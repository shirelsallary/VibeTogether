# ADR 0005: Session concurrency, the anchor transaction and the playlist-edit retry limit

**Status:** Proposed (the project owner decides, CLAUDE.md rule 9). §8 is filled in once all questions are answered and the result of probe test (g) is in.
**Date:** 2026-12-16 (revised 2026-12-17: §2.8, the way a recalculation edits the playlist, and question 9)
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

**The project owner's direction (2026-12-17):** B, **if** probe test (g) shows that a reorder on a playing playlist is picked up in time; otherwise A with its accepted risk. Recorded here as direction, not yet as the decision (§8 stays empty until all questions are answered and the probe result is in).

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
9. **How a recalculation edits the upcoming part (§2.8):** A or B? *Your direction (2026-12-17): B if probe test (g) passes, otherwise A.* Open until the probe result is in. What "in time" means for the probe: my suggestion is the same as T1a, a move shown as next within about 1 s, and the moved track playing at the next track change. Please confirm or give your own threshold.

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
- *(With §2.8 A)* The recalculation edit is: delete the whole old upcoming tail by URI (batches of 100), then append the new tail without `position` (batches of 100); no `snapshot_id`, since we are the only writer and remove by URI.
- *(With §2.8 A)* **Accepted risk:** between that delete and that append there is a moment (well under a second, not measured) with no upcoming tracks; if a track ends exactly then, Spotify may stop or play Autoplay. Rare. §2.8 B removes it.
- *(With §2.8 B, added 2026-12-17)* The diff function returns the fewest reorder calls: tracks that stay keep the longest run already in plan order (a longest increasing subsequence) and only the rest move, adjacent ones together as one block.
- *(With §2.8 B)* Each reorder call sends the `snapshot_id` returned by the call before it, so a position computed for our last version still lands right if something else changed the playlist in between (Spotify merges up to 20 changes, notes §1.6).
- *(With §2.8 B)* The diff function's input is labels/URIs and the current track's position only; its tests use invented labels, never Spotify IDs (CLAUDE.md rule 2).
- A reconcile pass reads the playlist only after a call that failed or lost its response, never after a successful edit (quota).
- The plan in the database is the source of truth; reconcile changes Spotify to match it, never the plan to match Spotify.
- Reconcile makes the part **after the current track** exactly the plan; a track the host added there by hand in Spotify is removed. Tracks up to and including the current one are never touched (SR-RECALC-03).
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
- **`sweep-sessions`** function (JWT off, authenticated by the secret key sent by `pg_cron`, as in Supabase's scheduling guide): finds sessions with pending jobs and no live lease and starts a runner for each.
- `Clock`, the request-ID check and logging injected where used. Every interface above has a real implementation and a fake that can produce every listed result (principles §3.2).

### 6.2 App (Flutter, Dart)

```
abstract interface class SessionActionsGateway {
  Future<ActionResult> extend(SessionId id, int minutes, RequestId requestId);
  Future<ActionResult> startPlaying(SessionId id, RequestId requestId);
  // rebuild, transferHost, takeOver, endSession: same shape
  Future<void> doneVoting(SessionId id);   // returns once queued
}
// ActionResult: Done(details) | StillWorking | RateLimited(retryAfter) | NeedsActivePhone
//             | PremiumRequired | AppUnavailable | SessionEnded | Failed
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
- **Plan:** the ordered track list with track URI and `duration_ms` (also needed by ADR 0002), so a reconcile can compare by URI.
- **RLS input:** clients may read the status and result of jobs in their own session; only Edge Functions insert or change jobs, leases, the plan and the anchor.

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

### 7.3 A failing edit and the retry limit

```mermaid
flowchart TD
    A[Apply the edit of section 2.8: A delete then append, or B insert, delete, reorder] --> B{Every call succeeded?}
    B -- yes --> Z[recordPlanReplaced, clear out of sync]
    B -- no, after SpotifyRequester retries --> C[Reconcile pass: read playlist, compare after current track, delete extras, append missing]
    C --> D{In sync?}
    D -- yes --> Z
    D -- no --> E{Passes so far less than 2?}
    E -- yes --> C
    E -- no --> F[Mark out of sync, log, host notice]
    F --> G[Next playlist job reconciles first]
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

*To be filled in once the project owner decides.*

## 9. Consequences

*For the options as recommended.*

- **Positive:** one writer per session, so extensions and recalculations can't overwrite each other and nothing runs twice (SR-CONC-01); every event's database writes are all-or-nothing, so the anchor always matches the state (ADR 0002); a failing edit is repaired within seconds or clearly marked; no new dependency.
- **Negative:** a job table, a sweeper function and about ten small SQL functions to write and test; operations on one session wait for each other; a crashed runner delays that session's playlist operations by up to about 3½ minutes (lease plus sweeper tick); the host's actions have a second return path (`StillWorking`).
- **Follow-ups:** ADR 0006 (the fields in §6.4, RLS for jobs, deleting jobs at session end); ADR 0007 (pushing job results and `plan_version` changes; until then the app reads); time-based events (takeover deadline, the clock passing the end) need a trigger when nobody calls the server: the sweeper is a candidate, to be decided in ADR 0007 or 0008; definition §14 item 8 (`pg_cron` and `pg_net` on Free) before implementation; probe test (g) (PR 32), whose result settles §2.8 and goes into notes §1.9; stage 4 (the out-of-sync notice and the `StillWorking` state on host actions).

## 10. Principles applied

- **SRP:** queueing (`SessionJobs`), running (`SessionRunner`), each operation (`JobHandler`s), playlist editing (`PlaylistEditor`), anchor rules (`ClockAnchorRules`) and event writes (`SessionEvents`) each have one reason to change.
- **OCP:** a new operation is a new handler and job kind; the runner, lease and sweeper don't change.
- **DIP / Abstract Server:** handlers depend on `PlaylistEditor`, `SpotifyPlayback` and `SessionEvents` interfaces they own; Postgres, PostgREST and HTTP are details.
- **LSP:** the fakes of `SessionJobs` and `PlaylistEditor` produce every listed result (including `Busy`, `NotOwner`, `StillOutOfSync`) and pass the same contract tests as the real implementations (principles §3.2).
- **ADP:** `_shared/session` depends on `_shared/playlist` and `_shared/spotify` interfaces, never the other way.

## 11. Deliberate trade-offs

- **Coarse serialisation per session over finer locks:** an Extend may wait a few seconds behind a recalculation, in exchange for one simple rule that can't be got wrong (YAGNI on finer-grained locking until waiting shows up as a problem).
- **A long lease over a renewed short one:** a rare crash blocks a session for up to 150 s, in exchange for making two runners impossible rather than unlikely.
- **Our own small job table over `pgmq`:** a little more SQL to write, in exchange for per-session order without a second mechanism and nothing new to learn or operate.
- **A bounded, immediate repair over persistence:** after 2 passes the playlist may stay wrong until the next change, in exchange for a hard cap on quota spent during a Spotify outage.
