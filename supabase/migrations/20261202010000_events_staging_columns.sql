-- ============================================================================
-- Option A: Quest_backend -> public.events Staging Pipeline Columns (2026-12-02)
-- Adds nullable provenance, geo, and timestamp columns plus unique deduplication
-- constraint so Quest_backend can idempotently publish approved Ghana events.
-- ============================================================================

ALTER TABLE public.events
  ADD COLUMN IF NOT EXISTS source TEXT,
  ADD COLUMN IF NOT EXISTS external_url TEXT,
  ADD COLUMN IF NOT EXISTS ghana_region TEXT,
  ADD COLUMN IF NOT EXISTS latitude DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS starts_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'events_source_external_url_key'
      AND table_name = 'events'
  ) THEN
    ALTER TABLE public.events
      ADD CONSTRAINT events_source_external_url_key
      UNIQUE (source, external_url);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_events_starts_at
  ON public.events (starts_at)
  WHERE starts_at IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_events_ghana_region
  ON public.events (ghana_region)
  WHERE ghana_region IS NOT NULL;
