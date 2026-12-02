-- ============================================================================
-- Audit Remediation Migration (2026-12-02)
-- Aligns schema, RLS policies, RPCs, and video tables with Flutter & Edge Functions.
-- ============================================================================

-- 1. Profiles: add updated_at for update-profile edge function
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT now();

-- 2. Videos: add visibility column used by CreatorVideosNotifier
ALTER TABLE public.videos
  ADD COLUMN IF NOT EXISTS visibility TEXT DEFAULT 'public';

-- 3. Daily Quests: add category column used by QuestItem.toJson()
ALTER TABLE public.daily_quests
  ADD COLUMN IF NOT EXISTS category TEXT DEFAULT 'Personal';

-- 4. Communities & Events: add columns expected by Flutter models
ALTER TABLE public.communities
  ADD COLUMN IF NOT EXISTS "bannerUrl" TEXT;

ALTER TABLE public.events
  ADD COLUMN IF NOT EXISTS "muxPlaybackId" TEXT,
  ADD COLUMN IF NOT EXISTS "videoUrl" TEXT;

-- Events UPDATE policy (was missing)
DROP POLICY IF EXISTS "Authenticated users can update events" ON public.events;
CREATE POLICY "Authenticated users can update events" ON public.events
  FOR UPDATE TO authenticated
  USING (NOT public.is_guest())
  WITH CHECK (NOT public.is_guest());

-- 5. Community Posts: link author_id to public.profiles(id) for PostgREST joins
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'community_posts_author_profile_fkey'
      AND table_name = 'community_posts'
  ) THEN
    ALTER TABLE public.community_posts
      ADD CONSTRAINT community_posts_author_profile_fkey
      FOREIGN KEY (author_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;

-- 6. Chat Rooms & Chat Messages: rich metadata, room types, and proper RLS
ALTER TABLE public.chat_rooms
  ADD COLUMN IF NOT EXISTS room_type TEXT DEFAULT 'dm',
  ADD COLUMN IF NOT EXISTS handle TEXT,
  ADD COLUMN IF NOT EXISTS description TEXT;

ALTER TABLE public.chat_messages
  ADD COLUMN IF NOT EXISTS media_url TEXT,
  ADD COLUMN IF NOT EXISTS file_name TEXT,
  ADD COLUMN IF NOT EXISTS file_size INT,
  ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}';

DROP POLICY IF EXISTS "Allow public read access to chat_messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Allow public insert to chat_messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Participants read chat messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Participants insert chat messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Senders update own chat messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Senders delete own chat messages" ON public.chat_messages;

CREATE POLICY "Participants read chat messages" ON public.chat_messages
  FOR SELECT TO authenticated
  USING (public.is_chat_participant("roomId"));

CREATE POLICY "Participants insert chat messages" ON public.chat_messages
  FOR INSERT TO authenticated
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = "senderId"
    AND public.is_chat_participant("roomId")
  );

CREATE POLICY "Senders update own chat messages" ON public.chat_messages
  FOR UPDATE TO authenticated
  USING (auth.uid() = "senderId" AND NOT public.is_guest())
  WITH CHECK (auth.uid() = "senderId" AND NOT public.is_guest());

CREATE POLICY "Senders delete own chat messages" ON public.chat_messages
  FOR DELETE TO authenticated
  USING (auth.uid() = "senderId" AND NOT public.is_guest());

DROP POLICY IF EXISTS "Users leave chat rooms" ON public.chat_participants;
CREATE POLICY "Users leave chat rooms" ON public.chat_participants
  FOR DELETE TO authenticated
  USING ("userId" = auth.uid());

-- 7. Notifications: add UPDATE & DELETE RLS policies
DROP POLICY IF EXISTS "Users update own notifications" ON public.notifications;
CREATE POLICY "Users update own notifications" ON public.notifications
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users delete own notifications" ON public.notifications;
CREATE POLICY "Users delete own notifications" ON public.notifications
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- 8. Stories: add UPDATE & DELETE RLS policies
DROP POLICY IF EXISTS "Users update own stories" ON public.stories;
CREATE POLICY "Users update own stories" ON public.stories
  FOR UPDATE TO authenticated
  USING (user_id IS NULL OR auth.uid() = user_id);

DROP POLICY IF EXISTS "Users delete own stories" ON public.stories;
CREATE POLICY "Users delete own stories" ON public.stories
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- 9. Coordinate protect_profile_columns() with award_xp() RPC
CREATE OR REPLACE FUNCTION public.protect_profile_columns()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF COALESCE(auth.role(), 'service_role') = 'service_role'
     OR current_setting('app.xp_update', true) = '1' THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'INSERT' THEN
    NEW."level" := 1; NEW."currentXp" := 0; NEW."xpToNextLevel" := 100;
    NEW."streak" := 0; NEW."badges" := '{}'; NEW.role := 'user';
    NEW.creator_status := 'pending'; NEW.is_banned := false;
    NEW.is_shadowbanned := false;
  ELSE
    NEW."level" := OLD."level"; NEW."currentXp" := OLD."currentXp";
    NEW."xpToNextLevel" := OLD."xpToNextLevel"; NEW."streak" := OLD."streak";
    NEW."badges" := OLD."badges"; NEW.role := OLD.role;
    NEW.creator_status := OLD.creator_status; NEW.is_banned := OLD.is_banned;
    NEW.is_shadowbanned := OLD.is_shadowbanned;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.award_xp(p_user_id UUID, p_amount INT, p_reason TEXT)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_current_xp INT;
    v_current_level INT;
    v_needed_xp INT;
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() <> p_user_id THEN
        RAISE EXCEPTION 'Unauthorized XP target';
    END IF;
    IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 500 THEN
        RAISE EXCEPTION 'Invalid XP amount';
    END IF;

    SELECT "currentXp", "level" INTO v_current_xp, v_current_level
    FROM public.profiles
    WHERE id = p_user_id;

    IF v_current_xp IS NULL THEN
        RETURN;
    END IF;

    v_current_xp := v_current_xp + p_amount;

    LOOP
      v_needed_xp := (100 * power(1.25, v_current_level - 1))::INT;
      EXIT WHEN v_current_xp < v_needed_xp;

      v_current_xp := v_current_xp - v_needed_xp;
      v_current_level := v_current_level + 1;
    END LOOP;

    v_needed_xp := (100 * power(1.25, v_current_level - 1))::INT;

    PERFORM set_config('app.xp_update', '1', true);
    UPDATE public.profiles
    SET "currentXp" = v_current_xp, "level" = v_current_level, "xpToNextLevel" = v_needed_xp
    WHERE id = p_user_id;
END;
$$;

REVOKE ALL ON FUNCTION public.award_xp(UUID, INT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.award_xp(UUID, INT, TEXT) TO authenticated, service_role;

-- 10. Fix get_edge_feed RPC to query unified public.videos without dropped tables
CREATE OR REPLACE FUNCTION public.get_edge_feed(
  p_user_id UUID DEFAULT NULL,
  p_limit INT DEFAULT 15,
  p_cursor_rank INT DEFAULT 0,
  p_cursor_id UUID DEFAULT NULL,
  p_session_seed TEXT DEFAULT 'default',
  p_seen_ids UUID[] DEFAULT NULL,
  p_recent_genres TEXT[] DEFAULT '{}',
  p_local_blocked_ids UUID[] DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  creator_id UUID,
  title TEXT,
  description TEXT,
  video_url TEXT,
  thumbnail_url TEXT,
  duration_seconds INT,
  duration_ms INT,
  view_count INT,
  like_count INT,
  comment_count INT,
  share_count INT,
  status TEXT,
  category TEXT,
  avg_completion_pct NUMERIC,
  engagement_score NUMERIC,
  mux_playback_id TEXT,
  mux_status TEXT,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  deleted_at TIMESTAMPTZ,
  creator_username TEXT,
  creator_avatar_url TEXT,
  tmdb_id INT,
  tmdb_title TEXT,
  tmdb_type TEXT,
  liked_by_current_user BOOLEAN,
  rank_position INT
)
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
AS $$
BEGIN
  RETURN QUERY
  SELECT
    v.id,
    v.user_id AS creator_id,
    v.title,
    v.description,
    v.video_url,
    v.thumbnail_url,
    v.duration_seconds,
    COALESCE(v.duration_seconds, 0) * 1000 AS duration_ms,
    v.view_count,
    v.like_count,
    v.comment_count,
    v.share_count,
    COALESCE(v.visibility, 'public') AS status,
    CASE WHEN v.tags IS NOT NULL AND array_length(v.tags, 1) > 0
         THEN v.tags[1]
         ELSE NULL
    END AS category,
    0::NUMERIC AS avg_completion_pct,
    v.engagement_score,
    v.mux_playback_id,
    'ready'::TEXT AS mux_status,
    v.created_at,
    v.updated_at,
    NULL::TIMESTAMPTZ AS deleted_at,
    p.username AS creator_username,
    COALESCE(p.avatar_url, p."avatarUrl") AS creator_avatar_url,
    NULL::INT AS tmdb_id,
    NULL::TEXT AS tmdb_title,
    NULL::TEXT AS tmdb_type,
    EXISTS (
      SELECT 1 FROM public.video_reactions vr
       WHERE vr.video_id = v.id
         AND vr.user_id = p_user_id
         AND vr.reaction_type = 'heart'
    ) AS liked_by_current_user,
    (ROW_NUMBER() OVER (ORDER BY v.engagement_score DESC, v.created_at DESC, v.id ASC))::INT AS rank_position
  FROM public.videos v
  LEFT JOIN public.profiles p ON p.id = v.user_id
  WHERE v.video_type = 'feed'
    AND COALESCE(v.visibility, 'public') = 'public'
    AND COALESCE(p.is_banned, false) = false
    AND (COALESCE(p.is_shadowbanned, false) = false OR v.user_id = p_user_id)
    AND (
      p_seen_ids IS NULL
      OR array_length(p_seen_ids, 1) IS NULL
      OR v.id != ALL(p_seen_ids)
    )
    AND (
      p_local_blocked_ids IS NULL
      OR array_length(p_local_blocked_ids, 1) IS NULL
      OR v.user_id != ALL(p_local_blocked_ids)
    )
  ORDER BY v.engagement_score DESC, v.created_at DESC, v.id ASC
  OFFSET GREATEST(p_cursor_rank, 0)
  LIMIT p_limit;
END;
$$;
