-- ============================================================================
-- User-to-User Call Signaling Schema (2026-12-04)
-- Supports 1:1 audio & video calls over Agora RTC with Supabase Realtime.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.call_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  channel_id TEXT NOT NULL,
  room_id UUID REFERENCES public.chat_rooms(id) ON DELETE CASCADE,
  caller_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  callee_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  call_type TEXT NOT NULL DEFAULT 'audio' CHECK (call_type IN ('audio', 'video')),
  status TEXT NOT NULL DEFAULT 'ringing' CHECK (status IN ('ringing', 'accepted', 'declined', 'ended', 'missed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  answered_at TIMESTAMPTZ,
  ended_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_call_sessions_callee_status
  ON public.call_sessions (callee_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_call_sessions_caller_status
  ON public.call_sessions (caller_id, status, created_at DESC);

ALTER TABLE public.call_sessions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Participants read own call sessions" ON public.call_sessions;
CREATE POLICY "Participants read own call sessions" ON public.call_sessions
  FOR SELECT TO authenticated
  USING (auth.uid() = caller_id OR auth.uid() = callee_id);

DROP POLICY IF EXISTS "Users initiate own call sessions" ON public.call_sessions;
CREATE POLICY "Users initiate own call sessions" ON public.call_sessions
  FOR INSERT TO authenticated
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = caller_id
    AND caller_id <> callee_id
  );

DROP POLICY IF EXISTS "Participants update own call sessions" ON public.call_sessions;
CREATE POLICY "Participants update own call sessions" ON public.call_sessions
  FOR UPDATE TO authenticated
  USING (NOT public.is_guest() AND (auth.uid() = caller_id OR auth.uid() = callee_id))
  WITH CHECK (NOT public.is_guest() AND (auth.uid() = caller_id OR auth.uid() = callee_id));

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'call_sessions'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.call_sessions;
  END IF;
END $$;
