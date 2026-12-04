-- ============================================================================
-- Security & RLS Lockdown Migration (2026-12-04)
-- Eliminates permissive development-era policies, locks down privilege
-- escalation paths, adds atomic join_beacon RPC, and sets search_path on
-- SECURITY DEFINER functions.
-- ============================================================================

-- 1. Communities: require authenticated non-guest for INSERT
DROP POLICY IF EXISTS "Allow public insert to communities" ON public.communities;
CREATE POLICY "Authenticated users can create communities" ON public.communities
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest());

-- 2. Events: require authenticated non-guest for INSERT
DROP POLICY IF EXISTS "Allow public insert to events" ON public.events;
CREATE POLICY "Authenticated users can create events" ON public.events
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest());

-- 3. Stories: require authenticated non-guest owner for INSERT & UPDATE
DROP POLICY IF EXISTS "Allow public insert to stories" ON public.stories;
CREATE POLICY "Authenticated users can create own stories" ON public.stories
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest() AND auth.uid() = user_id);

DROP POLICY IF EXISTS "Users update own stories" ON public.stories;
CREATE POLICY "Users update own stories" ON public.stories
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id AND NOT public.is_guest())
  WITH CHECK (auth.uid() = user_id AND NOT public.is_guest());

-- 4. Leaderboard: remove public INSERT (written by service_role / server triggers)
DROP POLICY IF EXISTS "Allow public insert to leaderboard" ON public.leaderboard;

-- 5. Radar Nodes: require authenticated non-guest for INSERT
DROP POLICY IF EXISTS "Allow public insert to radar_nodes" ON public.radar_nodes;
CREATE POLICY "Authenticated users can create radar nodes" ON public.radar_nodes
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest());

-- 6. Stage Rooms: require authenticated non-guest host for INSERT & UPDATE
DROP POLICY IF EXISTS "Allow public insert to stage_rooms" ON public.stage_rooms;
CREATE POLICY "Hosts can create stage rooms" ON public.stage_rooms
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest() AND auth.uid() = "hostId");

DROP POLICY IF EXISTS "Hosts can update own stage rooms" ON public.stage_rooms;
CREATE POLICY "Hosts can update own stage rooms" ON public.stage_rooms
  FOR UPDATE TO authenticated
  USING (NOT public.is_guest() AND auth.uid() = "hostId")
  WITH CHECK (NOT public.is_guest() AND auth.uid() = "hostId");

-- 7. Daily Quests: scope SELECT/INSERT/UPDATE to owning user
DROP POLICY IF EXISTS "Allow public read access to daily_quests" ON public.daily_quests;
DROP POLICY IF EXISTS "Allow public insert to daily_quests" ON public.daily_quests;
DROP POLICY IF EXISTS "Allow public update to daily_quests" ON public.daily_quests;

CREATE POLICY "Users read own daily quests" ON public.daily_quests
  FOR SELECT TO authenticated
  USING (auth.uid() = "userId");

CREATE POLICY "Users create own daily quests" ON public.daily_quests
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest() AND auth.uid() = "userId");

CREATE POLICY "Users update own daily quests" ON public.daily_quests
  FOR UPDATE TO authenticated
  USING (NOT public.is_guest() AND auth.uid() = "userId")
  WITH CHECK (NOT public.is_guest() AND auth.uid() = "userId");

-- 8. Videos: disallow anonymous / null user_id inserts
DROP POLICY IF EXISTS "Users can insert own videos" ON public.videos;
CREATE POLICY "Users can insert own videos" ON public.videos
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest() AND auth.uid() = user_id);

-- 9. User Trust Scores: read-only for clients; written only by service_role
DROP POLICY IF EXISTS "Users can upsert own trust score" ON public.user_trust_scores;

-- 10. Beacons: restrict direct UPDATE to creator; provide atomic join_beacon RPC
DROP POLICY IF EXISTS "Authenticated users can update attendee lists" ON public.beacons;
CREATE POLICY "Creators update own beacons" ON public.beacons
  FOR UPDATE TO authenticated
  USING (NOT public.is_guest() AND auth.uid() = creator_id)
  WITH CHECK (NOT public.is_guest() AND auth.uid() = creator_id);

CREATE OR REPLACE FUNCTION public.join_beacon(p_beacon_id UUID, p_user_avatar TEXT DEFAULT '')
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required to join beacon';
  END IF;

  UPDATE public.beacons
  SET
    attendee_ids = CASE
      WHEN v_uid = ANY(attendee_ids) THEN attendee_ids
      ELSE array_append(attendee_ids, v_uid)
    END,
    attendee_avatars = CASE
      WHEN v_uid = ANY(attendee_ids) THEN attendee_avatars
      ELSE array_append(attendee_avatars, COALESCE(p_user_avatar, ''))
    END
  WHERE id = p_beacon_id
    AND expires_at > now();
END;
$$;

REVOKE ALL ON FUNCTION public.join_beacon(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_beacon(UUID, TEXT) TO authenticated;

-- 11. Chat Participants: allow adding self or adding members if already a participant
DROP POLICY IF EXISTS "Members add participants" ON public.chat_participants;
CREATE POLICY "Members add participants" ON public.chat_participants
  FOR INSERT TO authenticated
  WITH CHECK (
    NOT public.is_guest()
    AND (
      "userId" = auth.uid()
      OR public.is_chat_participant("roomId")
    )
  );

-- 12. Video Engagement Events: bind user_id to caller
DROP POLICY IF EXISTS "Auth insert engagement" ON public.video_engagement_events;
CREATE POLICY "Auth insert engagement" ON public.video_engagement_events
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() IS NOT NULL AND user_id = auth.uid());

-- 13. Harden award_xp() against unauthenticated or guest callers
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
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    IF auth.uid() IS NULL OR public.is_guest() OR auth.uid() <> p_user_id THEN
      RAISE EXCEPTION 'Unauthorized XP target';
    END IF;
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

-- 14. Pin search_path on existing SECURITY DEFINER functions (when present)
DO $$
BEGIN
  IF to_regprocedure('public.is_admin_or_reviewer()') IS NOT NULL THEN
    ALTER FUNCTION public.is_admin_or_reviewer() SET search_path = public;
  END IF;
  IF to_regprocedure('public.handle_community_comment_count()') IS NOT NULL THEN
    ALTER FUNCTION public.handle_community_comment_count() SET search_path = public;
  END IF;
  IF to_regprocedure('public.handle_reaction_count()') IS NOT NULL THEN
    ALTER FUNCTION public.handle_reaction_count() SET search_path = public;
  END IF;
  IF to_regprocedure('public.handle_video_comment_count()') IS NOT NULL THEN
    ALTER FUNCTION public.handle_video_comment_count() SET search_path = public;
  END IF;
  IF to_regprocedure('public.get_edge_feed(uuid,integer,integer,uuid,text,uuid[],text[],uuid[])') IS NOT NULL THEN
    ALTER FUNCTION public.get_edge_feed(UUID, INT, INT, UUID, TEXT, UUID[], TEXT[], UUID[]) SET search_path = public;
  END IF;
END $$;
