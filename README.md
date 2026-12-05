# TypeRush — Neon Arcade Online Typing Car Racing Game

TypeRush is a futuristic arcade typing racing game built with **HTML5, CSS3, Vanilla JavaScript, HTML5 Canvas, Web Audio API, and Supabase (Auth, PostgreSQL, Realtime & Edge Functions)** — packaged in a single-file static frontend (`index.html`) with zero build steps.

---

## Project Files

- `index.html` — Complete single-file frontend (underground street-racing UI, vertical navigation, 8-rival Wanted List Career mode, 6 realistic street tracks + weather, Industrial Garage carousel, O(1) typing engine with Slipstream & Turbo words, circular speedometer + gear shifts, weak-key analytics, multi-scene crossfading Web Audio soundtrack, and Supabase Realtime multiplayer).
- `supabase_schema.sql` — Complete PostgreSQL schema, indexes, Row Level Security (RLS), column-level privilege protections, triggers, achievements seed data, and `SECURITY DEFINER` RPCs.
- `supabase/functions/submit-race/index.ts` — Optional Supabase Edge Function adding an extra anti-cheat validation layer on top of `submit_race_result`.
- `netlify.toml` — Static deployment & security headers configuration for Netlify.

---

## 1. Supabase Setup Instructions

1. Open your Supabase project dashboard: `https://oqgvkhhqmyyyagwkgfsf.supabase.co`
2. Go to **SQL Editor** → **New query**.
3. Copy the entire contents of `supabase_schema.sql` and click **Run**.
4. Verify in **Database → Replication** (or Tables) that `rooms` and `room_players` are enabled for **Supabase Realtime** (the SQL script automatically adds them to `supabase_realtime`).
5. Go to **Authentication → Providers → Email**:
   - Ensure Email signups are enabled.
   - *(Optional for faster testing)*: Disable **Confirm email** under **Authentication → Providers → Email** if you want new accounts to log in immediately without clicking an email link.
   - Under **Authentication → URL Configuration**, add your Netlify URL (e.g. `https://your-site.netlify.app`) and `http://localhost:8080` to **Site URL / Redirect URLs**.

### Optional: Deploy the Edge Function (`submit-race`)
The SQL schema already enforces full server-side validation via `SECURITY DEFINER` RPCs (`submit_race_result`, `unlock_car`, `claim_daily_reward`). If you also want the Deno Edge Function active:
```bash
npm install -g supabase
supabase login
supabase link --project-ref oqgvkhhqmyyyagwkgfsf
supabase functions deploy submit-race
```
*(The frontend automatically calls `/functions/v1/submit-race` and falls back to the server-validated `submit_race_result` RPC if the Edge Function is not deployed.)*

---

## 2. Configuring Project URL & Publishable Key

`index.html` is already pre-configured in the `CONFIG` object with your public Supabase Project URL and Publishable Key:
- `SUPABASE_URL`: `https://oqgvkhhqmyyyagwkgfsf.supabase.co`
- `SUPABASE_PUBLISHABLE_KEY`: `sb_publishable_NHMJxEA3IVF7WDajaG5lSg_Q12iFfaC`

> **Security Note:** Never place your `service_role` key, secret key, or database password in `index.html` or commit them to GitHub.

---

## 3. Upload to GitHub

Run these commands from the project folder (`d:\Typing game`):

```bash
git init
git add index.html supabase_schema.sql supabase/ netlify.toml .gitignore README.md
git commit -m "Initial TypeRush game release"
git branch -M main
git remote add origin https://github.com/shyamshankarss2004-jpg/project-3.git
git push -u origin main
```

---

## 4. Deploy to Netlify

1. Log in to [Netlify](https://app.netlify.com/).
2. Click **Add new site → Import an existing project**.
3. Connect **GitHub** and select `shyamshankarss2004-jpg/project-3`.
4. Build settings (automatically read from `netlify.toml`):
   - **Build command:** *(leave empty)*
   - **Publish directory:** `.`
5. Click **Deploy site**.

---

## 5. Testing Multiplayer (Two Browsers / Devices)

1. Open your deployed Netlify URL (or `http://localhost:8080` via `python -m http.server 8080`) in **Browser A** (e.g. Chrome) and **Browser B** (e.g. Edge or an Incognito window / Phone).
2. In **Browser A**, click **Login → Sign Up** and create `PlayerOne` (e.g. `player1@example.com`).
3. In **Browser B**, click **Login → Sign Up** and create `PlayerTwo` (e.g. `player2@example.com`).
4. Go to the **Multiplayer** tab in both browsers:
   - **Private Room test:** Click **Create Private Room** in Browser A, copy the 6-character code, paste it into **Join by Room Code** in Browser B, and click **Join Room**.
   - **Quick Match test:** Click **Find Quick Match** in both browsers to auto-pair into the same public lobby.
5. Verify both players appear live in the Lobby with green presence indicators, test Lobby Chat, toggle **Ready Up**, and click **Start Race** as the host.
6. Type simultaneously in both windows — watch live positions, WPM, speeds, and Nitro flames update across both screens via Supabase Realtime, then verify the server-validated Results screen and Global Leaderboard update!
