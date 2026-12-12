-- Per-trip driver: a trip can be driven by someone other than the group's
-- regular driver. NULL = regular group driver (backwards compatible).

ALTER TABLE public.trips
  ADD COLUMN IF NOT EXISTS driver_member_id UUID
    REFERENCES public.members(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_trips_driver_member_id
  ON public.trips (driver_member_id);

DROP FUNCTION IF EXISTS public.upsert_standard_trip(
  UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT
);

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
  p_activity_summary TEXT DEFAULT NULL,
  p_driver_member_id UUID DEFAULT NULL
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

  IF p_driver_member_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.members m
    WHERE m.id = p_driver_member_id AND m.group_id = p_group_id
  ) THEN
    RAISE EXCEPTION 'INVALID_DRIVER'
      USING ERRCODE = '23503',
            DETAIL = 'Driver must be a member of this group.';
  END IF;

  INSERT INTO public.trips (
    group_id, trip_date, is_special, mode, distance_km, fuel_price_per_l,
    fuel_source_label, total_cost, notes, created_by, updated_by, driver_member_id
  )
  VALUES (
    p_group_id, p_trip_date, false, p_mode, p_distance_km, p_fuel_price_per_l,
    p_fuel_source_label, p_total_cost, p_notes, p_actor_member_id,
    p_actor_member_id, p_driver_member_id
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
    driver_member_id = EXCLUDED.driver_member_id,
    updated_at = now()
  RETURNING id, (xmax = 0)
  INTO v_trip_id, v_was_inserted;

  SELECT * INTO v_trip FROM public.trips WHERE id = v_trip_id;

  DELETE FROM public.trip_participants WHERE trip_id = v_trip.id;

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
    INSERT INTO public.activity_logs (group_id, trip_id, actor_member_id, action, summary)
    VALUES (
      p_group_id, v_trip.id, p_actor_member_id,
      CASE WHEN v_was_inserted THEN 'trip_created' ELSE 'trip_updated' END,
      p_activity_summary
    );
  END IF;

  RETURN v_trip;
END;
$$;

DROP FUNCTION IF EXISTS public.update_trip_with_participants(
  UUID, UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT
);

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
  p_activity_summary TEXT DEFAULT NULL,
  p_driver_member_id UUID DEFAULT NULL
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

  IF p_driver_member_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.members m
    WHERE m.id = p_driver_member_id AND m.group_id = p_group_id
  ) THEN
    RAISE EXCEPTION 'INVALID_DRIVER'
      USING ERRCODE = '23503',
            DETAIL = 'Driver must be a member of this group.';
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
    driver_member_id = p_driver_member_id,
    updated_at = now()
  WHERE id = p_trip_id
    AND group_id = p_group_id
  RETURNING * INTO v_trip;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TRIP_NOT_FOUND'
      USING ERRCODE = 'P0002',
            DETAIL = 'Trip not found in this group.';
  END IF;

  DELETE FROM public.trip_participants WHERE trip_id = v_trip.id;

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
    INSERT INTO public.activity_logs (group_id, trip_id, actor_member_id, action, summary)
    VALUES (p_group_id, v_trip.id, p_actor_member_id, 'trip_updated', p_activity_summary);
  END IF;

  RETURN v_trip;
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_standard_trip(
  UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT, UUID
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_standard_trip(
  UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT, UUID
) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.update_trip_with_participants(
  UUID, UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT, UUID
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_trip_with_participants(
  UUID, UUID, DATE, TEXT, NUMERIC, NUMERIC, TEXT, NUMERIC, TEXT, UUID, JSONB, TEXT, UUID
) TO authenticated, anon;
