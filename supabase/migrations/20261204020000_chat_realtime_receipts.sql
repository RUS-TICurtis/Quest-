-- ============================================================================
-- Chat Realtime, Read Receipts & Atomic Room Creation (2026-12-04)
-- Adds client_id deduplication, unread_count/lastReadAt tracking, atomic
-- create_chat_with_participants & mark_chat_read RPCs, and Realtime pubs.
-- ============================================================================

-- 1. Deterministic client_id on chat_messages for optimistic deduplication
ALTER TABLE public.chat_messages
  ADD COLUMN IF NOT EXISTS client_id TEXT;

CREATE INDEX IF NOT EXISTS idx_chat_messages_client_id
  ON public.chat_messages (client_id)
  WHERE client_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_chat_messages_room_created
  ON public.chat_messages ("roomId", "createdAt" DESC);

-- 2. Participant read-receipt & unread tracking
ALTER TABLE public.chat_participants
  ADD COLUMN IF NOT EXISTS "lastReadAt" TIMESTAMPTZ DEFAULT now(),
  ADD COLUMN IF NOT EXISTS unread_count INT NOT NULL DEFAULT 0;

-- 3. Atomic DM room creation RPC (avoids RLS race & duplicate DM rooms)
CREATE OR REPLACE FUNCTION public.create_chat_with_participants(p_other_user_id UUID)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_room_id UUID;
  v_peer_name TEXT;
  v_peer_avatar TEXT;
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required to create chat';
  END IF;

  IF p_other_user_id IS NULL OR p_other_user_id = v_uid THEN
    RAISE EXCEPTION 'Invalid target participant';
  END IF;

  SELECT cp1."roomId" INTO v_room_id
  FROM public.chat_participants cp1
  JOIN public.chat_participants cp2 ON cp1."roomId" = cp2."roomId"
  JOIN public.chat_rooms cr ON cr.id = cp1."roomId"
  WHERE cp1."userId" = v_uid
    AND cp2."userId" = p_other_user_id
    AND COALESCE(cr."isGroup", false) = false
    AND COALESCE(cr.room_type, 'dm') = 'dm'
  LIMIT 1;

  IF v_room_id IS NOT NULL THEN
    RETURN v_room_id;
  END IF;

  SELECT COALESCE(NULLIF(name, ''), NULLIF(username, ''), 'Chat'), "avatarUrl"
  INTO v_peer_name, v_peer_avatar
  FROM public.profiles
  WHERE id = p_other_user_id;

  INSERT INTO public.chat_rooms ("isGroup", room_type, name, "avatarUrl", "lastMessageText", "lastMessageTime")
  VALUES (false, 'dm', COALESCE(v_peer_name, 'Chat'), v_peer_avatar, '', now())
  RETURNING id INTO v_room_id;

  INSERT INTO public.chat_participants ("roomId", "userId", "lastReadAt", unread_count)
  VALUES
    (v_room_id, v_uid, now(), 0),
    (v_room_id, p_other_user_id, NULL, 0)
  ON CONFLICT ("roomId", "userId") DO NOTHING;

  RETURN v_room_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_chat_with_participants(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_chat_with_participants(UUID) TO authenticated;

-- 4. Atomic mark_chat_read RPC (updates lastReadAt & resets unread_count)
CREATE OR REPLACE FUNCTION public.mark_chat_read(p_room_id UUID)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RETURN;
  END IF;

  UPDATE public.chat_participants
  SET "lastReadAt" = now(),
      unread_count = 0
  WHERE "roomId" = p_room_id
    AND "userId" = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_chat_read(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_chat_read(UUID) TO authenticated;

-- 5. Ensure chat_participants & chat_rooms are in Realtime publication
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'chat_participants'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_participants;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'chat_rooms'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_rooms;
  END IF;
END $$;
