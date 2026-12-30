# ADR 0007: Realtime (what the app learns without asking)

**Status:** Accepted (decided by the project owner on 2026-12-23, CLAUDE.md rule 9). §8 records the decisions; §2–§5 are kept as they were proposed, so the reasoning stays visible.
**Date:** 2026-12-21 (revised the same day after the project owner's review: a failed signal never undoes a write, RLS on `realtime.messages` as a fact and a migration rule, late signals ignored, lock order; accepted 2026-12-23: §8 filled in, the check interval set to 15 s, the data budget in §6.8, follow-ups of §4.1 applied)
**Stage:** 3 (Architecture & data model), seventh ADR
**Inputs:** [`requirements.md`](../requirements.md) SR-FETCH-03, FR-START-04, FR-REV-01/02, FR-HOST-03/04/06/08, SR-HOST-09, FR-NOW-01, FR-EXT-01, FR-END-01/02, SR-LIFE-02, SR-SPOT-02, SR-DATA-01, NFR-SEC-03, NFR-PERF-01, §2, §2.4, §5 (network loss rows); [`project-definition.md`](../project-definition.md) §7 step 10, §9, §11 (MVP feature list: "live updates (Supabase Realtime)"), §13; [ADR 0002](0002-shared-clock-function.md) §8 items 2–3; [ADR 0004](0004-server-side-spotify-connection.md) §8 item 5; [ADR 0005](0005-session-concurrency.md) §8.1 item 4, §9; [ADR 0006](0006-data-model-and-rls.md) §6.4, §6.7, §6.8, §8, §9; [`architecture-principles.md`](../architecture-principles.md) §2, §3, §5 (Observer), §6, §7 item 5, §8; CLAUDE.md rules 1, 2, 9, 10.

---

## 1. Context

### 1.1 What this ADR covers

The project owner's scope (2026-12-21):

1. **What the app learns without asking, and how:** Postgres Changes, Broadcast, Presence or plain reads (§2.1, question 1).
2. **Which tables or signals are pushed** (§6.4, question 2).
3. **Channel names and who may join them** (§6.5, question 3).
4. **How the app recovers** after a lost connection and when it comes back from the background (§2.3, question 4).
5. **What the app does when a push is missed** (question 5).

Not covered: the trigger for time-based events when nobody calls the server (the 60-second takeover countdown, the clock passing the end of the playlist) goes to ADR 0008, as already planned; folder layout and DI (ADR 0008); tests (ADR 0009). Where this ADR needs one of those, it says what it hands over (§9).

### 1.2 What is already decided

Collected from the sources the project owner listed, so nothing below is asked again (CLAUDE.md rule 10):

- **ADR 0006 §9 (inputs handed to this ADR):** Realtime applies RLS to `INSERT` and `UPDATE` changes but not to `DELETE` events, so a session's deletion needs another signal (or "row gone" means "ended"); `plan_version` and job rows are the natural change signals; `private` tables can't be subscribed to; the insert into the host's own `session_outcomes` row is a natural push.
- **ADR 0006 §8:** the app only reads, through `SELECT` policies; every write goes through an Edge Function; server-only tables are in the unexposed `private` schema; `private.my_session_id()` is the only function `authenticated` may execute; the session row is deleted at session end and a missing session means "ended"; the End job writes the host's `pub.session_outcomes` row in the same transaction (`record_ended`), and the app reads it whenever it finds its session gone and on start. **The grant plan of §6.8 still holds:** anything Realtime needs is stated explicitly here (§6.5), with no write access for `authenticated`.
- **ADR 0005 §8.1 item 4:** host actions (Start playing, Rebuild, Extend, Transfer host, Take over, End) wait up to **25 s** for their own job, then return `StillWorking`; triggers ("Done voting", joins, leaves) return at once. `plan_version` increases with every committed job (§6.4). **Realtime adds to that answer; it doesn't replace it.**
- **ADR 0005 §9 and ADR 0006 §1.1:** the trigger for time-based events is not decided here.
- **ADR 0004 §8 item 5:** users learn about the app-wide flag on their next call, through the typed "app unavailable" error. A push is an optional addition here; if proposed, it needs a public signal, since `priv.app_status` is private (question 6).
- **ADR 0002 §8 items 2–3:** "Now playing" is computed on the host's phone from the anchor (`anchored_at_ms`, `anchor_position_ms`) and the track durations, with the phone's clock corrected by the server's time once per visit of the session screen. **The clock itself is never pushed, only anchor changes.**
- **Requirements:** SR-FETCH-03 says the shared artist list "updates live for everyone as pools arrive (Supabase Realtime)"; the definition's MVP feature list says "live updates (Supabase Realtime)". FR-START-04 (done counter for everyone), FR-REV-02 (the host's "N changes since this build" banner), FR-HOST-03/04 (the host gets the takeover request; everyone sees it with a 60-second countdown), FR-HOST-08 (the "updates paused" banner for everyone), the out-of-sync notice and "Try again" (§5, ADR 0005 §8.1 item 8), SR-LIFE-02 (the host's message when the playlist couldn't be made public), §5 "Network loss on a participant's phone: … the server state is authoritative and the app resyncs on reconnect". NFR-PERF-01 defers latency targets to implementation.
- **CLAUDE.md rules 1 and 2:** no Spotify Content in AI tools or in the repository; this document uses invented labels only. Rule 2 also shapes question 2: what a push carries may be stored by Realtime (§1.3).

### 1.3 Facts checked for this ADR (2026-12-21)

Read on Supabase's own documentation (and, for the Flutter client's behaviour, in Supabase's own Dart packages on pub.dev) on 2026-12-21.

| Fact | Source |
|---|---|
| **Postgres Changes and RLS:** Realtime sends an `INSERT` or `UPDATE` only to a subscriber whose role can read the row; "`DELETE` events are the exception, because Realtime can't apply RLS to them". On a table with RLS, the `old` record of a `DELETE` holds only the primary key. A table must be in the `supabase_realtime` publication, or the subscription is refused. "Postgres Changes authorizes every event against each subscriber" (100 subscribers, 100 checks), on a single thread to keep the order. | [Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes) |
| Supabase offers two ways to follow database changes: **Broadcast**, "the recommended method for scalability and security", and Postgres Changes, "a simpler method … but does not scale as well". | [Subscribing to Database Changes](https://supabase.com/docs/guides/realtime/subscribing-to-database-changes) |
| **Broadcast from the database:** `realtime.send(payload, event, topic, is_private)` inserts a row into `realtime.messages`, which Realtime reads through logical replication and sends to connected clients. Database broadcasts are private by default; a private broadcast only reaches private channels. "All the messages sent using Broadcast from the Database are stored in `realtime.messages` table and will be deleted after 3 days" (daily partitions). | [Broadcast](https://supabase.com/docs/guides/realtime/broadcast) |
| *(Added 2026-12-21 from the project owner's review.)* **`realtime.send` doesn't create the daily partition:** "A client connecting over WebSocket creates those daily partitions. `realtime.send` does not." "With no partition for today, the insert fails and Postgres logs a `WarnSendingBroadcastMessage` warning", so the page advises connecting a client before broadcasting from the database. It doesn't say whether the failure reaches the caller as an error. | [Broadcast](https://supabase.com/docs/guides/realtime/broadcast) |
| **Broadcast delivery:** a message goes to the clients connected at that moment. **Replay** lets a client joining a **private** channel receive earlier messages, only those sent with Broadcast from the database, from a `since` time in milliseconds, at most **25** messages (`limit`). The Dart client supports it from version 2.10.0. *(Corrected 2026-12-23 after the project owner's review, read again on the same page: `limit` is "the number of messages to return, from 1 to 100. Defaults to 25." So 25 is the default and 100 the maximum. An earlier copy of the page gave 25 as the maximum. Decision 4 (A, no replay) doesn't change.)* | [Broadcast](https://supabase.com/docs/guides/realtime/broadcast) (Broadcast replay) |
| **Realtime Authorization:** Broadcast and Presence access is controlled by RLS policies on `realtime.messages`: `select` to receive, `insert` to send, with `realtime.topic()` returning the topic being joined and `extension` telling Broadcast from Presence. The client must open the channel with `private: true`. "To enforce private channels you need to disable the 'Allow public access' setting" in the Realtime settings. Postgres Changes use the tables' own RLS instead, on private and public channels. | [Realtime Authorization](https://supabase.com/docs/guides/realtime/authorization) |
| *(Added 2026-12-21 from the project owner's review.)* **RLS is already enabled on `realtime.messages`.** A migration must not run `alter table realtime.messages enable row level security`: our migration role doesn't own the table, so the statement fails with `42501 must be owner of table messages` and aborts the migration's transaction. | [Realtime Authorization](https://supabase.com/docs/guides/realtime/authorization) |
| **Authorization is cached:** "Client access policies are cached for the duration of the connection." They are evaluated again when a client connects and subscribes, and when it sends a new JWT (`access_token` message); without a new JWT the client is disconnected when the JWT expires. | [Realtime Authorization](https://supabase.com/docs/guides/realtime/authorization) (Updating RLS policies) |
| **Free plan limits:** 200 concurrent connections, **100 messages per second** (above it, connections may be disconnected with `tenant_events`; "an event is a WebSocket message delivered to, or sent from a client"), 100 channel joins per second, 100 channels per connection, 20 Presence messages per second, Broadcast payload 256 KB. | [Realtime Limits](https://supabase.com/docs/guides/realtime/limits) |
| **Free plan quota:** 2 million Realtime messages and 200 peak connections per month, no over-usage price listed for Free. A database change counts "one message per client that listens"; a Broadcast counts one sent plus one per receiving client. | [Realtime Pricing](https://supabase.com/docs/guides/realtime/pricing), [Manage Realtime Messages usage](https://supabase.com/docs/guides/platform/manage-your-usage/realtime-messages) |
| *(Added 2026-12-23.)* **Free plan egress:** 5 GB uncached per month for the whole organization, counting "data sent to the client when retrieving data stored in your database" (PostgREST reads) as well as Realtime pushes and Edge Function responses. | [Manage Egress usage](https://supabase.com/docs/guides/platform/manage-your-usage/egress) |
| **Presence** shares "a small piece of state" per connected client (online status, current page), synced through the server, with `sync`, `join` and `leave` events; not for high-frequency updates. | [Presence](https://supabase.com/docs/guides/realtime/presence) |
| **Connection and reconnection:** a heartbeat at least every 25 s keeps the socket open; an unexpected channel termination (`phx_error`) should trigger a rejoin with exponential backoff (the JS client uses 1, 2, 5, 10 s); a refused join carries an error code (an expired token: refresh and rejoin; rate limits: back off). With `ack` off (the default) failed client sends are dropped silently, and RLS denials are always silent. | [Realtime Protocol](https://supabase.com/docs/guides/realtime/protocol) |
| **The Flutter client follows the app lifecycle:** by default `supabase_flutter` disconnects the Realtime socket as soon as the app is paused (sent to the background) and, when the app is resumed, reconnects and rejoins every channel. `RealtimeLifecycleOptions(disconnectAfterPause: …)` keeps the socket through short pauses; `.manual()` leaves it to the operating system. Channel status is one of `subscribed`, `channelError`, `closed`, `timedOut`. The client passes each refreshed session token to Realtime (`setAuth` on `tokenRefreshed`). | [`supabase_flutter` 2.18.5](https://pub.dev/packages/supabase_flutter) (`lib/src/realtime_lifecycle_options.dart`, `lib/src/supabase.dart`); [`supabase` 2.16.6](https://pub.dev/packages/supabase) (`supabase_client.dart`); [`realtime_client` 2.13.2](https://pub.dev/packages/realtime_client) (`types.dart`) |
| Already checked in ADR 0006 §1.3 and used here: one `rpc()` call is one transaction; `security definer` functions set `search_path = ''`; the Data API reaches only exposed schemas. | ADR 0006 §1.3 |

**Inference, to verify by a test (ADR 0009 input):** because `realtime.send` is an `insert` that Realtime reads through logical replication, and logical replication only carries committed transactions, a message sent inside one of our SQL functions goes out **only if that transaction commits**, and after it commits. The documentation describes the mechanism but doesn't state this consequence in words. *(2026-12-24, [ADR 0009](0009-tests-and-ci.md) §1.3: confirmed on a local Supabase stack. Of a rolled-back and a committed send, only the committed one arrived.)*

*(2026-12-24, [ADR 0009](0009-tests-and-ci.md) §1.3:)* on the same local stack, `realtime.send` without a partition for today gave a **warning, not an error**: the function catches the failure itself. The decisions here don't change. The helper's own `exception` block (§6.1) stays, because the documentation doesn't promise this behaviour.

**Key consequence.** A Broadcast is delivered **at most once**, to whoever is connected at that moment, and the Flutter client disconnects whenever the app goes to the background. So whatever mechanism is chosen, **a push can never be the only way the app learns something**: the app must be able to rebuild its whole view from plain reads at any time (§5 of the requirements already says "the server state is authoritative and the app resyncs on reconnect"). The design below treats every push as a hint to read, never as the truth itself.

---

## 2. Options

Seven questions are open; §5 asks them. This section explains the two structural ones in more depth.

### 2.1 How the app learns about a change

What needs to reach open apps (§1.2): the participant list and done counter, the shared artist list, the session's state and banners (review, updates paused, out of sync, build notice, takeover request), the playlist after every committed job, job results, anchor changes for the host, and the session's end.

**A. Postgres Changes on the app-facing tables.** The app subscribes to `INSERT` and `UPDATE` on `pub.sessions`, `pub.session_participants`, `pub.pool_entries`, `pub.catalog_tracks`, `pub.votes`, `pub.session_tracks` and `pub.session_jobs`, filtered by `session_id`; each event carries the new row and is checked against the table's RLS policy for each subscriber.
- Pros: no SQL to write for the pushes; the push carries the data, so the app often needs no read; the existing `SELECT` policies decide who receives what.
- Cons: one push **per row**, so bulk writes multiply: a join inserts about 150 pool rows and their catalog rows, and every playlist read rewrites all session track rows (ADR 0005 §8.3); `DELETE` events skip RLS, so subscribing to them would send the primary keys of other sessions' deleted rows (`session_tracks` keys contain `session_id`) to every subscriber, and not subscribing to them leaves the end of a session and removed track rows unseen; seven tables to add to the publication; Supabase calls this the method that "does not scale as well". *Variant:* subscribe only to `UPDATE` on the one session row, used as a "something changed" signal. It needs a counter that every event bumps and still can't deliver the session's deletion (the row is gone when Realtime checks RLS), so it has B's work without B's end signal.

**B. Broadcast signals from our SQL functions (recommended).** Every SQL function that changes a session (one per event, ADR 0005 §8.1 item 6 and ADR 0006 §6.1) ends by calling one private helper, which sends **one** small private Broadcast on the session's topic through `realtime.send`: "these parts changed" plus a revision number (question 2, §6.4). The app reacts by reading those parts through the same `SELECT` policies it already uses.
- Pros: one push per event, however many rows changed; the session's end is just another signal, sent in the same transaction as the delete; all data still reaches the app through one read path, under RLS; sent only if the transaction commits (§1.3 inference), so a push never announces a change that was rolled back; Supabase's recommended method.
- Cons: a `realtime.messages` policy, private channels and the "Allow public access" switch to set up (§6.5); every write function must call the helper (a review and test rule, §6.6); an extra read after each push (a few small reads per event per phone).

**C. Plain reads only (polling).** While a session screen is visible, the app reads the session every few seconds.
- Pros: nothing new to set up; works through any network hiccup by construction.
- Cons: changes appear only at the next poll; reads all evening even when nothing changes (battery, requests); Supabase advises against polling loops; SR-FETCH-03 and the definition's feature list name Supabase Realtime, so C needs a requirements change.

**Presence** isn't proposed for any of these. Nothing decided needs to know whose app is open: FR-HOST-03 deliberately treats "the host's phone is locked, off or offline, or the app is closed" as one case because the server can't tell. A "who's online" indicator would be a new feature, not something a requirement asks for.

### 2.2 What a push carries

- **A signal** ("event notification"): which parts of the session changed and a revision number; the app reads the parts. Nothing personal and no Spotify Content in the push.
- **The data** ("event-carried state"): the changed rows themselves (Postgres Changes does this; Broadcast can too).
- **A bare "changed"**: no parts; the app reads everything.

Question 2 compares them. The deciding facts are in §1.3: authorization is cached for the whole connection, and database broadcasts are stored in `realtime.messages` for 3 days.

### 2.3 Recovery: lost connection and background

A phone loses pushes in three situations: the app is in the background (the Flutter client closes the socket on pause, §1.3), the network drops, or a single message is lost while connected (Broadcast is at most once; for example while the client rejoins after an error). Question 4 covers the first two (the app knows it was disconnected), question 5 the third (it doesn't).

### 2.4 Example used in the questions

The session of ADR 0006 §2.3: **Dana (host), Avi, Noa and Lior**, 60 minutes, 30 tracks, about 150 pool tracks per participant. The evening is Friday 18 December 2026; times are the participants' local times.

---

## 3. Recommendation

1. **Broadcast signals from our SQL functions** (§2.1 B); no Postgres Changes and no Presence.
2. **A push carries a signal only:** the parts that changed and the session's revision number, never data.
3. **One private topic per session**, `session:<session id>`, which only active participants may receive (`realtime.messages` `SELECT` policy through `private.my_session_id()`); nobody may send from the app; "Allow public access" off.
4. **After every (re)connection, the app reads the whole session;** no Broadcast replay; the Flutter client's default lifecycle (disconnect on pause, rejoin on resume) is kept.
5. **Missed pushes are caught by the revision number** (a gap means "read everything") **and by a light check every 30 s** while a session screen is visible, which reads only the revision.
6. **No push of the app-wide flag** (ADR 0004's "on the next call" stays as it is).
7. **The session's end is pushed to everyone connected** as an `ended` signal, sent in the same transaction as the delete; an app that missed it finds the session gone at its next read (the host also has the outcome row, ADR 0006 §8.1 item 8).

---

## 4. What changes with each option

### 4.1 As recommended

- **In this PR:** only this ADR. Nothing else changes before the decisions.
- **After the decisions, in this PR:**
  - `requirements.md`: SR-FETCH-03 (how "updates live" works, one line), SR-SPOT-02 (the "the realtime ADR may add a push later" note closed: no push), §5 "Network loss on a participant's phone" (the resync rule: full read after every reconnection, revision check), FR-HOST-03 (the countdown is computed on each phone from the request time, §5 derived point), NFR-PERF-01 (the latency to measure: from a commit to the other phones' updated screens).
  - `project-definition.md` §9 (retention table: `realtime.messages` keeps the signals, which hold a session ID, part names and numbers only, for about 3 days), §13 (Realtime channels resolved; a setup step on the "Work breakdown" row: turn off "Allow public access" in the Realtime settings before the first channel exists).
  - `architecture-principles.md` §5 (Observer: "Use", mechanism decided), §7 item 5 (resolved), §6 checklist (one line: does every new SQL write function lock the session row first and call the signal helper exactly once, last?).
  - ADR 0006 §6.4: a dated note adding `pub.sessions.rev` (question 5) and pointing to this ADR's policy on `realtime.messages`.
- No code, no migration. The migration (the `rev` column, the helper, the policy) is written in the implementation stage and needs the project owner's approval as a schema change (project rules).

### 4.2 With the other options

- **Question 1 A:** seven tables added to the `supabase_realtime` publication; no helper; `DELETE` handled by "row gone" plus the outcome row; the message budget of §6.7 changes by two orders of magnitude, and bulk writes have to be checked against the 100-messages-per-second limit. **C:** no Realtime at all; SR-FETCH-03 and the definition's feature list change; question 5's check becomes the only mechanism, at a shorter interval.
- **Question 2 B:** the helper builds payloads per event, and the retention table (definition §9) must list session data in `realtime.messages` for 3 days, which conflicts with SR-DATA-01 for Spotify data (question 2). **C:** the helper sends no parts; every phone reads all parts after every push.
- **Question 3 B:** a second topic `user:<user id>` and a second policy branch. **C:** "Allow public access" stays on, no policy, the topic is the session ID alone.
- **Question 4 B:** the app stores the time of the last signal it received and asks for replay on rejoin, with a full read when 25 messages come back. **C:** `RealtimeLifecycleOptions.manual()` in the composition root.
- **Question 5 B:** no timer. **C:** no `rev` column; the timer reads everything.
- **Question 6 B:** a third topic `app:status`, a policy branch for every signed-in user, and a send in the SQL function that sets the flag; SR-SPOT-02 changes.
- **Question 7 B:** `pub.session_outcomes` gets a row for every member at session end (not only the host), and stage 4 gets a screen for it. **C:** no `ended` signal.

---

## 5. Questions for the project owner

Each question first checks the ADRs' §8, the requirements and the definition's decision log (CLAUDE.md rule 10) and says why they don't settle it.

1. **How the app learns about a change (§2.1).**
   - **The problem.** SR-FETCH-03 and the definition say "Supabase Realtime", but not which of its features, and the requirements list a dozen things that must appear on other phones without anyone asking (§1.2). ADR 0006 §9 handed over the facts that decide it (RLS doesn't cover `DELETE` events; `private` tables can't be subscribed to), not a choice. Nothing decided picks between Postgres Changes, Broadcast and reads.
   - **A. Postgres Changes on the app-facing tables.** Pros: no SQL for pushes; the push carries the row; existing policies decide who receives it. Cons: one push per row; `DELETE` events bypass RLS (other sessions' keys would leak) or must be ignored (the end and removed rows go unseen); seven tables in the publication; scales worse.
   - **B. Broadcast signals from our SQL functions (recommended).** Pros: one push per event; the end is just another signal; data still only through RLS reads; sent only on commit. Cons: a `realtime.messages` policy and settings to set up; every write function must call the helper; a read after each push.
   - **C. Plain reads every few seconds.** Pros: nothing new. Cons: delay up to the interval; reads all evening; against Supabase's advice; SR-FETCH-03 and the definition change.
   - **Example.** At 21:02:05 Lior joins. His pool fetch inserts about 150 `pool_entries` rows and about 120 new `catalog_tracks` rows in one transaction. With A, that is about 270 pushes to each of the 4 phones, about 1,080 messages within a second, which is over the Free plan's **100 messages per second** for the whole project, so Realtime may disconnect everyone (`tenant_events`, §1.3); then at about 21:10 a recalculation rewrites the 30 `session_tracks` rows and sends another 120 or more. With B, one signal (`rev` 18, parts `participants` and `pool`) costs 5 messages (1 sent, 4 received) and each phone makes 2 small reads (participants and the shared artist list). With C at a 3-second interval, Lior's artists appear after 0–3 s, and 4 phones make about 4 reads per second all evening, including the 40 minutes when nothing changes.
   - **Recommendation: B.** It is the only option that stays within the Free plan's message rate during a join, and it keeps one read path for data.
   - **The question:** A, B or C?

2. **What a push carries (§2.2).**
   - **The problem.** NFR-SEC-03 says a user only sees what is needed for a session they are part of, and SR-DATA-01 deletes session data at session end. Two Realtime facts (§1.3) that no earlier decision considered make the payload matter: authorization is **cached for the whole connection** (a participant who leaves keeps receiving the session's pushes until their app reconnects or sends a new token), and database broadcasts are **kept in `realtime.messages` for 3 days**. *What is new (rule 10):* neither fact was known when ADR 0006 decided that the app reads only through RLS.
   - **A. A signal: the parts that changed plus a revision number (recommended).** For example `{"rev": 27, "parts": ["tracks", "jobs"], "job": "<job id>"}` (§6.4). Pros: nothing personal and no Spotify Content ever leaves the database through Realtime, so the cache and the 3-day retention don't matter; all data comes through RLS, so a leaver's stale authorization shows them nothing; the app reads only what changed. Cons: one or two reads after each push.
   - **B. The data itself** (for example the new track list with titles after a recalculation). Pros: no read after a push. Cons: track titles and artist names (Spotify Content) and participants' names stay in `realtime.messages` for up to 3 days after the session ended, against SR-DATA-01 and the retention table; a participant who left still receives them until reconnecting; a second path for data next to the RLS reads, so two shapes to keep in step.
   - **C. A bare "changed".** Pros: the simplest payload. Cons: every phone reads every part (session, participants, artists, votes, tracks, jobs) after every push, about 6 reads instead of 1–2.
   - **Example.** At 21:08:00 Avi leaves. At 21:10:41 a recalculation triggered by Noa's "Done voting" commits a new upcoming part. Avi's app is still open and its connection's authorization is cached. With A, Avi's app receives `{"rev": 27, "parts": ["tracks", "jobs"]}`, reads the tracks, and RLS returns nothing, because `private.my_session_id()` no longer returns this session for him. With B, Avi's app would receive the new playlist's titles though he left, and the same titles would stay in `realtime.messages` until about Monday, after the session row was deleted on Friday. With C, Dana, Noa and Lior would each read all 6 parts to pick up a change to one.
   - **Recommendation: A.**
   - **The question:** A, B or C?

3. **Channel names and who may receive them.**
   - **The problem.** ADR 0006 §6.8 lists everything `authenticated` may reach; Realtime Authorization adds a new place (`realtime.messages`) and a project setting ("Allow public access"), which the grant plan doesn't mention. Nothing decided says how topics are named or who may join them.
   - **A. One private topic per session, `session:<session id>` (recommended).** A `SELECT` policy on `realtime.messages` lets a signed-in user receive Broadcasts only on the topic of the session `private.my_session_id()` returns for them; no `INSERT` policy, so no app can send; "Allow public access" turned off (§6.5). Pros: the same rule as every session table ("mine"), reusing the one function `authenticated` already may execute, so no new grant; a leaver loses the topic at the next reconnection or token refresh; one channel per phone. Cons: a policy in a Supabase-managed schema; a project setting to remember.
   - **B. A session topic plus a per-user topic `user:<user id>`** (for messages to one person, such as the host's outcome or "you were removed"). Pros: room for personal messages later. Cons: nothing decided needs it: the host's outcome is read from `pub.session_outcomes` (ADR 0006 §8.1 item 8) and every per-person fact is a read away; a second channel and policy branch (YAGNI).
   - **C. A public topic named by the session ID, no policy.** Pros: no policy, no setting. Cons: anyone who learns a session ID can listen for as long as they like, including a participant long after leaving; "Allow public access" stays on for every topic in the project.
   - **Example.** The §2.4 session's topic is `session:3f2a…` (the session's UUID). Lior's app opens it with `private: true` right after his join returns at 21:02:05; the policy allows it because his participant row is active. Avi leaves at 21:08:00; the next time his app reconnects (for example after the phone was locked), the join is refused and his app stops listening. With C, Avi's app could keep listening until the session ends, and so could anyone he gave the ID to.
   - **Recommendation: A.**
   - **The question:** A, B or C?

4. **Recovery after a lost connection or the background.**
   - **The problem.** §5 of the requirements says "the app resyncs on reconnect" but not how. The Flutter client disconnects the socket every time the app is paused and rejoins when it is resumed (§1.3), and the host leaves the app often, to use the Spotify app. Pushes sent meanwhile are lost unless replayed. Nothing decided says what the app does on return.
   - **A. After every (re)subscription, read the whole session (recommended).** The app opens the channel, waits for `subscribed`, then reads every part (session, participants, artists, own votes and languages, tracks, jobs) and takes the revision from the session row. The same happens after `channelError`, `closed` or `timedOut` once the client has rejoined. Keep the client's default lifecycle. Pros: one rule for every case (first open, resume, network back, Realtime restart); nothing to store between connections; subscribing before reading means no change can fall in the gap. Cons: about 6 reads at each return to the app, also after a 10-second trip to Spotify.
   - **B. Broadcast replay.** The app remembers when it last received a signal and asks for replay on rejoin (`since`, at most 25 messages), reading only the parts named; a full read if 25 come back. Pros: fewer reads after a short absence. Cons: replay returns at most 25 messages *(corrected 2026-12-23: 25 is the default, the maximum is 100, §1.3)*, so the full read is needed anyway; two code paths; the replayed signals and the app's own state must be merged in the right order; replay depends on Realtime's 3-day storage.
   - **C. Keep the socket open in the background** (`RealtimeLifecycleOptions.manual()`). Pros: no rejoin after short trips. Cons: Android can still freeze or kill the app, so A's full read is still needed; the app holds a socket and handles pushes while nobody looks (battery); doesn't change what happens after a real disconnect.
   - **Example.** At 21:20:00 Dana switches to the Spotify app to turn the volume down and comes back at 21:20:40. Meanwhile, at 21:20:15, Lior taps "Done voting" and at 21:20:27 the recalculation commits. With A, Dana's app rejoins at 21:20:40, gets `subscribed` about half a second later, reads the session, and shows the new upcoming tracks and the anchor (unchanged, since a recalculation doesn't move it). With B, it asks for signals since 21:20:00, gets 4 (participants, job queued, running, done), and reads participants, tracks and jobs. With C, the socket may have stayed open and the 4 signals arrived in the background, but if Android had frozen the app they were lost and A's read is needed anyway.
   - **Recommendation: A.**
   - **The question:** A, B or C?

5. **What the app does when a push is missed while it is connected.**
   - **The problem.** Broadcast is at most once (§1.3): a signal can be lost without the app ever seeing a disconnect, for example when it arrives while the client is rejoining after a channel error. The requirements say the server is authoritative but not how the app notices that it is behind. One case where it matters: the host has 60 seconds to answer a takeover request (FR-HOST-03); if the signal is lost and nothing else happens, the role moves without the host ever seeing the request. *What is new (rule 10):* ADR 0006 named `plan_version` as a change signal, but it increases only with committed jobs, not with joins, votes, takeover requests or banners, so it can't show a gap in all signals. Recommendation A adds one column, `pub.sessions.rev`.
   - **A. A revision number in every signal, plus a light check every 30 s (recommended).** The signal helper increases `pub.sessions.rev` and puts the new value in the push, in the same transaction (§6.4). The app keeps the last revision it has read; a signal with the next revision means "read the parts named"; a signal whose revision is **less than or equal to** the one already read is ignored (it arrived late, after a full read already included it); only a revision **greater than the next one** means "read everything". While a session screen is visible, the app reads only `rev` every **30 s** (a named constant, `RESYNC_CHECK_SECONDS`); a different value means "read everything", and no session means "ended or no longer a member". Pros: a gap is noticed at the next signal, and at the latest after 30 s even if no other signal comes; if Realtime is down altogether, the app still updates every 30 s; the check reads one number. Cons: one more column, written by every event (the session row is already written by most of them, for `last_activity_at`); a small read every 30 s per open phone.
   - **B. The revision number only, no timer.** Pros: no periodic read. Cons: a lost last signal stays unnoticed until something else happens; the takeover example below fails.
   - **C. A full read every 30 s, no revision number.** Pros: no new column. Cons: about 6 reads per phone every 30 s all evening; a gap is still noticed only at the next full read.
   - **Example.** At 21:30:00 Avi taps "Take over as host" (case 2). The signal (`rev` 41, part `session`) is lost on Dana's phone, which was rejoining after a brief network change. With A, Dana's app reads `rev` at its next check, at the latest at 21:30:30, sees 41 instead of 40, reads the session and shows "Avi wants to take over as host. Keep / Hand over" with about 30 s of the countdown left. With B, if nothing else happens, the countdown ends at 21:31:00 and the role moves to Avi without Dana ever seeing the request. With C, Dana also sees it by 21:30:30, but all 4 phones read 6 parts every 30 s all evening.
   - **Recommendation: A.**
   - **The question:** A, B or C?

6. **A push of the app-wide flag.**
   - **The problem.** ADR 0004 §8 item 5 decided that users learn about the app-wide flag (SR-SPOT-02) on their next call, and that this ADR may add a push. The flag table is private, so a push would need a public signal readable by every signed-in user. This question doesn't re-open the decided behaviour; it only asks whether to add the optional push.
   - **A. No push (recommended).** Pros: nothing to build; a host whose job fails because of the flag already learns it from the job's result through the normal session signal; participants learn it on their next call, as decided. Cons: a participant who isn't calling the server (just looking at the playlist) doesn't see the message.
   - **B. Push on an `app:status` topic.** The SQL function that sets the flag sends `{"reason": "...", "until": ...}` to a topic every signed-in user may receive; each app shows the message until `until` (no second push needed at expiry, since the time is in the payload). Pros: everyone sees it within seconds. Cons: a third topic and a policy branch for every signed-in user; apps outside a session would need a channel open too; SR-SPOT-02 changes; little effect on what anyone can do, since nothing works during the flag anyway.
   - **Example.** At 21:40:12 the owner's Premium has lapsed; a recalculation gets a 403, SR-SPOT-01 runs and the flag is set until 21:45:12. With A, the job ends as failed; Dana's app reads the job after its signal and shows the "app unavailable" message; Avi, Noa and Lior see it when they next tap something. With B, all four see it at about 21:40:13.
   - **Recommendation: A.**
   - **The question:** A or B?

7. **What participants other than the host learn when the session ends.**
   - **The problem.** FR-END-02 and SR-LIFE-02 say what the host sees; ADR 0006 decided the host's outcome row. No requirement says what the other participants see when the host ends the session, the lone host leaves or the 12-hour cleanup ends it. With the session row deleted, their apps find nothing at their next read and can't tell why. *What is new (rule 10):* ADR 0006 question 8 was about the host's message after `StillWorking`; the other participants' view of the end wasn't asked.
   - **A. An `ended` signal on the session topic, sent in the same transaction as the delete, plus "no session" as the fallback (recommended).** Connected apps show that the session has ended (wording stage 4) and go to the start screen; an app that missed it finds no session at its next read and simply shows the start screen. Pros: nothing stored; reaches everyone who is connected, which is the usual case when the host taps End in the room; the host also reads their outcome row (ADR 0006). Cons: an app that was closed at the end learns only that there is no session, not why (a saved playlist still appears in "My playlists", D24).
   - **B. An outcome row for every member.** `record_ended` writes a `pub.session_outcomes` row for each participant with a user ID (not only the host), and each app shows it once. Pros: everyone learns about the end, even with the app closed. Cons: more rows and a stage 4 screen for everyone; a new use of a table decided for one purpose; tells people something they mostly already know (they were in the room).
   - **C. No signal; the session just disappears.** Pros: nothing to build. Cons: connected apps keep showing the old session until their next read (at most 30 s with question 5 A), then it vanishes with no explanation.
   - **Example.** At 22:05:00 Dana taps End; the End job commits at 22:05:08 and the playlist "Friday night" is saved. Avi's and Noa's apps are open: with A they show "The session has ended" at about 22:05:09, and "Friday night" is in their "My playlists". Lior's phone has been locked since 21:50: when he opens the app at 22:30 it finds no session and shows the start screen; "Friday night" is in his "My playlists" too. With B, Lior's app would also show "The session ended at 22:05" once. With C, Avi's and Noa's apps would show the old session until up to 22:05:38.
   - **Recommendation: A.**
   - **The question:** A, B or C?

**Points I derived myself, for your review (one line each):**

- No table of ours is added to the `supabase_realtime` publication, so Postgres Changes can't be used on our tables even by mistake (a subscription to an unpublished table is refused, §1.3), and the `DELETE` gap of ADR 0006 §9 can't leak anything.
- Signals are sent from the SQL functions, never from Edge Function code (`httpSend`): a send after the commit could be lost if the function stops, and a send before it could announce a change that then rolls back.
- One helper, `private.signal_session(session, parts, job)`, increases `rev` and calls `realtime.send` once, as the last statement of each write function, so the revision and the push can't diverge; `EXECUTE` to `service_role` only, like every function (ADR 0006 §6.8).
- *(Added 2026-12-21 from the project owner's review.)* **A failed signal never undoes the write.** `realtime.send` fails when today's partition doesn't exist yet (§1.3), and the signal is the last statement of every write function, so an error there would roll back the whole write. Example: at 04:00 the 12-hour cleanup ends a forgotten session; nobody has connected to Realtime that day, so the insert into `realtime.messages` fails, and without this rule the end would be undone and retried every hour. So the helper increases `rev` first and then calls `realtime.send` inside its own `begin … exception when others` block, which only logs a warning (no session data in the log); the write commits, and because `rev` was increased, the apps' 30-second check (question 5) catches the lost signal. `record_ended`'s `ended` signal is wrapped the same way. Checked at the first real setup and by an ADR 0009 test: a write on a day with no connected client still commits.
- *(Added 2026-12-21 from the project owner's review.)* **Lock order: the session row first.** Every write function now updates the session row (`rev`), so two functions that lock the same rows in different orders could deadlock (for example a join locking a participant row and then the session row, while a job commit locks the session row and then participant rows). Rule: each write function locks the session row **at its start** (by updating `last_activity_at` where D13 counts the event as activity, otherwise with `select … for update`), before any other row of that session; the helper's `rev` update at the end then reuses the lock it already holds. A review rule (§6.6).
- `record_ended` sends the `ended` signal (no parts, no revision) before it deletes the session, in the same transaction.
- Every job status change (queued, running, done, failed, cancelled) is signalled with part `jobs` and the job's ID; a commit that changed the plan or the anchor adds `tracks` and `session`.
- The host's 25-second wait (ADR 0005) is unchanged; a signal for the host's own job that arrives during the wait changes nothing, and after `StillWorking` the app shows the result when that job's `done` or `failed` signal arrives, or when its next full read finds the job finished.
- The takeover countdown isn't pushed: each phone computes it from `takeover_requested_at` plus 60 s, using the server-time correction of ADR 0002 §8 item 3; the moment the role actually moves is the time-based trigger of ADR 0008, whose SQL function signals like any other.
- The clock isn't pushed (ADR 0002): an anchor change arrives as part `session`, and the host's app reads the anchor and the track durations again.
- The app subscribes only while the user is in a session (from the moment join or create returns) and unsubscribes when they leave or the session ends; "My playlists", the profile and the outcome row are read when their screens open, never pushed.
- The Flutter client's default lifecycle is kept (disconnect at once on pause, rejoin on resume; no grace period): question 4 A's full read makes a short trip to Spotify cost a few reads, which is simpler than tuning a grace period.
- The library's own rejoin with backoff is used after `channelError` and `timedOut`; the app adds no reconnect loop of its own (in line with "the app adds no automatic retries", requirements §11, which is about Spotify calls but fits here too); while not subscribed, question 5's check keeps the screen at most 30 s behind.
- A participant who leaves may keep receiving signals until their connection re-authorizes (reconnect or token refresh); with question 2 A those signals carry nothing they can read.
- Signal payloads hold only the revision number, part names and a job ID: no names, no user IDs, no Spotify Content (CLAUDE.md rules 1 and 2), so the 3-day storage in `realtime.messages` holds nothing personal beyond a session ID; that retention goes into the definition's §9 table.
- The Free plan's limits are far away with B: one phone is one connection with one channel, at most 6 phones per session (NFR-SCALE-01), and about 300 messages per session evening (§6.7).
- Whether `service_role` may execute `realtime.send` by default is checked at the first real setup; if a grant is missing, it goes to `service_role` only, never to `authenticated`. *(2026-12-21: whether RLS is already enabled on `realtime.messages` is no longer a check; the documentation answers it, §1.3 and §6.5.)*
- The joined topic is checked again after a host transfer only through `my_session_id()`, which doesn't depend on the host role, so a transfer needs no new subscription.
- The latency to measure for NFR-PERF-01 is "commit to updated screen on another phone"; no target is set now.

---

## 6. Interfaces, signals and policies assumed

Shown for the options as decided (§8). Working names; ADR 0008 and `docs/design.md` decide where the code lives.

### 6.1 Server (SQL and Edge Functions)

- **`private.signal_session(p_session uuid, p_parts text[], p_job uuid default null) returns bigint`**: `update pub.sessions set rev = rev + 1 where id = p_session returning rev` (reusing the session-row lock the write function took at its start, §5 derived points), then `realtime.send(jsonb_build_object('rev', rev, 'parts', p_parts, 'job', p_job), 'changed', 'session:' || p_session, true)` inside its own `begin … exception when others then raise warning …; end` block, so a failed send (for example no partition for today, §1.3) is logged and never rolls back the write. Called once, last, by every SQL write function of ADR 0006 §6.1 that changes a session.
- **`private.signal_session_ended(p_session uuid)`**: `realtime.send('{}'::jsonb, 'ended', 'session:' || p_session, true)` in the same kind of exception block. Called by `record_ended` before the delete.
- **Every write function** locks the session row first (`last_activity_at` update or `select … for update`), before touching any other row of that session.
- Both `security invoker`, `search_path = ''`, `EXECUTE` revoked from `public`, `anon` and `authenticated` and granted to `service_role` (ADR 0006 §6.8 step 3).
- The Edge Functions don't change: `SessionEvents`, `SessionJobs`, `SessionWrites` and the others call the same SQL functions, which now also signal. No Edge Function talks to Realtime.

### 6.2 App (Flutter, Dart)

```
enum SessionPart { session, participants, pool, votes, tracks, jobs }

sealed class SessionSignal {}
final class Subscribed extends SessionSignal {}         // (re)joined: read everything
final class Changed extends SessionSignal {             // a push
  Changed(this.rev, this.parts, this.job);
  final int rev; final Set<SessionPart> parts; final JobId? job;
}
final class Ended extends SessionSignal {}
final class Interrupted extends SessionSignal {}        // channelError, closed, timedOut

abstract interface class SessionSignals {               // Observer: the subject
  Stream<SessionSignal> watch(SessionId id);
}
```

- **`SupabaseSessionSignals`** (Adapter): wraps the Realtime channel (`private: true`, event names `changed` and `ended`) and maps the channel status to `Subscribed` / `Interrupted`. Nothing from `supabase_flutter` leaks past it.
- **`SessionSync`** (app service, one per open session): listens to `SessionSignals`, uses `SessionReader` (ADR 0006 §6.2) to read the parts, keeps the last revision, runs the 15-second check (`RESYNC_CHECK_SECONDS = 15`, §8.1 item 5) with an injected ticker, and exposes `Stream<SessionSnapshot>` to the view models. Rules: `Subscribed`, or a check that finds a different revision → read everything; `Changed` with revision = last read + 1 → read the parts named; `Changed` with revision ≤ last read → ignore (it arrived late, after a full read); `Changed` with revision > last read + 1 → read everything (a signal was missed); `Ended` → "the session has ended" (the host also reads `pub.session_outcomes`); no session found, and the user didn't leave by their own tap → call `spotify-status` (ADR 0004): Spotify disconnected → "your Spotify connection ended, reconnect and rejoin", otherwise → "the session has ended" (§8.1 item 7). While a full read runs, the snapshot it replaces stays on screen (§8.1 item 4). A full read reads our database only, never Spotify.
- **`FakeSessionSignals`** in test code: emits every variant, including gaps, `Interrupted` and `Ended`, so `SessionSync` is tested without Supabase (principles §3.2).

### 6.3 Patterns

- **Observer** (principles §5): `SessionSignals` is the subject; `SessionSync` and, through it, the view models are observers. Status moves from "candidate" to "use".
- **Event notification, then pull** (as opposed to event-carried state transfer): the push says *what* changed, the read says *how it is now*.
- **Adapter** around the Realtime channel; **Abstract Server** for `SessionSignals` with real and fake implementations.

### 6.4 The signals

Topic `session:<session id>`, private. Two events:

| Event | Payload | Sent by |
|---|---|---|
| `changed` | `{"rev": <int>, "parts": [<part>…], "job": <job id or null>}` | `private.signal_session`, last statement of each write function |
| `ended` | `{}` | `record_ended`, before deleting the session |

| What happened (SQL function, ADR 0005/0006) | Parts |
|---|---|
| Join (with the pool fetch, SR-FETCH-01) | `participants`, `pool` |
| Leave, Disconnect, Delete account, definitive token failure of a participant | `participants`, plus `pool` if the pool was deleted |
| "Done voting" | `participants`, `votes`, plus `jobs` if a first build or recalculation was queued |
| A job queued, started, finished, failed or cancelled | `jobs` (with the job ID), plus `tracks` and `session` when the commit changed the plan, the anchor or the state |
| Save toggle or name (FR-SES-08) | `session` |
| Takeover request, answer, cooldown (FR-HOST-03/04) | `session`, `participants` |
| Updates paused, out of sync, repair timing, build notice, state change | `session` |
| Session end | event `ended` |

Not signalled: profile changes (participants keep a copy of the name, ADR 0006), "My playlists" changes, the outcome row (read when the app finds its session gone), the app-wide flag (question 6).

### 6.5 Policy and setup

```sql
-- Realtime Authorization: members receive their own session's signals.
-- No INSERT, UPDATE or DELETE policy on realtime.messages for anyone:
-- the app can't send.
create policy "session members receive session signals"
on realtime.messages
for select
to authenticated
using (
  realtime.messages.extension = 'broadcast'
  and (select realtime.topic()) = 'session:' || (select private.my_session_id())::text
);
```

- **No `alter table realtime.messages enable row level security` in any migration:** RLS is already enabled there, and the statement fails with `42501 must be owner of table messages`, aborting the migration (§1.3). Our migrations only create the policy above.
- `private.my_session_id()` is already executable by `authenticated` with `USAGE` on `private` (ADR 0006 §6.8 step 5), so the policy needs **no new grant**. For a user in no session it returns `null`, the comparison is `null`, and the join is refused.
- **Dashboard, once:** turn off "Allow public access" in the Realtime settings, so no public channel can be opened in the project (a roadmap setup step next to ADR 0006's "Automatically expose new tables" step).
- **Publication:** no table of ours is added to `supabase_realtime`.
- **Automated checks (ADR 0009, §8.1 item 3):** joining a public channel is refused (so a Dashboard change of "Allow public access" is caught); an active participant can join their session's topic, and a user who isn't in the session or has left is refused (which also catches a change on Supabase's side to `realtime.messages`, which we don't own).
- **First real setup, checked once:** whether `service_role` may execute `realtime.send` (grant it to `service_role` only if not); that a write on a day with no connected client still commits (the exception block of §6.1).
- **New column** (question 5 A, decided): `pub.sessions.rev bigint not null default 0`, readable under the existing "mine" policy.
- `anon` gets nothing; `authenticated` gets one `SELECT` policy and no write policy; the grant plan of ADR 0006 §6.8 is otherwise unchanged.

### 6.6 Rules for code review

- Every SQL write function that changes a session calls `private.signal_session` exactly once, as its last statement (a checklist line, §4.1, and a test per function, §9).
- Every such function locks the session row before any other row of that session (lock order, §5).
- `realtime.send` is called only inside the helpers' exception blocks, so a failed send never rolls back a write.
- No migration alters `realtime.messages` itself; only the `SELECT` policy of §6.5.
- No Edge Function and no app code sends Broadcasts.
- No payload contains anything but the revision, part names and a job ID.

### 6.7 Message budget (Free plan: 2 million per month, 100 per second)

For the §2.4 session, roughly: 4 joins, 8 "Done voting" taps, about 12 jobs (first build, Start playing, about 8 recalculations, an Extend, a transfer) with 3 status changes each, 2 takeover events, a few banners, and the end: about **60 signals**. Each costs 1 sent plus 4 received, so about **300 messages per session**; the monthly quota covers several thousand such evenings. Peak rate: one signal per event, a handful per second at most. With option A of question 1, a single join is about 1,080 messages within a second.

### 6.8 Data budget (Free plan: 5 GB egress per month) *(added 2026-12-23, §8.1 item 4)*

The project owner's estimate was about 100 KB per full read, mostly the catalog of about 500 tracks. Checked against the columns of ADR 0006 §6.4, as JSON from PostgREST (column names repeat in every row):

| What a full read returns (§2.4 session) | Rows | About |
|---|---|---|
| The shared artist list, if read as `artist_uri` and `artist_name` from `catalog_tracks` without de-duplication | ~500 | 45 KB (25 KB if a view returns each artist once, about 250 artists) |
| The user's own pool with title and artist name, for the language buckets (FR-LANG-04) | ~150 | 18 KB |
| Session tracks with their catalog rows (title, artist, duration, cover URL; about 320 bytes each) | 30 (60 after an Extend) | 10 KB (20 KB) |
| The session's jobs | ~12 | 4 KB |
| Session row, participants, own votes and languages | ~15 | 3 KB |
| HTTP headers, about 0.7 KB per request | 6 requests | 4 KB |
| **Total** | | **about 85 KB, at most about 95 KB** |

So the whole catalog isn't read (Track sources reads its pool rows when it opens), but the estimate holds: about 0.1 MB. With about 50 returns per phone per evening and 6 phones, that is about **25–30 MB per session**. The 15-second check adds about **3 MB** in the worst case (6 phones with the session screen open for 3 hours: 4,320 small requests of about 0.7 KB, mostly headers), and the reads after each signal about 1 MB (about 60 signals, 5 phones, 1–2 small reads). **Total about 30–35 MB per session, so the 5 GB covers roughly 150 sessions a month**, far more than the owner plus 5 friends will hold. Responses may be smaller if they are compressed in transit; that isn't relied on.

**Fallback if it ever matters** (the project owner's): after a return, read only what the current screen needs, and the rest when its screen opens.

---

## 7. Diagrams

### 7.1 "Done voting" leads to a new playlist on every phone

```mermaid
sequenceDiagram
    participant N as Noa's app
    participant EF as Edge Functions
    participant DB as SQL functions
    participant RT as Realtime
    participant D as Dana's app
    N->>EF: Done voting
    EF->>DB: submit votes (one transaction)
    DB->>DB: replace votes, queue recalculation, rev 26
    DB-->>RT: changed rev 26 (participants, votes, jobs)
    EF-->>N: Done (returns at once)
    RT-->>D: changed rev 26
    D->>DB: read participants and jobs (RLS)
    Note over EF,DB: the runner runs the recalculation job
    EF->>DB: commit plan, job done, rev 27
    DB-->>RT: changed rev 27 (jobs, tracks, session)
    RT-->>D: changed rev 27
    RT-->>N: changed rev 27
    D->>DB: read tracks and session (RLS)
    N->>DB: read tracks and session (RLS)
```

### 7.2 Back from the background

```mermaid
sequenceDiagram
    participant D as Dana's app
    participant RT as Realtime
    participant DB as Database (RLS reads)
    Note over D: 21:20:00 app paused, socket closed
    Note over DB: 21:20:27 recalculation committed, signals lost for Dana
    Note over D: 21:20:40 app resumed
    D->>RT: reconnect, rejoin session topic (private)
    RT->>DB: policy check with my_session_id
    RT-->>D: subscribed
    D->>DB: read everything (session with rev, participants, artists, tracks, jobs)
    DB-->>D: current state, rev 27
```

### 7.3 A lost signal caught by the check

```mermaid
sequenceDiagram
    participant A as Avi's app
    participant DB as Database
    participant RT as Realtime
    participant D as Dana's app
    A->>DB: Take over as host (through an Edge Function)
    DB->>DB: takeover request, rev 41
    DB-->>RT: changed rev 41 (session, participants)
    RT--xD: lost while rejoining
    Note over D: at most 15 s later
    D->>DB: read rev
    DB-->>D: 41, Dana has 40
    D->>DB: read everything
    Note over D: shows Keep / Hand over with the remaining countdown
```

### 7.4 Who can receive what

```mermaid
flowchart LR
    SQL["SQL write functions<br/>(service_role)"] -- "signal_session<br/>realtime.send, private" --> MSG[("realtime.messages<br/>kept about 3 days")]
    MSG --> RT["Realtime"]
    RT -- "topic session:id<br/>if SELECT policy passes" --> APP["Member's app<br/>(authenticated)"]
    POL["policy: topic = session: + my_session_id()<br/>no INSERT policy"] -. "checked on join<br/>and on new JWT" .-> RT
    APP -- "reads parts through<br/>SELECT policies (ADR 0006)" --> TABLES[("pub tables")]
    APP -. "cannot send" .-x RT
```

---

## 8. Decision

*Decided by the project owner on 2026-12-23 (CLAUDE.md rule 9). §2–§5 are kept as they were proposed, so the reasoning stays visible; where a decision differs from the recommendation, this section wins.*

### 8.1 Decisions

1. **How the app learns about a change: B.** Broadcast signals from our SQL functions (§2.1 B). No Postgres Changes, no Presence.
2. **What a push carries: A.** A signal only (the changed parts, `rev`, a job ID), never data.
3. **Channels: A.** One private topic per session, `session:<session id>`, receive-only through the `SELECT` policy on `realtime.messages` (§6.5); "Allow public access" off. **Addition:** because "Allow public access" is a manual Dashboard setting outside the repository, two automated tests are ADR 0009 inputs: (a) joining a public channel is refused; (b) an active participant can join their session's topic, and a user who isn't in the session, or has left, is refused. (b) also catches a change on Supabase's side to `realtime.messages`, which we don't own.
4. **Recovery: A.** A full read after every (re)subscription. **Additions:**
   - (a) The data cost is recorded in §6.8: about 85–95 KB per full read and about 30–35 MB per session, so the Free plan's 5 GB egress covers roughly 150 sessions a month. This is the owner's estimate (about 100 KB and 160 sessions), checked against the columns. Fallback if it ever matters: after a return, read only what the current screen needs.
   - (b) **Stage 4 rule:** while the full read runs, the app keeps showing the data it had; no blank loading screen.
   - (c) **The full read reads our database only.** It never triggers a Spotify playlist read: ADR 0005 §8.2 ("no automatic read when the host returns to the app") stays as decided.
5. **Missed pushes: A, with `RESYNC_CHECK_SECONDS = 15`** (not 30). `rev` in every signal plus a light check of it every 15 s while a session screen is visible. *Reason:* the takeover countdown is 60 s (FR-HOST-03); with 30 s a host whose signal was lost might see the request with only 30 s left, with 15 s at least 45 s. The check reads one number (about 3 MB per session in the worst case, §6.8). *(Note 2026-12-23, from the project owner's review:)* the accepted derived points in §5 still say "30" ("the apps' 30-second check", "at most 30 s behind"); they mean `RESYNC_CHECK_SECONDS = 15`, so read 15 s there. *(Note 2026-12-23, [ADR 0008](0008-code-structure-and-di.md) §6.5, at the project owner's request:)* "while a session screen is visible" means while the user is in a session and the app is in the foreground, also when another screen covers the session screen.
6. **App-wide flag: A, no push** (ADR 0004 unchanged). **Addition:** job rows are readable by every member (ADR 0006), so when a job fails because of the app-wide flag, **every participant's app in that session** shows an "app unavailable" banner after the normal `jobs` signal, not only the host's. Wording in stage 4. Recorded in requirements SR-SPOT-02.
7. **Session end: A.** An `ended` signal in the same transaction as the delete, with "no session" as the fallback. **Addition:** "no session" doesn't always mean the session ended: a participant whose Spotify token failed definitively (SR-TOKEN-01) is removed while the session goes on, and RLS then hides the session from them, so both cases look the same to the app. When the app finds no session (and the user didn't leave by their own tap), it calls `spotify-status` (ADR 0004): if Spotify is disconnected, it says the Spotify connection ended and they can reconnect and rejoin; otherwise it says the session has ended. Wording in stage 4. Recorded in requirements §5.
8. **Derived points (§5): accepted as written**, including the two added on 2026-12-21 (a failed signal never undoes the write; the session row locked first).

### 8.2 Applied in this PR

- **This ADR:** status Accepted; §1.3 (the egress fact); §6 and §9 describe the options as decided (15-second check, the "no session" path, the full read keeping old data on screen and never reading Spotify, the automated channel tests); new §6.8 data budget; §7.3 note; §11 interval.
- **[`requirements.md`](../requirements.md):** SR-FETCH-03, SR-SPOT-02, FR-HOST-03, NFR-PERF-01, §5 (the network-loss row and a new "the app finds no session" row).
- **[`project-definition.md`](../project-definition.md):** §9 (Realtime signals in `realtime.messages` for about 3 days), §13 (Realtime channels resolved on the data model row; stage 4 reminders on the UI/UX row; a setup task on the "Work breakdown" row).
- **[`architecture-principles.md`](../architecture-principles.md):** §5 Observer row ("Use"), §7 item 5 resolved, §6 checklist item 11.
- **[ADR 0006](0006-data-model-and-rls.md) §6.4:** a dated note adding `pub.sessions.rev` and pointing to the `realtime.messages` policy.

### 8.3 Reminders for stage 4 (UI/UX)

Recorded on the definition §13 UI/UX row: while a full read runs, the app keeps showing the data it had (no blank loading screen); the "app unavailable" banner for every participant when a session job fails because of the app-wide flag; the two "no session" messages ("the session has ended" and "your Spotify connection ended, reconnect and rejoin"). *(Added 2026-12-23, from the project owner's review:)* when the "app unavailable" banner disappears for participants: they can't read the flag's end time (the flag table is private and there is no push, decision 6), so stage 4 defines the rule. Also open for stage 4: the exact wording of "The session has ended" and how the app shows that it is reconnecting, if at all.

## 9. Consequences

*For the options as decided (§8).*

- **Positive:** other phones see a change within about the time of one push and one read; one push per event keeps the Free plan's message rate and quota far away; data reaches the app only through the RLS reads of ADR 0006, so the cached authorization and the 3-day storage of `realtime.messages` expose nothing; the session's end is signalled in the same transaction as the delete; every way of falling behind (background, network loss, a lost push, Realtime down) ends in the same full read; no new dependency (`supabase_flutter` is already the client).
- **Negative:** a policy in Supabase's `realtime` schema and a project setting to keep; one more column written by every event; every write function must remember the helper; a few extra reads after each push and at each return to the app; a small read every 15 s per open phone; about 30–35 MB of egress per session (§6.8).
- **Inputs for ADR 0008 (code structure and the time-based trigger):** where `SessionSignals`, its adapter and `SessionSync` live and how they are injected; the time-based trigger's SQL functions (takeover deadline, the clock passing the end) call `private.signal_session` like every other write function.
- **Inputs for ADR 0009 (tests and CI):** a test per SQL write function that it sends exactly one signal with the right parts and an increased `rev`; a test that a rolled-back transaction sends nothing (the §1.3 inference); a test that a write on a day with no connected Realtime client (no partition for today) still commits, with `rev` increased; a test that a non-member and a signed-out user can't join a session topic and that nobody can send on it; a test that no table of ours is in `supabase_realtime`; `SessionSync` tests with `FakeSessionSignals` for gaps, late signals, `Interrupted`, `Ended`, the 15-second check and the two "no session" paths; *(2026-12-23, §8.1 item 3)* an automated test that joining a public channel is refused, and one that an active participant can join their session's topic while a non-member or a leaver is refused; where they run (principles §7 item 6).
- **Follow-ups:** applied in this PR (§8.2): the definition's §9 retention table, the roadmap setup step ("Allow public access" off), the stage 4 reminders (§8.3).

## 10. Principles applied

- **Observer** (principles §5): the app's view models observe one stream of session signals; the database doesn't know who listens.
- **Single source of truth / one read path:** pushes say what changed, reads say what is true, always through RLS (NFR-SEC-03); a lost push costs time, never correctness.
- **Stateless server** (principles §2): pushes come from the same transaction as the change, so nothing in an Edge Function's memory decides whether a push happens.
- **DIP / Abstract Server and Adapter:** `SessionSync` depends on the `SessionSignals` interface it owns; Supabase's channel is a detail behind `SupabaseSessionSignals`.
- **LSP:** the fake emits every signal the real adapter can, including gaps and interruptions, and both pass the same contract tests (principles §3.2).
- **ISP:** signals (`SessionSignals`) and reads (`SessionReader`) are separate interfaces; a screen that only reads doesn't depend on Realtime.

## 11. Deliberate trade-offs

- **Notify, then pull, over carrying data:** an extra read after each push, in exchange for one read path, nothing personal in Realtime's storage and nothing for a leaver to receive.
- **A full read after every reconnection over replay:** a few reads more after a short trip to the Spotify app, in exchange for one rule that covers every way of falling behind.
- **A light periodic check, although Supabase advises against polling:** one number every 15 s per open phone, in exchange for an upper bound on how long a lost push or a Realtime outage can keep a screen wrong.
- **YAGNI on Presence, a per-user topic and a flag push:** nothing decided needs them; each can be added later as a new part, topic or event without changing the rest.
