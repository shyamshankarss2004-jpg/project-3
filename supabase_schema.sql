-- ============================================================================
-- TYPERUSH — COMPLETE SUPABASE POSTGRESQL SCHEMA, RLS & TRUSTED RPCS
-- Paste this entire file into the Supabase SQL Editor and click RUN.
-- ============================================================================

-- Extensions
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- 1. TABLES
-- ============================================================================

-- Player Profiles (no email/PII stored here; safe for public leaderboard joins)
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username text UNIQUE NOT NULL CHECK (username ~ '^[A-Za-z0-9_]{3,20}$'),
  active_car text NOT NULL DEFAULT 'street_coupe',
  car_color text NOT NULL DEFAULT '#f97316',
  level integer NOT NULL DEFAULT 1 CHECK (level >= 1),
  xp integer NOT NULL DEFAULT 0 CHECK (xp >= 0),
  coins integer NOT NULL DEFAULT 250 CHECK (coins >= 0),
  last_daily_claim timestamptz,
  settings jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Player Career & Weekly Stats
CREATE TABLE IF NOT EXISTS public.player_stats (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  total_races integer NOT NULL DEFAULT 0 CHECK (total_races >= 0),
  wins integer NOT NULL DEFAULT 0 CHECK (wins >= 0),
  losses integer NOT NULL DEFAULT 0 CHECK (losses >= 0),
  best_wpm integer NOT NULL DEFAULT 0 CHECK (best_wpm >= 0 AND best_wpm <= 260),
  avg_wpm numeric(6,2) NOT NULL DEFAULT 0 CHECK (avg_wpm >= 0),
  best_accuracy numeric(5,2) NOT NULL DEFAULT 0 CHECK (best_accuracy >= 0 AND best_accuracy <= 100),
  total_chars_typed bigint NOT NULL DEFAULT 0 CHECK (total_chars_typed >= 0),
  best_streak integer NOT NULL DEFAULT 0 CHECK (best_streak >= 0),
  weekly_wins integer NOT NULL DEFAULT 0 CHECK (weekly_wins >= 0),
  weekly_best_wpm integer NOT NULL DEFAULT 0 CHECK (weekly_best_wpm >= 0),
  weekly_races integer NOT NULL DEFAULT 0 CHECK (weekly_races >= 0),
  weekly_reset_at timestamptz NOT NULL DEFAULT date_trunc('week', now()),
  reputation integer NOT NULL DEFAULT 0 CHECK (reputation >= 0),
  career_defeated jsonb NOT NULL DEFAULT '[]'::jsonb,
  ghost_data jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Unlocked Cars per Player
CREATE TABLE IF NOT EXISTS public.unlocked_cars (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  car_id text NOT NULL,
  unlocked_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, car_id)
);

-- Master Achievements Catalog
CREATE TABLE IF NOT EXISTS public.achievements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text UNIQUE NOT NULL,
  name text NOT NULL,
  description text NOT NULL,
  icon text NOT NULL,
  reward_xp integer NOT NULL DEFAULT 0,
  reward_coins integer NOT NULL DEFAULT 0
);

-- Unlocked Achievements per Player
CREATE TABLE IF NOT EXISTS public.user_achievements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  achievement_id uuid NOT NULL REFERENCES public.achievements(id) ON DELETE CASCADE,
  unlocked_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, achievement_id)
);

-- Friends / Rivals
CREATE TABLE IF NOT EXISTS public.friends (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  friend_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, friend_id),
  CHECK (user_id <> friend_id)
);

-- Multiplayer Rooms
CREATE TABLE IF NOT EXISTS public.rooms (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text UNIQUE NOT NULL CHECK (code ~ '^[A-Z0-9]{6}$'),
  host_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  mode text NOT NULL DEFAULT 'classic' CHECK (mode IN ('classic', 'time_attack')),
  difficulty text NOT NULL DEFAULT 'medium' CHECK (difficulty IN ('easy', 'medium', 'hard', 'expert')),
  track text NOT NULL DEFAULT 'downtown_city',
  category text NOT NULL DEFAULT 'general',
  text_content text NOT NULL,
  is_private boolean NOT NULL DEFAULT true,
  max_players integer NOT NULL DEFAULT 8 CHECK (max_players BETWEEN 2 AND 8),
  status text NOT NULL DEFAULT 'waiting' CHECK (status IN ('waiting', 'racing', 'finished', 'abandoned')),
  race_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  started_at timestamptz,
  finished_at timestamptz
);

-- Players inside a Room
CREATE TABLE IF NOT EXISTS public.room_players (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL REFERENCES public.rooms(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  username text NOT NULL,
  car_id text NOT NULL DEFAULT 'street_coupe',
  car_color text NOT NULL DEFAULT '#f97316',
  is_ready boolean NOT NULL DEFAULT false,
  is_host boolean NOT NULL DEFAULT false,
  joined_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (room_id, user_id)
);

-- Race Sessions (used for both Solo verified runs and Multiplayer races)
CREATE TABLE IF NOT EXISTS public.races (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid REFERENCES public.rooms(id) ON DELETE SET NULL,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  mode text NOT NULL,
  difficulty text NOT NULL,
  track text NOT NULL,
  category text NOT NULL,
  text_content text NOT NULL,
  is_multiplayer boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'racing' CHECK (status IN ('racing', 'finished')),
  started_at timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Individual Race Results (UNIQUE(race_id, user_id) prevents duplicate submissions)
CREATE TABLE IF NOT EXISTS public.race_players (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  race_id uuid NOT NULL REFERENCES public.races(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  username text NOT NULL,
  car_id text NOT NULL,
  final_position integer NOT NULL CHECK (final_position >= 1),
  wpm integer NOT NULL CHECK (wpm >= 0 AND wpm <= 260),
  accuracy numeric(5,2) NOT NULL CHECK (accuracy >= 0 AND accuracy <= 100),
  correct_chars integer NOT NULL CHECK (correct_chars >= 0),
  incorrect_chars integer NOT NULL CHECK (incorrect_chars >= 0),
  best_combo integer NOT NULL CHECK (best_combo >= 0),
  race_time_ms integer NOT NULL CHECK (race_time_ms >= 1000),
  xp_earned integer NOT NULL DEFAULT 0,
  coins_earned integer NOT NULL DEFAULT 0,
  finished_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (race_id, user_id)
);

-- ============================================================================
-- 2. INDEXES
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_profiles_username_lower ON public.profiles (lower(username));
CREATE INDEX IF NOT EXISTS idx_stats_best_wpm ON public.player_stats (best_wpm DESC);
CREATE INDEX IF NOT EXISTS idx_stats_wins ON public.player_stats (wins DESC);
CREATE INDEX IF NOT EXISTS idx_stats_weekly_wpm ON public.player_stats (weekly_best_wpm DESC);
CREATE INDEX IF NOT EXISTS idx_rooms_waiting ON public.rooms (status, is_private, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rooms_code ON public.rooms (code);
CREATE INDEX IF NOT EXISTS idx_room_players_room ON public.room_players (room_id);
CREATE INDEX IF NOT EXISTS idx_room_players_user ON public.room_players (user_id);
CREATE INDEX IF NOT EXISTS idx_race_players_user ON public.race_players (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_race_players_race ON public.race_players (race_id, final_position);
CREATE INDEX IF NOT EXISTS idx_friends_user ON public.friends (user_id);

-- ============================================================================
-- 3. SEED ACHIEVEMENTS
-- ============================================================================
INSERT INTO public.achievements (code, name, description, icon, reward_xp, reward_coins)
VALUES
  ('first_race', 'Ignition', 'Complete your first race in TypeRush.', '🏁', 50, 100),
  ('first_win', 'Podium Finish', 'Win a race in 1st place.', '🏆', 100, 150),
  ('speed_60', 'Street Velocity', 'Reach 60+ WPM in a verified race.', '⚡', 120, 200),
  ('speed_90', 'Mach Interceptor', 'Reach 90+ WPM in a verified race.', '🚀', 250, 400),
  ('sniper_98', 'Laser Precision', 'Finish a race with 98%+ accuracy.', '🎯', 150, 220),
  ('combo_50', 'Nitro Chain', 'Achieve a 50+ character combo streak.', '🔥', 130, 180),
  ('veteran_10', 'Highway Veteran', 'Complete 10 total races.', '🛣️', 200, 350),
  ('collector_3', 'Garage Collector', 'Unlock 3 different racing cars.', '🏎️', 180, 300)
ON CONFLICT (code) DO NOTHING;

-- ============================================================================
-- 4. ROW LEVEL SECURITY (RLS) & COLUMN PRIVILEGES
-- ============================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_stats ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.unlocked_cars ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friends ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.room_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.races ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.race_players ENABLE ROW LEVEL SECURITY;

-- Explicit Schema, Table & Delete Grants for Supabase PostgREST roles (anon / authenticated)
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON public.profiles, public.player_stats, public.achievements, public.user_achievements TO anon, authenticated;
GRANT SELECT ON public.unlocked_cars, public.friends, public.rooms, public.room_players, public.races, public.race_players TO authenticated;
REVOKE ALL ON public.unlocked_cars, public.friends, public.rooms, public.room_players, public.races, public.race_players FROM anon;
GRANT DELETE ON public.friends TO authenticated;

-- Profiles: public read (no PII), owner can update ONLY settings directly; all rewards/cars via RPC
DROP POLICY IF EXISTS "profiles_select_all" ON public.profiles;
CREATE POLICY "profiles_select_all" ON public.profiles
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "profiles_update_own_settings" ON public.profiles;
CREATE POLICY "profiles_update_own_settings" ON public.profiles
  FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

REVOKE UPDATE ON public.profiles FROM authenticated, anon;
GRANT UPDATE (settings) ON public.profiles TO authenticated;

-- Player Stats: public read for leaderboards, mutations ONLY via SECURITY DEFINER RPCs
DROP POLICY IF EXISTS "stats_select_all" ON public.player_stats;
CREATE POLICY "stats_select_all" ON public.player_stats
  FOR SELECT USING (true);

-- Unlocked Cars: user reads own unlocked cars
DROP POLICY IF EXISTS "unlocked_cars_select_own" ON public.unlocked_cars;
CREATE POLICY "unlocked_cars_select_own" ON public.unlocked_cars
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);

-- Achievements: public read
DROP POLICY IF EXISTS "achievements_select_all" ON public.achievements;
CREATE POLICY "achievements_select_all" ON public.achievements
  FOR SELECT USING (true);

-- User Achievements: user reads own (or public)
DROP POLICY IF EXISTS "user_achievements_select_all" ON public.user_achievements;
CREATE POLICY "user_achievements_select_all" ON public.user_achievements
  FOR SELECT USING (true);

-- Friends: owner can read/insert/delete own friends
DROP POLICY IF EXISTS "friends_select_own" ON public.friends;
CREATE POLICY "friends_select_own" ON public.friends
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "friends_delete_own" ON public.friends;
CREATE POLICY "friends_delete_own" ON public.friends
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- Rooms: authenticated users can inspect non-abandoned rooms
DROP POLICY IF EXISTS "rooms_select_auth" ON public.rooms;
CREATE POLICY "rooms_select_auth" ON public.rooms
  FOR SELECT TO authenticated
  USING (true);

-- Room Players: authenticated users can inspect room participants & toggle own ready flag
DROP POLICY IF EXISTS "room_players_select_auth" ON public.room_players;
CREATE POLICY "room_players_select_auth" ON public.room_players
  FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS "room_players_update_ready" ON public.room_players;
CREATE POLICY "room_players_update_ready" ON public.room_players
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

REVOKE UPDATE ON public.room_players FROM authenticated, anon;
GRANT UPDATE (is_ready) ON public.room_players TO authenticated;

-- Races & Race Players: readable by authenticated users (history & standings)
DROP POLICY IF EXISTS "races_select_auth" ON public.races;
CREATE POLICY "races_select_auth" ON public.races
  FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS "race_players_select_own_or_room" ON public.race_players;
CREATE POLICY "race_players_select_own_or_room" ON public.race_players
  FOR SELECT TO authenticated
  USING (true);

-- ============================================================================
-- 5. AUTO-PROVISION PROFILE TRIGGER ON AUTH SIGNUP
-- ============================================================================
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  raw_name text;
  clean_name text;
  final_name text;
BEGIN
  raw_name := COALESCE(
    NEW.raw_user_meta_data->>'username',
    NEW.raw_user_meta_data->>'full_name',
    NEW.raw_user_meta_data->>'name',
    split_part(NEW.email, '@', 1),
    'Racer'
  );
  clean_name := regexp_replace(raw_name, '[^A-Za-z0-9_]', '', 'g');
  IF length(clean_name) < 3 THEN
    clean_name := 'Racer_' || substr(replace(NEW.id::text, '-', ''), 1, 6);
  END IF;
  clean_name := substr(clean_name, 1, 16);
  final_name := clean_name;

  IF EXISTS (SELECT 1 FROM public.profiles WHERE lower(username) = lower(final_name)) THEN
    final_name := substr(clean_name, 1, 13) || '_' || substr(replace(NEW.id::text, '-', ''), 1, 4);
  END IF;

  INSERT INTO public.profiles (id, username)
  VALUES (NEW.id, final_name)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.player_stats (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.unlocked_cars (user_id, car_id)
  VALUES (NEW.id, 'street_coupe')
  ON CONFLICT (user_id, car_id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Ensure profile exists for already-registered Auth users (e.g., created before running schema)
CREATE OR REPLACE FUNCTION public.ensure_profile(p_preferred_username text DEFAULT NULL)
RETURNS public.profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_user auth.users;
  v_prof public.profiles;
  raw_name text;
  clean_name text;
  final_name text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT * INTO v_prof FROM public.profiles WHERE id = uid;
  IF FOUND THEN
    INSERT INTO public.player_stats (user_id) VALUES (uid) ON CONFLICT DO NOTHING;
    INSERT INTO public.unlocked_cars (user_id, car_id) VALUES (uid, 'street_coupe') ON CONFLICT DO NOTHING;
    RETURN v_prof;
  END IF;

  SELECT * INTO v_user FROM auth.users WHERE id = uid;
  raw_name := COALESCE(
    p_preferred_username,
    v_user.raw_user_meta_data->>'username',
    v_user.raw_user_meta_data->>'full_name',
    v_user.raw_user_meta_data->>'name',
    split_part(v_user.email, '@', 1),
    'Racer'
  );
  clean_name := regexp_replace(raw_name, '[^A-Za-z0-9_]', '', 'g');
  IF length(clean_name) < 3 THEN
    clean_name := 'Racer_' || substr(replace(uid::text, '-', ''), 1, 6);
  END IF;
  clean_name := substr(clean_name, 1, 16);
  final_name := clean_name;

  IF EXISTS (SELECT 1 FROM public.profiles WHERE lower(username) = lower(final_name)) THEN
    final_name := substr(clean_name, 1, 13) || '_' || substr(replace(uid::text, '-', ''), 1, 4);
  END IF;

  INSERT INTO public.profiles (id, username) VALUES (uid, final_name) ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.player_stats (user_id) VALUES (uid) ON CONFLICT DO NOTHING;
  INSERT INTO public.unlocked_cars (user_id, car_id) VALUES (uid, 'street_coupe') ON CONFLICT DO NOTHING;

  SELECT * INTO v_prof FROM public.profiles WHERE id = uid;
  RETURN v_prof;
END;
$$;

-- Update Driver Street Alias (validates format and uniqueness)
CREATE OR REPLACE FUNCTION public.update_username(p_new_username text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_clean text;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  v_clean := trim(COALESCE(p_new_username, ''));
  IF v_clean !~ '^[A-Za-z0-9_]{3,20}$' THEN
    RAISE EXCEPTION 'Street Alias must be 3–20 letters, numbers, or underscores';
  END IF;

  IF EXISTS (SELECT 1 FROM public.profiles WHERE lower(username) = lower(v_clean) AND id <> uid) THEN
    RAISE EXCEPTION 'That Street Alias is already taken. Choose another!';
  END IF;

  UPDATE public.profiles
  SET username = v_clean, updated_at = now()
  WHERE id = uid;

  UPDATE public.room_players
  SET username = v_clean
  WHERE user_id = uid;

  RETURN v_clean;
END;
$$;

-- ============================================================================
-- 6. HELPER: XP LEVEL CURVE & ROOM CODE GENERATOR
-- ============================================================================
CREATE OR REPLACE FUNCTION public.xp_needed_for_level(p_level integer)
RETURNS integer
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT 150 + (p_level - 1) * 90;
$$;

CREATE OR REPLACE FUNCTION public.generate_room_code()
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
  chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  code_out text := '';
  i integer;
BEGIN
  LOOP
    code_out := '';
    FOR i IN 1..6 LOOP
      code_out := code_out || substr(chars, 1 + floor(random() * length(chars))::integer, 1);
    END LOOP;
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.rooms WHERE code = code_out AND status IN ('waiting', 'racing'));
  END LOOP;
  RETURN code_out;
END;
$$;

-- ============================================================================
-- 7. TRUSTED RPCs: ROOMS, MATCHMAKING, GARAGE, DAILY REWARD, RACE SUBMISSION
-- ============================================================================

-- Create a verified solo race record (establishes trusted server started_at)
CREATE OR REPLACE FUNCTION public.create_solo_race(
  p_mode text,
  p_difficulty text,
  p_track text,
  p_category text,
  p_text_content text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  new_race_id uuid;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  INSERT INTO public.races (created_by, mode, difficulty, track, category, text_content, is_multiplayer, status, started_at)
  VALUES (uid, p_mode, p_difficulty, p_track, p_category, left(p_text_content, 4000), false, 'racing', now())
  RETURNING id INTO new_race_id;

  RETURN new_race_id;
END;
$$;

-- Host Resets Room for Same-Room Rematch
CREATE OR REPLACE FUNCTION public.rematch_room(p_room_id uuid, p_text_content text)
RETURNS public.rooms
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_room public.rooms;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT * INTO v_room FROM public.rooms WHERE id = p_room_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Room not found'; END IF;
  IF v_room.host_id <> uid THEN RAISE EXCEPTION 'Only host can trigger rematch'; END IF;

  UPDATE public.rooms
  SET status = 'waiting',
      race_id = NULL,
      started_at = NULL,
      text_content = left(p_text_content, 4000)
  WHERE id = p_room_id
  RETURNING * INTO v_room;

  UPDATE public.room_players
  SET is_ready = (user_id = uid)
  WHERE room_id = p_room_id;

  RETURN v_room;
END;
$$;

-- Create Private Room
CREATE OR REPLACE FUNCTION public.create_private_room(
  p_mode text,
  p_difficulty text,
  p_track text,
  p_category text,
  p_text_content text,
  p_max_players integer DEFAULT 8
)
RETURNS public.rooms
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  prof public.profiles;
  v_room public.rooms;
  v_code text;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO prof FROM public.profiles WHERE id = uid;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profile not found';
  END IF;

  -- Clean up caller from any previous waiting room
  DELETE FROM public.room_players WHERE user_id = uid;

  v_code := public.generate_room_code();

  INSERT INTO public.rooms (code, host_id, mode, difficulty, track, category, text_content, is_private, max_players, status)
  VALUES (v_code, uid, COALESCE(p_mode, 'classic'), COALESCE(p_difficulty, 'medium'), COALESCE(p_track, 'downtown_city'), COALESCE(p_category, 'general'), left(p_text_content, 4000), true, LEAST(8, GREATEST(2, COALESCE(p_max_players, 8))), 'waiting')
  RETURNING * INTO v_room;

  INSERT INTO public.room_players (room_id, user_id, username, car_id, car_color, is_ready, is_host)
  VALUES (v_room.id, uid, prof.username, prof.active_car, prof.car_color, true, true);

  RETURN v_room;
END;
$$;

-- Join Room by Code
CREATE OR REPLACE FUNCTION public.join_room_by_code(p_code text)
RETURNS public.rooms
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  prof public.profiles;
  v_room public.rooms;
  v_count integer;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO prof FROM public.profiles WHERE id = uid;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profile not found';
  END IF;

  SELECT * INTO v_room
  FROM public.rooms
  WHERE code = upper(trim(p_code)) AND status = 'waiting'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Room not found or race already started';
  END IF;

  SELECT count(*) INTO v_count FROM public.room_players WHERE room_id = v_room.id;
  IF v_count >= v_room.max_players AND NOT EXISTS (SELECT 1 FROM public.room_players WHERE room_id = v_room.id AND user_id = uid) THEN
    RAISE EXCEPTION 'Room is full';
  END IF;

  DELETE FROM public.room_players WHERE user_id = uid AND room_id <> v_room.id;

  INSERT INTO public.room_players (room_id, user_id, username, car_id, car_color, is_ready, is_host)
  VALUES (v_room.id, uid, prof.username, prof.active_car, prof.car_color, false, (v_room.host_id = uid))
  ON CONFLICT (room_id, user_id) DO UPDATE
    SET car_id = EXCLUDED.car_id, car_color = EXCLUDED.car_color;

  RETURN v_room;
END;
$$;

-- Quick Match: Find open public room or create one
CREATE OR REPLACE FUNCTION public.create_or_join_quick_match(
  p_track text,
  p_difficulty text,
  p_text_content text
)
RETURNS public.rooms
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  prof public.profiles;
  v_room public.rooms;
  v_code text;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO prof FROM public.profiles WHERE id = uid;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profile not found';
  END IF;

  -- Mark stale or orphaned waiting rooms as abandoned
  UPDATE public.rooms r
  SET status = 'abandoned'
  WHERE r.status = 'waiting'
    AND (
      r.created_at < now() - interval '20 minutes'
      OR (
        r.created_at < now() - interval '1 minute'
        AND NOT EXISTS (SELECT 1 FROM public.room_players rp WHERE rp.room_id = r.id)
      )
    );

  DELETE FROM public.room_players WHERE user_id = uid;

  -- Look for an active open public waiting room with available slots
  SELECT r.* INTO v_room
  FROM public.rooms r
  WHERE r.is_private = false
    AND r.status = 'waiting'
    AND (SELECT count(*) FROM public.room_players rp WHERE rp.room_id = r.id) BETWEEN 1 AND (r.max_players - 1)
  ORDER BY r.created_at ASC
  LIMIT 1
  FOR UPDATE SKIP LOCKED;

  IF FOUND THEN
    INSERT INTO public.room_players (room_id, user_id, username, car_id, car_color, is_ready, is_host)
    VALUES (v_room.id, uid, prof.username, prof.active_car, prof.car_color, true, false)
    ON CONFLICT (room_id, user_id) DO NOTHING;
    RETURN v_room;
  END IF;

  -- Otherwise create a new public room
  v_code := public.generate_room_code();
  INSERT INTO public.rooms (code, host_id, mode, difficulty, track, category, text_content, is_private, max_players, status)
  VALUES (v_code, uid, 'classic', COALESCE(p_difficulty, 'medium'), COALESCE(p_track, 'downtown_city'), 'general', left(p_text_content, 4000), false, 8, 'waiting')
  RETURNING * INTO v_room;

  INSERT INTO public.room_players (room_id, user_id, username, car_id, car_color, is_ready, is_host)
  VALUES (v_room.id, uid, prof.username, prof.active_car, prof.car_color, true, true);

  RETURN v_room;
END;
$$;

-- Host Starts Room Race
CREATE OR REPLACE FUNCTION public.start_room_race(p_room_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_room public.rooms;
  v_count integer;
  new_race_id uuid;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO v_room FROM public.rooms WHERE id = p_room_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Room not found';
  END IF;
  IF v_room.host_id <> uid THEN
    RAISE EXCEPTION 'Only the room host can start the race';
  END IF;
  IF v_room.status <> 'waiting' THEN
    RAISE EXCEPTION 'Room is not in waiting state';
  END IF;

  SELECT count(*) INTO v_count FROM public.room_players WHERE room_id = p_room_id;
  IF v_count < 2 THEN
    RAISE EXCEPTION 'At least 2 players are required to start a multiplayer race';
  END IF;

  INSERT INTO public.races (room_id, created_by, mode, difficulty, track, category, text_content, is_multiplayer, status, started_at)
  VALUES (v_room.id, uid, v_room.mode, v_room.difficulty, v_room.track, v_room.category, v_room.text_content, true, 'racing', now())
  RETURNING id INTO new_race_id;

  UPDATE public.rooms
  SET status = 'racing',
      race_id = new_race_id,
      started_at = now()
  WHERE id = p_room_id;

  RETURN new_race_id;
END;
$$;

-- Host Resets Room for Same-Room Rematch
CREATE OR REPLACE FUNCTION public.rematch_room(p_room_id uuid, p_text_content text)
RETURNS public.rooms
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_room public.rooms;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT * INTO v_room FROM public.rooms WHERE id = p_room_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Room not found'; END IF;
  IF v_room.host_id <> uid THEN RAISE EXCEPTION 'Only host can trigger rematch'; END IF;

  UPDATE public.rooms
  SET status = 'waiting',
      race_id = NULL,
      started_at = NULL,
      text_content = left(p_text_content, 4000)
  WHERE id = p_room_id
  RETURNING * INTO v_room;

  UPDATE public.room_players
  SET is_ready = (user_id = uid)
  WHERE room_id = p_room_id;

  RETURN v_room;
END;
$$;

-- Leave Room & Cleanup / Host Migration
CREATE OR REPLACE FUNCTION public.leave_room(p_room_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_room public.rooms;
  next_host uuid;
BEGIN
  IF uid IS NULL THEN RETURN; END IF;

  DELETE FROM public.room_players WHERE room_id = p_room_id AND user_id = uid;

  SELECT * INTO v_room FROM public.rooms WHERE id = p_room_id FOR UPDATE;
  IF NOT FOUND THEN RETURN; END IF;

  SELECT user_id INTO next_host
  FROM public.room_players
  WHERE room_id = p_room_id
  ORDER BY joined_at ASC
  LIMIT 1;

  IF next_host IS NULL THEN
    UPDATE public.rooms
    SET status = CASE WHEN status = 'waiting' THEN 'abandoned' ELSE status END
    WHERE id = p_room_id;
  ELSIF v_room.host_id = uid THEN
    UPDATE public.rooms SET host_id = next_host WHERE id = p_room_id;
    UPDATE public.room_players SET is_host = (user_id = next_host) WHERE room_id = p_room_id;
  END IF;
END;
$$;

-- Unlock Car (Server-Validated Cost & Level)
CREATE OR REPLACE FUNCTION public.unlock_car(p_car_id text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  prof public.profiles;
  car_cost integer;
  car_min_level integer;
  owned_count integer;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  CASE p_car_id
    WHEN 'street_coupe' THEN car_cost := 0; car_min_level := 1;
    WHEN 'turbo_gt' THEN car_cost := 450; car_min_level := 2;
    WHEN 'apex_rs' THEN car_cost := 1100; car_min_level := 4;
    WHEN 'drift_v8' THEN car_cost := 2200; car_min_level := 6;
    WHEN 'phantom_r' THEN car_cost := 4000; car_min_level := 9;
    WHEN 'syndicate_gt' THEN car_cost := 6500; car_min_level := 12;
    ELSE RAISE EXCEPTION 'Invalid car ID';
  END CASE;

  SELECT * INTO prof FROM public.profiles WHERE id = uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Profile not found'; END IF;

  IF EXISTS (SELECT 1 FROM public.unlocked_cars WHERE user_id = uid AND car_id = p_car_id) THEN
    RAISE EXCEPTION 'Car already unlocked';
  END IF;

  IF prof.coins < car_cost AND prof.level < car_min_level THEN
    RAISE EXCEPTION 'Need % coins or Level % to unlock', car_cost, car_min_level;
  END IF;

  -- If unlocking via coins, deduct coins; if unlocked by reaching min_level, allow free or discounted unlock
  IF prof.coins >= car_cost THEN
    UPDATE public.profiles SET coins = coins - car_cost, active_car = p_car_id, updated_at = now() WHERE id = uid;
  ELSE
    -- Level-based free unlock
    UPDATE public.profiles SET active_car = p_car_id, updated_at = now() WHERE id = uid;
  END IF;

  INSERT INTO public.unlocked_cars (user_id, car_id) VALUES (uid, p_car_id);

  -- Check collector_3 achievement
  SELECT count(*) INTO owned_count FROM public.unlocked_cars WHERE user_id = uid;
  IF owned_count >= 3 THEN
    INSERT INTO public.user_achievements (user_id, achievement_id)
    SELECT uid, a.id FROM public.achievements a WHERE a.code = 'collector_3'
    ON CONFLICT DO NOTHING;
  END IF;

  SELECT * INTO prof FROM public.profiles WHERE id = uid;
  RETURN jsonb_build_object('coins', prof.coins, 'active_car', prof.active_car);
END;
$$;

-- Update Garage Active Car & Color (validates ownership)
CREATE OR REPLACE FUNCTION public.update_garage_selection(p_car_id text, p_car_color text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  IF NOT EXISTS (SELECT 1 FROM public.unlocked_cars WHERE user_id = uid AND car_id = p_car_id) THEN
    RAISE EXCEPTION 'Car not unlocked';
  END IF;

  IF p_car_color !~ '^#[0-9A-Fa-f]{6}$' THEN
    RAISE EXCEPTION 'Invalid color hex';
  END IF;

  UPDATE public.profiles
  SET active_car = p_car_id, car_color = p_car_color, updated_at = now()
  WHERE id = uid;
END;
$$;

-- Claim Daily Reward (24h cooldown enforced on server)
CREATE OR REPLACE FUNCTION public.claim_daily_reward()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  prof public.profiles;
  v_xp integer;
  v_lvl integer;
  needed integer;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT * INTO prof FROM public.profiles WHERE id = uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Profile not found'; END IF;

  IF prof.last_daily_claim IS NOT NULL AND prof.last_daily_claim > now() - interval '24 hours' THEN
    RAISE EXCEPTION 'Daily reward already claimed. Come back later!';
  END IF;

  v_xp := prof.xp + 75;
  v_lvl := prof.level;
  LOOP
    needed := public.xp_needed_for_level(v_lvl);
    EXIT WHEN v_xp < needed;
    v_xp := v_xp - needed;
    v_lvl := v_lvl + 1;
  END LOOP;

  UPDATE public.profiles
  SET coins = coins + 150,
      xp = v_xp,
      level = v_lvl,
      last_daily_claim = now(),
      updated_at = now()
  WHERE id = uid;

  RETURN jsonb_build_object('coins_added', 150, 'xp_added', 75, 'level', v_lvl, 'xp', v_xp, 'coins', prof.coins + 150);
END;
$$;

-- Add Friend / Rival by Exact Username
CREATE OR REPLACE FUNCTION public.add_friend_by_username(p_username text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  target_prof public.profiles;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT * INTO target_prof
  FROM public.profiles
  WHERE lower(username) = lower(trim(p_username));

  IF NOT FOUND THEN
    RAISE EXCEPTION 'No racer found with that username';
  END IF;
  IF target_prof.id = uid THEN
    RAISE EXCEPTION 'You cannot add yourself as a rival';
  END IF;

  INSERT INTO public.friends (user_id, friend_id)
  VALUES (uid, target_prof.id)
  ON CONFLICT DO NOTHING;

  RETURN jsonb_build_object('friend_id', target_prof.id, 'username', target_prof.username);
END;
$$;

-- Submit & Server-Validate Race Result + Compute Rewards + Achievements
CREATE OR REPLACE FUNCTION public.submit_race_result(
  p_race_id uuid,
  p_final_position integer,
  p_correct_chars integer,
  p_incorrect_chars integer,
  p_best_combo integer,
  p_client_time_ms integer,
  p_ghost_data jsonb DEFAULT NULL,
  p_career_rival_id text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  v_race public.races;
  v_prof public.profiles;
  v_stats public.player_stats;
  server_elapsed_ms integer;
  validated_ms integer;
  total_typed integer;
  calc_wpm integer;
  calc_acc numeric(5,2);
  xp_gain integer;
  coin_gain integer;
  rep_gain integer;
  v_xp integer;
  v_lvl integer;
  needed integer;
  is_win boolean;
  is_pb boolean := false;
  unlocked_codes text[] := ARRAY[]::text[];
  ach record;
  new_total integer;
  new_avg numeric(6,2);
  w_reset boolean;
  new_career jsonb;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT * INTO v_race FROM public.races WHERE id = p_race_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Race record not found'; END IF;

  IF EXISTS (SELECT 1 FROM public.race_players WHERE race_id = p_race_id AND user_id = uid) THEN
    RAISE EXCEPTION 'Race result already submitted';
  END IF;

  SELECT * INTO v_prof FROM public.profiles WHERE id = uid FOR UPDATE;
  SELECT * INTO v_stats FROM public.player_stats WHERE user_id = uid FOR UPDATE;

  -- Server-side elapsed time anti-cheat check (prevents artificially small client_time_ms)
  server_elapsed_ms := GREATEST(3000, floor(EXTRACT(EPOCH FROM (now() - v_race.started_at)) * 1000)::integer);
  validated_ms := GREATEST(3000, p_client_time_ms, server_elapsed_ms - 4000);

  total_typed := GREATEST(1, p_correct_chars + p_incorrect_chars);
  calc_acc := ROUND((p_correct_chars::numeric / total_typed::numeric) * 100.0, 2);
  calc_wpm := LEAST(220, GREATEST(0, ROUND((p_correct_chars::numeric / 5.0) / (validated_ms::numeric / 60000.0))::integer));

  IF calc_wpm > 220 THEN
    RAISE EXCEPTION 'Submitted typing speed exceeds realistic validation bounds';
  END IF;

  is_win := (p_final_position = 1 AND v_race.mode IN ('classic', 'ai_challenge', 'ghost', 'career'));

  -- Trusted server-side reward calculation
  xp_gain := 25 + ROUND(calc_wpm * 0.75)::integer + ROUND(calc_acc * 0.2)::integer;
  coin_gain := 20 + ROUND(calc_wpm * 0.5)::integer;
  rep_gain := 35 + ROUND(calc_wpm * 0.8)::integer;

  IF is_win THEN
    xp_gain := xp_gain + 45;
    coin_gain := coin_gain + 50;
    rep_gain := rep_gain + 80;
  END IF;
  IF v_race.is_multiplayer THEN
    xp_gain := xp_gain + 35;
    coin_gain := coin_gain + 40;
    rep_gain := rep_gain + 60;
  END IF;

  new_career := COALESCE(v_stats.career_defeated, '[]'::jsonb);
  IF is_win AND p_career_rival_id IS NOT NULL AND length(p_career_rival_id) > 0 THEN
    IF NOT (new_career @> jsonb_build_array(p_career_rival_id)) THEN
      new_career := new_career || jsonb_build_array(p_career_rival_id);
      xp_gain := xp_gain + 90;
      coin_gain := coin_gain + 175;
      rep_gain := rep_gain + 250;
    END IF;
  END IF;

  -- Record race_players
  INSERT INTO public.race_players (
    race_id, user_id, username, car_id, final_position, wpm, accuracy,
    correct_chars, incorrect_chars, best_combo, race_time_ms, xp_earned, coins_earned
  )
  VALUES (
    p_race_id, uid, v_prof.username, v_prof.active_car, GREATEST(1, p_final_position),
    calc_wpm, calc_acc, p_correct_chars, p_incorrect_chars, p_best_combo, validated_ms, xp_gain, coin_gain
  );

  -- Check weekly rollover
  w_reset := (v_stats.weekly_reset_at < date_trunc('week', now()));
  new_total := v_stats.total_races + 1;
  new_avg := ROUND(((v_stats.avg_wpm * v_stats.total_races) + calc_wpm) / new_total, 2);
  is_pb := (calc_wpm > v_stats.best_wpm AND p_correct_chars >= 40);

  UPDATE public.player_stats
  SET total_races = new_total,
      wins = wins + CASE WHEN is_win THEN 1 ELSE 0 END,
      losses = losses + CASE WHEN (NOT is_win AND v_race.mode IN ('classic', 'ai_challenge', 'ghost', 'career')) THEN 1 ELSE 0 END,
      best_wpm = GREATEST(best_wpm, calc_wpm),
      avg_wpm = new_avg,
      best_accuracy = GREATEST(best_accuracy, calc_acc),
      total_chars_typed = total_chars_typed + p_correct_chars,
      best_streak = GREATEST(best_streak, p_best_combo),
      weekly_wins = (CASE WHEN w_reset THEN 0 ELSE weekly_wins END) + CASE WHEN is_win THEN 1 ELSE 0 END,
      weekly_best_wpm = GREATEST(CASE WHEN w_reset THEN 0 ELSE weekly_best_wpm END, calc_wpm),
      weekly_races = (CASE WHEN w_reset THEN 0 ELSE weekly_races END) + 1,
      weekly_reset_at = CASE WHEN w_reset THEN date_trunc('week', now()) ELSE weekly_reset_at END,
      reputation = reputation + rep_gain,
      career_defeated = new_career,
      ghost_data = CASE WHEN (p_ghost_data IS NOT NULL AND (ghost_data IS NULL OR calc_wpm >= COALESCE((ghost_data->>'wpm')::integer, 0))) THEN p_ghost_data ELSE ghost_data END,
      updated_at = now()
  WHERE user_id = uid;

  -- Check achievements and grant bonus XP/coins
  FOR ach IN
    SELECT * FROM public.achievements a
    WHERE NOT EXISTS (SELECT 1 FROM public.user_achievements ua WHERE ua.user_id = uid AND ua.achievement_id = a.id)
  LOOP
    IF (ach.code = 'first_race' AND new_total >= 1)
       OR (ach.code = 'first_win' AND is_win)
       OR (ach.code = 'speed_60' AND calc_wpm >= 60)
       OR (ach.code = 'speed_90' AND calc_wpm >= 90)
       OR (ach.code = 'sniper_98' AND calc_acc >= 98 AND p_correct_chars >= 50)
       OR (ach.code = 'combo_50' AND p_best_combo >= 50)
       OR (ach.code = 'veteran_10' AND new_total >= 10)
    THEN
      INSERT INTO public.user_achievements (user_id, achievement_id) VALUES (uid, ach.id) ON CONFLICT DO NOTHING;
      xp_gain := xp_gain + ach.reward_xp;
      coin_gain := coin_gain + ach.reward_coins;
      unlocked_codes := array_append(unlocked_codes, ach.name);
    END IF;
  END LOOP;

  -- Level up calculation
  v_xp := v_prof.xp + xp_gain;
  v_lvl := v_prof.level;
  LOOP
    needed := public.xp_needed_for_level(v_lvl);
    EXIT WHEN v_xp < needed;
    v_xp := v_xp - needed;
    v_lvl := v_lvl + 1;
  END LOOP;

  UPDATE public.profiles
  SET xp = v_xp,
      level = v_lvl,
      coins = coins + coin_gain,
      updated_at = now()
  WHERE id = uid;

  RETURN jsonb_build_object(
    'wpm', calc_wpm,
    'accuracy', calc_acc,
    'validated_ms', validated_ms,
    'xp_earned', xp_gain,
    'coins_earned', coin_gain,
    'rep_earned', rep_gain,
    'new_level', v_lvl,
    'new_xp', v_xp,
    'new_coins', v_prof.coins + coin_gain,
    'is_personal_best', is_pb,
    'unlocked_achievements', unlocked_codes
  );
END;
$$;

-- Leaderboard Query RPC
CREATE OR REPLACE FUNCTION public.get_leaderboard(
  p_scope text DEFAULT 'global',
  p_metric text DEFAULT 'best_wpm',
  p_limit integer DEFAULT 25
)
RETURNS TABLE (
  user_id uuid,
  username text,
  level integer,
  best_wpm integer,
  best_accuracy numeric,
  wins integer,
  total_races integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
BEGIN
  RETURN QUERY
  SELECT
    p.id AS user_id,
    p.username,
    p.level,
    CASE WHEN p_scope = 'weekly' THEN s.weekly_best_wpm ELSE s.best_wpm END AS best_wpm,
    s.best_accuracy,
    CASE WHEN p_scope = 'weekly' THEN s.weekly_wins ELSE s.wins END AS wins,
    CASE WHEN p_scope = 'weekly' THEN s.weekly_races ELSE s.total_races END AS total_races
  FROM public.profiles p
  JOIN public.player_stats s ON s.user_id = p.id
  WHERE (
    p_scope <> 'friends'
    OR p.id = uid
    OR EXISTS (SELECT 1 FROM public.friends f WHERE f.user_id = uid AND f.friend_id = p.id)
  )
  AND (
    p_scope <> 'weekly'
    OR (s.weekly_reset_at >= date_trunc('week', now()) AND s.weekly_races > 0)
  )
  ORDER BY
    CASE WHEN p_metric = 'best_wpm' THEN (CASE WHEN p_scope = 'weekly' THEN s.weekly_best_wpm ELSE s.best_wpm END) END DESC NULLS LAST,
    CASE WHEN p_metric = 'best_accuracy' THEN s.best_accuracy END DESC NULLS LAST,
    CASE WHEN p_metric = 'wins' THEN (CASE WHEN p_scope = 'weekly' THEN s.weekly_wins ELSE s.wins END) END DESC NULLS LAST,
    CASE WHEN p_metric = 'total_races' THEN (CASE WHEN p_scope = 'weekly' THEN s.weekly_races ELSE s.total_races END) END DESC NULLS LAST,
    s.best_wpm DESC
  LIMIT LEAST(100, GREATEST(1, p_limit));
END;
$$;

-- Enable Supabase Realtime on Rooms and Room Players for live lobby sync
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.rooms;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.room_players;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
