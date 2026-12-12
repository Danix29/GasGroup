-- Realistic consumption profile per group (weight, traffic, A/C, headlights,
-- windows down). NULL = use the app's default profile.
ALTER TABLE public.groups
  ADD COLUMN IF NOT EXISTS consumption_profile JSONB;
