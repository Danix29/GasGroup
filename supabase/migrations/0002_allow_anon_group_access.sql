-- Allow GasGroup access both with Supabase Anonymous Sign-Ins enabled
-- (`auth.uid() IS NOT NULL`, tracked in group_sessions) and disabled
-- (`auth.uid() IS NULL`, using the public anon API role), plus client writes
-- to `fuel_price_history` when live fuel prices are fetched via FUEL_API_URL.

CREATE OR REPLACE FUNCTION public.is_group_member(p_group_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN EXISTS (
      SELECT 1
      FROM public.groups g
      WHERE g.id = p_group_id
    )
    ELSE EXISTS (
      SELECT 1
      FROM public.group_sessions gs
      WHERE gs.user_id = auth.uid()
        AND gs.group_id = p_group_id
    )
  END;
$$;

CREATE OR REPLACE FUNCTION public.is_trip_member(p_trip_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN EXISTS (
      SELECT 1
      FROM public.trips t
      WHERE t.id = p_trip_id
    )
    ELSE EXISTS (
      SELECT 1
      FROM public.trips t
      JOIN public.group_sessions gs
        ON gs.group_id = t.group_id
      WHERE t.id = p_trip_id
        AND gs.user_id = auth.uid()
    )
  END;
$$;

CREATE OR REPLACE FUNCTION public.join_group_by_code(p_invite_code TEXT)
RETURNS SETOF public.groups
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_normalized TEXT := upper(trim(coalesce(p_invite_code, '')));
  v_group public.groups%ROWTYPE;
BEGIN
  IF v_normalized = '' THEN
    RETURN;
  END IF;

  SELECT *
    INTO v_group
  FROM public.groups
  WHERE upper(invite_code) = v_normalized
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF v_uid IS NOT NULL THEN
    INSERT INTO public.group_sessions (user_id, group_id)
    VALUES (v_uid, v_group.id)
    ON CONFLICT (user_id, group_id) DO NOTHING;
  END IF;

  RETURN NEXT v_group;
  RETURN;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_group_with_members(
  p_invite_code TEXT,
  p_name TEXT,
  p_base_distance_km NUMERIC,
  p_consumption_l_per_100km NUMERIC,
  p_fuel_type TEXT,
  p_driver_pin_hash TEXT,
  p_members JSONB,
  p_group_id UUID DEFAULT NULL
)
RETURNS public.groups
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_group_id UUID := COALESCE(p_group_id, gen_random_uuid());
  v_group public.groups%ROWTYPE;
BEGIN
  INSERT INTO public.groups (
    id,
    invite_code,
    name,
    base_distance_km,
    consumption_l_per_100km,
    fuel_type,
    driver_pin_hash,
    created_by_uid
  )
  VALUES (
    v_group_id,
    upper(trim(p_invite_code)),
    trim(p_name),
    p_base_distance_km,
    p_consumption_l_per_100km,
    p_fuel_type,
    NULLIF(trim(coalesce(p_driver_pin_hash, '')), ''),
    v_uid
  )
  RETURNING *
  INTO v_group;

  IF p_members IS NOT NULL AND jsonb_array_length(p_members) > 0 THEN
    INSERT INTO public.members (
      group_id,
      name,
      role,
      color_hex,
      avatar_icon,
      is_active
    )
    SELECT
      v_group.id,
      trim(elem->>'name'),
      elem->>'role',
      elem->>'color_hex',
      elem->>'avatar_icon',
      COALESCE((elem->>'is_active')::BOOLEAN, true)
    FROM jsonb_array_elements(p_members) AS elem;
  END IF;

  RETURN v_group;
END;
$$;

DROP POLICY IF EXISTS "groups_select_member" ON public.groups;
CREATE POLICY "groups_select_member"
  ON public.groups
  FOR SELECT
  TO anon, authenticated
  USING (
    auth.uid() IS NULL
    OR created_by_uid = auth.uid()
    OR public.is_group_member(id)
  );

DROP POLICY IF EXISTS "groups_insert_authenticated" ON public.groups;
DROP POLICY IF EXISTS "groups_insert_anon_or_auth" ON public.groups;
CREATE POLICY "groups_insert_anon_or_auth"
  ON public.groups
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    (auth.uid() IS NULL AND created_by_uid IS NULL)
    OR (auth.uid() IS NOT NULL AND created_by_uid = auth.uid())
  );

DROP POLICY IF EXISTS "fuel_price_history_insert_client" ON public.fuel_price_history;
CREATE POLICY "fuel_price_history_insert_client"
  ON public.fuel_price_history
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (price > 0);

DROP POLICY IF EXISTS "fuel_price_history_update_client" ON public.fuel_price_history;
CREATE POLICY "fuel_price_history_update_client"
  ON public.fuel_price_history
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (price > 0);

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO anon, authenticated;
