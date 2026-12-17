# ADR 0005: Session concurrency, the anchor transaction and the playlist-edit retry limit

**Status:** Accepted (decided by the project owner on 2026-12-17, CLAUDE.md rule 9). §8 records the decisions, including questions 10–12. §2–§5 are kept as they were proposed, so the reasoning stays visible.
**Date:** 2026-12-16 (revised 2026-12-17: §2.8 and question 9; then the decisions in §8, the after-limit option D in §2.7, questions 10 and 11, and the derived points in §5 changed as §8 item 11 says)
**Stage:** 3 (Architecture & data model), fifth ADR
**Inputs:** [`requirements.md`](../requirements.md) SR-CONC-01, SR-START-01, FR-REV-01/02, FR-PLAY-04, SR-PLAY-01…03, SR-PLAY-06, SR-PLAY-07, SR-RECALC-01…04, FR-HOST-03…07, SR-HOST-09, FR-EXT-01, FR-EXT-02, FR-END-02/03, SR-LIFE-01…04, SR-DATA-01, SR-DATA-03, §2.2, §2.4, §5, §11 (Retries, Concurrency); [`project-definition.md`](../project-definition.md) D12, D16, D20…D23, §13, §14 item 8; [ADR 0001](0001-playback-mechanism.md) (§6, §8); [ADR 0002](0002-shared-clock-function.md) (§5 anchor, §6.2 `ClockAnchorRules`, §8); [ADR 0004](0004-server-side-spotify-connection.md) (§1.3 Edge Function limits, §2.3 lease + compare-and-swap, §6.1 `SpotifyRequester`, §8); [`spotify-api-notes.md`](../spotify-api-notes.md) §1.6 (`snapshot_id`, remove by URI), §1.9 (edits picked up within about 1 s), §1.10; [`architecture-principles.md`](../architecture-principles.md) §3–§5, §8; CLAUDE.md rules 2, 4, 5.

---

## 1. Context

### 1.1 What this ADR covers

Your decision 10 on ADR 0004 (2026-12-16) put three things here:

1. **SR-CONC-01:** extensions and recalculations must not overwrite each other's result, and the same computation must not run twice.
2. **The anchor transaction (ADR 0002):** the clock anchor must be written in the same transaction as the event that changes it.
3. **The retry limit for failing playlist edits** and what happens after it (requirements §5, §11).

Like ADR 0004, it decides the **mechanisms** and hands the data model ADR (0006) the fields they need (§6.4).

Not covered: the tables, columns, indexes and RLS policies themselves (ADR 0006); how the app learns about a change without asking (Realtime, ADR 0007); folder layout and DI (ADR 0008); time-based events such as the end of the 60-second takeover countdown (FR-HOST-03) and the move to `finished_playback` when the clock passes the end (§2.2). Those need a trigger at a moment when nobody calls the server; §9 lists them as a follow-up, and the sweeper of §2.3 is one candidate.

### 1.2 Where interference can happen

Several Edge Function calls can work on the same session at the same moment. The ones that change the **plan** (the session's intended track list, stored in the database) or the **Spotify playlist**:

| Operation | Triggered by | Changes |
|---|---|---|
| First build | SR-START-01 (last participant done, or a leave), or "Start without waiting" | plan, state `collecting` → `review` |
| Rebuild | host, in `review` | plan |
| Start playing | host | Spotify playlist created, items added, playback started; plan; anchor; state → `playing` |
| Recalculation | "Done voting" (SR-RECALC-01), right after Start playing with pending changes, every host transfer during playback | Spotify upcoming tail replaced; plan |
| Extend | host | items appended, maybe a playback start; plan; duration; anchor |
| Host transfer | Transfer host, Take over as host, leave / disconnect / delete while hosting, token failure | a new playlist on the new host's side; plan; anchor; old playlist's toggle applied |
| End session | host, lone host leaving, the cleanup job after 12 hours | old playlist renamed / made public, or removed from the library; session data deleted |

Examples of what goes wrong without a rule:

- Two friends tap "Done voting" a second apart. Two recalculations run side by side; each deletes the upcoming tail it read and appends its own, so the playlist ends up with both new tails, or with tracks twice (breaking SR-PLAY-01).
- The host taps Extend while a recalculation runs. The recalculation read the playlist before the extension was appended, so it deletes the appended tracks as "upcoming" and the extension is lost; or the duration it used doesn't include the extension.
- The last two participants tap "Done voting" at the same moment. SR-START-01 fires twice and the first build runs twice.
- A function writes the anchor, then crashes before it writes the new state, or the other way round. The host's "Now playing" (computed from the anchor, ADR 0002) then disagrees with the server.

### 1.3 What is already decided

- **SR-CONC-01** asks for no interference; **requirements §11** says how: "how extensions and recalculations are serialised", with the input that Remove Items and reorder merge by `snapshot_id` (up to 20 changes old), Add Items always acts on the latest version, so we remove by URI (notes §1.6).
- **§11 Retries:** connection-level failures retried once for repeatable calls only (`GET`, a `PUT` with the same body, `DELETE` of items by URI); appends never retried blindly (before retrying a lost append, read the playlist and append only what is missing); a repeated `DELETE` runs before the recalculation's `POST`; before retrying a playback start, one `GET /me/player`. ADR 0004: `5xx` retried once after 1 s; `429` up to 3 retries, `Retry-After` ≤ 5 s, ≤ 10 s waiting per logical operation; quota `429` never retried. All of this lives in `SpotifyRequester` (ADR 0004 §6.1).
- **§5:** a playlist edit that fails part-way is "retried until the playlist matches the build, with a **limited** number of retries so a failing edit doesn't burn the quota". The limit and what happens after it are this ADR.
- **ADR 0002:** the server stores an anchor (`anchoredAtMs` on the server clock, `anchorPositionMs`), set only by server-side `ClockAnchorRules`; "the anchor must be written in the same transaction as the event that changes it".
- **ADR 0004:** the pattern of a short **lease plus compare-and-swap** for token refreshes, chosen over row locks and advisory locks because those hold a database connection across a Spotify call, need a Postgres driver in the functions, and make deletes wait.
- **SR-PLAY-06:** edits during playback need no playback command; the Spotify app picks them up within about 1 s; no safety margin before a track change (accepted).
- **SR-PLAY-03 / SR-RECALC-03:** a recalculation makes one `GET /me/player` and never replaces the playing track.
- **§2.4:** recalculation is not run while updates are paused, and there is no queue for that case (the transfer rebuilds from current votes).
- **D16 / SR-DATA-03:** one scheduled `pg_cron` job (hourly) for cleanup; whether `pg_cron` is on the Free plan is still definition §14 item 8.

### 1.4 Facts checked for this ADR (2026-12-16)

| Fact | Source |
|---|---|
| Edge Functions: **wall clock 150 s** per worker on the Free plan (400 s on Pro and above), "the duration an Edge Function worker stays active"; a worker "can serve multiple requests or process background tasks" in that time and "shuts down when it reaches the wall clock, CPU, or memory limit". CPU time 2 s, not counting async I/O. Request idle timeout 150 s (then `504`). | [Supabase: Edge Functions limits](https://supabase.com/docs/guides/functions/limits) |
| `EdgeRuntime.waitUntil(promise)`: the function instance keeps running until the promise completes, without blocking the response; capped by the same limits; a `beforeunload` event says when a worker is about to shut down. | [Supabase: Background tasks](https://supabase.com/docs/guides/functions/background-tasks) |
| PostgREST (what `supabase.rpc()` calls): "every request to an API resource runs inside a transaction". A `VOLATILE` function runs `READ WRITE`. Isolation is `READ COMMITTED` unless the role or **the function** overrides `default_transaction_isolation`. So one SQL function called through `rpc()` is one transaction; supabase-js has no other way to group statements into a transaction. | [PostgREST: Transactions](https://docs.postgrest.org/en/stable/references/transactions.html), [Supabase: Database functions](https://supabase.com/docs/guides/database/functions) |
| Supabase database functions: `security invoker` is the default and recommended; a `security definer` function must set `search_path` (recommended `''`, with schema-qualified names). | [Supabase: Database functions](https://supabase.com/docs/guides/database/functions) |
| Supabase Cron (`pg_cron`): jobs "can run anywhere from every second to once a year"; "no more than 8 Jobs run concurrently" recommended; each job "should run no more than 10 minutes". An Edge Function is scheduled with `pg_cron` plus `pg_net`'s `net.http_post`, with the URL and key in Vault; the page warns that any role that can log in to the database can read the key while the request waits in `net.http_request_queue`. No plan tiers are named (definition §14 item 8 stays open). | [Supabase Cron](https://supabase.com/docs/guides/cron), [Scheduling Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions) |
| Spotify facts used here are already in the notes: `DELETE /playlists/{id}/items` and `POST /playlists/{id}/items` take up to 100 items per call; `PUT …/items` with `uris` overwrites the whole playlist; removing by URI is position-independent; Add Items without `position` appends to the latest version (§1.6); a playlist over 100 tracks needs paging on read (notes §5 item 15). | notes |

**Key consequence.** A Spotify call can't be inside a database transaction: the database can be rolled back, Spotify can't. So "no interference" can't come from transactions alone. Something must make sure that **only one function at a time works on a session's playlist**, and the transaction then only has to cover the database writes that follow a Spotify result.

---

## 2. Options

Eight sub-decisions; §3 collects the recommendations.

### 2.1 How operations on one session are serialised (SR-CONC-01)

**A. A per-session operation queue with one runner at a time (recommended).** Every operation of §1.2 is inserted as a **job** row (kind, request ID, small payload such as the extension minutes or the successor). The call that inserted it then tries to become the session's **runner** by claiming a lease on the session row (one atomic SQL update, as in ADR 0004). The runner takes jobs in insertion order and runs them one by one. When the queue is empty it releases the lease **in the same SQL function that checks for a next job**, so a job inserted at that moment is never left behind. Two recalculation requests collapse into one pending job (§5).
- Pros: one writer per session, so nothing can overwrite anything; every request is kept and runs (an Extend tapped during a recalculation runs right after it, with the plan the recalculation left); "the same computation never runs twice" becomes a uniqueness rule on pending jobs; jobs are plain rows, easy to test and to inspect when something goes wrong; it is the same lease idea as ADR 0004, so there is one concurrency idea in the project.
- Cons: a new table and about four small SQL functions; jobs on one session wait for each other (an Extend waits for a running recalculation, a few seconds); a crashed runner needs recovery (§2.2, §2.3).

**B. A per-session lease only, no queue.** A call claims the lease and runs its operation. If the lease is busy: a recalculation sets a `recalc_requested` flag that the lease holder checks before releasing; any other operation (Extend, Start playing, Transfer, End) returns "busy, try again" and the host taps again.
- Pros: no job table; fewer SQL functions.
- Cons: host actions can fail for a reason the host can't see or fix, just because a friend tapped "Done voting"; Extend, the most likely to collide, becomes "try again"; a transfer started by the system (token failure, leave) has nobody to tap again; the "same computation twice" rule still needs the flag plus a request ID.

**C. Supabase Queues (`pgmq`) with a consumer on `pg_cron`.**
- Pros: a managed queue with visibility timeouts and retries built in.
- Cons: a queue shared by all sessions gives no per-session order on its own, so a lease per session is still needed; the consumer runs on a schedule, so every operation waits for the next tick (about a second at best) instead of starting at once; one more extension to set up and learn. More machinery than A for the same result.

*Rejected without a full write-up:* **a row lock or advisory lock held during the Spotify calls** (the reasons ADR 0004 §2.3 B/C gave: a Postgres driver dependency, a connection held across HTTP calls, End waiting behind it); and **optimistic checks alone** (each operation reads a `plan_version`, works, then commits only if unchanged): the conflict is found **after** the Spotify edits are already in the playlist, so it detects the overwrite instead of preventing it.

### 2.2 Lease length and a runner that crashes

A runner can die mid-job: the 2 s CPU limit, a deployment, a platform restart. Its lease must then run out so someone else can continue. The risk on the other side: if a lease runs out while its runner is **still working** (just slow), two runners edit the same playlist.

**A. Lease = the platform's wall-clock limit (150 s on Free), no renewal (recommended).** A worker can't live longer than the wall clock (§1.4), and the lease is taken inside that worker's life, so when the lease runs out its runner is certainly gone. A job found `running` with an expired lease is run again from the start (§5 for the limit).
- Pros: two runners at once is impossible, not just unlikely, as long as the constant matches the plan; no heartbeat code.
- Cons: after a crash, the session's playlist operations wait up to 150 s (rare; nothing is lost, the jobs stay queued); the constant must be raised to 400 s if the project moves to Pro (a named constant with a comment pointing to the limits page).

**B. A short lease (30 s) renewed before each Spotify call, with a fencing check.** The runner extends its lease before every Spotify call and stops if it lost it.
- Pros: a crash blocks the session for at most 30 s.
- Cons: a check-then-call gap remains: a runner that pauses between "lease still mine" and the Spotify call (a slow `429` wait of up to 10 s is enough) can still write after another runner took over; more code and more database round trips per job.

### 2.3 Who picks up jobs when no runner is alive

After a crash, the queued jobs need someone to start a runner. With §2.1 A, a new request on the same session does this anyway, but a session where nobody taps anything (the host's phone locked, everyone listening) could keep a half-done recalculation for a long time.

**A. A sweeper every minute (recommended).** A `pg_cron` job calls a small Edge Function (`pg_net`, as in Supabase's scheduling guide, §1.4) that finds sessions with pending jobs and no live lease, and starts a runner for each.
- Pros: a crash is repaired within about a minute plus the lease, whether or not anyone taps; the same scheduled call can later serve the time-based events listed in §1.1.
- Cons: depends on `pg_cron` and `pg_net` on the Free plan (definition §14 item 8, already needed for D16); the scheduling guide's warning about the key being readable in `net.http_request_queue` applies (only database roles that can log in, which in this project means the owner); one call per minute even when nothing is pending (it returns at once).

**B. Only the next request.** Any later call on the session (a vote, Extend, a session-screen read) starts a runner if jobs are pending.
- Pros: nothing scheduled.
- Cons: a quiet session keeps a half-done playlist edit until someone acts; the host's screen-open read would become a write path.

### 2.4 How a caller learns the result of its job

**A. Host actions wait for their own job; triggers don't (recommended).** Start playing, Rebuild, Extend, Transfer host, Take over and End session are taps that expect an answer ("X minutes added", FR-EXT-01; the SR-PLAY-07 message). Their call waits for its own job, up to **25 s**, and returns its typed result. If the job isn't finished by then (it was queued behind another, or a `429` wait), the call returns `StillWorking` and the app shows the result when the session data changes (a read now; a push once ADR 0007 decides Realtime). "Done voting" and other triggers return as soon as the job is inserted; the runner continues in the background (`EdgeRuntime.waitUntil`, §1.4).
- Pros: the host gets a direct answer in nearly every case; a participant's "Done voting" is instant; works before ADR 0007.
- Cons: two return paths for host actions (direct and `StillWorking`) that the app must both handle.

**B. Every call returns at once; results come through Realtime.**
- Pros: one return path.
- Cons: depends on ADR 0007 (not decided); even the common case of an Extend with nothing queued gets its answer through a second channel.

**C. Every call waits for its job.**
- Pros: simplest for the app.
- Cons: a participant's "Done voting" would wait for a recalculation with Spotify calls (seconds, up to tens of seconds with `429` waits), for something they don't need to see.

### 2.5 End session while other jobs are queued

**A. End is a job; it cancels pending recalculations, rebuilds and extensions (recommended).** A job already running finishes first, then End runs. Pending jobs that would change a playlist about to be saved or removed are marked `cancelled` (their callers get `SessionEnded`).
- Pros: End never races a playlist edit, so the saved playlist (FR-END-03, "saved as it is") is exactly what the last finished job left; one rule for everything.
- Cons: End can wait for a running job (seconds; at worst the 25 s of §2.4 A, then `StillWorking`).

**B. End bypasses the queue and runs at once.** Later writes by a running job are discarded by the fenced commit (§5).
- Pros: End is never delayed.
- Cons: a Spotify edit already in flight can still land **after** End renamed and published the playlist, so the saved playlist can differ from what End saw; the fenced commit protects only the database.

### 2.6 The anchor transaction (ADR 0002)

The anchor changes only after Spotify accepts a playback start (Start playing, transfer, an Extend that starts playback) or when an append-only Extend restarts a stopped clock (SR-PLAY-02, FR-EXT-02). The Spotify call comes first; then the database records the event.

**A. One SQL function per event, called once after the Spotify result (recommended).** For example `record_playback_started(session, job, newPlanVersion, anchorPositionMs, newState)`: in one transaction (one `rpc()` call, §1.4) it checks the caller still owns the lease and runs this job, writes the anchor with `anchoredAtMs` from the database clock, the state, the plan and the job's result. `ClockAnchorRules` (TypeScript, ADR 0002) computes the values; the SQL function only stores them.
- Pros: all or nothing, through the client already in use; no driver; the ownership check makes a late write from a dead runner impossible; one test per event function.
- Cons: one SQL function per event kind (about five) to write and test; the rule's inputs are computed in TypeScript and the write happens in SQL, so the function's parameters are the contract between them.

**B. A direct Postgres connection with `BEGIN … COMMIT` from the Edge Function** (`SUPABASE_DB_URL`).
- Pros: any sequence of statements in one transaction, written in TypeScript.
- Cons: a Postgres driver dependency in the functions (the cost ADR 0004 avoided); connection handling in short-lived workers; easy to hold the transaction open across a Spotify call by mistake.

**C. Separate writes in a fixed order, repaired on read.**
- Cons: a crash between two writes leaves an anchor without its state (the §1.2 example). Not recommended.

### 2.7 The retry limit for a failing playlist edit, and what happens after it (§5)

A recalculation replaces the upcoming tail, by one of the two edit methods of §2.8. Each call already gets the `SpotifyRequester` retries (§1.3). The question is what happens when a call still fails, part-way through the edit, after those retries: the playlist then doesn't match the plan. Bringing it back means a **reconcile pass**: read the playlist (`GET /playlists/{id}/items`), compare the part after the current track with the plan, and apply the same edit method as §2.8 to that difference.

**Limit:**
- **A. Up to 2 reconcile passes, right away, inside the same job (recommended).** Pro: a short Spotify hiccup is repaired within seconds, while the music is still on the tracks the plan expects; bounded quota cost (at most 2 × (1 read + 1 delete + 1 append) beyond the failed attempt, each call with the §11 retries). Con: a longer outage isn't ridden out.
- **B. Up to 3 passes spread over about 10 minutes (after 30 s, 2 min, 7 min), started by the sweeper.** Pro: rides out longer outages. Con: needs the sweeper (§2.3 A) to schedule them; the playlist can stay wrong for minutes while the music plays through it; jobs queued behind it wait, or the passes need their own job kind.
- **C. No reconcile; the next trigger fixes it.** Pro: no extra code path. Con: the playlist can stay wrong until someone votes again, which may never happen; it contradicts §5's "retried until the playlist matches".

**After the limit:**
- **A. Mark the session "out of sync", log it, and reconcile first in the next playlist job; the host sees a short notice (recommended).** For example "The playlist couldn't be fully updated. We'll try again with the next change." (wording in stage 4). Pro: the host knows why the music may differ from the app; the next recalculation, Extend or transfer repairs it at no extra cost; no new button. Con: if nothing triggers another job, the playlist stays wrong until End (End saves as it is, FR-END-03).
- **B. Same, but silent (log only).** Pro: no message for something the host can't act on. Con: the host sees tracks in the app that don't play, with no explanation.
- **C. Same as A, plus a "Try again" button for the host** that queues a reconcile job. Pro: the host can repair it without waiting for a trigger. Con: one more action and job kind; tapping it during a real outage only spends quota.
- **D. Escalation (the project owner's option, 2026-12-17; chosen, §8 item 8).** Mark the session out of sync and show the host a short notice; after 3 minutes the sweeper runs **one** automatic repair; if that fails, the host gets a "Try again" button whose wait between taps starts at 1 minute, doubles with each tap and is capped at 10 minutes (reset by a successful repair), enforced on the server, disabled while the app-wide flag is on, hidden while a repair runs, one tap = one pass. Throughout, every later playlist job repairs first. Pro: repairs itself after a short outage without anyone acting; the host keeps a way to act, which can't burn quota during a long outage. Con: the most code of the four (a scheduled repair, a backoff on the server, button states).

### 2.8 How a recalculation edits the upcoming part *(added 2026-12-17)*

Both options change only the part after the current track (SR-RECALC-03), and both rely on remove-by-URI (notes §1.6). The difference is the order of the calls. That order decides whether the playlist is ever briefly left with no upcoming tracks.

**A. Delete, then append.** Delete the whole old upcoming part by URI (batches of 100), then append the new part without `position` (batches of 100). §11's order (a repeated `DELETE` runs before the `POST`) comes from this method.
- Pros: two calls for a typical recalculation (four past 100 tracks), whatever the new order; no positions to compute, because appends go at the end; inserts and deletes on a playing playlist were already observed to work (notes §1.9 T1a, T1b).
- Cons: **for a moment between the two calls the playlist has no upcoming tracks**, well under a second and not measured. If a track ends just then, Spotify may stop or play Autoplay (accepted risk in §5's derived points). Tracks that stay in the plan are deleted and added again, because a delete by URI removes every copy. If the append fails after the delete, the playlist has no upcoming part until a reconcile pass repairs it.

**B. Insert, delete, reorder (the project owner's proposal, 2026-12-17).** A pure function compares the old and the new upcoming part and returns a list of operations:
1. **Insert** the tracks that are new to the plan right after the current track, in plan order, in one `POST /playlists/{id}/items` with `position` (batches of 100).
2. **Delete** the tracks that left the plan, by URI, in one `DELETE` (batches of 100). None of them is in the new plan, so the remove-every-copy behaviour does no harm.
3. **Reorder** the tracks that stay into the plan's order with `PUT /playlists/{id}/items` (`range_start`, `insert_before`, `range_length`; one call per contiguous block moved). Tracks that stay are moved, never deleted and added again.
- Pros: the upcoming part is **never empty**, so the accepted risk of A goes away; if any step fails midway, the playlist is still playable, only with extra tracks or the wrong order, and the reconcile pass (§2.7) finishes the job with the same function; tracks that stay are never touched by a delete; the diff (old part + new part → operations) is a pure function, easy to unit-test with invented labels, and reconcile reuses it (old part = what Spotify has).
- Cons: **the reorder call on a playing playlist hasn't been tested**: whether the Spotify app picks up a move as fast as an insert or delete is unknown. Probe test (g) answers it (PR 32). More calls when the order changes a lot: one reorder per block moved. Minimising moves keeps it small (§5 derived point), but a recalculation that reshuffles 15 upcoming tracks can still cost up to about 15 calls, compared with A's 2, each counting against the quota and the §11 `429` limits. Positions matter (the insert position and every reorder), so the editor must know the playlist's exact order; a track the host added by hand shifts positions (§5 derived point on `snapshot_id`).

**The project owner's direction (2026-12-17):** B, **if** probe test (g) shows that a reorder on a playing playlist is picked up in time; otherwise A with its accepted risk. **Probe test (g) ran on 2026-12-17** (notes §1.9): reorder `PUT` `200`, the moved track shown as next after about 1.5 s (timed by hand) and played at the track change; the full insert, delete, reorder sequence played exactly as planned. **Decided: B** (§8 item 9).

---

## 3. Recommendation

- **2.1 A:** a per-session job queue with one runner at a time. The only option that keeps every request and never lets two writers touch the playlist.
- **2.2 A:** lease = the wall-clock limit, as a named constant. Turns "two runners" from unlikely into impossible.
- **2.3 A:** a one-minute sweeper on `pg_cron` (fallback if §14 item 8 says no: B).
- **2.4 A:** host actions wait up to 25 s for their own job; triggers return at once.
- **2.5 A:** End is a job and cancels pending playlist jobs.
- **2.6 A:** one SQL function per anchor event, with the ownership check.
- **2.7 A + A:** up to 2 immediate reconcile passes; then "out of sync", a host notice, and repair in the next job.
- **2.8 B if probe test (g) passes, A otherwise:** your direction of 2026-12-17. B removes the only accepted risk in this ADR at the cost of more calls when the order changes a lot.

---

## 4. What changes with each option

### 4.1 As recommended

- `requirements.md`: SR-CONC-01 names the mechanism (per-session job queue, one runner, coalesced recalculations, request IDs); §5's "playlist edit fails part-way" row gets the limit (2 reconcile passes) and the after-limit behaviour (out of sync, host notice, repair in the next job); §11's "Retries: the retry limit…" and "Concurrency" bullets are marked resolved by ADR 0005; §2.3 or a note under FR-EXT-01 says host actions may answer "still working"; SR-DATA-01 adds the job rows to what is deleted at session end.
- `project-definition.md` §14 item 8 (`pg_cron` on Free) also covers `pg_net` and the sweeper; §13 roadmap inputs on the "Work breakdown" row: the sweeper schedule and its secret in Vault.
- `architecture-principles.md` §5: Command (a job), Lease and Unit of Work (one SQL function per event) get a "where" (this ADR), next to Optimistic Locking.
- No new app or function dependency. Extensions used: `pg_cron` (already planned, D16) and `pg_net`.
- The data model ADR receives the fields in §6.4.

### 4.2 With the other options

- 2.1 B: no job table; a `recalc_requested` flag; a "busy, try again" result in every host action. C: `pgmq` set-up and a cron consumer, plus the lease anyway.
- 2.2 B: a heartbeat in the runner and a fencing check before every Spotify call.
- 2.3 B: no scheduled job; every session read checks for orphaned jobs.
- 2.4 B: host actions wait for ADR 0007. C: "Done voting" waits for the recalculation.
- 2.5 B: End outside the queue; the saved playlist can differ from the plan.
- 2.6 B: a Postgres driver dependency in the functions (needs approval).
- 2.7 B: passes scheduled by the sweeper. C: no reconcile code; §5 rewritten. After-limit B: no notice. C: a "Try again" action for the host.
- 2.8 B: SR-PLAY-06 and §11 describe the edit as insert, delete, reorder; §11's "a repeated `DELETE` must run before the recalculation's `POST`" is replaced by the order of §2.8 B; notes §1.9 gets the test (g) result; the accepted risk line in §5 is dropped. 2.8 A: notes §1.9 gets the test (g) result as background, nothing else changes.

---

## 5. Questions for the project owner

Each question first checks whether an existing decision already answers it.

1. **How operations are serialised (§2.1):** A, B or C? SR-CONC-01 and §11 ask for serialisation but leave the mechanism here. **Recommendation: A.**
2. **Lease length (§2.2):** A or B? ADR 0004's 10 s lease is for a single token call, which can't take long; a recalculation can take tens of seconds with `429` waits, so that value doesn't carry over. **Recommendation: A** (150 s, tied to the plan's wall clock).
3. **Recovering orphaned jobs (§2.3):** A or B? Nothing decided covers it; D16's cleanup job is hourly and SQL-only, too slow and unable to call Spotify. **Recommendation: A**, with B as the fallback if `pg_cron` turns out not to be on the Free plan.
4. **How a caller learns its result (§2.4):** A, B or C, and is 25 s the right wait? FR-EXT-01 asks for a confirmation but says nothing about waiting. **Recommendation: A, 25 s.**
5. **End session and queued jobs (§2.5):** A or B? FR-END-02 says the host can end "at any time" but not what happens to work in flight. **Recommendation: A.**
6. **The anchor transaction (§2.6):** A, B or C? ADR 0002 decided the transaction must exist, not how. **Recommendation: A.**
7. **Retry limit for a failing edit (§2.7):** A, B or C? §5 asks for a limit and leaves the number here. **Recommendation: A (2 immediate reconcile passes).**
8. **After the limit (§2.7):** A, B or C? §5 leaves it here. **Recommendation: A (out of sync, host notice, repair in the next job).**
9. **How a recalculation edits the upcoming part (§2.8):** A or B? *Your direction (2026-12-17): B if probe test (g) passes, otherwise A.* Open until the probe result is in. What "in time" means for the probe: my suggestion is the same as T1a, a move shown as next within about 1 s, and the moved track playing at the next track change. Please confirm or give your own threshold. *(Answered 2026-12-17, §8 item 9.)*
10. **Removing only our copy of a track (added 2026-12-17; answered: C, §8.1 item 13).**
    - **The problem.** The only removal the Personal spec offers is `DELETE /playlists/{id}/items` with `items: [{uri}]`, where each object has one property, `uri` (S55 and the Remove Playlist Items reference, read 2026-12-17). Neither page says what happens when the playlist holds the same URI more than once. "A delete by URI removes every copy" is what we have assumed so far; it is **not a documented fact**. If it holds, three things break when a URI appears twice: the host added a copy of a track the app wants to remove (our delete removes the host's copy too, against "the host's edits win", §8.2); a copy that already played (history changes); the playing track itself (SR-RECALC-03; T2 showed the music keeps playing, but the track leaves the playlist and the positions after it move). Spotify's playlist concepts page (S22) mentions removal by `positions`, but only for local files ("Removing by URI doesn't work"), and the Personal spec's request body has no `positions` property, so CLAUDE.md rule 4 rules it out.
    - **A. Delete every copy, then re-insert the copies that must stay** at their positions (the host's copy, played copies). Pro: uses only documented calls. Con: if the playing track is one of the copies, it is removed mid-play, and whether re-inserting it is safe is untested; extra calls. **Needs a probe** (delete a URI that appears twice, one copy playing, then re-insert) before we rely on it.
    - **B. Park our copy instead of deleting it:** move it with the reorder call to just before the playing track, into the played part, where it never plays. Pro: nothing is deleted, so no other copy is touched; the reorder call itself is tested (g). Con: the saved playlist shows a track among the played ones that never played; moving an item across the playing position shifts the playing index, and **whether the client keeps playing the same track then is untested: needs a probe.**
    - **C. Never delete a URI that has another copy; keep our copy (recommended).** Every app edit starts with a read (§8.2), so the job knows the copies. A URI with more than one copy is not deleted; our copy stays and is treated as an ordinary upcoming track (counted in the time to fill, §8.2). Pro: relies on nothing untested; the host's copy and the history are never touched; rare (the host copies a track the app chose, and a later recalculation drops that track). Con: that track may play twice, against SR-PLAY-01 for this case only (the host created the duplicate).
    - *Rejected:* a `positions` field (not in the Personal spec, CLAUDE.md rule 4); overwriting the whole playlist with `PUT …/items` and `uris` (replaces the playing track, at most 100 items).
    - **Recommendation: C now**, because it relies on nothing untested; B can replace it later if a probe shows that a move across the playing position doesn't disturb playback. Whatever you choose, a small probe test should confirm whether a delete by URI really removes every copy, since this question rests on it.
    - **The question:** A, B or C?
11. **Finding the session playlist after a lost create response (added 2026-12-17 while applying §8 item 10; answered: probe first, §8.1 item 14; closed 2026-12-17: probe test (h) showed the marker comes back).**
    - **The problem.** Your decision puts a random marker in the playlist description and, after a lost create response, lists the host's playlists (`GET /me/playlists`, paged) to find it. Spotify's reference for both `GET /me/playlists` and `GET /playlists/{id}` describes `description` as "Only returned for modified, verified playlists, otherwise `null`." (read 2026-12-17). It doesn't define "modified, verified", so the marker may come back as `null` for our new playlist, and the search would then never find it.
    - **A. Probe first, keep the marker if it works (recommended).** A probe test creates a playlist with a marker description and reads it back with `GET /me/playlists` and `GET /playlists/{id}`, logging only "marker found: yes/no". Pro: we rely on it only once seen. Con: one more probe run.
    - **B. Match by exact name among the host's own playlists instead.** Pro: `name` is always returned. Con: a host who reuses a name could match an older playlist.
    - **C. Keep the 2026-12-15 rule** (don't search; tell the host an extra playlist may exist). Pro: no wrong match. Con: an extra playlist on the host's profile in that rare case.
    - **Recommendation: A, with C as the fallback** if the marker isn't returned.
    - **The question:** A (with C as the fallback), B or C?
12. **Spotify Jam and the play queue (added 2026-12-17 by the project owner; options written after probe test (h); answered 2026-12-17: C with a specific host hint, §8.1 item 16).**
    - **The problem.** Participants can join the host's Spotify Jam by hand (no Jam API). Probe test (h) (notes §1.9) showed what that means for us:
      - (a) **Playback follows the play queue, not the playlist.** A guest's reorder of playlist tracks in the queue never reached the playlist, and it **survived our own edits** (an append and a replace-in-the-middle both landed in the queue in the guest's order). Playback then followed the queue. So while a Jam is used, hole filling and the clock can't assume that playlist order is playback order.
      - (b) **Hand-queued songs are recognisable only by position.** They sit before the playlist part (guests' songs first, then the host's "Add to queue"); nothing in the queue response or in `GET /me/player` marks them (while one played, `context` still named our playlist). And the playlist part itself can be reordered by guests, so "where the playlist part starts" isn't reliable either.
      - (c) **The playing URI can differ from the queued URI.** The guest's song queued as X1 played as X3, and X1 left the queue. The likely cause is **track relinking** (Spotify's concepts page: a track can exist as several instances for different markets, and players substitute a playable one; read 2026-12-17). Relinking is shown to apps only through `linked_from`, and on the Personal tier `linked_from` was removed from the track object (notes §1.4; the player reference marks it deprecated). So we can't map a relinked URI back to the one we added or queued. *What is new here (rule 10):* relinking hasn't come up in any earlier decision. What it means for each one:
        - **SR-PLAY-03 (current track at recalculation):** if one of our tracks plays as a relinked instance, `GET /me/player` shows a URI that isn't in our playlist, so the existing fallback applies (the clock estimate). Nothing breaks, but the clock is less accurate than the player. No change proposed.
        - **Pins by URI and "never delete a URI with another copy":** both work on playlist reads, and the docs say relinking applies only when an app passes `market` (we don't) on reads such as Get Playlist Items. So playlist reads show the URIs we added, and both rules are unaffected. [Inference; not tested]
        - **"Now playing" clock:** computed from the clock and the playlist, not from the player's URI, so unaffected. Only the fresh cover from a recalculation's `GET /me/player` is lost when the URI doesn't match (the stored cover is used, FR-NOW-01).
        - **Reading the queue (option A):** a relinked queue item can't be matched to the playlist, which weakens any queue-based model.
      - (d) **No documented maximum** for the queue: up to 9 items came back in this run. A long playlist part may be cut off in the response.
      - (e) The API can add to the queue, but **can't remove or reorder** queue items, so we can't undo a guest's reorder either.
    - **A. Read the queue too and treat hand-queued songs as pinned (the owner's earlier idea).** Before every app edit, also call `GET /me/player/queue`; songs before the playlist part are hand-queued and counted like pinned tracks (position and duration), including in the clock.
      - Pros: the clock and remaining time account for songs added in Spotify; "End" and "Extend" come closer to the real end.
      - Cons: (a) the queue's order of playlist tracks can differ from the playlist, so a "pinned" model on top of the playlist is the wrong shape: we would have to model playback as the queue, which we can't edit (e); (b) and (c) make recognising hand-queued songs a guess; (d) the response may be cut off. One more call per app edit. Most code, least reliable.
    - **B. Ask the host to set the Jam to "add songs only", and count hand-queued time.** The app tells the host that, if they start a Jam, they should turn off "Let others change what's playing" (Spotify's support page: guests can then only add songs). With no guest reorders, the playlist part of the queue stays in playlist order, so the server can read the queue before each app edit and add the duration of the songs before the playlist part to the clock.
      - Pros: fixes (a) by keeping guests out of the order; the clock stays closer to the music; cheaper than A (no pins, only a time correction).
      - Cons: the app can't read or enforce the Jam setting (no Jam API), so a host who ignores the hint gets A's problems silently; (c) and (d) still apply; one extra call per app edit; the host can still reorder.
    - **C. Treat a Jam (and "Add to queue") as an accepted cost, like pauses and skips (recommended).** No queue reading. The host sees a hint (wording in stage 4) that songs added in Spotify's queue or in a Jam aren't tracked by VibeTogether, and that a Jam set to "add songs only" keeps the playlist order. Effects, all already handled by existing rules: hand-queued songs make the clock run ahead of the music (the same direction as a pause, SR-PLAY-02), so the End / Extend screen and the close of joining come early; Extend's `GET /me/player` check sees our track still playing and only appends (FR-EXT-02); a recalculation's `GET /me/player` finds the real current track when it is one of ours (SR-PLAY-03); a guest's reorder survives our edits, so tracks may play in a different order than the app shows.
      - Pros: no new code or calls; relies only on decided behaviour; consistent with how the project already treats pauses, skips and Crossfade drift.
      - Cons: during a Jam, the app's list and the music can disagree in order, and the clock can be ahead by the length of the queued songs; nothing tells the server a Jam is running.
    - **D. Tell participants not to use a Jam** (a line on the join screen: "Add songs by voting in VibeTogether, not in a Spotify Jam"), on top of C. Pros: fewer Jams, so C's cost shows up less. Cons: the app still can't stop it; one more line of text on a screen that already carries notices (FR-SES-06).
    - **Recommendation: C**, with D's line if you want fewer Jams. A can't be made reliable given (a)–(e); B depends on a setting the app can't check. C reuses decisions already made for pauses and skips and adds nothing that could break silently.
    - **Related point (answered 2026-12-17: host only, §8.1 item 17):** "The button is on the host's screen only" (§5 derived points). The probe showed guests never changed the playlist (steps 2–4b): only the queue. Since the button reads the playlist, my reading is that host-only holds under every option; please confirm with your answer.
    - **The question:** A, B, C or D (with C)? And does the button stay host-only?

**Points I derived myself, for your review (one line each):**

- Every operation in §1.2 goes through the queue; votes, language selections, "Done voting", joins and leaves are direct writes and don't.
- At most one **pending** recalculation per session: a trigger while one is pending adds nothing (it will read current votes when it starts); a trigger while one is **running** queues one new job, so votes made during a run are never lost.
- At most one pending or running first build per session; a first-build trigger after the session left `collecting` does nothing (SR-START-01 can't fire twice).
- Every job the host taps carries a request ID made by the app, unique per session; a repeated call with the same ID returns the first call's result, so a double tap or a retried call never extends twice.
- Jobs run in insertion order; the only exceptions are cancellations: End cancels pending recalculations, rebuilds and extensions (§2.5 A), and a host transfer cancels pending recalculations, since it rebuilds the upcoming part from current votes itself (FR-HOST-05).
- A job reads all its build inputs (votes, languages, pools, done flags, duration, anchor, plan) in **one** SQL function run at `REPEATABLE READ` (set on the function, §1.4), so they all come from the same moment.
- Every write that ends a job goes through one SQL function that first checks the session's runner is still this job; otherwise it writes nothing and logs it (a fenced commit; with §2.2 A it should never trigger, it is the safety net).
- Leases and `anchoredAtMs` use the database clock (`now()`), never the Edge Function's clock, so there is one server clock; the app's server-time read of ADR 0002 §8 item 3 reads the same clock.
- The runner releases the lease only through "take the next pending job, or release if there is none" in one SQL function, so a job inserted while the runner finishes is never stranded.
- A job found `running` with an expired lease is run again from the start **once**; if that also dies, it is marked `failed` and logged, and the host's next view shows a generic error with Retry (no endless re-runs).
- A re-run of a start uses §11's rule (one `GET /me/player` first; the intended track already playing counts as accepted), so a crash after Spotify accepted but before the anchor was written repairs itself with an anchor a little late (accepted).
- ~~*(With §2.8 A)* The recalculation edit is: delete the whole old upcoming tail by URI, then append the new tail.~~ *(Replaced 2026-12-17, §8 item 11:)* every playlist edit, recalculation and repair alike, uses the insert-first method (§2.8 B): insert, then remove the tracks that left, then reorder. Delete-then-append is not a fallback.
- ~~*(With §2.8 A)* **Accepted risk:** a moment with no upcoming tracks between the delete and the append.~~ *(Removed 2026-12-17 with §2.8 A.)*
- The diff function returns the fewest reorder calls: tracks that stay keep the longest run already in plan order (a longest increasing subsequence) and only the rest move, adjacent ones together as one block. *(2026-12-17:)* the same longest-increasing-subsequence rule detects which tracks the host moved (§8.2).
- Each reorder call sends the `snapshot_id` returned by the call before it, so a position computed for our last version still lands right if something else changed the playlist in between (Spotify merges up to 20 changes, notes §1.6).
- The diff function's input is URIs and positions only; its tests use invented labels, never Spotify IDs (CLAUDE.md rule 2).
- ~~A reconcile pass reads the playlist only after a call that failed or lost its response.~~ *(Changed 2026-12-17:)* every app edit (§8.2 table) and the "I changed something in the queue" button start with a read of the playlist.
- ~~The plan in the database is the source of truth; reconcile changes Spotify to match it.~~ *(Changed 2026-12-17:)* for tracks the host touched, the real playlist decides and the session track table follows it; for the app's own tracks, the plan decides.
- ~~Reconcile removes a track the host added by hand.~~ *(Changed 2026-12-17:)* a track the host added is adopted and pinned, never removed. Reconcile changes only the app's own tracks after the current one; tracks up to and including the current one are never touched (SR-RECALC-03).
- *(Added 2026-12-17)* The "I changed something in the queue" button and the "Try again" repair are jobs in the queue, so they never run alongside a recalculation.
- *(Added 2026-12-17)* Before every app edit, the job reads the playlist, records the host's edits, updates the session track table and the clock, and only then computes.
- *(New 2026-12-17, derived while applying §8, for review)* The "I changed something in the queue" button is on the host's screen only, since only the host can edit their playlist in Spotify. *(Approved 2026-12-17, §8.1 item 17.)*
- *(New 2026-12-17; approved 2026-12-17)* "Updates the clock" means: when the host's edits add, remove or move tracks **before** the playing track, `anchor_position_ms` is shifted by the change in duration before that point, so `currentTrackAt` (ADR 0002) still returns the same track and offset; edits after the playing track only change the durations it reads.
- *(New 2026-12-17; approved 2026-12-17)* A host transfer after a definitive token failure can't read the old playlist (no token); it uses the session track table as last recorded, with the SR-HOST-09 estimate. **Cost:** host edits made after the last read are not carried over to the new host.
- The out-of-sync mark is cleared by the next successful edit or reconcile; End does not reconcile (FR-END-03, "saved as it is").
- The cleanup job's inactivity end (SR-END-04) inserts an End job and starts a runner like any caller, so the toggle is applied the same way (SR-LIFE-04).
- Job rows hold only kinds, request IDs, minutes, user IDs and result codes; no Spotify content beyond what the plan already stores (CLAUDE.md rule 2 is about the repository; this keeps the database lean too). They are deleted with the session data (SR-DATA-01).
- A failed job reports a typed result code to its caller (e.g. `RateLimited(retryAfter)`, `NeedsActivePhone`, `PremiumRequired`, `AppUnavailable`, `SessionEnded`), never a Spotify message (CLAUDE.md rule 5).

---

## 6. Interfaces and patterns assumed

Working names; `docs/design.md` brings them together (principles §8). Shown for the recommended options.

### 6.1 Server (Edge Functions, TypeScript)

- **`SessionJobs`** (Repository over the job table and the session's lease): `enqueue(sessionId, kind, requestId, payload) → Enqueued(jobId) | AlreadyQueued(jobId) | SessionEnded`, `claimRunner(sessionId) → Claimed(job) | Busy`, `nextOrRelease(sessionId, finishedJobId, result) → Next(job) | Released`, `waitFor(jobId, maxMs) → Done(result) | StillWorking`. Each method is one SQL function.
- **`SessionRunner`**: the drain loop. Claims, runs each job through its handler, calls `nextOrRelease`. Started by the caller (inline for host actions, under `EdgeRuntime.waitUntil` for triggers) or by the sweeper.
- **`JobHandler`** (Command): one per kind (`FirstBuildHandler`, `RebuildHandler`, `StartPlayingHandler`, `RecalculationHandler`, `ExtendHandler`, `TransferHandler`, `EndHandler`), each `run(job, inputs) → JobResult`. A new kind adds a handler and touches nothing else (OCP).
- **`BuildInputs`**: `read(sessionId) → Snapshot` (the one `REPEATABLE READ` function).
- **`SessionEvents`** (Unit of Work): one method per SQL event function, e.g. `recordPlaybackStarted`, `recordPlanReplaced`, `recordExtended`, `recordTransferred`, `recordEnded`; each fenced by job ID and returns `Recorded | NotOwner`.
- **`PlaylistEditor`**: `replaceUpcoming(playlist, currentIndex, newTail)`, `append(playlist, tracks)`, `reconcile(playlist, currentIndex, plan) → InSync | StillOutOfSync`. Uses ADR 0004's `SpotifyRequester`; owns the reconcile limit.
- **`planUpcomingEdit(oldUpcoming, newUpcoming) → EditStep[]`** *(with §2.8 B)*: pure, no I/O. `EditStep = Insert(position, uris) | Delete(uris) | Move(rangeStart, rangeLength, insertBefore)`. Used by `replaceUpcoming` and by `reconcile`. Unit-tested with invented labels, including the property that applying the steps to the old part always gives the new part.
- **`ClockAnchorRules`** (ADR 0002 §6.2) computes anchors; `PlaybackStarter` (ADR 0001) starts playback with SR-PLAY-07.
- *(Added 2026-12-17, §8.2)* **`HostEditRecorder`**: `record(sessionId, playlistItems) → HostEdits(added, moved, deleted)`. Compares the real playlist (read at the start of every app edit and on the button) with the session track table: a URI the server never added is host-added; tracks outside the longest increasing subsequence of the old order are host-moved; a track that disappeared is host-deleted (blocked). Writes the new positions, pins and blocked tracks in one SQL function (one transaction).
- *(Added 2026-12-17)* **`fillHoles(upcoming, queueB) → upcoming'`**: pure, no I/O. `upcoming` is the list of upcoming slots, each pinned (with its track) or a hole; it returns the new upcoming order by the hole-filling rules of §8.2. Unit-tested with invented labels, including the §8.2 example and the "B too short" case.
- *(Added 2026-12-17)* **`RepairPolicy`**: pure. From the session's out-of-sync fields and the server's `Clock`, says whether an automatic repair is due (3 minutes after the mark, once) and when "Try again" may next run (1, 2, 4, 8, then 10 minutes), and whether the app-wide flag blocks it.
- **`sweep-sessions`** function (JWT off, authenticated by the secret key sent by `pg_cron`, as in Supabase's scheduling guide): finds sessions with pending jobs and no live lease and starts a runner for each.
- *(2026-12-17)* The sweeper also queues the one automatic repair job when `RepairPolicy` says it is due.
- `Clock`, the request-ID check and logging injected where used. Every interface above has a real implementation and a fake that can produce every listed result (principles §3.2).

### 6.2 App (Flutter, Dart)

```
abstract interface class SessionActionsGateway {
  Future<ActionResult> extend(SessionId id, int minutes, RequestId requestId);
  Future<ActionResult> startPlaying(SessionId id, RequestId requestId);
  // rebuild, transferHost, takeOver, endSession: same shape
  // 2026-12-17: queueChanged ("I changed something in the queue") and
  // tryRepair ("Try again" after the limit): same shape
  Future<void> doneVoting(SessionId id);   // returns once queued
}
// ActionResult: Done(details) | StillWorking | RateLimited(retryAfter) | NeedsActivePhone
//             | PremiumRequired | AppUnavailable | SessionEnded | TooSoon(retryAfter) | Failed
```

The app makes a new `RequestId` per tap and reuses it only when the user taps Retry on the same action after a network failure. `FakeSessionActionsGateway` lives in test code.

### 6.3 Patterns

- **Command:** each job is an operation stored as data and run later by a handler.
- **Lease** (a lock with an expiry) for the runner; with ADR 0004's refresh lease, the project's one concurrency idea.
- **Unit of Work:** each SQL event function writes everything an event changes, or nothing.
- **Optimistic Locking / fencing:** the job-ID check on every commit.
- **Retry** stays in `SpotifyRequester` (ADR 0004); the reconcile limit sits on top of it.

### 6.4 Fields the data model ADR (0006) receives

- **Session:** `runner_job_id`, `runner_lease_until`; the anchor from ADR 0002 (`anchored_at_ms`, `anchor_position_ms`, empty before the first accepted start); `plan_version` (increased by every committed job, also useful to ADR 0007); `out_of_sync_since` (empty when in sync).
- **Session job:** `id`, `session_id`, `kind`, `request_id` (unique per session), `requested_by` (user ID, or empty for system jobs), `payload` (minutes, successor), `status` (`pending`, `running`, `done`, `failed`, `cancelled`), `attempts`, `created_at`, `started_at`, `finished_at`, `result` (typed code and small details such as minutes added). Uniqueness rules: one pending recalculation per session; one pending or running first build per session.
- ~~**Plan:** the ordered track list with track URI and `duration_ms`.~~ *(Replaced 2026-12-17, §8.3:)*
- **Session track** (one row per track in the session playlist): `session_id`, `track_uri`, `position` (zero-based, from the start of the playlist, played tracks included), `duration_ms` (ADR 0002's clock needs it), `pinned`, `added_by_server`. Rewritten from the real playlist at every read, in one transaction. No track names.
- **Blocked track** (tracks the host deleted): `session_id`, `track_uri`. Never added again in this session.
- **Session, added 2026-12-17:** `auto_repair_at` (3 minutes after `out_of_sync_since`, empty once run), `repair_backoff_s` (60, doubling to 600), `next_repair_allowed_at`; `create_marker` (the random description marker, §8.1 item 10; question 11 closed 2026-12-17 by probe test (h), §8.1 item 14: the marker search stands).
- **Session job kinds, added 2026-12-17:** `queue_changed`, `repair`.
- All of these are deleted with the session (SR-DATA-01).
- **RLS input:** clients may read the status and result of jobs in their own session; only Edge Functions insert or change jobs, leases, session tracks, blocked tracks and the anchor.

### 6.5 Packages (principles §4.2)

| Package (server folder) | Depends on | Depended on by | Rough I |
|---|---|---|---|
| `_shared/session` (jobs, runner, handlers, events, build inputs) | `_shared/core`, the build algorithm, `_shared/spotify` interfaces, `ClockAnchorRules` | session functions, `sweep-sessions` | medium |
| `_shared/playlist` (`PlaylistEditor`) | `_shared/spotify` interfaces | `_shared/session` handlers | medium |
| session functions (`session-action`, `done-voting`, `sweep-sessions`) | the two above | nobody | 1 |

The handlers depend on `PlaylistEditor` and `SpotifyPlayback` through interfaces, so the session package never imports HTTP or Postgres details (DIP).

---

## 7. Diagrams

### 7.1 "Done voting" while an Extend runs

```mermaid
sequenceDiagram
    actor P as Participant
    actor H as Host
    participant F1 as Edge Function (Extend call)
    participant F2 as Edge Function (Done voting call)
    participant DB as Database
    participant SP as Spotify Web API

    H->>F1: Extend 15 min, request ID r1
    F1->>DB: enqueue extend r1
    F1->>DB: claimRunner
    DB-->>F1: Claimed, job extend r1
    F1->>DB: read build inputs (one snapshot)
    P->>F2: Done voting
    F2->>DB: enqueue recalculation
    F2->>DB: claimRunner
    DB-->>F2: Busy
    F2-->>P: Queued (returns at once)
    F1->>SP: GET /me/player, then POST items (append)
    F1->>DB: recordExtended (fenced by job ID)
    F1->>DB: nextOrRelease
    DB-->>F1: Next, job recalculation
    F1-->>H: Done, 15 minutes added
    Note over F1: keeps running in the background
    F1->>DB: read build inputs (includes the extension)
    F1->>SP: GET /me/player, DELETE old tail, POST new tail
    F1->>DB: recordPlanReplaced (fenced by job ID)
    F1->>DB: nextOrRelease
    DB-->>F1: Released
```

### 7.2 A runner crashes, the sweeper recovers

```mermaid
sequenceDiagram
    participant R as Runner (crashes)
    participant DB as Database
    participant CR as pg_cron (every minute)
    participant SW as sweep-sessions
    participant R2 as New runner
    participant SP as Spotify Web API

    R->>DB: claimRunner, lease until now + 150 s
    R->>SP: DELETE old tail
    Note over R: worker stops (CPU limit or restart)
    CR->>SW: net.http_post with the secret key
    SW->>DB: sessions with pending or running jobs and no live lease
    DB-->>SW: none yet (lease still live)
    Note over DB: 150 s later the lease expires
    CR->>SW: net.http_post
    SW->>DB: sessions with pending or running jobs and no live lease
    DB-->>SW: this session
    SW->>R2: start runner
    R2->>DB: claimRunner, job attempt 2
    R2->>SP: GET /me/player, then reconcile against the plan
    R2->>DB: recordPlanReplaced (fenced by job ID)
    R2->>DB: nextOrRelease
```

### 7.3 A failing edit and the retry limit *(as decided 2026-12-17)*

```mermaid
flowchart TD
    A["Read playlist, record host edits, then insert, delete, reorder"] --> B{Every call succeeded?}
    B -- yes --> Z[Commit, clear out of sync]
    B -- "no, after SpotifyRequester retries" --> C["Repair pass: read, compare, add, remove, reorder"]
    C --> D{In sync?}
    D -- yes --> Z
    D -- no --> E{Fewer than 2 passes so far?}
    E -- yes --> C
    E -- no --> F[Mark out of sync, log, host notice]
    F --> G["After 3 minutes the sweeper queues one repair"]
    G --> H{Repaired?}
    H -- yes --> Z
    H -- no --> I["Host sees Try again: 1, 2, 4, 8, then 10 min between taps"]
    I --> J{Tap, wait over, app-wide flag off?}
    J -- yes --> K[One repair pass as a job]
    K --> H
    F -.-> L[Every later playlist job repairs first]
```

### 7.5 A recalculation with pinned tracks (hole filling)

```mermaid
flowchart TD
    A[Read the playlist] --> B[Record host edits: adopt and pin added or moved tracks, block deleted ones]
    B --> C[Holes = upcoming positions that are not pinned]
    C --> D[Time to fill = remaining time minus upcoming pinned durations]
    D --> E[Build queue B for that time with the normal rules]
    E --> F[Put B into the holes in order, leftovers after the last pinned track]
    F --> G{B ran out before a pinned track?}
    G -- yes --> H[Close the remaining holes, pinned tracks move up in their order]
    G -- no --> I[Diff old and new upcoming part]
    H --> I
    I --> J[Insert, then remove, then reorder]
```

### 7.4 A job's states

```mermaid
stateDiagram-v2
    [*] --> pending: enqueue
    pending --> running: runner claims it
    pending --> cancelled: End or transfer cancels it
    running --> done: committed
    running --> failed: typed failure, or second crash
    running --> running: lease expired, re-run once
    done --> [*]
    failed --> [*]
    cancelled --> [*]
```

---

## 8. Decision

Decided by the project owner on 2026-12-17 (items 13–17 later the same day; item 14 confirmed by probe test (h)). All questions are answered; the status is **Accepted**.

### 8.1 Decisions

1. **Serialisation: option A (§2.1).** A per-session job queue with one runner at a time.
2. **Lease: option A (§2.2).** 150 s, the Free plan's wall-clock limit, as a named constant (400 s if the project moves to Pro).
3. **Orphaned jobs: option A (§2.3).** A `pg_cron` sweeper every minute. The project owner confirmed `pg_cron` 1.6.4 and `pg_net` 0.20.4 on the Free plan, so definition §14 item 8 is closed.
4. **Results: option A (§2.4).** Host actions wait up to 25 s for their own job, then `StillWorking`; triggers return at once.
5. **End session: option A (§2.5).** End is a job; it cancels pending playlist jobs.
6. **Anchor transaction: option A (§2.6).** One SQL function per anchor event, with the ownership check.
7. **Retry limit (question 7): option A, with the decided edit method.** Up to 2 repair passes, right away. A repair pass uses the same method as a normal edit (read, compare, add, remove, reorder), never a delete-first path.
8. **After the limit (question 8): option D (§2.7), escalation.** (1) Mark the session out of sync and show the host a short notice. (2) After 3 minutes the sweeper runs one automatic repair. (3) If that fails, the host gets a "Try again" button: the wait between taps starts at 1 minute, doubles with each tap, is capped at 10 minutes and resets when a repair succeeds; enforced on the server; disabled while the app-wide 5-minute flag is on; hidden while a repair runs; one tap = one pass. (4) Throughout, every later playlist job repairs first.
9. **Edit method (question 9): option B (§2.8), insert-first.** Insert new tracks, then remove the tracks that left the plan, then reorder. Never delete first.
   - *Rejected:* delete-then-append (§2.8 A). It would delete and re-add the host's pinned tracks (§8.2) and can't keep positions.
   - *Probe test (g), 2026-12-17* (notes §1.9): g1 reorder `PUT` `200`, A3 shown as next after 1.5 s (timed by hand), A3 played at the track change; g2 `POST` `201`, `DELETE` `200`, reorder `PUT` `200`, playback order R1, A5, A2 exactly as planned. The phone's queue screen updated the next track quickly but showed neither the delete nor the reorder further down, although playback followed the new order: the queue screen can lag beyond the next track. This doesn't affect us, because participants see the playlist in our app.
   - *Threshold, set before the run:* shown as next within about 1 s and played at the next change; a borderline result comes back to the owner. The result, 1.5 s hand-timed, was judged by the owner to be most likely under 1 s in reality, within hand-timing error. **Accepted cost:** if a recalculation lands within about 1.5 s of a track change, one wrong track may play.
10. **Scope `playlist-read-private` is requested from every user** at the first Spotify connection, with the other six (7 in total). This amends ADR 0001 §8 item 2 and the 2026-12-15 scope decision (research note §3).
    - *Why:* every app edit now starts with a read of the playlist (§8.2). `GET /playlists/{id}` returns at most 100 items without this scope, so a long session with extensions could hide the end of the playlist and break hole filling. With the scope, longer playlists are read page by page with `GET /playlists/{id}/items` (up to 100 per page, `next` for the rest; reference read 2026-12-17). Notes §5 item 15 is closed. No 100-track cap on Extend.
    - *Why everyone:* any participant can become host (transfer, take over), and the server must read the session playlist with the host's token. Asking only hosts would add a second consent screen in the middle of a host transfer, against ADR 0001's "all scopes up front".
    - *Rejected:* capping the playlist at 100 tracks through the Extend picker (kept the old privacy decision but limited long sessions); reading only the first 100 (a silent bug).
    - *Lost create response:* the 2026-12-15 "don't search" rule (FR-PLAY-04) is replaced. At creation, a short random per-session marker goes into the playlist description (replaced at session end anyway, D23). If the create response is lost, the server lists the host's playlists (`GET /me/playlists`, paged) and looks for the marker: found, it uses that playlist; not found, it creates again. Nothing from other playlists is stored or logged. **Depends on question 11:** Spotify's reference says `description` is returned only for "modified, verified" playlists.
    - *Privacy policy:* states that this access is used only to find and read the session playlist, never to read or store anything from other playlists.
    - *Developer Policy check (2026-12-17):* §I.1.1 says "Only request and process the data that is needed to operate your SDA" (S16); S42 says to request only the scopes the app needs. Our justification: the scope is needed to read the session playlist past 100 items before every app edit and after a lost create response, and it must be granted up front because any participant can become host; its data is used only for those reads and nothing from other playlists is kept (notes §4.1).
11. **Derived points in §5:** kept, except the ones changed or added on 2026-12-17 (marked there).
12. **The host's manual edits win** (§8.2). **Storage and the stateless principle** (§8.3). **Track sources for a host-added track** shows only the label "Added by the host" instead of the two groups; wording and design in stage 4 (requirements FR-SRC-08).
13. **Removing only our copy (question 10): C.** A track that has another copy in the playlist is never deleted. Our copy stays where it is and counts as a pinned track in that recalculation: it keeps its position, and its duration is subtracted from the time to fill. *Reason:* safe whatever Spotify's delete does with duplicates, so no probe is needed; the host's copy, played tracks and the playing track are never touched. *Accepted cost:* a track the votes dropped can still play, but only when the host added a copy of it (so the host likely wants it). "A delete by URI removes every copy" is recorded as an **undocumented assumption we no longer rely on** (notes §1.6); a probe of it is on notes §5, not blocking.
14. **The description marker (question 11): probe first.** Probe test (h) checks whether the marker comes back through `GET /playlists/{id}` and through `GET /me/playlists`. If it does, §8.1 item 10 stands; if it is `null`, the old "don't search" rule (FR-PLAY-04, 2026-12-15) returns. **Result (2026-12-17, notes §1.9):** the marker came back in the create response, in `GET /playlists/{id}` and in `GET /me/playlists` (listed on page 1), and again about 5 minutes later. **Closed: §8.1 item 10's marker search stands**; "pending" is removed from the lost-create text.
15. **Derived points (2026-12-17):** the clock shift for host edits before the playing track is approved; the transfer after a definitive token failure using the last recorded track table is approved, with its cost recorded in §5 (host edits after the last read don't carry over; the no-call transfer and the SR-HOST-09 estimate were already decided, this only says what they mean for manual edits). "The button is on the host's screen only" was decided with question 12 (item 17).
16. **Spotify Jam and the play queue (question 12): option C, with a specific host hint.**
    - A Jam is an accepted cost, like pauses and skips. The server doesn't read the play queue and doesn't pin queued songs.
    - The host gets a hint that says what to do, not a general warning, along the lines of: "If you use a Jam, turn off 'Let others change what's playing' so the order stays the votes' order." Exact wording and where it appears: stage 4. No code or Spotify calls for it.
    - *Reasons:* probe test (h) showed that playback follows the queue, a guest's reorder survives our edits, the API can't edit the queue, nothing marks hand-queued songs, the playing URI can differ (relinking; `linked_from` removed on the Personal tier), and the queue has no documented maximum. So reading the queue can't be made reliable.
    - *Rejected:* A, reading the queue and pinning hand-queued songs (the owner's earlier idea; probe (h) showed it can't be reliable, for the reasons above); B, asking hosts for "add songs only" and adding queued durations to the clock (the app can't see the setting, and it still needs the queue read); D, a line on the join screen (participants already vote in the app, and that screen already has notices).
    - **Accepted cost:** during a Jam, the app's list and the music can be in different orders, and the clock can run ahead.
17. **The "I changed something in the queue" button is host only.** *Reason:* the button reads the playlist, and only the host can change the playlist (it is in their account). Probe test (h) showed Jam guests change only the queue, never the playlist, so on a participant's screen the button could never detect anything, and it might make them think their Jam change was picked up.

### 8.2 The host's manual edits, pinned tracks and hole filling

If the host adds, moves or deletes tracks in the Spotify app, the app never undoes it. The build rules (§4.6 duration rule, SR-RECALC-04 artist rule, SR-PLAY-01 no duplicates) apply only to tracks the app chooses.

**Pinned tracks.**
- A track the host added or moved is **pinned**. Pins are per session.
- Positions count from the start of the playlist, played tracks included (Spotify's own indexing).
- Pins are stored by **which track**, and the pinned position is taken from the real playlist at every read, never computed by shifting numbers. Reason: the server sees host edits only at a read, possibly several at once, in an unknown order. *Rejected:* updating stored indices arithmetically after each edit.
- A track the server never added in this session is host-added: it joins the plan at its position with its duration, which keeps the clock right. The server keeps a per-session list of the tracks it added.
- "Moved" is detected by **relative order, not by index**: the fewest tracks whose order changed (the tracks outside the longest increasing subsequence), so a delete that shifts later tracks up doesn't mark them as moved.
- A track the host deleted never returns in this session (a per-session blocked list). Its old slot is not locked.
- Moving a pinned track again simply gives it its new position at the next read.
- *(2026-12-17, §8.1 item 13)* An app track that has another copy in the playlist is never deleted; in that recalculation it counts as pinned (keeps its position, its duration is subtracted from the time to fill).

**Recalculation with pins ("hole filling").**
1. Find the holes: upcoming positions (after the playing track) that are not pinned.
2. Time to fill = remaining time minus the durations of upcoming pinned tracks, under §4.6 (overrun up to `MAX_OVERRUN_MINUTES`).
3. Build queue B for that time with the normal rules.
4. Put B's tracks into the holes in order: the first B track into the first hole, and so on. B tracks left after the last hole go after the last pinned track.
5. If B is too short to fill the holes before a pinned track, the remaining holes close and the pinned tracks move up, keeping their order among themselves. A pinned track is never deleted and never moves later.
6. Old tracks in holes that weren't chosen again are removed (after adding, §8.1 item 9).

*Example:* `1 2 3 4` with 1 and 3 pinned, B = `[x, y, z]` → `1 x 3 y z`.
*Accepted costs:* a pinned track plays at the same position, not at the same time; the app's rules aren't checked across a pinned track's boundaries.
*Rejected:* "freeze everything up to the last host edit" (locks most of the playlist, so votes lose their effect); "move all pinned tracks to the front at each recalculation" (the host puts "Happy Birthday" at position 20 for the end of the evening, and the next recalculation plays it now; it also undoes a host's "later" move and delays the effect of new votes).

**Detecting host edits.**
- A button **"I changed something in the queue"**, visible throughout playback. Tapping it queues a job that reads the playlist, compares it with the session track table, records the manual edits (what changed, tap time), and updates the plan and the clock.
- Safety net: the read before every app edit records manual edits too, so a forgotten tap never loses them (only the display lags).
- No automatic read when the host returns to the app (a possible post-MVP idea). Reads happen only before an app edit or on the button, to avoid wasted Spotify calls.

**App edits** (referenced from requirements SR-PLAY-08):

| Operation | When | Read before? |
|---|---|---|
| Start playing | host, once | No (the playlist is new) |
| Recalculation | "Done voting", right after Start playing with pending changes, every host transfer | Yes |
| Extend | host | Yes |
| Host transfer | transfer, take over, the host leaves or disconnects | Yes (read the old playlist so the host's edits carry over) |
| Repair | after a failed edit | Already starts with a read |

Not app edits (they never cause a read): votes before "Done voting", opening screens, "Now playing" and the clock, End session (it changes the name and public/private, not tracks).

### 8.3 Storage and the stateless principle

- Session track state lives in the database, never in Edge Function memory: one row per session track (session, track URI, position, pinned, added by server; plus `duration_ms` for ADR 0002's clock) and a separate blocked-tracks table. Positions are rewritten from the real playlist at every read, in one transaction. All of it is deleted when the session ends. Tracks are identified by URI only; no track names are stored. The fields go to ADR 0006 (§6.4).
- *Reasons:* Edge Functions are stateless (an invocation lives seconds, may stop at any time, and several may run in parallel with separate memory), while a session lasts an hour or more across hundreds of invocations; playlists are small, so rewriting O(n) rows is negligible next to the Spotify call; `ORDER BY position` is the standard approach.
- *Rejected:* an in-memory `LinkedHashMap` (memory doesn't survive between invocations or across parallel ones; fine as a helper inside one invocation); a linked list in the database (recursive queries, and one bad row breaks the chain).
- A general principle is added to `architecture-principles.md` (§2 and the §6 checklist): **the server side is stateless**; any state that must outlive one invocation lives in Postgres, and memory is used only within one invocation. ADR 0004's flag table and this ADR are its examples. One line about it goes into the README when the README is written (roadmap input, definition §13).

**Applied in this PR:** `requirements.md` (SR-CONC-01, SR-PLAY-06, new SR-PLAY-08…10, SR-RECALC-06, FR-PLAY-04, FR-ACC-02, new FR-SRC-08, SR-DATA-01, §5, §11); `spotify-api-notes.md` (§1.6, §1.8, §1.9 probe test (g), §4.1, §5 items 15 and 17); `research/spotify-client-review.md` §3; ADR 0001 (a dated amendment note on scopes); `project-definition.md` (§14 items 6, 8, 20; §13 roadmap inputs); `architecture-principles.md` (§2 stateless principle, §5, §6 checklist).

**Applied later on 2026-12-17 (items 13–16, a follow-up docs PR, since the first PR was already merged):** `requirements.md` SR-PLAY-09, SR-PLAY-10, SR-HOST-09, FR-PLAY-04; `spotify-api-notes.md` §1.6 and §5 items 17–18; `project-definition.md` §14 item 22; `CLAUDE.md` rule 10.

## 9. Consequences

*For the options as decided.*

- **Positive:** one writer per session, so extensions and recalculations can't overwrite each other and nothing runs twice (SR-CONC-01); every event's database writes are all-or-nothing, so the anchor always matches the state (ADR 0002); the upcoming part is never empty during an edit; the host's own edits are respected and survive recalculations; a failing edit repairs itself or gives the host a bounded way to retry; no new dependency.
- **Negative:** a job table, a sweeper, the session track and blocked tables and about a dozen small SQL functions to write and test; one or more extra `GET` calls before every app edit; more Spotify calls when the order changes a lot (one reorder per block moved); a seventh scope that reads all of the user's private playlists, used only for the session playlist; operations on one session wait for each other; a crashed runner delays that session's playlist operations by up to about 3½ minutes; the host's actions have a second return path (`StillWorking`).
- **Follow-ups:** ADR 0006 (the fields in §6.4, RLS for jobs and track tables, deleting them at session end); ADR 0007 (pushing job results and `plan_version` changes; until then the app reads); time-based events (takeover deadline, the clock passing the end) need a trigger when nobody calls the server: the sweeper is a candidate, to be decided in ADR 0007 or 0008; the privacy policy text for `playlist-read-private`; stage 4 (the Jam hint for the host, §8.1 item 16; the out-of-sync notice, "Try again" with its wait, the "I changed something in the queue" button, "Added by the host", and the `StillWorking` state on host actions).

## 10. Principles applied

- **Stateless server** (new, principles §2): session track state, pins, blocked tracks, leases and repair timing live in Postgres; memory is used only within one invocation.
- **SRP:** queueing (`SessionJobs`), running (`SessionRunner`), each operation (`JobHandler`s), playlist editing (`PlaylistEditor`), host-edit detection (`HostEditRecorder`), hole filling (`fillHoles`), repair timing (`RepairPolicy`), anchor rules (`ClockAnchorRules`) and event writes (`SessionEvents`) each have one reason to change.
- **OCP:** a new operation is a new handler and job kind; the runner, lease and sweeper don't change (the button and the repair were added this way).
- **DIP / Abstract Server:** handlers depend on `PlaylistEditor`, `SpotifyPlayback` and `SessionEvents` interfaces they own; Postgres, PostgREST and HTTP are details.
- **LSP:** the fakes of `SessionJobs` and `PlaylistEditor` produce every listed result (including `Busy`, `NotOwner`, `StillOutOfSync`) and pass the same contract tests as the real implementations (principles §3.2).
- **ADP:** `_shared/session` depends on `_shared/playlist` and `_shared/spotify` interfaces, never the other way.

## 11. Deliberate trade-offs

- **Coarse serialisation per session over finer locks:** an Extend may wait a few seconds behind a recalculation, in exchange for one simple rule that can't be got wrong (YAGNI on finer-grained locking until waiting shows up as a problem).
- **A long lease over a renewed short one:** a rare crash blocks a session for up to 150 s, in exchange for making two runners impossible rather than unlikely.
- **Our own small job table over `pgmq`:** a little more SQL to write, in exchange for per-session order without a second mechanism and nothing new to learn or operate.
- **A bounded repair with a server-enforced backoff over unlimited retries:** the playlist may stay wrong for a while during a long Spotify outage, in exchange for a hard cap on quota spent.
- **More calls for a never-empty playlist:** insert-first can cost one reorder per block moved, in exchange for no silent gap and no deleting the host's tracks.
- **Positions over times for pinned tracks:** a pinned track keeps its place, not its clock time, in exchange for a simple rule the host can predict.
- **A Jam as an accepted cost over reading the queue** (§8.1 item 16): during a Jam the app's list and the music can be in different orders and the clock can run ahead, in exchange for not building on a queue we can't edit or reliably identify.
- **A wider scope for correctness:** `playlist-read-private` reads more than we need, in exchange for reading long session playlists fully; its use is limited by our own code and stated in the privacy policy.

**Applied after probe test (h), 2026-12-17 (another follow-up docs PR):** `spotify-api-notes.md` §1.9 (test (h)), §5 items 17–18; `requirements.md` FR-PLAY-04 (marker no longer pending), SR-PLAY-09 (Jam facts); `project-definition.md` §14 items 20 and 22; this ADR §5 question 12 options and §8.1 item 14.

**Applied with question 12, 2026-12-17 (same follow-up PR):** status Accepted; `requirements.md` SR-PLAY-09 (Jam decided, accepted cost), SR-PLAY-10 (button host only), §5 (a Jam row); `spotify-api-notes.md` §5 item 18 closed; `project-definition.md` §14 item 22 closed.
