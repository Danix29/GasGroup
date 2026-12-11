-- GasGroup initial schema, closed-month guards, Realtime publication, and RLS
-- Target: Supabase PostgreSQL

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- 1. Core Tables
-- ============================================================================

CREATE TABLE public.groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  invite_code TEXT UNIQUE NOT NULL,
  name TEXT NOT NULL,
  base_distance_km NUMERIC(6,2) NOT NULL DEFAULT 24.0 CHECK (base_distance_km > 0),
  consumption_l_per_100km NUMERIC(5,2) NOT NULL DEFAULT 6.5 CHECK (consumption_l_per_100km > 0),
  fuel_type TEXT NOT NULL DEFAULT 'gasolina95'
    CHECK (fuel_type IN ('gasolina95', 'gasolina98', 'gasoleoA', 'gasoleoPremium', 'glp')),
  station_id TEXT,
  station_name TEXT,
  manual_price_override NUMERIC(6,3)
    CHECK (manual_price_override IS NULL OR manual_price_override > 0),
  driver_pin_hash TEXT,
  created_by_uid UUID DEFAULT auth.uid(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX groups_invite_code_upper_idx
  ON public.groups (upper(invite_code));

CREATE TABLE public.group_sessions (
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, group_id)
);

CREATE INDEX idx_group_sessions_group_id
  ON public.group_sessions (group_id);

CREATE TABLE public.members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('driver', 'passenger')),
  color_hex TEXT NOT NULL,
  avatar_icon TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT true,
  archived_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_members_group_id
  ON public.members (group_id);

CREATE TABLE public.trips (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  trip_date DATE NOT NULL,
  is_special BOOLEAN NOT NULL DEFAULT false,
  mode TEXT NOT NULL CHECK (mode IN ('round_trip', 'outbound', 'return', 'custom')),
  distance_km NUMERIC(7,2) NOT NULL CHECK (distance_km >= 0),
  fuel_price_per_l NUMERIC(6,3) NOT NULL CHECK (fuel_price_per_l >= 0),
  fuel_source_label TEXT NOT NULL,
  total_cost NUMERIC(10,4) NOT NULL CHECK (total_cost >= 0),
  notes TEXT,
  created_by UUID REFERENCES public.members(id) ON DELETE SET NULL,
  updated_by UUID REFERENCES public.members(id) ON DELETE SET NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Guarantees at most 1 standard university trip per group per day, while
-- allowing unlimited special trips (is_special = true) on the same date.
CREATE UNIQUE INDEX trips_unique_standard_per_day
  ON public.trips (group_id, trip_date)
  WHERE NOT is_special;

CREATE INDEX idx_trips_group_date
  ON public.trips (group_id, trip_date DESC);

CREATE TABLE public.trip_participants (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  trip_id UUID NOT NULL REFERENCES public.trips(id) ON DELETE CASCADE,
  member_id UUID NOT NULL REFERENCES public.members(id),
  leg TEXT NOT NULL CHECK (leg IN ('both', 'outbound', 'return')),
  share_amount NUMERIC(10,4) NOT NULL CHECK (share_amount >= 0),
  UNIQUE (trip_id, member_id, leg)
);

CREATE INDEX idx_trip_participants_trip_id
  ON public.trip_participants (trip_id);

CREATE INDEX idx_trip_participants_member_id
  ON public.trip_participants (member_id);

CREATE TABLE public.monthly_settlements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  year_month TEXT NOT NULL CHECK (year_month ~ '^\d{4}-\d{2}$'),
  member_id UUID NOT NULL REFERENCES public.members(id),
  is_paid BOOLEAN NOT NULL DEFAULT false,
  paid_amount NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (paid_amount >= 0),
  paid_at TIMESTAMPTZ,
  UNIQUE (group_id, year_month, member_id)
);

CREATE INDEX idx_monthly_settlements_group_month
  ON public.monthly_settlements (group_id, year_month);

CREATE TABLE public.closed_months (
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  year_month TEXT NOT NULL CHECK (year_month ~ '^\d{4}-\d{2}$'),
  closed_by UUID REFERENCES public.members(id) ON DELETE SET NULL,
  closed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, year_month)
);

CREATE TABLE public.activity_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  trip_id UUID REFERENCES public.trips(id) ON DELETE SET NULL,
  actor_member_id UUID REFERENCES public.members(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  summary TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_activity_logs_group_created
  ON public.activity_logs (group_id, created_at DESC);

CREATE TABLE public.fuel_price_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  station_id TEXT NOT NULL,
  fuel_type TEXT NOT NULL
    CHECK (fuel_type IN ('gasolina95', 'gasolina98', 'gasoleoA', 'gasoleoPremium', 'glp')),
  price NUMERIC(6,3) NOT NULL CHECK (price > 0),
  recorded_date DATE NOT NULL,
  UNIQUE (station_id, fuel_type, recorded_date)
);

CREATE INDEX idx_fuel_price_history_lookup
  ON public.fuel_price_history (station_id, fuel_type, recorded_date DESC);

-- ============================================================================
-- 2. Triggers & Integrity Guards
-- ============================================================================

CREATE OR REPLACE FUNCTION public.prevent_closed_month_trip_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP IN ('DELETE', 'UPDATE') THEN
    IF EXISTS (
      SELECT 1
      FROM public.closed_months cm
      WHERE cm.group_id = OLD.group_id
        AND cm.year_month = to_char(OLD.trip_date, 'YYYY-MM')
    ) THEN
      RAISE EXCEPTION 'MONTH_CLOSED'
        USING ERRCODE = 'P0001',
              DETAIL = 'Cannot modify or delete trips in a closed month.';
    END IF;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    IF EXISTS (
      SELECT 1
      FROM public.closed_months cm
      WHERE cm.group_id = NEW.group_id
        AND cm.year_month = to_char(NEW.trip_date, 'YYYY-MM')
    ) THEN
      RAISE EXCEPTION 'MONTH_CLOSED'
        USING ERRCODE = 'P0001',
              DETAIL = 'Cannot insert or move trips into a closed month.';
    END IF;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE TRIGGER trg_01_prevent_closed_month_trip_mutation
  BEFORE INSERT OR UPDATE OR DELETE ON public.trips
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_closed_month_trip_mutation();

CREATE OR REPLACE FUNCTION public.set_trips_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_02_set_trips_updated_at
  BEFORE UPDATE ON public.trips
  FOR EACH ROW
  EXECUTE FUNCTION public.set_trips_updated_at();

CREATE OR REPLACE FUNCTION public.prevent_closed_month_participant_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP IN ('DELETE', 'UPDATE') THEN
    IF EXISTS (
      SELECT 1
      FROM public.trips t
      JOIN public.closed_months cm
        ON cm.group_id = t.group_id
       AND cm.year_month = to_char(t.trip_date, 'YYYY-MM')
      WHERE t.id = OLD.trip_id
    ) THEN
      RAISE EXCEPTION 'MONTH_CLOSED'
        USING ERRCODE = 'P0001',
              DETAIL = 'Cannot modify or delete participants for a trip in a closed month.';
    END IF;
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    IF EXISTS (
      SELECT 1
      FROM public.trips t
      JOIN public.closed_months cm
        ON cm.group_id = t.group_id
       AND cm.year_month = to_char(t.trip_date, 'YYYY-MM')
      WHERE t.id = NEW.trip_id
    ) THEN
      RAISE EXCEPTION 'MONTH_CLOSED'
        USING ERRCODE = 'P0001',
              DETAIL = 'Cannot insert or update participants for a trip in a closed month.';
    END IF;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE TRIGGER trg_prevent_closed_month_participant_mutation
  BEFORE INSERT OR UPDATE OR DELETE ON public.trip_participants
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_closed_month_participant_mutation();

-- ============================================================================
-- 3. Session Helpers & RPCs
-- ============================================================================

CREATE OR REPLACE FUNCTION public.is_group_member(p_group_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.group_sessions gs
      WHERE gs.user_id = auth.uid()
        AND gs.group_id = p_group_id
    );
$$;

CREATE OR REPLACE FUNCTION public.is_trip_member(p_trip_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.trips t
      JOIN public.group_sessions gs
        ON gs.group_id = t.group_id
      WHERE t.id = p_trip_id
        AND gs.user_id = auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.auto_register_group_creator_session()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.created_by_uid IS NOT NULL THEN
    INSERT INTO public.group_sessions (user_id, group_id)
    VALUES (NEW.created_by_uid, NEW.id)
    ON CONFLICT (user_id, group_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_auto_register_group_creator_session
  AFTER INSERT ON public.groups
  FOR EACH ROW
  EXECUTE FUNCTION public.auto_register_group_creator_session();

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
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED'
      USING ERRCODE = '28000',
            DETAIL = 'Anonymous or authenticated Supabase session is required to join a group.';
  END IF;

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

  INSERT INTO public.group_sessions (user_id, group_id)
  VALUES (v_uid, v_group.id)
  ON CONFLICT (user_id, group_id) DO NOTHING;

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
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED'
      USING ERRCODE = '28000',
            DETAIL = 'Anonymous or authenticated Supabase session is required to create a group.';
  END IF;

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

CREATE OR REPLACE FUNCTION public.upsert_standard_trip(
  p_group_id UUID,
  p_trip_date DATE,
  p_mode TEXT,
  p_distance_km NUMERIC,
  p_fuel_price_per_l NUMERIC,
  p_fuel_source_label TEXT,
  p_total_cost NUMERIC,
  p_notes TEXT,
  p_actor_member_id UUID,
  p_participants JSONB,
  p_activity_summary TEXT DEFAULT NULL
)
RETURNS public.trips
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_trip public.trips%ROWTYPE;
  v_trip_id UUID;
  v_was_inserted BOOLEAN;
BEGIN
  IF NOT public.is_group_member(p_group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN'
      USING ERRCODE = '42501',
            DETAIL = 'Caller does not belong to this group.';
  END IF;

  INSERT INTO public.trips (
    group_id,
    trip_date,
    is_special,
    mode,
    distance_km,
    fuel_price_per_l,
    fuel_source_label,
    total_cost,
    notes,
    created_by,
    updated_by
  )
  VALUES (
    p_group_id,
    p_trip_date,
    false,
    p_mode,
    p_distance_km,
    p_fuel_price_per_l,
    p_fuel_source_label,
    p_total_cost,
    p_notes,
    p_actor_member_id,
    p_actor_member_id
  )
  ON CONFLICT (group_id, trip_date) WHERE NOT is_special
  DO UPDATE SET
    mode = EXCLUDED.mode,
    distance_km = EXCLUDED.distance_km,
    fuel_price_per_l = EXCLUDED.fuel_price_per_l,
    fuel_source_label = EXCLUDED.fuel_source_label,
    total_cost = EXCLUDED.total_cost,
    notes = EXCLUDED.notes,
    updated_by = EXCLUDED.updated_by,
    updated_at = now()
  RETURNING id, (xmax = 0)
  INTO v_trip_id, v_was_inserted;

  SELECT *
    INTO v_trip
  FROM public.trips
  WHERE id = v_trip_id;

  DELETE FROM public.trip_participants
  WHERE trip_id = v_trip.id;

  IF p_participants IS NOT NULL AND jsonb_array_length(p_participants) > 0 THEN
    INSERT INTO public.trip_participants (trip_id, member_id, leg, share_amount)
    SELECT
      v_trip.id,
      (elem->>'member_id')::UUID,
      elem->>'leg',
      (elem->>'share_amount')::NUMERIC(10,4)
    FROM jsonb_array_elements(p_participants) AS elem;
  END IF;

  IF p_activity_summary IS NOT NULL AND length(trim(p_activity_summary)) > 0 THEN
    INSERT INTO public.activity_logs (
      group_id,
      trip_id,
      actor_member_id,
      action,
      summary
    )
    VALUES (
      p_group_id,
      v_trip.id,
      p_actor_member_id,
      CASE WHEN v_was_inserted THEN 'trip_created' ELSE 'trip_updated' END,
      p_activity_summary
    );
  END IF;

  RETURN v_trip;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_trip_with_participants(
  p_trip_id UUID,
  p_group_id UUID,
  p_trip_date DATE,
  p_mode TEXT,
  p_distance_km NUMERIC,
  p_fuel_price_per_l NUMERIC,
  p_fuel_source_label TEXT,
  p_total_cost NUMERIC,
  p_notes TEXT,
  p_actor_member_id UUID,
  p_participants JSONB,
  p_activity_summary TEXT DEFAULT NULL
)
RETURNS public.trips
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_trip public.trips%ROWTYPE;
BEGIN
  IF NOT public.is_group_member(p_group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN'
      USING ERRCODE = '42501',
            DETAIL = 'Caller does not belong to this group.';
  END IF;

  UPDATE public.trips
  SET
    trip_date = p_trip_date,
    mode = p_mode,
    distance_km = p_distance_km,
    fuel_price_per_l = p_fuel_price_per_l,
    fuel_source_label = p_fuel_source_label,
    total_cost = p_total_cost,
    notes = p_notes,
    updated_by = p_actor_member_id,
    updated_at = now()
  WHERE id = p_trip_id
    AND group_id = p_group_id
  RETURNING *
  INTO v_trip;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TRIP_NOT_FOUND'
      USING ERRCODE = 'P0002',
            DETAIL = 'Trip not found in this group.';
  END IF;

  DELETE FROM public.trip_participants
  WHERE trip_id = v_trip.id;

  IF p_participants IS NOT NULL AND jsonb_array_length(p_participants) > 0 THEN
    INSERT INTO public.trip_participants (trip_id, member_id, leg, share_amount)
    SELECT
      v_trip.id,
      (elem->>'member_id')::UUID,
      elem->>'leg',
      (elem->>'share_amount')::NUMERIC(10,4)
    FROM jsonb_array_elements(p_participants) AS elem;
  END IF;

  IF p_activity_summary IS NOT NULL AND length(trim(p_activity_summary)) > 0 THEN
    INSERT INTO public.activity_logs (
      group_id,
      trip_id,
      actor_member_id,
      action,
      summary
    )
    VALUES (
      p_group_id,
      v_trip.id,
      p_actor_member_id,
      'trip_updated',
      p_activity_summary
    );
  END IF;

  RETURN v_trip;
END;
$$;

REVOKE ALL ON FUNCTION public.join_group_by_code(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.join_group_by_code(TEXT) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.create_group_with_members(
  TEXT, TEXT, NUMERIC, NUMERIC, TEXT, TEXT, JSONB, UUID
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_group_with_members(
  TEXT, TEXT, NUMERIC, NUMERIC, TEXT, TEXT, JSONB, UUID
) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.upsert_standard_trip(
  UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_standard_trip(
  UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT
) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.update_trip_with_participants(
  UUID, UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_trip_with_participants(
  UUID, UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT
) TO authenticated, anon;

-- ============================================================================
-- 4. Row Level Security (RLS)
-- ============================================================================

ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trips ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trip_participants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.monthly_settlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.closed_months ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activity_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fuel_price_history ENABLE ROW LEVEL SECURITY;

-- groups
CREATE POLICY "groups_select_member"
  ON public.groups
  FOR SELECT
  USING (created_by_uid = auth.uid() OR public.is_group_member(id));

CREATE POLICY "groups_insert_authenticated"
  ON public.groups
  FOR INSERT
  WITH CHECK (
    auth.uid() IS NOT NULL
    AND created_by_uid = auth.uid()
  );

CREATE POLICY "groups_update_member"
  ON public.groups
  FOR UPDATE
  USING (public.is_group_member(id))
  WITH CHECK (public.is_group_member(id));

-- group_sessions (managed via join_group_by_code / creator trigger)
CREATE POLICY "group_sessions_select_own"
  ON public.group_sessions
  FOR SELECT
  USING (user_id = auth.uid());

CREATE POLICY "group_sessions_delete_own"
  ON public.group_sessions
  FOR DELETE
  USING (user_id = auth.uid());

-- members
CREATE POLICY "members_select_group"
  ON public.members
  FOR SELECT
  USING (public.is_group_member(group_id));

CREATE POLICY "members_insert_group"
  ON public.members
  FOR INSERT
  WITH CHECK (public.is_group_member(group_id));

CREATE POLICY "members_update_group"
  ON public.members
  FOR UPDATE
  USING (public.is_group_member(group_id))
  WITH CHECK (public.is_group_member(group_id));

CREATE POLICY "members_delete_group"
  ON public.members
  FOR DELETE
  USING (public.is_group_member(group_id));

-- trips
CREATE POLICY "trips_select_group"
  ON public.trips
  FOR SELECT
  USING (public.is_group_member(group_id));

CREATE POLICY "trips_insert_group"
  ON public.trips
  FOR INSERT
  WITH CHECK (public.is_group_member(group_id));

CREATE POLICY "trips_update_group"
  ON public.trips
  FOR UPDATE
  USING (public.is_group_member(group_id))
  WITH CHECK (public.is_group_member(group_id));

CREATE POLICY "trips_delete_group"
  ON public.trips
  FOR DELETE
  USING (public.is_group_member(group_id));

-- trip_participants
CREATE POLICY "trip_participants_select_group"
  ON public.trip_participants
  FOR SELECT
  USING (public.is_trip_member(trip_id));

CREATE POLICY "trip_participants_insert_group"
  ON public.trip_participants
  FOR INSERT
  WITH CHECK (
    public.is_trip_member(trip_id)
    AND EXISTS (
      SELECT 1
      FROM public.trips t
      JOIN public.members m
        ON m.group_id = t.group_id
      WHERE t.id = trip_id
        AND m.id = member_id
    )
  );

CREATE POLICY "trip_participants_update_group"
  ON public.trip_participants
  FOR UPDATE
  USING (public.is_trip_member(trip_id))
  WITH CHECK (
    public.is_trip_member(trip_id)
    AND EXISTS (
      SELECT 1
      FROM public.trips t
      JOIN public.members m
        ON m.group_id = t.group_id
      WHERE t.id = trip_id
        AND m.id = member_id
    )
  );

CREATE POLICY "trip_participants_delete_group"
  ON public.trip_participants
  FOR DELETE
  USING (public.is_trip_member(trip_id));

-- monthly_settlements
CREATE POLICY "monthly_settlements_select_group"
  ON public.monthly_settlements
  FOR SELECT
  USING (public.is_group_member(group_id));

CREATE POLICY "monthly_settlements_insert_group"
  ON public.monthly_settlements
  FOR INSERT
  WITH CHECK (
    public.is_group_member(group_id)
    AND EXISTS (
      SELECT 1
      FROM public.members m
      WHERE m.id = member_id
        AND m.group_id = monthly_settlements.group_id
    )
  );

CREATE POLICY "monthly_settlements_update_group"
  ON public.monthly_settlements
  FOR UPDATE
  USING (public.is_group_member(group_id))
  WITH CHECK (
    public.is_group_member(group_id)
    AND EXISTS (
      SELECT 1
      FROM public.members m
      WHERE m.id = member_id
        AND m.group_id = monthly_settlements.group_id
    )
  );

CREATE POLICY "monthly_settlements_delete_group"
  ON public.monthly_settlements
  FOR DELETE
  USING (public.is_group_member(group_id));

-- closed_months
CREATE POLICY "closed_months_select_group"
  ON public.closed_months
  FOR SELECT
  USING (public.is_group_member(group_id));

CREATE POLICY "closed_months_insert_group"
  ON public.closed_months
  FOR INSERT
  WITH CHECK (public.is_group_member(group_id));

CREATE POLICY "closed_months_update_group"
  ON public.closed_months
  FOR UPDATE
  USING (public.is_group_member(group_id))
  WITH CHECK (public.is_group_member(group_id));

CREATE POLICY "closed_months_delete_group"
  ON public.closed_months
  FOR DELETE
  USING (public.is_group_member(group_id));

-- activity_logs
CREATE POLICY "activity_logs_select_group"
  ON public.activity_logs
  FOR SELECT
  USING (public.is_group_member(group_id));

CREATE POLICY "activity_logs_insert_group"
  ON public.activity_logs
  FOR INSERT
  WITH CHECK (public.is_group_member(group_id));

-- fuel_price_history (public read; writes only via service_role in Edge Function)
CREATE POLICY "fuel_price_history_select_all"
  ON public.fuel_price_history
  FOR SELECT
  USING (true);

-- ============================================================================
-- 5. Realtime Publication
-- ============================================================================

-- Ensure Realtime DELETE events include non-PK filter columns (e.g. group_id)
ALTER TABLE public.members REPLICA IDENTITY FULL;
ALTER TABLE public.trips REPLICA IDENTITY FULL;
ALTER TABLE public.trip_participants REPLICA IDENTITY FULL;
ALTER TABLE public.monthly_settlements REPLICA IDENTITY FULL;

ALTER PUBLICATION supabase_realtime ADD TABLE public.groups;
ALTER PUBLICATION supabase_realtime ADD TABLE public.members;
ALTER PUBLICATION supabase_realtime ADD TABLE public.trips;
ALTER PUBLICATION supabase_realtime ADD TABLE public.trip_participants;
ALTER PUBLICATION supabase_realtime ADD TABLE public.monthly_settlements;
ALTER PUBLICATION supabase_realtime ADD TABLE public.closed_months;
ALTER PUBLICATION supabase_realtime ADD TABLE public.activity_logs;
