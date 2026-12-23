# ADR 0006: Data model and RLS

**Status:** Accepted (decided by the project owner on 2026-12-21, CLAUDE.md rule 9). §8 records the decisions; §2–§5 are kept as they were proposed, so the reasoning stays visible.
**Date:** 2026-12-17 (revised 2026-12-20 after the project owner's review: the grant plan, the grants for `my_session_id()`, the restore window, question 8, the wording of question 4; accepted 2026-12-21: §8 filled in, `participant_count` removed from "My playlists" (question 5), follow-ups of §4.1 applied)
**Stage:** 3 (Architecture & data model), sixth ADR
**Inputs:** [`requirements.md`](../requirements.md) SR-DATA-01…05, NFR-SEC-01…03, NFR-PRIV-01/02, FR-ACC-01…07, SR-TOKEN-01…03, SR-SPOT-01/02, FR-SES-01…08, SR-FETCH-01, SR-POOL-01, SR-LANG-01/02, FR-LANG-04/05, FR-VOTE-01/02, SR-START-01/02, FR-START-04, FR-REV-01/02, SR-PLAY-01…10, SR-RECALC-01…06, FR-HOST-01…08, SR-HOST-09, FR-EXT-01/02, SR-CONC-01, FR-END-01…03, SR-END-04, SR-LIFE-01…04, FR-MYPL-01/02, FR-SRC-01…08, SR-BUILD-42, NFR-SCALE-01, §2, §5; [`project-definition.md`](../project-definition.md) D11, D13, D15–D17, D19, D22–D25, §9, §13; [ADR 0002](0002-shared-clock-function.md) (anchor); [ADR 0003](0003-app-sign-in-method.md) §5, §8 items 5–6; [ADR 0004](0004-server-side-spotify-connection.md) §5, §6.3, §8; [ADR 0005](0005-session-concurrency.md) §5, §6.4, §8; [`architecture-principles.md`](../architecture-principles.md) §2, §3, §6, §8; CLAUDE.md rules 1, 2, 3, 10.

---

## 1. Context

### 1.1 What this ADR covers

Decision 10 on ADR 0004 put the data model and RLS here, collecting the fields ADRs 0003–0005 handed over:

1. **Every table, column, key, uniqueness rule and index the MVP needs** (§6.4, §6.5).
2. **Which rows are deleted when:** session end, Disconnect, Delete account, the cleanup job (§6.6).
3. **RLS policies for every table** (NFR-SEC-03), and **which role writes what**: the app (Supabase role `authenticated`) or the Edge Functions with the secret key (role `service_role`) (§6.7).
4. Two gaps found in ADR 0005: where the host's manual edits are recorded (question 6), and the stale "pending question 11" wording on `create_marker` (fixed in this PR, §4.1).
5. *(2026-12-20)* A gap found in review: how the host still gets the End job's message (SR-LIFE-02) once the session is deleted (question 8).

Not covered (written as inputs for those ADRs, §9): what Realtime pushes and on which channels (ADR 0007); folder layout, repositories in code and DI (ADR 0008); RLS tests and CI (ADR 0009). The trigger for time-based events (the takeover countdown, the clock passing the end) also stays where ADR 0005 §9 put it; this ADR only stores the fields they need.

### 1.2 What is already decided

Collected from the sources the project owner listed, so nothing below is asked again (CLAUDE.md rule 10):

- **ADR 0003:** the Supabase user ID (`auth.uid()`) is the only key for a person (§5, approved); the profile holds the display name (prefilled from Google, editable, never from Spotify, D11) and the accepted privacy policy version and time (§8 items 5–6); open sign-up; a non-allowlisted user's app account is kept; Delete account deletes the auth user with the service key in an Edge Function.
- **ADR 0004 §6.3, §8, §5:** the token record (one per user, `account_id` unique, both tokens AES-256-GCM encrypted with IV and key version, `expires_at`, `scope`, `authorized_at`, `version`, `refresh_lease_until`; no client may read it); OAuth `state` (hash, user ID, `expires_at`, 10 minutes, one pending state per user, consumed by one atomic delete); the app status flag (reason, `until`, `set_at`); 403 events (user ID, time, deleted after the 5-minute window).
- **ADR 0005 §6.4, §8.1, §8.3:** the session's runner lease, anchor, `plan_version`, out-of-sync and repair fields, `create_marker`; session jobs (kinds including `queue_changed` and `repair`, statuses, uniqueness rules); session tracks (URI, position from the start of the playlist, `duration_ms`, `pinned`, `added_by_server`; rewritten from the real playlist at every read, in one transaction; no track names in that table); blocked tracks; all deleted with the session. Clients may read the status and result of jobs in their own session; only Edge Functions change jobs, leases, session tracks, blocked tracks and the anchor. The server side is stateless: state that outlives one invocation lives in Postgres (principles §2).
- **ADR 0002:** the anchor is `anchoredAtMs` (server clock, integer milliseconds UTC) and `anchorPositionMs`, empty before the first accepted start, written in the same transaction as its event.
- **Requirements:** SR-DATA-01 (pools, the shared artist list, language selections, votes, participant rows and the join code are deleted at session end, and so are the jobs, track rows and blocked tracks); SR-DATA-02 (Disconnect and Delete account delete the user's tokens and Spotify Personal Data immediately and synchronously; the cleanup job is only a safety net); SR-DATA-03 (one `pg_cron` job, two idempotent steps: 12-hour inactivity end, dormant tokens); SR-DATA-04 (no listening data in logs; the ranking score is never stored, SR-BUILD-42); SR-DATA-05 / D24 / FR-MYPL-01 (one saved playlist link per session, plus the app account IDs of the participants, used only to decide who sees the entry; never shown who participated; deleted for everyone when the owner disconnects or deletes their account; a user's entries deleted when that user does); SR-LIFE-02 (the link only, after a host transfer the latest saved playlist, else the previous host's); D13 (`last_activity_at`); D15 (tokens kept until Disconnect, Spotify's 6-month expiry or 30 days without creating or joining a session); D19, D11 / FR-SRC-04…06 (a leaver stays "(left)" in both Track sources groups; a disconnected participant loses their pool but stays "(left)" in "Voted for this artist"; a deleted account becomes "a former participant" there); SR-LANG-01 (the language bucket is computed live and never stored); FR-SES-05 (one active session per user); NFR-SCALE-01 (at most 6 participants).
- **CLAUDE.md rules 1 and 2:** no Spotify Content in AI tools or in the repository. They apply to this ADR and to fixtures; the **database** of the running app holds the session's Spotify data for the session only, as the requirements already allow (URIs, titles, artist names, durations, cover URLs). This document and its examples use invented labels only.

### 1.3 Facts checked for this ADR (2026-12-17)

All read on Supabase's own documentation on 2026-12-17.

| Fact | Source |
|---|---|
| RLS **must** be enabled on every table in an exposed schema (by default `public`). A table created with SQL doesn't get it automatically. With RLS on and **no policy**, no rows are reachable through the API with the publishable key. | [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security) |
| Policies act as an implicit `WHERE`. Recommended: name the role with `TO authenticated`; write `(select auth.uid())` so it is evaluated once per statement, not once per row; index every column a policy filters on; for policies that need another table, use a `security definer` function, which must **not** be in an exposed schema. `auth.uid()` is `null` without a signed-in user, so a comparison with it is false. An `UPDATE` needs a matching `SELECT` policy. | same page; [RLS performance](https://supabase.com/docs/guides/database/postgres/row-level-security-performance) |
| Views bypass RLS by default (they run as their creator); with `security_invoker = true` (Postgres 15+) they obey the underlying tables' policies. | [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security) |
| **Secret keys** (`sb_secret_…`) give "full access to your project's data, bypassing Row Level Security": they act as the `service_role` role, which has the `BYPASSRLS` attribute. Only for backend components such as Edge Functions. The publishable key with a signed-in user maps to the role `authenticated`. | [API keys](https://supabase.com/docs/guides/getting-started/api-keys) |
| **Grants and RLS are two layers:** grants decide whether a role reaches a table or function through the Data API at all, RLS decides which rows. RLS does **not** apply to functions; access to a function is controlled by `EXECUTE` grants. On existing projects, new tables and functions in `public` are **automatically granted** to `anon`, `authenticated` and `service_role`; Supabase is moving the default to revoke, and an existing project can opt in with `alter default privileges … revoke …`. A dedicated schema can be exposed instead of `public`. | [Securing your API](https://supabase.com/docs/guides/api/securing-your-api) |
| *(Read again 2026-12-20.)* **New functions are executable by `PUBLIC`** (every role) through a Postgres-wide default, and a revoke limited to one schema can't remove it: the page's revoke of `EXECUTE` from `PUBLIC` is global (`alter default privileges for role postgres revoke execute on functions from public`, with no `in schema`). That global revoke also covers functions `postgres` creates in other schemas, such as helpers that RLS policies call, so each of those needs an explicit `EXECUTE` grant to the roles that call it, or the policies fail. The page's three other default-privilege revokes (tables, sequences, functions) are scoped to `public` and revoke from `anon`, `authenticated` **and** `service_role`, so even `service_role` then needs explicit grants. The Data API settings have an **"Automatically expose new tables"** switch; turned off, new tables don't get the Data API's privileges (existing tables keep theirs). | [Securing your API](https://supabase.com/docs/guides/api/securing-your-api) |
| Supabase's Security Advisor lint 0029: a `security definer` function in `public` that `authenticated` can execute is callable by any signed-in user at `/rest/v1/rpc/<name>`; with open sign-up that means anyone. The fix is to revoke `EXECUTE` from `authenticated`, `anon` **and `public`** ("because Postgres' default-grant lives there"). | [Advisor lint 0029](https://supabase.com/docs/guides/observability/advisors?queryGroups=lint&lint=0029_authenticated_security_definer_function_executable) |
| The Data API reaches only schemas listed as "Exposed schemas"; a schema not on that list (such as a `private` schema) "cannot be accessed over the API". | [Using custom schemas](https://supabase.com/docs/guides/api/using-custom-schemas), [Securing your API](https://supabase.com/docs/guides/api/securing-your-api) (rate-limit example) |
| The `auth` schema is not exposed. Own user tables should reference `auth.users` with `on delete cascade`, and reference only its primary key. A trigger on `auth.users` that fails blocks sign-ups. Deleting an auth user doesn't sign them out: their JWT stays valid until it expires. | [User management](https://supabase.com/docs/guides/auth/managing-user-data) |
| Column-level privileges exist but are "an advanced feature" Supabase does not recommend for most users; a role restricted that way can't use `select *`. | [Column level security](https://supabase.com/docs/guides/database/postgres/column-level-security) |
| Realtime Postgres Changes: "RLS policies are not applied to `DELETE` statements"; with RLS on and `replica identity full`, the old record carries only the primary key. (Input for ADR 0007.) | [Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes) |
| Free plan: the database goes **read-only** when the database size exceeds **500 MB**. | [Database size](https://supabase.com/docs/guides/platform/database-size) |
| Free plan projects are **paused** after low "user database activity" over 7 days ("a few user requests to the database each day" is typically enough); a warning email comes about a week before. *(Corrected 2026-12-20:)* a paused project can be restored from the Dashboard for up to **1 year** (the page's text; only the heading's link anchor still says "90-day"). The page doesn't say whether scheduled jobs count as activity. | [Project pausing](https://supabase.com/docs/guides/platform/free-project-pausing) |
| Already checked in ADR 0005 §1.4 and used here: one `rpc()` call is one transaction; `security definer` functions must set `search_path` (recommended `''`); Supabase Cron runs jobs from every second to yearly. | ADR 0005 §1.4 |

**Key consequence.** Because the Edge Functions use the secret key, **RLS never protects anything the Edge Functions do.** RLS is the wall between the app and the database; the Edge Functions' own checks (the JWT user from `requireUser`, membership checks inside the SQL functions) are the wall between one user and another for everything they write. The design below keeps the first wall as simple as possible so it is easy to verify.

---

## 2. Options

Eight questions are open; §5 asks them. This section explains the three structural ones in more depth.

### 2.1 Where the server-only tables live

Some tables must never be read by the app: the token record, OAuth states, the app status flag, 403 events, the runner lease and the per-track ranks (§6.4).

**A. Everything in `public`, RLS on, no policies, no grants to `authenticated`.**
- Pros: one schema; Edge Functions can read these tables directly with `supabase.from(…)`.
- Cons: protected only by RLS and grants, both of which can be undone by one mistake in a migration (a forgotten `enable row level security`, or the automatic grant on existing projects, §1.3); the Security Advisor and every reviewer must check them each time.

**B. Server-only tables in a `private` schema that is not exposed (recommended).** The app-facing tables stay in `public`. The Edge Functions reach `private` only through SQL functions in `public` whose `EXECUTE` is granted to `service_role` alone, which ADRs 0004 and 0005 already planned ("each method is one SQL function").
- Pros: two walls: the Data API can't reach `private` at all, whatever the grants or RLS say; a reviewer can see at a glance which tables the app could ever touch; RLS is still enabled on every table (NFR-SEC-03), with no policies.
- Cons: every server read of a private table goes through a function (a few more small SQL functions); the Table Editor shows two schemas.

**C. Expose a dedicated `api` schema and keep `public` unexposed** (the "dedicated API schema" pattern in §1.3).
- Pros: the cleanest boundary.
- Cons: changes the default every Supabase guide and client example assumes, for a gain B already gives.

### 2.2 How the app writes

**A. The app only reads; every write goes through an Edge Function (recommended).** No `INSERT`, `UPDATE` or `DELETE` policy exists for `authenticated` on any table, and no SQL function is executable by `authenticated` except the RLS helper. The Edge Function verifies the JWT (`requireUser`), then calls one SQL function with the user ID as a parameter; the function checks membership, state and the join window in the same transaction.
- Pros: one write path; the rules that need the clock or the state (the join and vote window, FR-SES-04; "only the host may…"; one active session) live in one place, in code that is unit-tested; most writes need an Edge Function anyway (joining fetches the pool, "Done voting" queues a recalculation, leaving can trigger the first build, SR-START-01); RLS reduces to `SELECT` policies, which are easy to read and test.
- Cons: a simple write such as a display-name change costs an Edge Function call (slower than a direct write, and it counts toward the Edge Function invocation quota); authorization for writes is in our code, not in RLS.

**B. Simple writes straight to the tables under RLS; Edge Functions for the rest.** `INSERT` / `UPDATE` policies for the profile name, the save toggle and name (FR-SES-08) and the takeover answer.
- Pros: fewer Edge Function calls for small writes.
- Cons: two write paths; the policies must re-implement state rules (for example, FR-SES-08 is host-only and only until session end) in SQL; an `UPDATE` policy allows every column unless column privileges are added, which Supabase advises against (§1.3).

**C. Simple writes through SQL functions the app calls with `rpc()`** (`security definer`, checking `auth.uid()`).
- Pros: no Edge Function cold start for small writes; the check is in one function.
- Cons: two write paths again; `security definer` functions in an exposed schema need careful `EXECUTE` grants and `search_path` (§1.3); the clock rules exist twice (SQL and TypeScript).

### 2.3 Example used in the questions

**A session with 4 participants and 30 tracks:** Dana (host), Avi, Noa and Lior, 60 minutes, `playing`. Each pool has about 150 tracks (3 × 50 top tracks plus recently played, with overlaps), so the session has about 600 pool entries and about 500 distinct tracks. Each participant voted for about 8 artists (32 vote rows) and selected 1–2 languages. The playlist has 30 tracks, 3 of them added by Dana in the Spotify app. Including about 10 jobs, the session holds roughly 1,800 rows, all deleted at session end. At 6 participants the numbers grow by half; even a thousand such sessions alive at once would stay far below the Free plan's 500 MB.

---

## 3. Recommendation

1. **Server-only tables in a `private` schema** (§2.1 B), reached only through SQL functions executable by `service_role`.
2. **The app only reads; all writes through Edge Functions** (§2.2 A). RLS on every table, `SELECT` policies only.
3. **Votes and language selections are written when the participant taps "Done voting"**, all at once.
4. **A track counts for the artist listed first in Spotify's response**, whatever that artist's role, and only that artist is stored.
5. **"My playlists" stores the name, date and participant count** at session end.
6. **The host's manual edits are recorded in the job's result** (counts per kind and the tap time), with their effect in the session track and blocked-track tables; no separate history table.
7. **Join code: 6 characters from an unambiguous 30-character alphabet**, generated by the server, unique among live sessions.
8. **The End job's message for the host goes into a small per-user outcome row** (`pub.session_outcomes`) that outlives the session; the app reads it and the server deletes it once shown.

---

## 4. What changes with each option

### 4.1 As recommended

- **In this PR, already (not waiting for decisions):**
  - ADR 0005 §6.4: `create_marker` no longer says "pending question 11" (question 11 closed 2026-12-17 by probe test (h), §8.1 item 14).
  - `project-definition.md` §13 "Work breakdown" row: roadmap input that the Supabase Free project pauses after 7 days of low user database activity; check that it is active before an interview or demo, and don't rely on the `pg_cron` sweeper to keep it awake (the project owner's input, §1.3).
- **After the decisions, in this PR:** `requirements.md` NFR-SEC-03 (the write path and the `private` schema in one line), FR-VOTE-02 (when votes are stored), SR-DATA-01 (the tables in this ADR's names), SR-DATA-03 (the cleanup steps' exact conditions, §6.6), FR-MYPL-01 (what is stored), SR-LIFE-02 (where the host's message is kept until shown, question 8), SR-PLAY-10 (where manual edits are recorded), §4 or a new SR-BUILD line (which artist a track counts for); `project-definition.md` D24 and §13 (the "My playlists" row resolved), §9 (retention table in the new names); `architecture-principles.md` §6 checklist (one line: no write policy for `authenticated`, no server-only table in `public`).
- No code, no migration. The migration is written in the implementation stage and needs the project owner's approval as a schema change (project rules).

### 4.2 With the other options

- **§2.1 A:** the private tables move to `public` with RLS on and no policies; the §6.7 grants table loses its "schema" column; one more checklist line ("every server-only table has no grant to `authenticated`").
- **§2.1 C:** one more setup step (expose `api`, unexpose `public`) and every client call names the schema.
- **§2.2 B or C:** §6.7 gains `INSERT` / `UPDATE` policies (or `rpc` functions) for the profile, the save toggle and name, and the takeover answer; the join-window and host checks are written twice.
- **Question 3 B:** a `submitted` copy of votes and language selections, and a rule for which copy each build reads.
- **Question 4 B:** a `catalog_track_artists` table (track, artist, position) instead of one artist column, and the build rules must say how a track with two voted artists is counted (§5).
- **Question 5 B or C:** `saved_playlists` loses `name` (and with B also `ended_on` and `participant_count`); the "My playlists" screen calls Spotify once per entry.
- **Question 6 B:** a `host_edits` table (§5) and its deletion with the session.
- **Question 8 B:** no outcome table; ADR 0007 must deliver the End result while the host's app is connected. **C:** sessions get an `ended` state and stay as a small row until a cleanup step deletes them (D16 gains a step). **D:** no table; SR-LIFE-02 changes so the message is shown only when End answers directly.

---

## 5. Questions for the project owner

Each question first checks the ADRs' §8, the requirements and the definition's decision log (CLAUDE.md rule 10), and says why they don't settle it.

1. **Where the server-only tables live (§2.1).**
   - **The problem.** ADR 0004 decided that no client may read the token record, and ADR 0005 that only Edge Functions change jobs, leases and track tables. Neither says how that is enforced. Supabase offers two mechanisms (grants plus RLS, and unexposed schemas), and on existing projects a new table in `public` is granted to every API role automatically (§1.3).
   - **The options.** A: everything in `public`, RLS on with no policies. B: server-only tables in an unexposed `private` schema. C: a dedicated exposed `api` schema. Pros and cons in §2.1.
   - **Example.** A migration adds a column to the token table and, by mistake, recreates the table without `enable row level security`. With A, every signed-in user can read every encrypted token (ciphertext, but still) until someone notices. With B, the Data API can't reach the table at all, so the same mistake exposes nothing.
   - **Recommendation: B.**
   - **The question:** A, B or C?

2. **How the app writes (§2.2).**
   - **The problem.** NFR-SEC-03 asks for RLS on every table and need-to-know reads, but nothing decided says whether the app writes to tables directly, through SQL functions or through Edge Functions. ADR 0005 §5 says votes, language selections, joins and leaves are "direct writes" that don't go through the job queue; that is about the queue, not about who performs the write.
   - **The options.** A: the app only reads, every write through an Edge Function. B: simple writes directly under RLS. C: simple writes through `rpc()` SQL functions. Pros and cons in §2.2.
   - **Example.** In the §2.3 session the clock has passed the end of the playlist, so voting is closed (FR-SES-04). Noa's app still shows the vote screen and she taps "Done voting". With A, the `done-voting` function runs one SQL function that computes the window from the anchor and the track durations and refuses. With B, a vote `INSERT` policy would need the same window rule written in SQL, next to the TypeScript one that the build uses.
   - **Recommendation: A.**
   - **The question:** A, B or C?

3. **When votes and language selections are stored.**
   - **The problem.** FR-VOTE-02 says a participant "taps 'Done voting' to submit" and can change votes later and tap again; the glossary says only then do their current votes count. Nothing says where votes live between taps. That decides whether the database holds one copy or two.
   - **A. Stored only when "Done voting" is tapped (recommended).** Choices made between taps live in the app's memory; "Done voting" sends the whole set of votes and languages, which replaces the participant's rows in one transaction and queues the recalculation (or SR-START-01). Pros: one copy, and every stored vote counts, so a build can't pick up half-finished choices; matches the word "submit". Cons: choices made before the tap are lost if the app is closed; the server can't show "N people are voting right now".
   - **B. Stored on every tap, with a separate submitted copy made at "Done voting".** Pros: choices survive an app restart. Cons: two copies and a rule for which one each build reads; about ten writes per participant instead of one.
   - **Example.** In the §2.3 session, Avi (already done) opens the vote screen during playback, adds two artists and removes one, then puts the phone away without tapping. Meanwhile Lior taps "Done voting" and a recalculation runs. With A, it uses Avi's last submitted 8 votes, because his edits never left his phone. With B, it reads the submitted copy too, but the database also holds his unsent edits.
   - **Recommendation: A.**
   - **The question:** A or B?

4. **Which artist a track counts for.**
   - **The problem.** A Spotify track can list several artists. The requirements speak of "the artist" of a track everywhere (the shared artist list, votes "for an artist", weight and slots per artist, SR-BUILD-31; no artist twice in a row, SR-BUILD-80; "Voted for this artist" in Track sources), but no decision says which artist that is when there are several. The data model has to store either one artist or all of them. *What is new (rule 10):* no earlier decision mentions tracks with more than one artist.
   - **A. The artist listed first in the API response, whatever its role (recommended).** Only that artist's URI and name are stored with the track. Spotify's reference describes the track's `artists` field only as the artists who performed the track; it doesn't say that the first one is the main artist, or that the order means anything (CLAUDE.md rule 4: we don't imply it). So "first" is simply the order the response gives, which is **undocumented and accepted as is**: if Spotify lists a featured artist first, the track counts for that artist. Pros: every rule above stays as written; one column; deterministic; stores less Spotify data (Policy §I.1.1, "only request and process the data that is needed"). Cons: an artist who is never listed first on anyone's tracks is not in the shared artist list and can't be voted for; which artist that is depends on an order Spotify doesn't document.
   - **B. Every listed artist.** A track belongs to all its artists. Pros: featured artists can be voted for. Cons: a track can fill a slot for two artists, so slot allocation (SR-BUILD-30/31), "no artist twice in a row" and Track sources all need a new rule; an extra table.
   - **Example.** A track's response lists "Artist A" and then "Artist B". Dana voted for Artist A, Noa for Artist B. With A, the track is one of Artist A's candidates (because A comes first in the response, not because A is known to be the main artist), and in Track sources "Voted for this artist" shows Dana only. With B, it is a candidate for both artists' slots; whether it uses one slot or two, and whether the next track may be by Artist B, needs a rule.
   - **Recommendation: A.** If B is chosen, the build rules for it are a requirements change, written before this ADR is accepted.
   - **The question:** A or B?

5. **Where "My playlists" gets the name, date and participant count** (definition §13 left this to the data model).
   - **The problem.** FR-MYPL-01 shows each entry's name, date and participant count. D24 and SR-LIFE-02 say "only its link is stored", which was about not storing the playlist's tracks. Definition §13 explicitly deferred "stored vs. read live from the playlist" to this ADR, so this is not re-opening a decision.
   - **A. Stored at session end (recommended).** `name` (what the host typed in our app, FR-SES-03/08), `ended_on` (our date) and `participant_count` (the same N as in the description, SR-LIFE-02). Pros: no Spotify call to show the tab; works even if the owner later makes the playlist private or deletes it; the count stays right when members disconnect (their rows are deleted, so counting member rows would shrink it); all three values are our app's data. Cons: a rename in the Spotify app isn't reflected; D24's wording "only the link" gets a dated note.
   - **B. Read live from Spotify** (`GET /playlists/{id}`: name, and date and count parsed from the description). Pros: always the current name; nothing extra stored. Cons: one Spotify call per entry each time the tab opens (quota); parsing our own description, which the owner can edit; nothing to show if the playlist went private or was deleted.
   - **C. Store date and count, read the name live.** Pros: current name. Cons: still one call per entry, and the B failure cases for the name.
   - **Example.** Dana saves the §2.3 playlist as "Friday night", ending on 2026-12-18 with 4 participants. A month later Avi disconnects Spotify. With A, Dana, Noa and Lior still see "Friday night · 18 Dec · 4 participants" without any Spotify call. If the count were computed from member rows it would now say 3.
   - **Recommendation: A.**
   - **The question:** A, B or C?

6. **Where the host's manual edits are recorded** (gap 1 of the project owner's brief).
   - **The problem.** SR-PLAY-10 and ADR 0005 §8.2 say the "I changed something in the queue" job "records the manual edits (what changed, tap time)", but ADR 0005 §6.4 has no table or column for that record. Their **effect** is already stored: added and moved tracks are `pinned` rows in the session track table, deleted tracks are in the blocked list, and host-added tracks show "Added by the host" (FR-SRC-08). What is missing is the record of the change itself. Nothing decided uses that record today, except the display.
   - **A. In the job's result (recommended).** The `queue_changed` job's result holds the counts `{added, moved, deleted}`; the job's `created_at` is the tap time. When the edits are found by the read before another app edit (a recalculation, an Extend…), that job's result carries the same counts. Deleted with the session's jobs. Pros: no new table; the host's app can show "2 changes picked up" from the result it already reads; nothing per track that isn't already in the track tables. Cons: no per-track history ("which track moved where") once the next read rewrites the positions.
   - **B. A `host_edits` table:** one row per detected change (session, job, kind added / moved / deleted, track URI, old and new position, detected at, tap time or empty). Deleted with the session. Pros: a full history, useful for debugging hole filling and possibly for a future "what changed" view. Cons: a new table and about one write per changed track; stores more about the host's actions than any requirement uses.
   - **Example.** Dana moves one track and deletes another in the Spotify app, then taps the button at 21:04. With A, the job created at 21:04 ends with result `{added: 0, moved: 1, deleted: 1}`; the moved track is pinned and the deleted one is blocked. With B, two rows also record which tracks and their old and new positions.
   - **Recommendation: A.** B can be added later if debugging needs it; nothing else depends on it.
   - **The question:** A or B?

7. **The join code's format.**
   - **The problem.** FR-SES-04 says participants join with a typed code or a QR code, valid until session end and deleted with it, but no decision sets its length or alphabet. The data model needs it for the uniqueness rule, and it is the only thing between a stranger and a session (though only allowlisted users can join at all, FR-SES-01).
   - **A. 6 characters from 30 unambiguous characters** (A–Z and 2–9, without O, I, L and S): about 729 million codes; unique among live sessions (a unique constraint, since ended sessions are deleted); generated by the server, retried on collision. Pros: short enough to read out loud; with a handful of live sessions a guess has about one chance in 100 million. Cons: six characters to type.
   - **B. 4 digits.** Pros: fastest to type. Cons: 10,000 codes, so with a few live sessions a few thousand guesses find one.
   - **C. 8 characters.** Pros: practically unguessable. Cons: tedious to read out; little gain over A at our scale.
   - **Example.** The §2.3 session's code is something like `K7MP4Q`; Lior types it, or scans the QR code that holds the same six characters.
   - **Recommendation: A.** The exact presentation (groups of three, QR style) is stage 4.
   - **The question:** A, B or C?

8. **The End job's message after `StillWorking`** *(added 2026-12-20 from the project owner's review)*.
   - **The problem.** SR-LIFE-02 says that if the playlist can't be made public at session end, the host sees "We couldn't make the playlist public. You can do it in the Spotify app." The End job knows the outcome, but in this ADR the session row and its job rows are deleted in the same transaction (§6.6). If the host's End call returned `StillWorking` (ADR 0005 §8.1 item 4: it waited 25 s behind another job), the app later finds the session gone and can never read the result. Ends the host didn't wait for have the same gap: a lone host leaving (FR-HOST-07) and the cleanup job's 12-hour end (SR-END-04) also apply the toggle (SR-LIFE-04) with nobody waiting. So a requirement is not met. *What is new (rule 10):* ADR 0005 decided `StillWorking` and that End is a job; neither looked at where a result goes once its session is deleted.
   - **A. A small per-user outcome row (recommended).** `pub.session_outcomes`: `user_id` (PK, FK `auth.users` cascade), `result_code` (`public_failed`, plus `saved` / `removed` if stage 4 wants a confirmation), `ended_on`, `created_at`. The End job writes it for the host, in the same transaction that deletes the session (`record_ended`). The app reads its own row (RLS: own row only) whenever it finds that its session is gone and on start; an Edge Function deletes the row once the app has shown the message. A newer end replaces the row (one per user); Delete account removes it by cascade. Pros: works for every end, including the ones nobody waited for; doesn't depend on ADR 0007; holds a code and a date, no Spotify data and nothing about other participants; no cleanup step (D16 unchanged). Cons: one more table and one more Edge Function call; a host who never opens the app again keeps a one-line row until their next session ends or they delete their account.
   - **B. Delivery through Realtime only (an input for ADR 0007).** The End job's result is pushed to the host's app. Pros: no table. Cons: only reaches an app that is connected at that moment, so a closed app or a locked phone misses it, which is the common case for the 12-hour end; depends on an ADR not written yet.
   - **C. Keep the ended session as a small tombstone.** The session row stays with state `ended` and the End result until a cleanup step deletes it after a fixed time (for example 24 hours). Pros: the app keeps reading the same row it already knows. Cons: SR-DATA-01 says the session's data is deleted at session end, so the tombstone must be trimmed to a few columns, and D16 gains a third cleanup step; every policy must also handle `ended`.
   - **D. Keep the current behaviour and change SR-LIFE-02.** The message is shown only when End answers within 25 s; otherwise the outcome is only logged. Pros: nothing to build. Cons: the host may believe the playlist is public when it isn't, so friends' "My playlists" links don't work for them (D24), and nobody knows why.
   - **Example.** In the §2.3 session, Dana taps End while a recalculation is running. After 25 s her app shows "Still working". The End job runs 10 s later: the `PUT` with `public: true` succeeds, but the `GET` still shows not public, the retried `PUT` and `GET` too, so SR-LIFE-02's message applies. `record_ended` writes the "My playlists" entry, writes Dana's outcome row with `public_failed`, and deletes the session. Dana's app finds the session gone, reads her outcome row, shows the message and calls the function that deletes the row. With D, she would see only that the session ended.
   - **Recommendation: A.** It is the only option that also covers the ends nobody waited for, and it keeps SR-LIFE-02 as written.
   - **The question:** A, B, C or D?

**Points I derived myself, for your review (one line each):**

- Every table has RLS enabled, including the `private` ones (no policies there), so NFR-SEC-03 holds literally.
- *(Revised 2026-12-20; the exact plan is §6.8.)* Nothing is executable or readable by default: "Automatically expose new tables" is turned off in the Data API settings; `alter default privileges for role postgres revoke execute on functions from public` runs **globally** (not `in schema`), because Postgres grants `EXECUTE` on every new function to `PUBLIC` and a schema-limited revoke can't remove that; the `public`-scoped revokes remove tables, sequences and functions from `anon`, `authenticated` and `service_role`; and every migration that creates a function also revokes it explicitly from `public`, `anon` and `authenticated` and grants `EXECUTE` to `service_role` only. Without this, any signed-in user could call `rpc('disconnect', {user: <someone else's id>})`, since the write functions take the user ID as a parameter.
- The app reads only through `SELECT` policies written `TO authenticated` with `(select auth.uid())` or `(select private.my_session_id())`, and every column they filter on is indexed (§1.3).
- `private.my_session_id()` (`security definer`, `search_path = ''`, in the unexposed schema) returns the one session the caller is an active participant of, or nothing; since a user is in at most one active session (FR-SES-05), every session policy compares with one value. It is the one function `authenticated` may execute, with `USAGE` on schema `private` (§6.8).
- A participant who left (FR-SES-07) or disconnected no longer reads the session; they rejoin to see it again (FR-ACC-03).
- A participant row keeps a copy of the display name taken when they join; a later profile rename shows in sessions joined afterwards. Reason: co-participants never need to read anyone's profile row.
- Votes and language selections point to the participant row, not the user, so on Delete account the participant row keeps its votes with `user_id` and `display_name` emptied, which is exactly "a former participant" (FR-SRC-06); those votes keep counting like a leaver's (D19).
- A participant row records why it left (`left` or `disconnected`), because "My playlists" members exclude people who disconnected before the save (D24 deletes a user's entries when they disconnect, so adding one afterwards would undo it).
- Ranks from the top lists (needed for the score, SR-BUILD-40/41) are in a server-only table; the app sees only pool membership (which tracks are in whose pool), which Track sources already shows by consent (FR-SES-06). No rank, number or score ever reaches a client (FR-SRC-02, SR-BUILD-42).
- Other participants' language selections aren't readable by the app: no screen shows them; the server reads them for builds.
- The shared artist list is computed from the pool (a query), never stored; so is the done counter (FR-START-04) and "N changes since this build" (FR-REV-02: joins and "Done voting" taps after `draft_built_at`).
- The language bucket is not stored (SR-LANG-01); the title and artist name it is computed from are stored for the session. Input for ADR 0008: where the app gets the buckets of its own pool (FR-LANG-04) without a second implementation (SR-LANG-02).
- Track metadata (title, artist, duration, cover URL) is stored once per session and track in a catalog table, shared by the pool and the playlist; the session track table keeps no names (ADR 0005 §8.3). A host-added track gets its catalog row from the playlist read, so the app can show it.
- On Disconnect, catalog rows that no remaining pool entry and no session track uses are deleted in the same transaction, so nothing that came only from that person's listening data stays.
- In `review`, the session track table holds the draft (positions 0…n−1, no playlist yet); Start playing creates the playlist from it.
- The build seed isn't stored: Rebuild draws a new one, and nothing needs to replay an old build (YAGNI).
- New fields not in ADRs 0003–0005, each needed by a requirement: `updates_paused_since` on the session (§2.4, FR-HOST-08 banner); `takeover_requested_by` / `takeover_requested_at` on the session and `takeover_blocked_until` on the participant (FR-HOST-03/04); `draft_built_at` (FR-REV-02); `build_notice` (the group messages of SR-BUILD-61/62); `pool_fetched_at` (SR-POOL-01); `last_participated_at` on the token record (D15's 30 days); the previous host's saved playlist on the session's private part (SR-LIFE-02: "else the previous host's saved playlist").
- The session row is deleted at session end (no `ended` row is kept); a missing session means "ended". *(2026-12-20: the earlier "cost" here, the host missing the End message after `StillWorking`, is now question 8.)*
- The End job writes the "My playlists" entry and its members, then deletes the session in one SQL function (one transaction), so an entry never exists without its session having ended.
- Server-only parts of the session (runner lease, `create_marker`, repair timing, the previous host's saved playlist) are in a 1:1 private table, so the app can read the session row with `select *` and see nothing it doesn't need, without column privileges (§1.3).
- At most one pending `repair` job per session (like recalculations): the automatic repair and a host tap can't queue two passes.
- The cleanup job's dormant-token step skips a user who is in an active session (a 6-month expiry mid-session is handled by `invalid_grant`, SR-TOKEN-01, like any definitive failure).
- Expired OAuth states and 403 events don't need a cleanup step: a new Connect replaces the user's state (ADR 0004 §5), and each new 403 event deletes the ones older than the 5-minute window in the same SQL function. D16 keeps its two steps.
- Times are `timestamptz` from the database clock (`now()`), except the anchor, which stays integer milliseconds (ADR 0002). Enumerations are `text` with a `check` constraint, which is simpler to change in a migration than a Postgres `enum`.
- Primary keys are `uuid` (`gen_random_uuid()`), so IDs reveal nothing about how many sessions exist.
- No profile trigger on `auth.users`: the first-sign-in screen creates the profile through an Edge Function with the chosen name and the policy version, so a failing trigger can never block sign-ups (§1.3); until the profile exists, the app shows that screen.

---

## 6. Interfaces, tables and policies assumed

Shown for the options as decided (§8). Working names; ADR 0008 and `docs/design.md` decide where the code lives.

### 6.1 Server (Edge Functions, TypeScript)

- Repositories over SQL functions, one SQL function per operation (each one transaction, ADR 0005 §1.4), all `EXECUTE` to `service_role` only. ADR 0004's `TokenStore`, `OAuthStates`, `AppStatus`, `ForbiddenEvents` and ADR 0005's `SessionJobs`, `SessionEvents`, `BuildInputs`, `HostEditRecorder` keep their names and gain only the tables below.
- New: **`SessionWrites`** (join, leave, submit votes and languages, profile setup and rename, save toggle and name, takeover request and answer), **`AccountDeletion`** (`disconnect(userId)`, `deleteAccountData(userId)`, §6.6), **`SavedPlaylists`** (`recordAtEnd`, `forOwnerRemoved`).
- Each write function takes the user ID from `requireUser` (ADR 0003 §6.2) and checks membership, role and state inside SQL, returning a typed result (`Done`, `NotMember`, `NotHost`, `WindowClosed`, `SessionEnded`, …), never a message.

### 6.2 App (Flutter, Dart)

```
abstract interface class SessionReader {          // SELECT only, under RLS
  Future<SessionView?> session();                 // null = no active session (or it ended)
  Future<List<ParticipantView>> participants();
  Future<List<PlaylistTrackView>> tracks();       // session tracks + catalog
  Future<TrackSources> trackSources(TrackUri uri);
  Future<List<ArtistView>> sharedArtists();
  Future<JobView?> job(JobId id);
}
abstract interface class MyPlaylistsReader {
  Future<List<SavedPlaylistView>> entries();      // name, date, count, link only
}
```

Writes stay on the gateways of ADRs 0003–0005 (`SessionActionsGateway` and friends), all backed by Edge Functions. `Fake…` versions live in test code.

### 6.3 Patterns

- **Repository** on both sides; **Unit of Work** for each SQL function (one transaction).
- **Two walls** for server-only data: an unexposed schema and RLS without policies.
- **Snapshot** of the display name on the participant row.

### 6.4 Tables

`pub.` = schema `public` (the app can read some rows, §6.7); `priv.` = schema `private` (server only). Every table has RLS enabled. Keys: **PK** primary key, **FK** foreign key (with its `on delete` rule), **UQ** unique.

**Accounts**

| Table | Columns | Keys and rules |
|---|---|---|
| `pub.profiles` | `user_id uuid`, `display_name text not null` (not empty), `policy_version text not null`, `policy_accepted_at timestamptz not null`, `created_at` | PK `user_id`; FK `auth.users` **cascade** |
| `priv.spotify_connections` | `user_id uuid`, `account_id text not null`, `access_token_ct bytea`, `access_token_iv bytea`, `refresh_token_ct bytea`, `refresh_token_iv bytea`, `key_version smallint`, `expires_at timestamptz`, `scope text`, `authorized_at timestamptz`, `version bigint`, `refresh_lease_until timestamptz null`, `last_participated_at timestamptz` | PK `user_id`; FK `auth.users` cascade; UQ `account_id` (ADR 0004 §8 item 9) |
| `priv.oauth_states` | `state_hash bytea`, `user_id uuid`, `expires_at timestamptz` | PK `state_hash`; UQ `user_id` (one pending state); FK cascade |
| `priv.app_status` | `reason text` (`app_wide_403` / `invalid_client`), `until timestamptz`, `set_at timestamptz` | PK `reason` (one row per reason, upserted) |
| `priv.forbidden_events` | `id bigint identity`, `user_id uuid`, `at timestamptz` | PK `id`; FK cascade |

**Sessions**

| Table | Columns | Keys and rules |
|---|---|---|
| `pub.sessions` | `id uuid`, `state text` (`collecting`, `review`, `playing`, `playback_blocked`, `finished_playback`), `join_code text`, `playlist_name text not null`, `save_playlist boolean`, `duration_minutes int` (≥ 15; Extend adds), `spotify_playlist_id text null`, `anchored_at_ms bigint null`, `anchor_position_ms bigint null`, `plan_version bigint`, `draft_built_at timestamptz null`, `build_notice text null` (`language_split_changed` / `thin_pool`), `out_of_sync_since timestamptz null`, `next_repair_allowed_at timestamptz null`, `updates_paused_since timestamptz null`, `takeover_requested_by uuid null`, `takeover_requested_at timestamptz null`, `last_activity_at timestamptz`, `created_at` | PK `id`; UQ `join_code`; FK `takeover_requested_by` → participant, set null; check: both anchor fields empty or both set |
| `priv.session_runtime` (1:1) | `session_id uuid`, `runner_job_id uuid null`, `runner_lease_until timestamptz null`, `create_marker text`, `auto_repair_at timestamptz null`, `repair_backoff_s int` (60 doubling to 600), `prev_saved_playlist_id text null`, `prev_saved_owner uuid null`, `prev_saved_name text null` | PK/FK `session_id` cascade; FK `prev_saved_owner` → `auth.users` set null |
| `pub.session_participants` | `id uuid`, `session_id uuid`, `user_id uuid null`, `display_name text null`, `is_host boolean`, `joined_at`, `pool_fetched_at null`, `done_at null`, `left_at null`, `left_reason text null` (`left` / `disconnected`), `takeover_blocked_until null` | PK `id`; FK session cascade; FK `auth.users` **set null**; UQ (`session_id`, `user_id`); UQ `user_id` where `left_at is null` (one active session, FR-SES-05); UQ `session_id` where `is_host` (one host) |
| `pub.votes` | `session_id`, `participant_id`, `artist_uri text` | PK (`participant_id`, `artist_uri`); FK participant cascade |
| `pub.language_selections` | `session_id`, `participant_id`, `bucket text` (`hebrew`, `arabic`, `cyrillic`, `latin`, `other`) | PK (`participant_id`, `bucket`); FK participant cascade |

**Tracks**

| Table | Columns | Keys and rules |
|---|---|---|
| `pub.catalog_tracks` | `session_id`, `track_uri text`, `title text`, `artist_uri text`, `artist_name text`, `duration_ms int`, `cover_url text null` | PK (`session_id`, `track_uri`); FK session cascade |
| `pub.pool_entries` | `session_id`, `participant_id`, `track_uri` | PK (`participant_id`, `track_uri`); FK participant cascade; FK (`session_id`, `track_uri`) → catalog |
| `priv.pool_signals` | `participant_id`, `track_uri`, `short_rank smallint null`, `medium_rank smallint null`, `long_rank smallint null`, `in_recent boolean` | PK = FK → `pool_entries` cascade; check ranks 1–50 |
| `pub.session_tracks` | `session_id`, `position int` (from 0, played included), `track_uri`, `duration_ms int`, `pinned boolean`, `added_by_server boolean` | PK (`session_id`, `position`); FK (`session_id`, `track_uri`) → catalog; a URI may repeat (a host's copy, ADR 0005 §8.1 item 13) |
| `priv.blocked_tracks` | `session_id`, `track_uri` | PK both; FK session cascade |

**Jobs** (ADR 0005 §6.4)

| Table | Columns | Keys and rules |
|---|---|---|
| `pub.session_jobs` | `id uuid`, `session_id`, `kind text` (`first_build`, `rebuild`, `start_playing`, `recalculation`, `extend`, `transfer`, `end`, `queue_changed`, `repair`), `request_id uuid null`, `requested_by uuid null`, `payload jsonb` (minutes, successor), `status text` (`pending`, `running`, `done`, `failed`, `cancelled`), `attempts smallint`, `created_at`, `started_at null`, `finished_at null`, `result_code text null`, `result_details jsonb null` | PK `id`; FK session cascade; UQ (`session_id`, `request_id`); UQ `session_id` where kind = `recalculation` and status = `pending`; UQ `session_id` where kind = `first_build` and status in (`pending`, `running`); UQ `session_id` where kind = `repair` and status = `pending` |

**My playlists** (D24)

| Table | Columns | Keys and rules |
|---|---|---|
| `pub.saved_playlists` | `id uuid`, `spotify_playlist_id text`, `owner_user_id uuid`, `name text`, `ended_on date`, `created_at` (no participant count, §8.1 item 5) | PK `id`; FK owner → `auth.users` **cascade** (D24: gone for everyone) |
| `pub.saved_playlist_members` | `saved_playlist_id`, `user_id` | PK both; FK entry cascade; FK `auth.users` cascade |

**Session outcomes** *(question 8, decided A)*

| Table | Columns | Keys and rules |
|---|---|---|
| `pub.session_outcomes` | `user_id uuid`, `result_code text` (`public_failed`; `saved` / `removed` only if stage 4 wants them), `ended_on date`, `created_at` | PK `user_id` (one per user, replaced by a newer end); FK `auth.users` cascade |

*(2026-12-23, [ADR 0007](adr/0007-realtime.md) §8.1 item 5:)* `pub.sessions` gains `rev bigint not null default 0`, increased by `private.signal_session` in every write function that changes a session, and read by the app under the existing "mine" policy. [ADR 0007](adr/0007-realtime.md) §6.5 also adds one `SELECT` policy on Supabase's `realtime.messages` (members receive their own session's signals), with no write policy and no new grant.

**Not stored anywhere:** the language bucket (SR-LANG-01), the ranking score and artist intensity (SR-BUILD-42), the build seed, the shared artist list, the Google email beyond `auth.users` (Supabase Auth keeps it), any playlist image URL (FR-NOW-01), any Spotify response body.

### 6.5 Indexes (beyond primary keys and unique constraints)

| Index | Used by |
|---|---|
| `session_participants (user_id)` where `left_at is null` (the unique one above) | `private.my_session_id()` in every session policy |
| `votes (session_id)`, `language_selections (session_id)`, `pool_entries (session_id, track_uri)`, `catalog_tracks (session_id, artist_uri)` | policies filter on `session_id`; Track sources by track and artist; the shared artist list |
| `session_jobs (session_id, created_at)` where status = `pending` | the runner's "next job" in order; the sweeper's "sessions with pending jobs" |
| `session_runtime (runner_lease_until)`, `session_runtime (auto_repair_at)` where not null | the sweeper (ADR 0005 §8.1 items 3, 8) |
| `sessions (last_activity_at)` | cleanup step 1 (12 hours, SR-END-04) |
| `spotify_connections (last_participated_at)`, `spotify_connections (authorized_at)` | cleanup step 2 (30 days, 180 days) |
| `forbidden_events (at)` | the 5-minute safety net (SR-SPOT-01) |
| `saved_playlists (owner_user_id)`, `saved_playlist_members (user_id)` | Disconnect / Delete account; the "My playlists" policy |
| `session_runtime (prev_saved_owner)` | Disconnect clears a previous host's saved playlist |

### 6.6 What is deleted when

| Event | What happens | How |
|---|---|---|
| **Session end** (End job: host's End, lone host leaving, cleanup step 1) | After the save toggle is applied in Spotify (SR-LIFE-04): if a playlist was saved (this host's, else `prev_saved_…`), one `saved_playlists` row plus a member row for each participant with a `user_id` whose `left_reason` isn't `disconnected`. Then, with question 8 A, the host's outcome row (replaced if one exists). Then the session row is deleted. | One SQL function (`record_ended`), fenced by the job ID (ADR 0005 §8.1 item 6). The delete **cascades** to the runtime row, participants, votes, language selections, catalog, pool entries and signals, session tracks, blocked tracks and jobs: everything in SR-DATA-01. |
| **Leave** (FR-SES-07) | `left_at`, `left_reason = 'left'`. Nothing deleted (D19). | Edge Function → SQL function. |
| **Disconnect Spotify** (FR-ACC-03, SR-DATA-02) | Token row deleted. If in an active session: `left_at`, `left_reason = 'disconnected'`; their pool entries (and signals, by cascade) deleted; catalog rows nothing else uses deleted; votes and language selections kept (FR-SRC-05). Their "My playlists" member rows deleted; playlists they own deleted for everyone (D24); a `prev_saved_…` they own cleared. Their OAuth state and 403 events deleted. A host first transfers or, alone, ends the session (FR-HOST-02, -07). | One SQL function (one transaction), so it is immediate and synchronous; never waits for a refresh (ADR 0004 §8 item 3). |
| **Delete account** (FR-ACC-04, D17) | The Disconnect steps; then the participant row's `user_id` and `display_name` emptied ("a former participant", FR-SRC-06); then the auth user is deleted with the secret key. | SQL function, then Supabase's admin delete. **Cascades** from `auth.users`: profile, token row, OAuth state, 403 events, member rows, owned saved playlists; `set null` on the participant row. |
| **Definitive token failure** (SR-TOKEN-01) | As Disconnect (the participant leaves as in D19); a host's case follows FR-HOST-06 (`updates_paused_since` set; the old playlist stays). | Same SQL function as Disconnect. |
| **Not on the allowlist** (FR-ACC-05) | Token row deleted (and, if they joined, as Disconnect). App account and profile kept. | Same function. |
| **Cleanup job** (`pg_cron`, hourly, D16) | Step 1: sessions with `last_activity_at` older than 12 hours get an End job (ADR 0005 §5). Step 2: token rows with `last_participated_at` older than 30 days or `authorized_at` older than 180 days, for users not in an active session, deleted. | Two idempotent SQL statements. |
| **Sweeper** (`pg_cron`, every minute, ADR 0005) | Deletes nothing. | — |
| **403 events** | Rows older than 5 minutes deleted whenever a new one is written. | Same SQL function as the insert. |

### 6.7 Grants and RLS policies

All policies are `TO authenticated`; `anon` gets nothing anywhere. "Mine" = `session_id = (select private.my_session_id())`.

| Table | `SELECT` for `authenticated` | `INSERT` / `UPDATE` / `DELETE` for `authenticated` | Written by |
|---|---|---|---|
| `pub.profiles` | own row: `user_id = (select auth.uid())` | none | Edge Functions |
| `pub.sessions` | `id = (select private.my_session_id())` | none | Edge Functions |
| `pub.session_participants` | mine | none | Edge Functions |
| `pub.votes` | mine (Track sources shows who voted for an artist) | none | Edge Functions |
| `pub.language_selections` | own rows only (via own participant row) | none | Edge Functions |
| `pub.catalog_tracks`, `pub.pool_entries`, `pub.session_tracks`, `pub.session_jobs` | mine | none | Edge Functions |
| `pub.saved_playlists` | `id in (select saved_playlist_id from saved_playlist_members where user_id = (select auth.uid()))` | none | Edge Functions (End job) |
| `pub.saved_playlist_members` | own rows only (nobody sees who else participated, D24) | none | Edge Functions |
| `pub.session_outcomes` | own row only | none | Edge Functions (End job writes it; deleted once shown) |
| every `priv.` table | no grant, no policy, schema not exposed | none | Edge Functions through SQL functions |

`EXECUTE` on every SQL function goes to `service_role` only, except `private.my_session_id()`, which `authenticated` needs inside its own policies (§6.8).

### 6.8 The grant plan *(added 2026-12-20)*

RLS only filters rows of tables a role can already reach; who can reach a table or call a function at all is decided by grants (§1.3). The plan, in the order the first migration applies it:

1. **Dashboard, once:** turn off "Automatically expose new tables" in the Data API settings, before any table exists. Recorded as a roadmap setup step.
2. **Defaults, in the first migration:**
   ```sql
   -- Postgres-wide: no new function is executable by PUBLIC. Not "in schema": a
   -- schema-limited revoke can't remove the global PUBLIC default.
   alter default privileges for role postgres revoke execute on functions from public;
   -- Supabase's automatic grants in public, removed for all three API roles.
   alter default privileges for role postgres in schema public
     revoke all on tables from anon, authenticated, service_role;
   alter default privileges for role postgres in schema public
     revoke all on sequences from anon, authenticated, service_role;
   alter default privileges for role postgres in schema public
     revoke all on functions from anon, authenticated, service_role;
   ```
3. **Every function, explicitly** (in the migration that creates it, even though the defaults already cover it, so the intent is visible and a function created before step 2 can't slip through):
   ```sql
   revoke all on function public.disconnect(uuid) from public, anon, authenticated;
   grant execute on function public.disconnect(uuid) to service_role;
   ```
   The write functions are `security invoker`, run by `service_role`, so they don't escalate anyone's privileges; even so, only `service_role` may call them.
4. **Tables:** `grant select` on the `pub.` tables of §6.7 to `authenticated` only; `grant select, insert, update, delete` on the `pub.` tables to `service_role`; `anon` gets nothing. For `private`: `grant usage on schema private to service_role` and the table privileges the SQL functions need, to `service_role` only.
5. **The RLS helper**, the only exception for `authenticated`:
   ```sql
   grant usage on schema private to authenticated;
   grant execute on function private.my_session_id() to authenticated;
   ```
   Both are needed: a policy runs with the caller's privileges, so `authenticated` must be able to look up the schema (`USAGE`) and call the function (`EXECUTE`); step 2's global revoke removed `EXECUTE` from `PUBLIC`, so without the explicit grant every session policy would fail. **This doesn't expose `private` through the Data API:** what the API can route to is the "Exposed schemas" setting, not grants, and `private` isn't on that list, so there is no `/rest/v1/rpc/my_session_id` and no endpoint for any private table. `USAGE` on a schema gives no rights on its tables: `authenticated` has no table privileges in `private`, and the function returns only the caller's own session ID (it reads `auth.uid()`, takes no argument).
6. **Checked by tests** (ADR 0009 inputs, §9) and by Supabase's Security Advisor before each release.

---

## 7. Diagrams

### 7.1 Tables and relations

Private tables are marked `PRIV`. Columns are abbreviated; §6.4 is complete.

```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : "has"
    AUTH_USERS ||--o| PRIV_SPOTIFY_CONNECTIONS : "has"
    AUTH_USERS ||--o| PRIV_OAUTH_STATES : "has"
    AUTH_USERS ||--o{ PRIV_FORBIDDEN_EVENTS : "has"
    AUTH_USERS |o--o{ SESSION_PARTICIPANTS : "is (set null on delete)"
    AUTH_USERS ||--o{ SAVED_PLAYLISTS : "owns"
    AUTH_USERS ||--o{ SAVED_PLAYLIST_MEMBERS : "sees"
    AUTH_USERS ||--o| SESSION_OUTCOMES : "last end result"
    SAVED_PLAYLISTS ||--|{ SAVED_PLAYLIST_MEMBERS : "visible to"
    SESSIONS ||--|| PRIV_SESSION_RUNTIME : "runner and repair"
    SESSIONS ||--|{ SESSION_PARTICIPANTS : "has"
    SESSIONS ||--o{ SESSION_JOBS : "queues"
    SESSIONS ||--o{ CATALOG_TRACKS : "knows"
    SESSIONS ||--o{ SESSION_TRACKS : "plays"
    SESSIONS ||--o{ PRIV_BLOCKED_TRACKS : "blocks"
    SESSION_PARTICIPANTS ||--o{ VOTES : "casts"
    SESSION_PARTICIPANTS ||--o{ LANGUAGE_SELECTIONS : "selects"
    SESSION_PARTICIPANTS ||--o{ POOL_ENTRIES : "pool"
    POOL_ENTRIES ||--|| PRIV_POOL_SIGNALS : "ranks"
    CATALOG_TRACKS ||--o{ POOL_ENTRIES : "in"
    CATALOG_TRACKS ||--o{ SESSION_TRACKS : "at positions"

    SESSIONS {
        uuid id PK
        text state
        text join_code UK
        int duration_minutes
        bigint anchored_at_ms
        bigint anchor_position_ms
        bigint plan_version
        timestamptz last_activity_at
    }
    SESSION_PARTICIPANTS {
        uuid id PK
        uuid session_id FK
        uuid user_id FK
        text display_name
        boolean is_host
        timestamptz done_at
        timestamptz left_at
    }
    CATALOG_TRACKS {
        uuid session_id PK
        text track_uri PK
        text artist_uri
        int duration_ms
    }
    SESSION_TRACKS {
        uuid session_id PK
        int position PK
        text track_uri FK
        boolean pinned
        boolean added_by_server
    }
    SESSION_JOBS {
        uuid id PK
        uuid session_id FK
        text kind
        uuid request_id
        text status
    }
    SAVED_PLAYLISTS {
        uuid id PK
        text spotify_playlist_id
        uuid owner_user_id FK
        text name
        date ended_on
    }
```

### 7.2 Who can reach what

```mermaid
flowchart LR
    App["App (publishable key + user JWT)<br/>role authenticated"]
    EF["Edge Functions (secret key)<br/>role service_role, bypasses RLS"]
    subgraph PUB["schema public (exposed)"]
        T1["app-facing tables<br/>RLS on, SELECT policies only"]
        F1["SQL functions<br/>EXECUTE: service_role only"]
    end
    subgraph PRIV["schema private (not exposed)"]
        T2["server-only tables<br/>RLS on, no policies"]
        H["my_session_id()<br/>security definer"]
    end
    App -- "SELECT, filtered by RLS" --> T1
    T1 -. "policies call" .-> H
    App -- "every write" --> EF
    EF -- "rpc(), one transaction" --> F1
    F1 --> T1
    F1 --> T2
```

### 7.3 Disconnect while in a session

```mermaid
sequenceDiagram
    participant App as Avi's app
    participant EF as disconnect function
    participant DB as SQL function (one transaction)
    App->>EF: Disconnect Spotify (JWT)
    EF->>EF: requireUser gives Avi's user ID
    EF->>DB: rpc disconnect(user)
    DB->>DB: delete token row (never waits for a refresh)
    DB->>DB: participant left_at, left_reason disconnected
    DB->>DB: delete pool entries (signals cascade)
    DB->>DB: delete catalog rows nobody else uses
    DB->>DB: delete own member rows and owned saved playlists
    DB-->>EF: Done
    EF-->>App: Done, then FR-ACC-06 connected-apps link
```

### 7.4 Session end

```mermaid
sequenceDiagram
    participant R as runner (End job)
    participant S as Spotify
    participant DB as record_ended (one transaction)
    R->>S: apply the save toggle (SR-LIFE-02 or -03)
    S-->>R: result (or no token: playlist stays)
    R->>DB: record_ended(session, job, saved playlist or none)
    DB->>DB: check the runner is still this job
    DB->>DB: insert saved_playlists row and member rows, if saved
    DB->>DB: insert or replace the host's session_outcomes row
    DB->>DB: delete the session row
    Note over DB: cascade deletes participants, votes, languages, catalog, pool, tracks, blocked, jobs, runtime
    DB-->>R: Recorded
```

---

## 8. Decision

*Decided by the project owner on 2026-12-21 (CLAUDE.md rule 9). §2–§5 are kept as they were proposed, so the reasoning stays visible; where a decision differs from the recommendation, this section wins.*

### 8.1 Decisions

1. **Server-only tables: B.** A `private` schema that the Data API can't reach (§2.1 B), with the grant plan of §6.8.
2. **How the app writes: A.** The app only reads; every write goes through an Edge Function. RLS has `SELECT` policies only (§2.2 A, §6.7).
3. **When votes and language selections are stored: A.** Only when "Done voting" is tapped, replacing the participant's rows in one transaction. Nothing unsubmitted goes to the database. **Input for stage 4 and ADR 0008:** choices that haven't been submitted yet are kept in local storage on the phone, so they survive the app being closed or killed by Android before the tap. This removes the first "Con" of option A in §5 (choices are no longer lost when the app closes); the server still can't see them.
4. **Tracks with several artists: A.** A track counts for the artist listed first in Spotify's response, whatever its role. The order is undocumented and accepted as is. Only that artist is stored with the track (`catalog_tracks.artist_uri`). Recorded in requirements SR-BUILD-05.
   - **Rejected option C** (suggested by the project owner): treat a combination of artists ("A + B") as its own category in the shared artist list. Rejected because collaboration tracks would almost never be played (few people vote for a combination, and a vote for Artist A would no longer reach A's collaborations); the shared list would grow with many one-track categories; and it would still need new rules ("A" then "A + B" in a row; whether [A, B] and [B, A] are the same).
5. **"My playlists": A, stored at session end, but name and date only.** No participant count: `participant_count` is removed from `pub.saved_playlists` and from the tab, and `prev_saved_count` from `priv.session_runtime` (it only carried the count for the previous host's playlist). D24 and FR-MYPL-01 get a dated note: each entry shows the playlist name and date. The playlist description in Spotify does **not** change: it keeps "Created with VibeTogether · <date> · <N> participants" (D23, SR-LIFE-02 unchanged).
6. **The host's manual edits: A.** The counts `{added, moved, deleted}` go in the job's result; the job's `created_at` is the tap time. No `host_edits` table. SR-PLAY-10 updated.
7. **Join code: A.** 6 characters from the 30-character unambiguous alphabet (A–Z and 2–9, without O, I, L and S), generated by the server, unique among live sessions, plus a QR code that holds the same 6 characters (FR-SES-04). Presentation is stage 4.
8. **The End result after `StillWorking`: A.** The per-user `pub.session_outcomes` row, written by `record_ended` in the same transaction that deletes the session, read by the app (own row only) and deleted by an Edge Function once shown. SR-LIFE-02 updated with where the message is kept until shown.
9. **Derived points (§5): accepted as written.**

### 8.2 Applied in this PR

- **This ADR:** status Accepted; §6.4 and the §7.1 diagram without `participant_count` and `prev_saved_count`; §6 and §9 now describe the options as decided; §7.4 shows the outcome row; §11 says two values.
- **[`requirements.md`](../requirements.md):** NFR-SEC-03, FR-SES-04, FR-VOTE-02, SR-PLAY-10, SR-LIFE-02, FR-MYPL-01, SR-DATA-01, SR-DATA-03, new SR-BUILD-05.
- **[`project-definition.md`](../project-definition.md):** D24, §9 (retention table), §13 ("My playlists" row resolved, data model row, the UI/UX row's stage 4 reminders, a setup task on the "Work breakdown" row).
- **[`architecture-principles.md`](../architecture-principles.md):** §6 checklist item 10.
- **Earlier in this PR (not waiting for decisions):** ADR 0005 §6.4 `create_marker` wording; the definition §13 note on Free project pausing.

### 8.3 Reminders for stage 4 (UI/UX)

Recorded on the definition §13 UI/UX row: the join QR code (same 6 characters as the typed code); keeping unsubmitted votes and language selections in local storage on the phone (decision 3, with ADR 0008 for where the code lives); the screen or message that shows the End outcome from `pub.session_outcomes` (decision 8).

## 9. Consequences

*For the options as decided (§8).*

- **Positive:** every table has RLS; the app can only read, and only its own session, its own profile and its own "My playlists" entries; tokens, ranks, leases and markers can't be reached through the Data API even by a misconfigured grant; one SQL function per event keeps every delete immediate and all-or-nothing; one `delete` ends a session and removes everything SR-DATA-01 lists; a session's data is about 2,000 rows, so the Free plan's 500 MB is no concern.
- **Negative:** about 17 tables and two schemas; every write costs an Edge Function call; authorization for writes is in our SQL functions and code, not in RLS, so it needs its own tests; the `private` schema needs a SQL function for every server read.
- **Inputs for ADR 0007 (Realtime):** Realtime applies RLS to `INSERT` and `UPDATE` changes but not to `DELETE` events (§1.3), so a session's deletion should be pushed some other way, or the app should treat "row gone" as "ended"; `plan_version` and job rows are the natural change signals; `private` tables can't be subscribed to, so the app-wide flag (ADR 0004 §8 item 5) needs a public signal if it is pushed. *(2026-12-20:)* With question 8 A, an insert into the host's own `session_outcomes` row is a natural push (own row, so RLS applies); with question 8 B, delivering the End result is ADR 0007's job.
- **Inputs for ADR 0008 (code structure):** where the app gets the language buckets of its own pool without a second implementation (SR-LANG-02); the repositories of §6.1–§6.2 and how they are injected; whether the SQL lives in migrations only or also in generated types.
- **Inputs for ADR 0009 (tests and CI):** RLS tests per table (a member, a non-member, a leaver, a signed-out caller), tests that no `private` table is reachable through the Data API, tests that each SQL write function refuses non-members, and the cascade tests for §6.6; where they run (principles §7 item 6). *(2026-12-20:)* Also: a test that `authenticated` and `anon` can't call **any** write function (each gets a permission error, not a refused result); a test that **no** function in `public` or `private` is executable by `PUBLIC` (a catalog query over `pg_proc` access lists, so a new function without the explicit revoke fails CI); a test that `authenticated` can execute `private.my_session_id()` and nothing else in `private`.
- **Follow-ups:** the privacy policy's retention text uses the table names in plain words (§9 of the definition); the roadmap's project-pausing check (§4.1).

## 10. Principles applied

- **Least privilege / need-to-know (NFR-SEC-03):** the app reads only rows of its own session, with ranks and other participants' language selections hidden; the secret key only in Edge Functions.
- **Stateless server** (principles §2): leases, repair timing, track state and the clock anchor all in Postgres.
- **SRP:** one table per kind of fact (pool membership vs ranks, session vs its runtime, catalog vs positions), so each has one reason to change and its own access rule.
- **DIP / Repository:** Edge Functions and the app depend on repository interfaces (§6.1, §6.2); SQL and PostgREST are details behind them.
- **Unit of Work:** each SQL function is one transaction.

## 11. Deliberate trade-offs

- **Two schemas for two walls** instead of one schema with RLS alone: a few more SQL functions, in exchange for server-only data that a single migration mistake can't expose.
- **Read-only app** over direct writes: an Edge Function call per write, in exchange for one place where every write rule lives.
- **Copies over joins:** the display name is copied to the participant row and `duration_ms` to the track row, in exchange for policies and reads that need no other user's profile and a clock that reads one table.
- **Storing two small values for "My playlists"** (name and date; no participant count, §8.1 item 5) over reading them live: a renamed playlist shows its old name, in exchange for a tab that needs no Spotify call and keeps working when the playlist doesn't.
- **YAGNI on history:** no host-edit history table and no stored seed until something needs them.
