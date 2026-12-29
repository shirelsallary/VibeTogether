# VibeTogether: Requirements

**Stage:** 2 of 6 (Requirements)
**Status:** Approved (merged 2026-12-07). All open questions are resolved (§8). Items marked *derived* follow from existing rules and were approved on 2026-12-07.
**Date:** 2026-12-02 (last updated 2026-12-29: [ADR 0009](adr/0009-tests-and-ci.md) (tests and CI, decisions of 2026-12-29) applied in NFR-TEST-01, NFR-A11Y-01, §7; 2026-12-23: [ADR 0008](adr/0008-code-structure-and-di.md) (code structure, decisions of 2026-12-23) applied in §2.2, FR-LANG-04, FR-VOTE-02, FR-HOST-03, SR-DATA-01, SR-DATA-03, §11; [ADR 0007](adr/0007-realtime.md) (Realtime, decisions of 2026-12-23) applied in SR-FETCH-03, SR-SPOT-02, FR-HOST-03, NFR-PERF-01, §5; 2026-12-21: [ADR 0006](adr/0006-data-model-and-rls.md) (data model and RLS, decisions of 2026-12-21) applied in FR-SES-04, FR-VOTE-02, SR-PLAY-10, SR-LIFE-02, FR-MYPL-01, SR-DATA-01, SR-DATA-03, new SR-BUILD-05, NFR-SEC-03; 2026-12-17: ADR 0005 question 12 (Jam) and the host-only button in SR-PLAY-09, SR-PLAY-10, §5; probe test (h) results in FR-PLAY-04 and SR-PLAY-09; ADR 0005 questions 10–11 and the Jam open point in SR-PLAY-09/10, SR-HOST-09, FR-PLAY-04; earlier the same day ADR 0005 (session concurrency, decisions of 2026-12-17; questions 10 and 11 still open) applied in FR-ACC-02, FR-PLAY-04, SR-PLAY-06, new SR-PLAY-08…10, new SR-RECALC-06, SR-CONC-01, new FR-SRC-08, SR-DATA-01, §2.3, §5, §11; 2026-12-16: ADR 0004 (server-side Spotify connection) applied in FR-ACC-07, SR-TOKEN-02, SR-TOKEN-03, SR-SPOT-01, SR-SPOT-02, §5, §11; ADR 0003 (app sign-in method: Google sign-in) applied in FR-ACC-01, FR-ACC-05; ADR 0002 applied in FR-NOW-01; Demo Mode postponed to after the MVP, design kept: §3.15 moved to §10.1, FR-ACC-05, FR-ACC-07, FR-SRC-07, §5, NFR-COMP-01, NFR-PORT-01 (narrowed), O-20, §9, §10; 2026-12-15: ADR 0001 (playback mechanism: Web API) applied: FR-PLAY-04, SR-PLAY-03, SR-PLAY-07 (`404` by status only), FR-NOW-01, FR-EXT-02, §11; end user agreement not in the MVP, release condition added to §10 (definition §14 item 16); stage order: every "UI/UX stage" reference now means stage 4 (definition §13): FR-SES-02, FR-EXT-01, the Track sources wording note, §10; D23 follow-ups (definition §14 item 21): FR-ACC-01, FR-SES-03, FR-SES-06, FR-SES-08, SR-LIFE-02; D23 revised (public playlist during the session): FR-PLAY-04, FR-HOST-06, SR-LIFE-01…03; §11 append-retry caveat resolved by the probe rerun of test (a); decisions after the Spotify Personal docs re-check (notes 1.10, 6.1): FR-ACC-02, FR-ACC-05, FR-ACC-06, new FR-ACC-07, SR-TOKEN-01, new SR-TOKEN-03, new SR-SPOT-01…03, SR-FETCH-02, FR-PLAY-04, FR-PLAY-05, FR-NOW-01, NFR-A11Y-01, §5, §10, §11; 2026-12-14: playback probe results applied: SR-PLAY-03, SR-PLAY-06, SR-PLAY-07, FR-EXT-02, §5, §11; notes §1.9; NFR-SCALE-01 raised to 6 participants; 2026-12-12: Spotify tier terminology and section references to the Developer Terms, last updated 2026-12-08, effective for existing developers 2027-01-07, with no requirement changed by that update)
**Inputs:** [`project-definition.md`](project-definition.md) (decisions D1–D25, authoritative), [`spotify-api-notes.md`](spotify-api-notes.md) (every Spotify claim), [`research/spotify-client-review.md`](research/spotify-client-review.md).

This document says **what** the system must do. **How** (playback mechanism, sign-in method, data model, RLS policies, Realtime channels) is decided in stage 3 ADRs.

---

## 1. Conventions

### 1.1 Requirement formats

| Kind | Format | Example ID |
|---|---|---|
| Something a person does | User story + Given/When/Then acceptance criteria | `FR-VOTE-02` |
| System behaviour (algorithm, cleanup, security) | "The system shall…" rule | `SR-BUILD-05` |
| Quality attribute | Measurable target | `NFR-SEC-01` |

Each requirement links to the D-number it comes from (e.g. `[D20]`) or to the stage 2 decision that created it (`[S2]`).

### 1.2 Glossary

| Term | Meaning |
|---|---|
| **Session** | One group listening event, from "Create session" to session end. A user can be in only one active session [D20]. |
| **Host** | The participant whose Spotify account owns the playlist and plays it. Needs Premium [D21]. |
| **Participant** | Any member of a session, including the host. |
| **Pool** (a participant's) | That participant's top tracks (short, medium, long term) and recently played tracks, fetched for this session only [D5]. Not the user's Spotify "library". |
| **Session pool** | The union of the pools of all participants whose pool has been fetched, whether or not they are done, de-duplicated by track [O-6]. Includes participants who left (D19), excludes those who disconnected Spotify or deleted their account. |
| **Shared artist list** | Artists with at least one track in the session pool [D20]. |
| **Overlap** (of an artist or track) | How many participants have it in their pool. |
| **Done** | A participant has tapped "Done voting". Only then do their current votes and language selections count. Their pool counts from joining (SR-POOL-01). |
| **Build** | Running the algorithm (§4) to produce an ordered list of tracks for a target duration. |
| **Draft** | The result of the first build, shown to the host before "Start playing" [D4]. |
| **Rebuild** | The host re-runs the build during review with a new seed; no Spotify calls [D4]. |
| **Recalculation** | During playback, rebuilding only the not-yet-played part to fill the remaining time [D20]. |
| **Extension** | Appending a newly built part after "Extend" [D12]. |
| **Elapsed playback** | Clock time since the last playback start the server issued itself and Spotify accepted (Start playing, host transfer, or an Extend that starts playback, FR-EXT-02), added to what was already elapsed before it. The clock stops at the end of the playlist and resumes when an extension is applied (FR-EXT-02); an Extend that starts playback makes it jump to the start of the extension. Pauses, skips and blocked time after the first successful start are not seen and count as played (SR-PLAY-02). |
| **Seed** | The random seed for a build. Affects only tie-breaks, choices among similar candidates and ordering, never weights [S2]. |
| **Track sources** | The per-track button listing participant names in two groups [D11, PR #4]. |

---

## 2. Session state machine

Derived from D4, D12, D20–D23 and stage 2 decisions; all gaps are resolved (O-7).

### 2.1 States

| State | Meaning |
|---|---|
| `collecting` | Session created. Participants join, connect, select languages and vote. No build yet. |
| `review` | The draft exists. The host can Rebuild or Start playing. Joining and voting continue. |
| `playing` | The playlist exists in the host's Spotify account and is playing (or should be). Recalculation is active. |
| `playback_blocked` | Like `playing`, but playback is paused because no host with Premium is available [D21]. Voting and recalculation continue. |
| `finished_playback` | The playlist reached its end. The host sees "End session" / "Extend" [D12]. |
| `ended` | Terminal. Playlist saved or removed [D23]; session data deleted [§9 of the definition]. |

### 2.2 Transitions

| From | Event | To | Who |
|---|---|---|---|
| — | Create session | `collecting` | Any allowlisted, connected user not in another active session |
| `collecting` | All participants done (SR-START-01) | `review` (first build runs) | System |
| `collecting` | A participant leaves or disconnects and the rest are all done (SR-START-01) | `review` (first build runs) | System |
| `collecting` | "Start without waiting" (§3.6) | `review` | Host |
| `review` | Rebuild | `review` | Host |
| `review` | Start playing | `playing` | Host |
| `playing` | Premium-required error with no Premium successor | `playback_blocked` | System [D21] |
| `playing` / `finished_playback` | Host transfer | same state; the new host's playlist keeps played tracks and rebuilds the upcoming part (FR-HOST-05) | Transfer host or Take over as host (§3.10) |
| `playback_blocked` | Host transfer, and Spotify accepts the playback start on the new host's side | `playing` (FR-HOST-05) | Transfer host or Take over as host (§3.10) |
| `playback_blocked` | Host transfer, and the new host also gets a Premium-required error | stays `playback_blocked` (D21) | Transfer host or Take over as host (§3.10) |
| `playing` (updates paused) | Take over as host, and the SR-HOST-09 estimate passes the end of the playlist | `finished_playback` | Participant (case 1) |
| `playing` | Elapsed playback (clock estimate, SR-PLAY-02) passes the end of the playlist | `finished_playback` | System |
| `playback_blocked` | Elapsed playback (clock estimate, SR-PLAY-02) passes the end of the playlist; only after a first successful playback start | `finished_playback` | System |
| `finished_playback` | Extend (host picks a length) | `playing`; tracks appended, and playback started from the first new track unless `GET /me/player` shows a track from our playlist (FR-EXT-02) | Host [D12] |
| `playing` | Extend | same state; tracks appended at the end, and playback may be started from the first new track (FR-EXT-02) | Host |
| `playback_blocked` | Extend | same state; tracks only appended: no `GET /me/player` call and no playback start (FR-EXT-02) | Host |
| any non-terminal | End session | `ended` | Host [D12] |
| any non-terminal | The host is alone (SR-START-02 denominator) and leaves, disconnects Spotify, deletes their account, or their token fails definitively (FR-HOST-07) | `ended` | Host / System |
| any non-terminal | 12 hours without activity [D13] | `ended` | System (cleanup job) [D16] |

*Who triggers the move to `finished_playback`* *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §8.1 item 4):* the host's phone calls the server when the clock passes the end; if it is locked or offline, the one-minute sweeper does it. The server decides by its own clock, and the move waits while a playlist job is pending or running. Joining and voting close on time in any case, because each write checks the clock (FR-SES-04).

*Resolved gaps (O-7):* if the host never answers End / Extend, the session ends after 12 hours without activity [D12]. The `playback_blocked` → `finished_playback` row holds because blocked time counts after a first successful start (SR-PLAY-02; *derived*). If everyone else leaves during `collecting`, the host alone behaves like a 1-person session (SR-START-01).

### 2.3 Who can do what in each state

| Action | collecting | review | playing / blocked | finished_playback |
|---|---|---|---|---|
| Join (code / QR) | ✓ | ✓ | ✓ while playback time is left (FR-SES-04) | ✗ until the host extends |
| Select languages, vote, "Done voting" | ✓ | ✓ (banner, §3.7) | ✓ while playback time is left (triggers recalculation) | ✗ until the host extends |
| Leave | ✓ | ✓ | ✓ | ✓ |
| Start without waiting (host) | ✓ (§3.6) | — | — | — |
| Rebuild (host) | — | ✓ | — (no manual rebuild during playback [D4]) | — |
| Start playing (host) | — | ✓ | — | — |
| Transfer host (host) | ✓ | ✓ | ✓ | ✓ |
| Take over as host (non-host, §3.10) | ✓ | ✓ | ✓ | ✓ |
| Extend (host, token works) | — | — | ✓ (FR-EXT-01) | ✓ |
| "I changed something in the queue" (host, SR-PLAY-10) | — | — | ✓ | ✓ |
| "Try again" after a failed playlist edit (host, §5) | — | — | ✓ when shown | ✓ when shown |
| End session (host) | ✓ | ✓ | ✓ | ✓ |
| Open "Track sources" | — | ✓ | ✓ | ✓ |

### 2.4 Host token lost: playlist updates paused (derived)

Not a separate state: a condition that can hold in any non-terminal state, from a host's definitive token failure (FR-HOST-06) until a new host takes the role. Derived from existing rules on 2026-12-02; items marked *derived* were approved on 2026-12-07.

| Action | While paused | Rule it follows from |
|---|---|---|
| Banner for everyone: "Playlist updates are paused until someone takes over as host." | Shown | FR-HOST-08 |
| Join, select languages, vote, "Done voting" (while playback time is left, FR-SES-04), leave, Track sources | Allowed | They don't need the host's token; votes count when the upcoming part is rebuilt on transfer (FR-HOST-05) |
| Recalculation | Not run; no queue | Can't edit the playlist; the rebuild on transfer uses current votes (FR-HOST-05) |
| First build (`collecting`) | Runs as usual | Needs no Spotify calls (§4) |
| Rebuild, Start playing, Extend | Wait for the new host (Extend: FR-EXT-01 requires a working host token) | *Derived:* Start playing and Extend need the host's Spotify; Rebuild is left to the new host, who will approve and play it |
| "Take over as host" | Transfers **immediately**: no request, no Keep / Hand over, no countdown (FR-HOST-03, case 1) | O-14: the old host has no token and, per SR-TOKEN-01, has left; there is nothing to decline |
| Transfer host (old host chooses a successor) | Allowed | FR-HOST-06 |
| End session (old host) | Allowed, with the FR-HOST-06 limitation (playlist stays as it is) | *Derived* from D12 (host can end any time) and FR-HOST-07 |
| Playback on the old host's phone | May continue; the app can't stop it | *Known limitation:* no token means no player control; people in the room stop it by hand after a transfer |
| 12-hour inactivity | Still applies; participant writes keep the session alive | D13, D16 |

---

## 3. Functional requirements

> Areas are listed in flow order. Acceptance criteria are written so they become tests directly. Items marked *derived* follow from existing decisions and were approved on 2026-12-07.

### 3.1 Accounts and Spotify connection [D2, D15, D17, D25]

- **FR-ACC-01** Sign up / sign in with an app account; the privacy policy is shown **before** signup (T V.12). It states what data is collected, how it is used and shared, retention periods (definition §9; Appendix A.3), contact, and that session members see which artists a participant voted for and which tracks come from their music (D11). *(2026-12-15, D23:)* It also states that the session playlist, built from participants' listening data, is public on the host's Spotify profile during the session. ~~Sign-in method decided in stage 3.~~ *(2026-12-16, [ADR 0003](adr/0003-app-sign-in-method.md):* Google sign-in on the phone (Google ID token passed to Supabase Auth). The privacy policy also states that the app receives the user's Google email address and name and stores them with the app account. Sign-up is open to anyone; Spotify's allowlist stays the gate (D25). The accepted privacy policy version and time are recorded with the account. The display name is prefilled from Google and editable at first sign-in and in the profile, never taken from Spotify (D11).)
- **FR-ACC-02** Connect Spotify via Authorization Code flow, server-side; all required scopes requested at first connection (definition §14 item 6). *(2026-12-17, [ADR 0005](adr/0005-session-concurrency.md) §8 item 10:)* 7 scopes: the 4 always-on scopes, the 2 playback scopes and `playlist-read-private`, from every user, because any participant can become host and the server reads the session playlist with the host's token (SR-PLAY-10). The privacy policy says this access is used only to find and read the session playlist, never to read or store anything from other playlists.
  - *(2026-12-15)* The Spotify account is identified by `account_id` from `GET /me` (immutable; notes 1.4; present in the probe run of 2026-12-15, notes §1.9). The Spotify user `id` is not stored: no endpoint we call needs it. A playlist's owner carries only `id` (notes 1.4), so a future rule that compares playlist owners with users would need `id` too. The scopes granted, from the token response's `scope` field, are stored with the tokens (used by SR-SPOT-03).
- **FR-ACC-03** Disconnect Spotify: tokens and Spotify Personal Data deleted immediately and synchronously.
  - *Given* a participant in an active session, *when* they disconnect Spotify, *then* they leave the session, their pool is deleted, they are removed from the "Has this track in their music" group and shown in "Voted for this artist" with "(left)" [D11, D19].
  - *Given* they reconnect later, *when* they rejoin the same session, *then* their data is fetched again.
  - *Given* the disconnecting user is the host, *then* they choose a successor first (FR-HOST-02).
- **FR-ACC-04** Delete account [D17]; a host must choose a successor first (FR-HOST-02), or ends the session if alone (FR-HOST-07). Deletes the app account, tokens and all the user's data per §3.14; Track sources shows them as "a former participant" (FR-SRC-06).
- **FR-ACC-06** After Disconnect or Delete account, the app explains how to remove VibeTogether from the user's Spotify connected apps, with a link to Spotify's connected-apps page, https://www.spotify.com/account/apps/ (definition §9; §14 item 7; notes 1.5; confirmed by the project owner on 2026-12-15 to open the list of connected apps). Deleting our tokens does not revoke the app on Spotify's side, and no revoke endpoint was found on the pages read.
- **SR-TOKEN-02 (token storage)** Tokens are encrypted at rest, unreadable by clients, and used only by Edge Functions [D15]. They are kept until Disconnect, Spotify's 6-month expiry, or 30 days without participating in a session (creating or joining) [D15, D16]. *(2026-12-16, [ADR 0004](adr/0004-server-side-spotify-connection.md)):* both tokens are encrypted with AES-256-GCM inside the Edge Functions, with the key in Edge Function secrets, so the database and its backups hold only ciphertext. One Spotify account can be connected to only one app account (`account_id` unique); connecting one that is already linked fails with "This Spotify account is connected to another VibeTogether account.")
- **SR-TOKEN-01 (refresh failures)** *(revised 2026-12-15, notes 1.5, 1.10)* Only a **definitive** failure counts as a disconnect: the participant leaves the session as in D19 (pool deleted, shown as "(left)", out of the denominator) and can rejoin after reconnecting. A host's definitive failure follows FR-HOST-06. Definitive means one of:
  - `invalid_grant` for the refresh token **still stored** for that user. After an `invalid_grant`, the server re-reads the stored token: if it changed, another refresh won the race (Spotify rotates refresh tokens, and `invalid_grant` also means "already replaced"), so the new token is used and nothing is definitive.
  - A second `401` on an API call right after a successful renew (Spotify: renew and retry once, then reauthorize).
  - **Never definitive:** `invalid_client` (our credentials are wrong: tokens kept, app-wide flag with its own reason, SR-SPOT-02); network loss, timeouts, `5xx` and `429` from the token endpoint or the API (tokens kept, retried per §11). See §5.
- **SR-TOKEN-03 (one refresh at a time; Disconnect wins)** *(2026-12-15)* At most one token refresh runs per user at a time; a request that waits for it uses its result instead of sending the old refresh token again. A refresh result is written only if the token record it started from still exists unchanged; otherwise it is discarded. So Disconnect, Delete account and the cleanup job (SR-DATA-02, SR-DATA-03) stay immediate, and a refresh already in flight can't write tokens back. ~~The mechanism (lock or compare-and-swap) is a stage 3 ADR (§11).~~ *(2026-12-16, [ADR 0004](adr/0004-server-side-spotify-connection.md)):* a 10-second refresh lease plus compare-and-swap on the token record's `version`; a request that finds a refresh in flight re-reads for up to about 3 s and uses the new token. Disconnect, Delete account and the cleanup job delete the record in one statement and never wait.)
- **FR-ACC-05** Not on the allowlist: a 403 that SR-SPOT-01 classifies as "not on the allowlist" (on the first data fetch or later in use) shows the allowlist screen and disconnects Spotify (tokens deleted at once) [D25]. *(Revised 2026-12-16: no Demo Mode offer; Demo Mode is postponed, §10.1. The user simply can't use the app.)* The screen tells the user to connect again once the app owner has added them. *(2026-12-16, ADR 0003:)* The app account is kept, and the screen also offers Delete account (FR-ACC-04). *(Revised 2026-12-15: a 403 alone no longer means "not on the allowlist".)*
- **SR-SPOT-01 (classifying a 403)** *(2026-12-15)* A 403 has several documented causes (allowlist, the owner's Premium, a missing scope, the user's Premium or the device for player commands) and no structured field tells them apart (notes 1.10). For a 403 on a non-player call:
  1. **App-wide check:** the server requests a fresh Client Credentials token (no caching) and makes one `GET /search` with a made-up query and `limit=1`. Only the HTTP status matters (an empty `200` result is fine); the response body is never stored or logged. If that call gets a 403, the problem is app-wide (most likely the owner's Premium has lapsed): SR-SPOT-02, and nobody is disconnected.
  2. **Safety net:** if the check passes but two or more different users got a 403 on a non-player call within ~~a few minutes (window set in the ADR)~~ **5 minutes** *(2026-12-16, ADR 0004)*, users see a generic "Spotify isn't available for VibeTogether right now" message instead of the allowlist screen, and nobody is disconnected.
  3. Otherwise the 403 means "not on the allowlist" (FR-ACC-05).
  - Probe test: a Client Credentials token gets `200` on that search in our Personal-tier app (definition §14 item 20 (b)). **Observed 2026-12-15:** token `200`, search `200` (notes §1.9). **Accepted, untested risk:** the owner-Premium-lapsed case itself can't be tested.
- **SR-SPOT-02 (app-wide flag)** *(2026-12-15)* An app-wide problem sets a flag in the database for **5 minutes** (initial value, to be verified), logged with its reason. While it is on, the server returns a typed "app unavailable" error and every user sees a message. *(2026-12-16, [ADR 0004](adr/0004-server-side-spotify-connection.md)):* the flag is a table row per reason with its end time, read before every Spotify call. Users see the message on their next call to the server; the realtime ADR may add a push later.) *(2026-12-23, [ADR 0007](adr/0007-realtime.md) §8.1 item 6:)* no push of the flag. When a session job fails because the flag is on, every participant's app in that session shows an "app unavailable" banner after the normal job signal, not only the host's (job rows are readable by every member, ADR 0006); wording in stage 4. The next 403 after it expires runs SR-SPOT-01 again. Two reasons:
  - **Owner Premium / app-wide 403** (SR-SPOT-01 step 1): no requests are sent to Spotify.
  - **`invalid_client`** from any token request ("invalid_client: check the client secret"): only token requests are blocked (refresh, login, Client Credentials); calls with still-valid access tokens continue.
- **SR-SPOT-03 (403 on a player command)** *(2026-12-15)* The server first calls `GET /me/player` with the host's token. If that also gets a 403, SR-SPOT-01 applies. If it succeeds: when the stored scopes (FR-ACC-02) lack `user-modify-playback-state`, the host is asked to reconnect; otherwise the host sees "Playing needs Spotify Premium on the host's account, or the device doesn't accept commands" (the two can't be told apart) and FR-PLAY-05 applies.
- **FR-ACC-07 (Spotify connection not completed)** *(2026-12-15)* No tokens are stored in any of these cases:
  1. **`access_denied`** (the user declined): explain that VibeTogether needs Spotify access, with Try again. *(2026-12-16: the Demo Mode button is gone with Demo Mode, §10.1.)*
  2. **Any other failure** (`invalid_scope`, `server_error`, `state` missing or mismatched, the user closed the page, no callback): a generic "Couldn't connect to Spotify" message with Try again; the reason is logged. A user who comes back without a result sees "Connect Spotify" again.
  3. **A repeated callback** (the code was already exchanged) for a user who is already connected: ignored; it never disconnects anyone.
  - ~~Technical details (state storage, expiry) are in the stage 3 ADR (§11).~~ *(2026-12-16, [ADR 0004](adr/0004-server-side-spotify-connection.md)):* `state` is single-use, stored only as a hash with the user ID, and expires after 10 minutes. The callback never writes or deletes tokens before the code exchange and `GET /me` succeed, so a repeated or forged callback can't disconnect anyone. The callback returns to the app with a `302` to a custom scheme carrying only a result code (`connected`, `denied`, `failed`, `not_allowlisted`, `app_unavailable`); the app then reads the connection status from the server, which wins.)

### 3.2 Sessions and joining [D12, D20, D23]

- **FR-SES-01** Joining a session requires a connected Spotify account [O-10, resolved]. A "listener without Spotify" role is out of scope for the MVP (§10).

- **FR-SES-02 (duration)** The host sets the session duration at creation: `MIN_SESSION_MINUTES = 15` to `MAX_SESSION_MINUTES = 180`, in `DURATION_STEP_MINUTES = 5` steps, default `DEFAULT_SESSION_MINUTES = 60`. Same picker style as Extend (decided in the UI/UX stage, stage 4). Extend-only afterwards [D23].

- **FR-SES-03 (create)** An allowlisted user with Spotify connected and not in another active session can create a session. The button carries the note "Hosting requires Spotify Premium" [D21]. The host sets the duration (FR-SES-02), a playlist name and the "Save the playlist to my library" toggle [D23]. *(2026-12-15:)* the name is always required, whether the toggle is on or off, because the playlist carries it on the host's profile from playback start (SR-LIFE-01).
- **FR-SES-04 (join window)** Participants join with a typed code or a QR code. Joining, language selection, voting and "Done voting" are open before playback starts and as long as the session has playback time left by the clock (SR-PLAY-02). Once the time runs out they are closed until the host extends; after an Extend they open again [O-7]. *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §8.1 item 7:)* the join code is 6 characters from a 30-character alphabet without look-alike characters (A–Z and 2–9, without O, I, L and S), generated by the server and unique among live sessions; the QR code holds the same 6 characters. Presentation is stage 4.
  - *Given* the clock has passed the end of the playlist, *when* someone opens the join code, *then* joining is refused with a message that the session is waiting for the host to extend.
  - Once the time has run out, the disabled Extend message is only "No more tracks to add." (nobody can join at that point); before that it stays as in FR-EXT-01.
  - **Accepted trade-offs:** if the time has run out and the pool can't fill 5 more minutes, the host can only end the session. If the clock is ahead of the music (e.g. after a pause), joining and voting close slightly before the music really ends.
- **FR-SES-08 (save setting)** The host can change the save toggle and the playlist name at any time until session end [O-21]. *(2026-12-15, D23:)* the playlist is created at playback start with the name set at that moment. A later name change reaches Spotify only at session end (in the one `PUT` of SR-LIFE-02, if the toggle is on), not at once. **Accepted trade-off:** the host's profile may show the earlier name until then. After a host transfer the new host has the same right (D22).
- **FR-SES-05 (one active session)** A user can be in only one active session [D20].
- **FR-SES-06 (consent notice)** On joining, a notice states: "Session members will see which artists you voted for and which tracks come from your music." [D11] *(2026-12-15, D23:)* The join screen also has one line saying that the session playlist is visible on the host's Spotify profile during the session, e.g. "The session playlist is visible on the host's Spotify profile during the session." Final wording is for the UI/UX stage.
- **FR-SES-07 (leave)** Any participant can leave at any time. Leaving changes nothing in the playlist; their votes, language selections and pool keep counting until session end [D19]. A host leaves via FR-HOST-02 or FR-HOST-07.
- The join code is valid until session end and deleted with the session data (definition §9).

### 3.3 Participant data fetch [D5]

- **SR-FETCH-01** On joining (and on rejoining after a reconnect), the backend fetches for this session only: top tracks for the three time ranges (short, medium, long term; up to 50 each) and recently played (up to 50) (notes §1.4). Top artists are **not** fetched (no artist images, FR-ART-01). Results are de-duplicated into the participant's pool.
- **SR-FETCH-02** *(revised 2026-12-15)* A 403 on this first fetch is classified by SR-SPOT-01: "not on the allowlist" (FR-ACC-05) only after the Client Credentials check and the safety net; otherwise it is the app-wide flag (SR-SPOT-02) and nobody is disconnected. Transient failures are retried per §11 (SR-TOKEN-01, §5); the participant's pool counts once fetched (SR-POOL-01).
- **SR-FETCH-03** The shared artist list contains exactly the artists with at least one track in the session pool [D20]; it updates live for everyone as pools arrive (Supabase Realtime). *(2026-12-23, [ADR 0007](adr/0007-realtime.md) §8.1 items 1–2:)* "live" means: every server write that changes a session sends one small signal (which parts changed and a revision number, never data) on the session's private Realtime topic, and each open app then reads those parts through RLS.

- **SR-POOL-01 (pool counts from joining)** A participant's pool counts fully in every build from the moment it has been fetched, before they tap "Done voting": for overlap, as tracks of voted artists, and as fallback [O-6]. Votes and language selections still count only after "Done voting".
  - Joining is **not** a new trigger: it starts no build or recalculation; the pool is included in the next one. The D20 triggers stay as they are.
  - Why not "only after Done": the shared artist list shows everyone's artists, so a vote for an artist found only in a not-yet-done pool would silently do nothing; with "Start without waiting" the playlist could come from the host's music alone; and FR-REV-02 and the Extend message already treat a join as adding tracks.
  - **Accepted trade-off:** a participant's tracks can appear before they vote. Limited: they enter only through artists that done participants voted for, or as fallback.

### 3.4 Languages [D10 as revised 2026-12-07, D20]

*(Revised 2026-12-07: manual language correction moved out of the MVP, to §10. This replaces the correction part of the O-4 answer.)*

- **SR-LANG-01 (auto-detection)** Rule-based, by Unicode script, computed live in each session and never stored [D10]; no ML (Policy §III.14) [O-4].
  - It looks at the letters of the track title. If the title has no letters, or no single script holds most of its letters, it uses the artist name. If that gives nothing either, the result is "Other". *(The majority rule for "mixed" is derived.)*
  - Output is a **script bucket**: Hebrew, Arabic, Cyrillic, Latin or Other (bucket names are named constants).
  - **Accepted trade-offs:** languages that share a script stay together (English and Spanish; Arabic and Moroccan Arabic), and a wrongly detected track can't be fixed (e.g. a Hebrew song with an English title counts as Latin).
- **SR-LANG-02 (single source)** A track's language is its auto-detected bucket, determined in **one place**, so manual corrections can be added later without changing the algorithm (§10, §11).
- **FR-LANG-04 (selection)** Each participant sees the languages in their own pool and selects at least one, unless their pool has none (FR-LANG-05) [D20]; selections count after "Done voting" (glossary). *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §5.1 point 8:)* the app gets these languages from the server (with the join answer, and again when the app restarts) and has no detector of its own; nothing is stored (D10).
- **FR-LANG-05 (at least one language)** To tap "Done voting", a participant must have selected at least one language, unless their own pool has none [O-22]. Reason: prevents an empty build (e.g. the host done with no languages, then "Start without waiting").
  - A participant whose pool has no languages selects none; their votes still count. *(Derived, approved.)*

### 3.5 Voting [D20]

- **FR-ART-01 (names only)** The shared artist list shows artist names only, with no images, real or generated *(revised 2026-12-07; replaces the earlier image rule)*. Spotify attribution and link-back rules still apply to the names (Policy §II.4.1/§II.4.2). Album cover art still appears while listening (FR-NOW-01), from the track data.

- **FR-VOTE-01** A participant can vote for any number of artists in the shared artist list, one vote per artist.
- **FR-VOTE-02** A participant taps "Done voting" to submit; they can change votes later and tap "Done voting" again. *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §8.1 item 3:)* votes and language selections are stored only when "Done voting" is tapped, replacing the participant's stored ones in one transaction. Choices not yet submitted are kept in local storage on the phone, so they survive the app being closed or killed by Android before the tap; nothing unsubmitted goes to the database (stage 4 and [ADR 0008](adr/0008-code-structure-and-di.md)). *(2026-12-23, ADR 0008 §5.1 points 13–16:)* the phone keeps artist URIs and language names only, and deletes them after a successful "Done voting", on leave, Disconnect, sign-out and Delete account, and when the app finds the session gone. Android backup is off for the app.
- **SR-VOTE-03** Every vote counts as one full point, regardless of how many artists the participant voted for. There is no per-participant normalization [S2].

### 3.6 "Start without waiting" [D20, S2]

*(Revised 2026-12-02: the majority threshold and escape hatch recorded earlier today were replaced by the rule below.)*

- **SR-START-01** The first build runs automatically when all participants are done, using the denominator in SR-START-02 [O-9, resolved].
  - "All participants done" is re-evaluated on "Done voting" **and** whenever a participant leaves or disconnects Spotify. If the leaver was the last one not done, the first build runs at that moment.
  - If everyone except the host leaves, the host alone behaves like a 1-person session: the first build runs when the host is done.
- **SR-START-02 (denominator)** For counting done participants, participants = those who connected Spotify and haven't left. Participants shown as "(left)" (including those who disconnected Spotify) don't count, in the denominator or as done. (Every participant has a connected Spotify account, FR-SES-01.)
- **FR-START-03** The host can tap "Start without waiting" at any time **after they have tapped "Done voting" themselves**, no matter how many others are done.
  - *Given* the host has not tapped "Done voting", *then* the button is disabled.
  - *Given* the host is done and 1 of 5 participants are done, *then* the button is enabled.
  - **Accepted trade-off:** the host may start before others vote. Late voters are included through the review banner (§3.7) and recalculation (§3.9).
- **FR-START-04 (done counter)** All participants see a done counter showing a **number only**, e.g. "2 of 5 done", never who hasn't finished. The host sees it next to the button; the others see it as a status line. This is where human judgment comes in.

### 3.7 Approval (review) [D4, S2]

- **FR-REV-01** The host sees the draft and can tap "Rebuild" as often as they like (new seed, no Spotify calls), then "Start playing".
- **FR-REV-02** If anyone joins or taps "Done voting" after the current draft was built, a banner shows "N changes since this build. Rebuild to include them". Rebuild always uses current votes.
  - *Given* pending changes, *when* the host taps "Start playing" without rebuilding, *then* the draft plays as shown and the remaining part is recalculated right after playback starts, so no change is ignored.

### 3.8 Playback and Premium [D1, D21, D23]

- **FR-PLAY-04 (Start playing)** When the host taps "Start playing", the playlist is created in the host's Spotify account, with the host's chosen name and `public: false`, and starts playing on the host's side [D1, D23], through the Web API Player endpoints called from an Edge Function (ADR 0001). *(2026-12-15, D23 revised:* Spotify ignores `public: false`, so the playlist is public and on the host's profile during the session; this is accepted. `public: false` is still sent, so the playlist is private if Spotify fixes that. Notes §1.9.) *(Mechanism decided 2026-12-15 in ADR 0001: Web API Player endpoints, server-side.)*
  - If "Start playing" fails and is retried, the retry must not create a second playlist: if one was already created **and the server knows its ID**, it is reused. *(Derived, approved with this rule.)*
  - ~~*(2026-12-15)* If the response to the create call is lost, the server does **not** search for the playlist. The host sees that an extra playlist may have been created and taps Retry. Reason: finding it needs `playlist-read-private`.~~ *(Replaced 2026-12-17, ADR 0005 §8 item 10, since `playlist-read-private` is now requested:)* at creation, a short random per-session marker goes into the playlist description (it is replaced at session end anyway, D23). If the create response is lost, the server lists the host's playlists (`GET /me/playlists`, paged) and looks for the marker. Found: that playlist is used. Not found: it creates again. Nothing from other playlists is stored or logged. *(Confirmed 2026-12-17 by probe test (h), notes §1.9: the marker comes back in `GET /playlists/{id}` and `GET /me/playlists`, also 5 minutes later. ADR 0005 §8.1 item 14.)*
- **SR-PLAY-07 (starting playback on an inactive phone)** Applies to every playback start the server issues: Start playing (FR-PLAY-04), host transfer (FR-HOST-05), an Extend that starts playback (FR-EXT-02) and their retries. Reason: after the playlist ends, or after a long pause, the host's phone becomes inactive (observed, notes §1.9 T5).
  - The start is sent without a device. On `404`, the server makes **one** `GET /me/player/devices` call. If it lists **exactly one** smartphone, the start is retried once with that device's ID. *(2026-12-15, ADR 0001: recognised by the HTTP status only, not by the `NO_ACTIVE_DEVICE` value the probe saw. That value is documented nowhere (no `reason` in any error schema, and the spec lists no `404` for this call), so relying on it could make this rule stop working without any error. A `404` on the retry with the device's ID leads to the message below.)*
  - Otherwise the host sees: "Open the Spotify app on your phone, then tap Retry here in VibeTogether." That covers an empty list, no smartphone, more than one smartphone, or `404` "Device not found" (seen after a long pause, when the phone can be missing from the device list until the Spotify app is opened). "Retry" repeats the same start, including this step.
  - The clock doesn't start until Spotify accepts a start (SR-PLAY-02). The session stays in its state until then, so joining and voting don't reopen.
  - **Accepted trade-off:** if the host presses Play in Spotify instead of Retry in VibeTogether, the music plays but the server doesn't know. The clock stays stopped, joining and voting stay closed, and no End / Extend screen comes when that music ends. The message says to tap Retry in VibeTogether for this reason.
- **FR-PLAY-05 (Premium)** Premium is detected at the first playback command. On a Premium-required error, a screen offers to transfer the host role. *(2026-12-15: Spotify gives no separate Premium error; "Premium-required" means a 403 that SR-SPOT-03 attributes to Premium or the device.)* If no Premium host is available, the session continues (voting, playlist) in `playback_blocked` with "Playback needs a host with Spotify Premium" [D21].
- **SR-PLAY-06 (editing the playing playlist)** During playback, changes only replace tracks that haven't played yet; an extension appends [D23]. No playback command is needed: the Spotify client picks up such edits within about 1 s, locked or not, without interrupting the playing track (observed, notes §1.9 T1–T3, definition §14 items 5, 11).
  - *(2026-12-17, [ADR 0005](adr/0005-session-concurrency.md) §8 item 9)* **Edit method: insert-first.** Every app edit inserts new tracks first, then removes the tracks that left the plan (by URI), then reorders the rest with the reorder call (`PUT /playlists/{id}/items` with `range_start` / `insert_before`). It never deletes first, so the upcoming part is never empty. A repair pass uses the same method. Probe test (g) (notes §1.9): a reorder on the playing playlist was shown as next after about 1.5 s (timed by hand) and played at the track change. **Accepted cost:** if a recalculation lands within about 1.5 s of a track change, one wrong track may play.
  - **Accepted trade-off: no safety margin before a track change.** A recalculation may edit the playlist at any time, including the last seconds of a track. Only an edit about 11 s before the actual change was tested; the last few seconds are untested. Worst case: the old next track plays, then gets removed, so a track that played isn't in the saved playlist.

- **SR-PLAY-08 (the host's manual edits win)** *(2026-12-17, ADR 0005 §8.2)* If the host adds, moves or deletes tracks in the Spotify app, the app never undoes it. The build rules (§4.6 duration rule, SR-RECALC-04 artist rule, SR-PLAY-01 no repeats) apply only to tracks the app chooses. Which operations count as "app edits" (and read the playlist first) is the table in ADR 0005 §8.2: Start playing (no read), recalculation, Extend, host transfer (reads the old playlist) and repair. Votes before "Done voting", opening screens, "Now playing", the clock and End session are not app edits and never cause a read.
- **SR-PLAY-09 (pinned tracks)** *(2026-12-17, ADR 0005 §8.2)* A track the host added or moved is pinned, per session.
  - Positions count from the start of the playlist, played tracks included. Pins are stored by which track; the pinned position is taken from the real playlist at every read, never computed by shifting numbers.
  - A track the server never added in this session is host-added: it joins the plan at its position with its duration, so the clock stays right. The server keeps a per-session list of the tracks it added.
  - "Moved" is detected by relative order (the fewest tracks whose order changed), so a delete that shifts later tracks up doesn't mark them as moved.
  - A track the host deleted never returns in this session (a blocked list); its old slot is not locked. Moving a pinned track again gives it its new position at the next read.
  - ~~**Open (2026-12-17, ADR 0005 question 12, definition §14 item 22):** songs added to Spotify's play queue play between playlist tracks without being in the playlist.~~ *(Decided 2026-12-17, ADR 0005 §8.1 item 16:)* **a Spotify Jam, and songs added with "Add to queue", are an accepted cost, like pauses and skips.** The server doesn't read the play queue and doesn't pin queued songs (probe test (h), notes §1.9: playback follows the queue, a guest's reorder survives our edits, the API can't edit the queue, nothing marks hand-queued songs, the playing URI can differ, and the queue has no documented maximum). The host gets a hint that says what to do, along the lines of "If you use a Jam, turn off 'Let others change what's playing' so the order stays the votes' order" (wording and placement in stage 4; no code or Spotify calls). **Accepted cost:** during a Jam, the app's list and the music can be in different orders, and the clock can run ahead.
- **SR-PLAY-10 (detecting the host's edits)** *(2026-12-17, ADR 0005 §8.2)* The host has a button "I changed something in the queue", visible throughout playback. The button is **host only** (ADR 0005 §8.1 item 17): it reads the playlist, which only the host can change; Jam guests change only the queue (probe test (h)), so on a participant's screen it could never detect anything. Tapping it reads the playlist, compares it with the session's tracks, records the manual edits (what changed, tap time) and updates the plan and the clock. *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §8.1 item 6:)* the record is the counts of added, moved and deleted tracks in that job's result, and the job's creation time is the tap time; there is no separate edit history. The edits' effect is kept in the session's tracks (pinned) and blocked tracks. The read before every app edit records manual edits too, so a forgotten tap never loses them; only the display lags. There is no automatic read when the host returns to the app (possible post-MVP idea, §10). Playlists longer than 100 tracks are read page by page (`GET /playlists/{id}/items`, needs `playlist-read-private`, FR-ACC-02).
  - ~~**Open (ADR 0005 question 10):** how the edit removes only the app's copy.~~ *(Decided 2026-12-17, ADR 0005 §8.1 item 13:)* a track that has another copy in the playlist is never deleted. The app's copy stays where it is and counts as pinned in that recalculation: it keeps its position, and its duration is subtracted from the time to fill. The host's copy, played tracks and the playing track are never touched. **Accepted cost:** a track the votes dropped can still play, only when the host added a copy of it.

- **SR-PLAY-01 (no repeats)** A track never appears twice in the session playlist. A track already played, or already in the playlist outside the part being rebuilt, is never added again by an extension or a recalculation. A recalculation may re-pick tracks from the upcoming part it is replacing (approved 2026-12-07).
- **SR-PLAY-02 (elapsed playback = clock time)** The server measures elapsed playback in clock time from the last playback start it issued itself (Start playing, host transfer, or an Extend that starts playback, FR-EXT-02). It receives no position reports from the host's app. This is the meaning of "last confirmed playback position" in SR-HOST-09, which is now the general rule [O-16].
  - The clock starts only once Spotify **accepts** a playback command. A failed first start, for any reason (Premium required, no available device, etc.), doesn't start it [O-17].
  - Time in `playback_blocked` counts as played only after playback has started successfully once in the session.
  - The clock **stops at the end of the playlist**: waiting on the End / Extend screen doesn't count as elapsed. It continues when an extension is applied (FR-EXT-02): from the start of the extension if the Extend starts playback, or from the end of the old playlist at the moment the Extend is confirmed if it only appends.
  - When an Extend starts playback from the first new track, the clock **jumps** to the start of the extension: all earlier tracks count as played, even if unheard [O-18]. Reason: the server issued that start, so it knows the position; keeping the old position would leave the clock behind the music (silence with no End / Extend screen), and it is consistent with skips counting as played.
  - Reason: the most common case is a locked host phone, where nothing can report (not even App Remote).
  - **Accepted trade-off:** pauses, skips and time in `playback_blocked` aren't seen and count as played, so the group may get less music than the duration. Extend (FR-EXT-01) compensates.
  - **Accepted trade-off (Crossfade drift, 2026-12-14):** with Crossfade on in the host's Spotify app, the next track starts about the crossfade length before the previous track's nominal end. The clock counts full durations, so it falls behind the music by that much per track change, about 2 minutes over 60 minutes at 8 s. The End / Extend screen and the close of joining and voting then come late. Until they come, there is silence (Autoplay off) or tracks outside the playlist (Autoplay on). With Crossfade off we expect no drift (not tested). Observed with Crossfade at 8 s and Automix on, notes §1.9.
- **SR-PLAY-03 (current track at recalculation)** On every recalculation (all SR-RECALC-01 triggers, including host transfers), the server makes **one** `GET /me/player` call, used only to find the track actually playing so it is never replaced (SR-RECALC-03). Elapsed time stays clock time. No polling.
  - If the call fails (429, quota, network), the recalculation is not blocked; it falls back to the clock estimate.
  - A transfer after a token failure makes no call (no token); the SR-HOST-09 estimate applies.
  - If the response has a track from our playlist, that is the current track, **even when paused** (`is_playing` false).
  - The current track is matched on the **track**, never on the context alone: with Autoplay on, `context` still names our playlist while a foreign track plays (observed, notes §1.9 T5b).
  - If the response is empty, or shows a track that isn't in the session playlist, the clock estimate is used.
  - Uses the Web API mechanism, decided in ADR 0001 (2026-12-15).
- **FR-NOW-01 ("Now playing", host only)** The host's screen shows the current track's cover art (resized only, Terms IV.2.1.2: "You may adjust the size of metadata or cover art as necessary"), track name, artist, a link back to Spotify and Spotify attribution. Reason: Policy §II.5 says no playback of Spotify Content without showing relevant cover art and metadata in the app (our reading, not legal advice; the Policy doesn't address playback happening in the Spotify app). The data source is the clock estimate (decided 2026-12-15 in ADR 0001; no App Remote). "Now playing" for all participants is a future idea (§10).
  - *(2026-12-15)* The current track comes from the clock estimate (SR-PLAY-02) and the playlist. The fresh album image from a `GET /me/player` response is used only when such a response is already available (a recalculation, SR-PLAY-03; no polling). Otherwise the cover URL stored for the session is used, with a placeholder if it fails to load. *(Details decided 2026-12-15, ADR 0001 §8:* the host's phone computes the current track with the same pure clock function as the server (`currentTrackAt`, injected `Clock`), from the last accepted start and the playlist, with no Spotify calls. The stored cover URL of that track is replaced by the fresh image when a recalculation's `GET /me/player` returned our track. ~~Where the shared function lives is the core-placement ADR.~~ *(2026-12-16, [ADR 0002](adr/0002-shared-clock-function.md):* `currentTrackAt` exists in Dart on the phone and in TypeScript on the server, both checked against the shared test vectors in `contracts/clock/current_track_at.json`. Its input is the server's stored clock anchor, and the phone's `Clock` is corrected by the server's time once per visit of the session screen.)) Album cover URLs are stored only for the session and deleted with it. Playlist image URLs are never stored (they expire in less than a day, notes 1.6). A later test session checks whether covers still load after a few hours; if they expire quickly, a re-fetch on load failure is added.

### 3.9 Recalculation [D20, S2]

- **SR-RECALC-01** Triggered when a new participant taps "Done voting", or an existing participant changes votes or language selections and taps "Done voting" again; also right after "Start playing" when the draft had pending changes (§3.7), and on every host transfer during playback (FR-HOST-05). Not run while updates are paused (§2.4).
- *Joining is not a trigger:* a new participant's pool is included in the next build or recalculation, whatever triggers it (SR-POOL-01).
- **SR-RECALC-02** Rebuilds only the not-yet-played part, to fill the remaining time (duration minus elapsed playback) under the duration rule in §4.6.
- **SR-RECALC-03** Played tracks and the **currently playing track** never change. The current track is found as in SR-PLAY-03.
- **SR-RECALC-04** The first new track after a recalculation is not by the currently playing artist, unless unavoidable.
- **SR-RECALC-05** There is no manual rebuild during playback [D4].
- **SR-RECALC-06 (hole filling with pinned tracks)** *(2026-12-17, ADR 0005 §8.2)* A recalculation (1) finds the holes: upcoming positions that are not pinned (SR-PLAY-09); (2) fills the remaining time minus the durations of upcoming pinned tracks, under §4.6 (overrun up to `MAX_OVERRUN_MINUTES`); (3) builds queue B for that time with the normal rules; (4) puts B's tracks into the holes in order, and any left after the last hole go after the last pinned track; (5) if B runs out before a pinned track, the remaining holes close and the pinned tracks move up in their order (a pinned track is never deleted and never moves later); (6) removes old tracks in holes that weren't chosen again, after adding (SR-PLAY-06).
  - *Example:* `1 2 3 4` with 1 and 3 pinned, B = `[x, y, z]` → `1 x 3 y z`.
  - **Accepted trade-offs:** a pinned track plays at the same position, not at the same time; the app's rules aren't checked across a pinned track's boundaries.

### 3.10 Host transfer [D22 as revised 2026-12-02]

*(Revised 2026-12-02: no automatic transfer and no Spotify-based presence checks; replaces D22's "automatic to the earliest joiner".)*

- **FR-HOST-01 (Transfer host)** The host can tap "Transfer host" at any time and choose a successor. A host who wants to leave early uses it.
- **FR-HOST-02** Leaving, disconnecting Spotify or deleting the account while hosting requires choosing a successor first.
- **FR-HOST-03 (Take over as host)** Every participant other than the host always has a "Take over as host" button.
  - The button shows the note "Hosting requires Spotify Premium", as next to "Create session" [D21, O-11]. Premium can't be checked in advance; a non-Premium taker is handled by the D21 flow.
  - **Case 1, host token known to have failed** (SR-TOKEN-01, updates paused, §2.4): *when* Dana taps it, *then* the role moves to Dana **immediately** through the normal transfer (FR-HOST-05): no request, no Keep / Hand over, no countdown [O-14]. Reason: without a token the host can't manage the playlist, so there is nothing to decline, and waiting only leaves the music unmanaged.
  - **Case 2, any other case** (the host's phone is locked, off or offline, or the app is closed, and the token is valid or not yet known to have failed): the request flow below applies. Reason: the server can't tell whether the host is still there.
  - No extra checks or Spotify calls decide the case: the server learns about a token failure only when it already uses the token (e.g. for a recalculation). If the token was revoked but the server hasn't found out yet, case 2 applies; in that rare case the transfer waits up to 60 seconds.
  - *(Case 2)* *When* Dana taps it, *then* the host gets an in-app request "Dana wants to take over as host. Keep / Hand over", and everyone sees the request with a countdown of `TAKEOVER_RESPONSE_SECONDS = 60`. *(2026-12-23, [ADR 0007](adr/0007-realtime.md) §8.1 item 5:)* each phone computes the countdown from the request time (server clock, ADR 0002); a phone that missed the signal notices the request within `RESYNC_CHECK_SECONDS = 15`, so the host sees it with at least 45 s left.
  - *When* the host taps "Hand over", **or** does not answer within 60 seconds, *then* the role moves to Dana through the normal transfer (FR-HOST-05).
  - *When* the host taps "Keep", *then* the request is declined and Dana cannot send another request for `TAKEOVER_COOLDOWN_SECONDS = 120`.
  - *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §8.1 item 4, §5.1 points 17–18, 22:)* when the 60 seconds are over, the phone that asked calls the server, which decides by its own clock. If that phone is locked or offline, the one-minute sweeper does it, so the transfer can start up to a minute late. A "Keep" that arrives after the 60 seconds is refused and starts the transfer.
- **FR-HOST-04** Only one takeover request can be pending at a time. While one is pending, others see "Dana asked to take over" and cannot send another.
- **FR-HOST-05 (transfer effect)** Applies to every host transfer (Transfer host, Take over as host, leaving, disconnecting, account deletion, token failure). A new playlist is created in the new host's account:
  - It contains **every track played so far**, as history.
  - Its **upcoming part is rebuilt from current votes** (recalculation rules, §3.9), not copied from the old playlist, so votes made while updates were paused are not lost and no queue is needed.
  - **Total duration never shrinks:** the upcoming part fills the remaining time (session duration minus elapsed playback) under the duration rule in §4.6 (the target is a minimum, overrun up to `MAX_OVERRUN_MINUTES`). *Example:* a 60-minute session transferred after 15 minutes gets the 15 played minutes plus at least 45 minutes of upcoming tracks, about 60 minutes in total.
  - Playback continues from the next track on the new host's side. The old host's playlist is handled by the old host's toggle (saved with its name, or removed from their library), before their tokens are deleted if they are disconnecting. The new host is asked whether to save at session end; the default is the original host's choice [D22].
- **Accepted trade-off:** a host whose phone is locked can't answer, so the role may move even though playback is fine. The people in the room decide whether to tap.
- **FR-HOST-06 (definitive token failure)** If the host's token refresh fails definitively (SR-TOKEN-01), it is handled like a host disconnect: the host's app asks them to choose a successor; otherwise anyone can use "Take over as host" (case 1, immediate).
  - **SR-HOST-09 (played estimate)** Since the server can't see the old host's playback after the failure, it **estimates** what was played: it assumes the old playlist kept playing in order from the **last confirmed playback position** (the last playback start the server issued, SR-PLAY-02) plus the clock time passed since then (not since the failure was detected, which can be much later). Tracks whose estimated end is before the transfer count as played, and the new host continues from the **estimated next track** [O-15]. There is no manual correction of the estimate.
  - If the estimate passes the end of the playlist, the session goes to `finished_playback` and the new host sees End / Extend.
  - Elapsed playback is clock time, as everywhere (SR-PLAY-02), so a pause on the old host's side counts as played time.
  - *(2026-12-17, ADR 0005 §5 derived point, approved)* The transfer uses the session's track table as last recorded (no token to read the old playlist). **Accepted cost:** manual edits the old host made in Spotify after the server's last read are not carried over to the new host.
  - **Accepted trade-off:** if the old host had paused, some tracks nobody heard are treated as played. A skipped unheard track is preferred over a track playing twice.
  - **Known limitation:** with the token gone, the old host's save/remove toggle can't be applied, so their playlist stays in their account as it is (public and on their profile since D23's 2026-12-15 revision, without the description).
- **FR-HOST-07 (lone host)** If the host is alone (SR-START-02 denominator: "(left)" participants don't count), leaving, disconnecting Spotify or deleting the account **ends the session** through the normal end flow [D12]: the save/remove toggle is applied first, then tokens are deleted if they are disconnecting [O-12].
  - The app first confirms: "You're the only one here. Leaving ends the session."
  - A lone host's definitive token failure also ends the session, with the FR-HOST-06 limitation.
- **FR-HOST-08 (updates paused)** While the host's token is gone (FR-HOST-06) and no one has taken over, everyone sees: "Playlist updates are paused until someone takes over as host." What is allowed meanwhile is in §2.4 [O-13].

### 3.11 Session end and extension [D12 as revised 2026-12-06, D23]

- **FR-EXT-01 (Extend)** Host only. Available in every state where the host's token works: `playing`, `playback_blocked`, `finished_playback`. Not while updates are paused (§2.4) [O-3].
  - Applies immediately: new tracks are **appended at the end**; the upcoming part is not touched. Whether playback is also started is decided by FR-EXT-02.
  - An extension **increases the session duration** by the minutes the host chose, or by the minutes actually added if the pool couldn't fill them, so the next recalculation (duration minus elapsed) can't delete it.
  - Lengths: `DURATION_STEP_MINUTES = 5` steps, from 5 to `MAX_EXTENSION_MINUTES = 60` per extension. Repeatable. No undo (extend-only, D23). Picker style (e.g. a wheel) and placement are for the UI/UX stage (stage 4).
  - The picker offers only lengths the **remaining eligible pool** can fill (pool tracks in the selected languages not already in the playlist), computed when the host opens it. No Spotify calls (durations are already known).
  - *Given* the pool changed meanwhile, *when* the host confirms, *then* as much as possible is added (SR-BUILD-62) and the confirmation states the minutes actually added.
  - *Given* less than 5 minutes are available, *then* the button is disabled with "No more tracks to add. New participants who join will add tracks."
  - After applying, only the host sees a confirmation ("X minutes added"), and the picker resets.
  - The appended part follows the build rules (§4) for its length, including the duration rule (§4.6) and no repeats (SR-PLAY-01).
- **FR-EXT-02 (playback check on Extend)** In `playback_blocked`, an Extend **only appends**: no `GET /me/player` call and no playback start, since playback can't work without a Premium host. In `playing` and `finished_playback`, on confirming an Extend the server makes **one** `GET /me/player` call (opening the picker still makes none):
  - A track from our playlist, playing or paused → only append.
  - A track that isn't in our playlist (e.g. Autoplay; matched on the track, SR-PLAY-03) → append **and start playback from the first new track**.
  - Empty response (`204`, nothing playing) → append **and start playback from the first new track**. In the probe, `204` appeared only when nothing was playing: after the playlist ended, and after a long pause (notes §1.9 T5). *(Decided 2026-12-14.)* Reason: with Crossfade drift (SR-PLAY-02), the clock can say the playlist hasn't ended while the music already has, and an append-only Extend would then leave silence through the whole extension.
  - A failed call (no information) → decide by the clock estimate: if it has reached the end of the playlist, append and start from the first new track; otherwise only append.
  - **Accepted trade-off:** after a long pause in the middle of the playlist, a `204` also starts the extension, so the unheard tracks are skipped and count as played (consistent with O-18).
  - If the start fails because the phone is inactive, SR-PLAY-07 applies. The extension stays appended, and the clock stays stopped until a retry is accepted.
  - **Accepted trade-off:** after a long pause, or if the host switched to their own music, the guess can be wrong.
  - Uses the Web API mechanism, decided in ADR 0001 (2026-12-15).
  - **Clock effect:** if playback is started, the clock jumps to the start of the extension and all earlier tracks count as played (SR-PLAY-02, O-18). If the clock had stopped at the end of the playlist (`finished_playback`) but the Extend only appends (a track from our playlist is still shown, e.g. the host paused earlier), the clock resumes from the end of the old playlist at the moment the Extend is confirmed. No extra calls. **Accepted trade-off:** the clock may then run a few minutes ahead of the music.
- **SR-CONC-01 (no interference)** Extensions and recalculations must not interfere: neither may overwrite the other's result, and the same computation must not run twice. ~~How is a stage 3 decision (§11).~~ *(2026-12-17, [ADR 0005](adr/0005-session-concurrency.md) §8.1:)* every operation that changes the plan or the playlist (first build, Rebuild, Start playing, recalculation, Extend, host transfer, End session, the "I changed something in the queue" button and repairs) is a job in a per-session queue run by one runner at a time; recalculation requests collapse into one pending job; host actions carry a request ID, so a repeated tap runs once. Host actions wait up to 25 s for their result, then show that the work is still running; "Done voting" returns at once. End session waits for the running job and cancels pending playlist jobs.
- **FR-END-01 (End/Extend screen)** When playback finishes (`finished_playback`), the host sees "End session" / "Extend" [D12].
- **FR-END-02 (End session)** The host can end the session at any time. Ending doesn't touch the player: the music keeps playing in Spotify. The confirmation says: "The music will keep playing in Spotify."
- **FR-END-03 (save on mid-session end)** If the session ends before the playlist finished and the save toggle is on, the whole playlist is saved as it is, including unplayed tracks [D23]. Trimming unplayed tracks is a future idea (§10).
- **SR-END-04 (inactivity)** 12 hours without activity ends the session [D13, D16]. Track changes on the host's side are **not** activity (the server can't see them); this is safe because the duration is at most 180 minutes and every extension or other write resets the 12 hours.

### 3.12 Playlist lifecycle and "My playlists" [D23, D24]

- **SR-LIFE-01 (during the session)** ~~The playlist is private (`public: false`) from creation to session end.~~ *(Revised 2026-12-15:)* The playlist is created with `public: false` and the host's chosen name. Spotify ignores `public: false` (on create, via `PUT` and with `collaborative: true`; notes §1.9), so the playlist is public and appears on the host's profile during the session; this is accepted. The app never relies on the create response or a `2xx` status for `public`: only a `GET /playlists/{id}` shows the real value [D23].
- **SR-LIFE-02 (save toggle on)** At session end the playlist gets its name, is made public (`PUT /playlists/{id}` with `public: true`, then a `GET` to confirm; *2026-12-15*; if the `GET` still shows `public=false`, the `PUT` is retried **once** and checked with another `GET`; if it is still not public, the host sees "We couldn't make the playlist public. You can do it in the Spotify app.", because D24 links only work for participants on a public playlist; the outcome is logged either way), gets the description "Created with VibeTogether · <date> · <N> participants" (N = everyone who took part up to that point), and only its link is stored [D23, D24]. *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §8.1 items 5 and 8:)* "only its link" means no tracks: the "My playlists" entry stores the link, the name and the date (FR-MYPL-01). The host's message is kept until shown in a per-user outcome row (`session_outcomes`), written in the same transaction that ends the session, so it also reaches a host whose End call returned "Still working" and the ends nobody waited for (FR-HOST-07, SR-END-04); the app reads its own row and the server deletes it once the message is shown.
- **SR-LIFE-03 (save toggle off)** At session end the playlist is removed from the host's library (`DELETE /me/library` with the playlist URI) [D23]. *(2026-12-15:)* the playlist leaves the host's public profile a few minutes later, not at once (notes §1.9, test (e)).
- **SR-LIFE-04** Every session end applies the toggle: End session (FR-END-02), lone host leaving (FR-HOST-07) and 12-hour inactivity (SR-END-04), as long as the host's token works. *(Derived for inactivity.)* Without a working token the playlist stays as it is (FR-HOST-06 limitation).
- **FR-MYPL-01 ("My playlists")** Each user sees links to all saved playlists from sessions they participated in (as host or not), showing only playlist name, date and participant count, never who participated [D24]. *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §8.1 item 5:)* each entry shows the **playlist name and date** only; no participant count. Stored: the link, the name and the date, set at session end, plus the participants' app account IDs. The playlist's description in Spotify is unchanged (SR-LIFE-02).
  - Stored: the playlist link + app account IDs of participants *(wording clarified 2026-12-15)*, used only to decide who sees the entry. Exactly one link per session: after a host transfer, the session's latest saved playlist; if the last host chose not to save, the previous host's saved playlist [D24].
  - If that playlist's owner disconnects Spotify or deletes their account, the entry disappears for everyone (no fallback). A user's entries are deleted when that user disconnects or deletes their account [D24].
- **FR-MYPL-02 ("Save to my Spotify")** At session end each participant can add the saved playlist to their own library (`PUT /me/library`; to test, definition §14 item 3) [D24]. *(Derived: also offered on each "My playlists" entry.)*

### 3.13 Track sources [D11 as revised in PR #4]

- **FR-SRC-01** Each track has a small "Track sources" button, placed next to the cover art, never on it (Branding Guidelines).
- **FR-SRC-02** It opens participant names in two groups: "Voted for this artist" and "Has this track in their music" (in their session pool). Nothing else: no ranks, numbers, weights, scores, language or explanation text.
- **FR-SRC-03** A fallback track (from a zero-vote artist) shows only the second group.
- **FR-SRC-04** A participant who left is listed with "(left)" in both groups.
- **FR-SRC-05** A participant who disconnected Spotify is removed from the second group and listed with "(left)" in the first.
- **FR-SRC-06** A participant who deleted their account is shown as "a former participant" in the first group and removed from the second.
- **FR-SRC-08 (host-added track)** *(2026-12-17, next to D11; ADR 0005 §8.1 item 12)* A track the host added in the Spotify app (SR-PLAY-09) shows only the label "Added by the host" instead of the two groups. Exact wording and design in stage 4.
- ~~**FR-SRC-07** Demo Mode shows the same button with persona names.~~ *(Postponed 2026-12-16 with Demo Mode; kept in §10.1.)*
- UI wording ("in their music" vs. other) is decided in the UI/UX stage (stage 4); it must not call the pool the user's "library".

### 3.14 Data lifecycle and deletion [definition §9, D15, D16, D17]

- **SR-DATA-01 (session end)** Participant listening data (pools), the shared artist list, language selections, votes, participant rows and the join code are deleted at session end (host action or cleanup job). *(2026-12-17, ADR 0005:)* so are the session's jobs, its track rows (URI, position, pinned, added by the server) and its blocked tracks. *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §6.6:)* in table names: one SQL function (`record_ended`) first writes the `saved_playlists` entry with its members (if saved) and the host's `session_outcomes` row, then deletes the `sessions` row (which holds the join code); the delete cascades to `session_runtime`, `session_participants`, `votes`, `language_selections`, `catalog_tracks`, `pool_entries`, `pool_signals`, `session_tracks`, `blocked_tracks` and `session_jobs`. *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §5.1 point 15:)* unsubmitted choices on a phone are deleted by the app when it finds the session gone; on a phone where the app is never opened again they stay until it is uninstalled (**accepted**).
- **SR-DATA-02 (disconnect / delete)** On Disconnect or Delete account, the user's tokens and Spotify Personal Data are deleted **immediately and synchronously**; the cleanup job is only a safety net (Policy §I.1.2, Terms V.8, Appendix A.5: within 5 days at most). Their tracks stay in the playlist (D19).
- **SR-DATA-03 (cleanup job)** One scheduled job (`pg_cron`, e.g. hourly; availability to verify, definition §14 item 8) with two independent, idempotent steps: (1) end sessions after 12 hours without activity; (2) delete dormant tokens (SR-TOKEN-02) [D16, revised 2026-12-07]. (The corrections step left with manual correction, §10.) *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §6.6:)* step 1 queues an End job for each session whose `last_activity_at` is more than 12 hours old (SR-END-04); step 2 deletes token records whose `last_participated_at` is more than 30 days old or whose `authorized_at` is more than 180 days old, skipping users in an active session. Expired OAuth states and old 403 events need no step (each new one replaces or trims them). *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §5.1 point 21:)* a third step deletes `pg_cron`'s own run history (`cron.job_run_details`) older than 7 days, because nothing else does.
- **SR-DATA-04** Logs never contain listening data. The internal ranking score is never stored (SR-BUILD-42).
- **SR-DATA-05** Saved playlist links and their participant lists follow D24 (FR-MYPL-01). The app account lives until the user deletes it.

### 3.15 Demo Mode (postponed to after the MVP)

*(2026-12-16)* Demo Mode is **not in the MVP**. Its requirements (FR-DEMO-01, -02, -04, -05, -07, -08, SR-DEMO-03, SR-DEMO-06) are kept unchanged, with their IDs, in **§10.1**, so it can be added later. Recruiter access is a demo video, a README with screenshots and a live demo in the interview (definition D6).

---

## 4. Build algorithm

All rules in this section are system rules (`SR-BUILD-*`). Inputs: the session pool (every fetched pool, done or not, SR-POOL-01), done participants' votes and language selections, the target duration, the seed, and (for recalculation) the played tracks and the currently playing track.

### 4.1 Principles

- **SR-BUILD-01** The algorithm is deterministic for a given input and seed. Candidates are sorted deterministically **before** the seed is applied.
- **SR-BUILD-02** The seed affects only tie-breaks, choices among similar candidates, and ordering. It never changes weights, slot counts or language shares.
- **SR-BUILD-03** Every tunable value is a named constant (§4.10).
- **SR-BUILD-04** The algorithm stays simple and testable. (Explaining every track is no longer a constraint, since Track sources shows only names.)
- **SR-BUILD-05 (a track's artist)** *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §8.1 item 4)* A track that lists several artists counts for the artist listed first in Spotify's response, whatever that artist's role, everywhere this document says "the artist" of a track (the shared artist list, votes, weights and slots, no artist twice in a row, Track sources). Spotify doesn't document what the order means; it is accepted as is. Combinations ("A + B" as their own category) were rejected.

### 4.2 Artist weight

- **SR-BUILD-10** For an artist with at least one vote:
  `weight = votes + OVERLAP_BONUS × (overlap − 1) + INTENSITY_FACTOR × intensity`
  - `votes`: number of participants who voted for the artist.
  - `overlap`: number of participants with the artist in their pool.
  - `intensity`: the artist's aggregated combined score (§4.5) divided by the highest artist score in the session, so 0–1.
  - `OVERLAP_BONUS = 0.5`; `INTENSITY_FACTOR = 0` (**off**; turned on only after the simulation harness shows results).
- **SR-BUILD-11** The overlap bonus and the intensity component apply **only to artists with at least one vote**. Zero-vote artists have weight 0 and are used only as fallback (§4.7) [D20].

### 4.3 Language shares

- **SR-BUILD-20** A language nobody (among done participants) selected is filtered out [D20].
- **SR-BUILD-21** Each selected language's share is proportional to how many participants selected it [D20]. Shares are measured in **number of tracks** [O-5].
- **SR-BUILD-22** A track's language is its auto-detected script bucket (SR-LANG-02).
- **SR-BUILD-23 (unit)** All fairness shares (between languages, and between artists within a language) are counted in tracks. Reason: people notice how many songs an artist or a language got, not how many minutes. **Accepted trade-off:** a language or an artist with long tracks takes more playing time than its share. Everything that measures time stays in minutes: session duration, overrun window (§4.6), Extend, elapsed playback.

### 4.4 Slot allocation

- **SR-BUILD-30** Split the **tracks** of the build by language shares; then, within each language, allocate track slots to artists in proportion to weight (SR-BUILD-10). The duration rule (§4.6) decides how long the build is, so the number of tracks is not known in advance: the shares apply to however many tracks the build ends up with.
- **SR-BUILD-31** Allocation is per **artist × language**, since one artist can have titles in different scripts (SR-LANG-01).

### 4.5 Combined track score

- **SR-BUILD-40** For each appearance of a track in a participant's top list (short, medium or long term), add `51 − rank` points. The three time ranges have equal weight. Sum across all participants and time ranges.
- **SR-BUILD-41** For each participant who has the track in recently played **and in none of their three top lists**, add `RECENT_ONLY_POINTS = 10`. Repeats within one participant's recently played count once.
- **SR-BUILD-42 (limits)** The score, and any artist intensity derived from it:
  1. is computed in memory during a build only, then discarded;
  2. is never stored in the database;
  3. is never shown to anyone (including in Track sources);
  4. is never exported or sent anywhere;
  5. is used only to select and order tracks within the current session.
  (Recorded as a conscious risk decision in notes §4.1, PR #4.)

### 4.6 Duration

- **SR-BUILD-50** The target is a **minimum**. The result is at least the target and at most `MAX_OVERRUN_MINUTES = 5` over, preferring the closest result above the target. Tracks are never shortened.
- **SR-BUILD-51** If no combination lands inside the window but the pool can reach the target, take the closest result above the target, even if more than 5 minutes over.
- **SR-BUILD-52** The same rule applies to the first build, rebuilds, recalculation (remaining time) and extensions.
- **SR-BUILD-53** Within the window, slot proportions take priority over hitting the target exactly.

### 4.7 Shortfall order

- Shortfalls against a share (SR-BUILD-60, 61, 63) are counted in **tracks**; the minimum duration (SR-BUILD-62) stays in minutes.
- **SR-BUILD-60** Voted artists' tracks are not enough → fill with zero-vote artists (fallback below). No group message; such tracks show only the second Track sources group.
- **SR-BUILD-61** A language is still short after all its tracks (including fallback) → redistribute the shortfall to the other selected languages, and show the group a message that the language split changed.
- **SR-BUILD-62** The whole eligible pool, in all selected languages, can't reach the minimum duration → build as long as possible and show the thin-pool message.
- **SR-BUILD-63 (fallback order)** Zero-vote artists are ordered by overlap, then the track selection order (§4.8), and added **one track at a time, round-robin**, until the shortfall is covered. Overlap here only orders the fallback; it is not a weight bonus.

### 4.8 Track selection within an artist's slots

- **SR-BUILD-70** Candidates are ordered by: (1) number of participants' pools containing the track (more first); (2) combined score (§4.5); (3) among **similar** scores, the **least-represented participant** (soft tilt); (4) the seed.
- **SR-BUILD-71 (similar)** A candidate is similar if its score is within `SIMILAR_SCORE_TOLERANCE = 10%` of the best remaining candidate's score.
- **SR-BUILD-72 (representation)** A participant's representation = the **number of tracks** in that participant's pool among every track that stays in the playlist (played, current and, on an Extend, the untouched upcoming tracks) plus the tracks already chosen earlier in the same build. A track in several pools counts for each of them [O-5].
- **SR-BUILD-73** The tilt never changes slot counts or language shares.

### 4.9 Ordering

- **SR-BUILD-80** Priority: (1) slot counts and duration are fixed; (2) no artist twice in a row, unless unavoidable; (3) languages mixed throughout. The order is decided with the seed.
- **SR-BUILD-81** After a recalculation, the first new track is not by the currently playing artist, unless unavoidable (= SR-RECALC-04).

### 4.10 Named constants

| Constant | Value | Section |
|---|---|---|
| `OVERLAP_BONUS` | 0.5 | 4.2 |
| `INTENSITY_FACTOR` | 0 (off) | 4.2 |
| `RECENT_ONLY_POINTS` | 10 | 4.5 |
| `RANK_POINTS_BASE` | 51 (points = base − rank) | 4.5 |
| `SIMILAR_SCORE_TOLERANCE` | 10% | 4.8 |
| `MAX_OVERRUN_MINUTES` | 5 | 4.6 |
| `TAKEOVER_RESPONSE_SECONDS` | 60 | 3.10 |
| `TAKEOVER_COOLDOWN_SECONDS` | 120 | 3.10 |
| `MIN_SESSION_MINUTES` / `MAX_SESSION_MINUTES` | 15 / 180 | 3.2 |
| `DURATION_STEP_MINUTES` | 5 (session duration and extensions) | 3.2, 3.11 |
| `DEFAULT_SESSION_MINUTES` | 60 | 3.2 |
| `MAX_EXTENSION_MINUTES` | 60 | 3.11 |

---

## 5. Edge cases and errors

Items marked *derived* follow from existing rules and were approved on 2026-12-07.

| Case | Required behaviour | Source |
|---|---|---|
| Access token expired | Refreshed server-side about a minute before expiry; invisible to users. A `401` triggers one renew and one retry; a second `401` is definitive (SR-TOKEN-01). | D15, SR-TOKEN-01 |
| Refresh token rejected (`invalid_grant`) | Definitive only for the refresh token still stored; a lost refresh race uses the new token. Definitive: the participant leaves as on disconnect; a host follows FR-HOST-06. | SR-TOKEN-01, SR-TOKEN-03 |
| `invalid_client` from any token request | Never disconnects anyone: tokens kept; app-wide flag that blocks token requests only. | SR-TOKEN-01, SR-SPOT-02 |
| Transient Spotify failure (network, 5xx) | Retried once, after 1 s, only for repeatable calls (§11, ADR 0004); appends and playlist creation are never retried blindly. Never removes anyone. | SR-TOKEN-01, §11 |
| 429 rate limiting (no `reason`) | Up to 3 retries, each only if `Retry-After` is at most 5 s, with at most 10 s of waiting per logical operation; otherwise a typed "rate limited, retry after N s" error and the user can tap Retry. The app adds no automatic retries. Never removes anyone. | §11 (decided 2026-12-15) |
| Personal-tier quota exceeded (429 with `reason` `QUOTA_EXCEEDED`; numbers unpublished, notes §5 item 4) | **Never retried automatically** (Spotify's rule, notes 1.10); users see that Spotify is busy and can retry later. Never removes anyone. | §11 (revised 2026-12-15) |
| `GET /me/player` fails | Recalculation and Extend continue on the clock estimate. | SR-PLAY-03, FR-EXT-02 |
| Premium-required error at first playback | Offer host transfer; otherwise `playback_blocked`. Clock doesn't start. | D21, SR-PLAY-02 |
| Phone inactive or not found at a playback start (first start, host transfer, Extend after the end, after a long pause) | One device lookup and retry; otherwise "Open the Spotify app on your phone, then tap Retry here in VibeTogether". Clock doesn't start until a start is accepted. | SR-PLAY-07, SR-PLAY-02 |
| Playlist creation fails at "Start playing" | The session stays in `review`; the host can retry; a retry reuses a playlist already created if its ID is known; if the response was lost, the host is told an extra playlist may exist (FR-PLAY-04). | approved 2026-12-07, revised 2026-12-15 |
| A playlist edit fails part-way (e.g. remove succeeded, add failed) | Retried until the playlist matches the build, with a **limited** number of retries so a failing edit doesn't burn the quota. *(2026-12-17, ADR 0005 §8.1 items 7–8:)* up to 2 repair passes right away, using the same insert-first method (read, compare, add, remove, reorder). After that: the session is marked out of sync and the host sees a short notice; after 3 minutes one automatic repair; if that fails, a "Try again" button for the host (wait between taps 1 min, doubling, at most 10 min, reset by a successful repair; enforced on the server; disabled while the app-wide flag is on; hidden while a repair runs; one tap = one pass). Every later playlist job repairs first. Extensions and recalculations never overwrite each other. | SR-CONC-01 |
| The host adds, moves or deletes tracks in the Spotify app | Never undone. Added and moved tracks are pinned; deleted tracks never return in the session; recorded at the next app edit or when the host taps "I changed something in the queue". | SR-PLAY-08…10, SR-RECALC-06 |
| A Spotify Jam, or songs added with "Add to queue" | Accepted cost: the queue isn't read and queued songs aren't tracked. The app's list and the music can be in different orders, and the clock can run ahead. The host gets a hint to turn off "Let others change what's playing" (stage 4). | SR-PLAY-09; ADR 0005 §8.1 item 16 |
| Network loss on a participant's phone | Their writes fail with a visible error and can be retried; the server state is authoritative and the app resyncs on reconnect. Nobody is removed. *(2026-12-23, [ADR 0007](adr/0007-realtime.md) §8.1 items 4–5:)* after every (re)connection, including every return from the background, the app reads the whole session from our database (never Spotify), keeping the old data on screen meanwhile; a revision number in every signal and a check of it every `RESYNC_CHECK_SECONDS = 15` catch a lost signal. | *derived* |
| The app finds no session, and the user didn't leave by their own tap | *(2026-12-23, [ADR 0007](adr/0007-realtime.md) §8.1 item 7:)* an `ended` signal says the session ended. Without one, "no session" can mean it ended or that the participant was removed after a definitive token failure (SR-TOKEN-01), since RLS then hides the session: the app calls `spotify-status` (ADR 0004); if Spotify is disconnected it says the Spotify connection ended and they can reconnect and rejoin, otherwise that the session has ended. Wording in stage 4. | ADR 0007 |
| Network loss on the host's phone | Playback continues in Spotify; the server clock keeps running; others can use "Take over as host" (case 2). | SR-PLAY-02, FR-HOST-03 |
| Host not answering | "Take over as host" request flow. | FR-HOST-03 |
| Non-allowlisted user | Allowlist screen and disconnect, once SR-SPOT-01 classifies the 403 as allowlist; no Demo Mode offer (2026-12-16). | D25, SR-SPOT-01 |
| App-wide 403 (e.g. the owner's Premium lapsed) | App-wide flag for 5 minutes: no Spotify calls, every user sees a message, nobody disconnected. | SR-SPOT-01, SR-SPOT-02 |
| 403 on a player command | `GET /me/player` check, then reconnect (missing scope) or the Premium / device message. | SR-SPOT-03, FR-PLAY-05 |
| Spotify consent declined or connection not completed | No tokens stored; Try again; a repeated callback never disconnects. | FR-ACC-07 |
| Cover image fails to load | Placeholder. | FR-NOW-01 |
| Thin pool | Shortfall order. | §4.7 |
| Playing playlist edited / track replaced / playlist removed from library while playing | Observed: edits apply within about 1 s; a replaced playing track keeps playing and its replacement plays next; removing from the library doesn't affect playback. No safety margin before a track change (accepted trade-off). | SR-PLAY-06, SR-RECALC-03, SR-LIFE-03; notes §1.9 |
| Join attempt after the time has run out | Refused until the host extends. | FR-SES-04 |

## 6. Non-functional requirements

Security and privacy rules are **mandatory** [O-8].

| ID | Requirement | Source |
|---|---|---|
| NFR-SEC-01 | No secret in client code or the repo: no Spotify client secret, no Supabase service key. | Project rules |
| NFR-SEC-02 | Spotify tokens managed server-side only (Edge Functions), encrypted at rest, unreadable by clients. | D2, D15 |
| NFR-SEC-03 | Every Supabase table has RLS policies from the start. A user only sees what is needed for a session they are part of. *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md) §8.1 items 1–2:)* server-only tables live in a `private` schema the Data API can't reach, with the grant plan of ADR 0006 §6.8; the app only reads, through `SELECT` policies, and every write goes through an Edge Function. | Project rules |
| NFR-PRIV-01 | Spotify Personal Data deleted immediately on disconnect (at most 5 days, Appendix A.5); session data deleted at session end; retention per definition §9. | §3.14 |
| NFR-PRIV-02 | Logs never contain listening data; the ranking score is never stored, shown or exported. | SR-DATA-04, SR-BUILD-42 |
| NFR-COMP-01 | Every screen showing Spotify metadata carries Spotify attribution and links back to Spotify; cover art only resized; no Spotify Green as primary colour. ~~demo screens carry no Spotify branding~~ *(2026-12-16: with Demo Mode, §10.1 SR-DEMO-06.)* | Definition §4, notes §4.4 |
| NFR-COMP-02 | All required scopes requested at the first Spotify connection. | Definition §14 item 6 |
| NFR-COST-01 | Free tiers only; any paid service needs explicit approval. | Definition §4 |
| NFR-PORT-01 | Platform-specific code behind interfaces. *(Narrowed 2026-12-16 by the project owner: ~~and web-compatible packages, so a Flutter web build of Demo Mode stays possible~~. Keeping a web build possible moved to the future ideas with Demo Mode, §10.)* | D7 |
| NFR-TEST-01 | Every feature has tests; CI runs format, analyze and tests. *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md):)* a change reaches `main` only through a PR whose CI jobs all pass, with nobody able to bypass it; coverage is reported, with no minimum. | Definition §12 |
| NFR-SCALE-01 | Sessions of up to **6** participants: the app owner plus up to 5 allowlisted users (Spotify's Personal tier, formerly Development Mode; the owner doesn't count toward the limit, confirmed in the Dashboard 2026-12-14, notes §1.1). A sixth participant is only possible when the owner takes part. If Spotify starts counting the owner, the extra user gets the existing "not on the allowlist" screen (D25). *(Revised 2026-12-14: was 5.)* | Definition §4 |
| NFR-PERF-01 | **Deferred:** speed targets (e.g. real-time update latency) are set during implementation, after measuring what the Spotify and Supabase calls allow [O-8]. *(2026-12-23, [ADR 0007](adr/0007-realtime.md):)* the real-time latency to measure is from a commit to the updated screen on another phone. | O-8 |
| NFR-A11Y-01 | Accessibility minimums from the start: system text scaling respected, text contrast at least 4.5:1, screen-reader labels on every control, tap targets at least 48 dp, and no state shown by colour alone. *(Added 2026-12-15, notes 4.5:)* essential icons at least 3:1 contrast; the system reduce-motion setting is honoured, with at most three flashes per second; a disabled button says why it is disabled. Checked with widget tests. *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md) §5.1 point 10:)* every screen's test checks tap targets, labels, text contrast and 200% text; every animation that repeats has a test that counts its flashes over one second and fails above three; the rest needs its own test or a review line. | O-19 |

## 7. Testing strategy (requirements level)

- **TEST-01** Every acceptance criterion in §3 maps to at least one automated test. *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md) §6.5:)* test names carry the requirement ID. A script lists the IDs without a test on every PR; it only reports during implementation and must be clean before the MVP is done. When a feature is finished, a reviewer agent other than the author checks each criterion against the tests. **Exception:** what can only be checked by hand (for example playback on a locked phone) is on a short list, with the reason.
- **TEST-02 Simulation harness.** Runs the build algorithm on synthetic groups with fixed seeds. Scenarios: similar tastes; one very different participant; someone voting for everything; few votes; a thin language pool; a mid-playback join. Measured outputs: duration error (minutes), language share accuracy (tracks), each participant's representation (tracks) (and, from §4.9, unavoidable back-to-back repeats). Used to tune the named constants and to decide whether to turn on `INTENSITY_FACTOR`. *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md) §5.1 point 12:)* in CI, the fixed-seed scenarios check only what §4 guarantees; the measurements are printed by a separate command and never fail a build.
- **TEST-03** The score limits in SR-BUILD-42 are checked: no table or API response contains the score. *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md) §5.1 point 13:)* another test checks that no track or artist name reaches a log (NFR-PRIV-02).
- **TEST-04 Whole app** *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md) §8.1 item 4)* Flow tests with fakes, plus a written script for a manual session. After the MVP works, one flow on an Android emulator runs in CI on every relevant PR.

## 8. Open questions

| # | Question | Status |
|---|---|---|
| O-1 | "Start without waiting" rule (§3.6) | **Resolved 2026-12-02, revised the same day:** the host can start any time after they are done; the majority threshold and escape hatch were dropped (D20 updated in PR #4) |
| O-2 | Host disappearance (Q11) | **Resolved 2026-12-02:** no automatic transfer; "Take over as host" request flow (§3.10, D22 updated in PR #4) |
| O-3 | Extension choices | **Resolved 2026-12-06:** 5–60 min in 5-min steps, any time during playback (FR-EXT-01, D12 revised in PR #4) |
| O-4 | Language detection | **Resolved 2026-12-07:** script buckets (SR-LANG-01). Manual correction later moved out of the MVP the same day (§10) |
| O-5 | Language shares by time or track count (§4.3) | **Resolved 2026-12-07:** track count, for languages, artists and representation (SR-BUILD-23, -30, -72) |
| O-6 | Does a not-yet-done participant's pool count before they tap "Done"? | **Resolved 2026-12-07:** yes, fully, from joining; joining is not a trigger (SR-POOL-01) |
| O-7 | State machine gaps | **Resolved 2026-12-07:** join/vote window (FR-SES-04); the rest follows from D12 and SR-PLAY-02 (§2.2) |
| O-8 | Non-functional targets | **Resolved 2026-12-07:** speed targets deferred to implementation; security and privacy mandatory (§6). Accessibility asked as O-19 |
| O-9 | Does the automatic first build ("all participants done", SR-START-01) use the same denominator as the threshold (connected, not left)? | **Resolved 2026-12-02:** yes; re-evaluated on leave/disconnect |
| O-10 | Can someone be in a session without a connected Spotify account? | **Resolved 2026-12-02:** no (FR-SES-01); token refresh rules in SR-TOKEN-01 |
| O-11 | "Hosting requires Spotify Premium" next to "Take over as host"? | **Resolved 2026-12-02:** yes (FR-HOST-03) |
| O-12 | Lone host leaving, disconnecting or deleting the account | **Resolved 2026-12-02:** ends the session via D12 (FR-HOST-07) |
| O-13 | What happens while the playlist can't be edited after a host token failure | **Resolved 2026-12-02:** upcoming part rebuilt on transfer, banner (FR-HOST-05, FR-HOST-08, §2.4) |
| O-14 | "Keep" while the host's token is gone | **Resolved 2026-12-02:** takeover is immediate in that case (FR-HOST-03 case 1) |
| O-15 | Which tracks count as played after a host token failure | **Resolved 2026-12-02:** estimate from the last confirmed position plus clock time (SR-HOST-09) |
| O-16 | How is "elapsed playback" measured | **Resolved 2026-12-06:** clock time everywhere (SR-PLAY-02); one `GET /me/player` per recalculation for the current track only (SR-PLAY-03) |
| O-17 | The clock starts only on an accepted playback command | **Resolved 2026-12-07:** yes, for any failure; blocked time counts only after a first successful start (SR-PLAY-02) |
| O-18 | Extend that starts playback while the clock says old tracks are still upcoming | **Resolved 2026-12-07:** the clock jumps to the start of the extension; earlier tracks count as played (SR-PLAY-02, FR-EXT-02) |
| O-19 | Accessibility targets (NFR-A11Y-01) | **Resolved 2026-12-07:** minimums now (NFR-A11Y-01) |
| O-20 | Which real features Demo Mode includes (§3.15) | **Resolved 2026-12-07:** full session flow, visitor gets a ready-made pool (FR-DEMO-07, -08). *(2026-12-16: Demo Mode postponed; the answer is kept with the design in §10.1.)* |
| O-21 | Can the host change the save toggle and playlist name during the session? | **Resolved 2026-12-07:** yes, until session end (FR-SES-08) |
| O-22 | Must a participant select at least one language to tap "Done voting"? | **Resolved 2026-12-07:** yes, unless the pool has none (FR-LANG-05) |

Spotify items still to verify are listed in definition §14 and notes §5.

## 9. Traceability

| Decision | Requirements |
|---|---|
| D4 | FR-REV-01, SR-RECALC-05 |
| D10 (rev.) | SR-LANG-01…02, FR-LANG-04…05, SR-BUILD-22, SR-BUILD-31 |
| D11 (rev.) | FR-SRC-01…07, FR-ACC-03 |
| D12 (rev.) | §2.2, FR-EXT-01, FR-EXT-02, SR-CONC-01, FR-END-01…03 |
| D13 (rev.) | SR-END-04 |
| D19 | FR-ACC-03, FR-SES-07, FR-SRC-04…06 |
| D20 | FR-VOTE-*, SR-VOTE-03, SR-START-*, FR-START-*, SR-RECALC-*, SR-BUILD-11, -20, -21 |
| D21 | §2.1 `playback_blocked`, FR-PLAY-05, FR-SES-03 |
| D23 | FR-ACC-01, FR-SES-02, FR-SES-03, FR-SES-06, FR-SES-08, FR-PLAY-04, FR-HOST-06, FR-END-03, SR-PLAY-01, SR-PLAY-06, SR-LIFE-01…04 |
| D22 (rev.) | FR-HOST-01…08, SR-HOST-09, FR-ACC-03, FR-ACC-04 |
| D25 | FR-ACC-05, SR-SPOT-01, SR-SPOT-02 |
| D1 | FR-PLAY-04, SR-PLAY-07 |
| D2 | FR-ACC-02, FR-ACC-07, SR-TOKEN-01, SR-TOKEN-03, SR-SPOT-03, NFR-SEC-02 |
| D3 | §10 (veto later) |
| D5 | SR-FETCH-01 |
| D6 (rev. 2026-12-16) | Demo video: definition §11, §12 (not app behaviour, so no requirement here); README screenshots: §10 |
| D8, D18 | §10.1 (postponed: FR-DEMO-01…08, SR-DEMO-03, SR-DEMO-06) |
| D7 (rev. 2026-12-16) | NFR-PORT-01, §10 |
| D15 | SR-TOKEN-02, NFR-SEC-02 |
| D16 | SR-DATA-03 |
| D17 | FR-ACC-04 |
| D24 | FR-MYPL-01…02, SR-LIFE-02 |
| D9, D14 | Superseded / scope only (§11 of the definition) |

## 10. Future ideas (out of MVP scope)

- A "listener without Spotify" role (join a session without connecting Spotify) [O-10].
- Veto [D3].
- Flutter web build of Demo Mode, and keeping such a build possible (web-compatible packages) [D7, NFR-PORT-01] *(moved with Demo Mode, 2026-12-16)*.
- **Demo Mode** *(postponed 2026-12-16)*: design and requirements kept in §10.1 [D6, D8, D18].
- **README with screenshots of the app** *(2026-12-16, D6)*. The demo video is in the MVP (definition D6, §11, §12); the screenshots come after it. Both are made with a capture tool the agent writes (for example a Flutter integration test that saves screenshots, or `adb` screencap/screenrecord commands) and the project owner runs on their own phone with their own account, so the files never pass through an AI tool (CLAUDE.md rule 1). Committed and shown in the README with Spotify attribution, after a short check of Spotify's Branding Guidelines and Developer Terms (IV.3, storage of Spotify Content) when they are made (CLAUDE.md rule 2 exception). If the check finds a storage problem, a link outside the repo (for example a hosted video) is the fallback; this applies to the demo video too.
- Count track changes on the host's side as activity again, if real playback data becomes available (SR-END-04).
- Trim unplayed tracks before saving on a mid-session end (FR-END-03; not retroactive).
- "Now playing" for all participants (FR-NOW-01).
- Read the playlist automatically when the host returns to the app, to show their Spotify edits sooner (SR-PLAY-10). *(2026-12-17)*
- Artist images in the voting list (FR-ART-01).
- A hint for the host to turn Crossfade off in Spotify, so the clock doesn't drift (SR-PLAY-02). Deferred to the UI/UX stage (stage 4): the server can't read the setting, so the hint would be shown to every host.
- Remind each user a few days before their Spotify connection reaches 180 days (notes 1.5). UI/UX stage (stage 4). *(2026-12-15)*
- When someone becomes host and their connection would expire during the session, ask them to reconnect first. UI/UX stage (stage 4). *(2026-12-15)*
- **End user agreement (Terms V.11), required before any wider release** *(decided 2026-12-15, definition §14 item 16)*. Not in the MVP, a conscious gap while the app is used only by the owner and up to 5 invited, allowlisted users on the Personal tier. Must be added before any user beyond the invited allowlist, or a move to the Business tier: an agreement with at least the five V.11 terms (V.11.1–V.11.5, notes §4.3), accepted actively at sign-up next to the privacy policy (FR-ACC-01), with the accepted version and date stored. This is a release condition, not an optional idea.
- Manual language correction at artist and track level: any language including varieties, no duplicates, track > artist > auto-detection, stored per Spotify ID with `last_used_on`, no user, deleted after 180 days unused (D10, SR-LANG-02).

### 10.1 Demo Mode (postponed 2026-12-16, design kept) [D6, D8, D10, D18, definition §10]

Moved here unchanged from §3.15, so Demo Mode can be added after the MVP. Not in the MVP: nothing here is built or tested now. Two lines no longer hold while it is postponed: FR-DEMO-01's "offered on the allowlist screen (D25)" (D25 revised 2026-12-16) and the build algorithm running in the app (since 2026-12-16 it runs only on the server, `architecture-principles.md` §7 item 1). If Demo Mode returns, both are decided again.

- **FR-DEMO-01** Demo Mode runs fully in the app, using the same fake layer as the tests; no backend access and no Spotify account [D8]. It is offered on the allowlist screen (D25) and at sign-in.
- **FR-DEMO-07 (scope)** The visitor is the host and gets the full session flow: create, languages, voting, "Start without waiting", Rebuild, playback with recalculation, Extend, End, Track sources [O-20]. Not included (they need a real Spotify account or a second real person): host transfer and takeover, Premium, the save toggle, "My playlists", disconnect.
- **FR-DEMO-08 (visitor pool)** The visitor gets a ready-made pool, like a persona, so they have languages of their own to select [O-20].
- **FR-DEMO-02 (personas)** A pool of 8–10 fake personas with distinct tastes; each run picks 3–4 at random. They vote randomly but according to their taste, joining and voting with small random delays [definition §10].
- **SR-DEMO-03 (seed)** Randomness is seeded: a fixed seed in tests, a new seed per demo run.
- **FR-DEMO-04 (playback)** No Spotify playlist is created. Playback is simulated in accelerated time (about 10 seconds per track) with "now playing" and a progress bar; a persona joins mid-way to show recalculation.
- **FR-DEMO-05** Track sources works the same way with persona names (FR-SRC-07). The voting list shows names only, as in real sessions.
- **SR-DEMO-06 (content)** Real artist names and track titles typed by hand, never fetched from Spotify or copied from the Spotify app; no Spotify IDs, audio or lyrics; generated covers standing in for album art while listening; clearly labelled as demo data; no Spotify branding; includes Hebrew, Arabic and Latin-script artists [D18].

## 11. Inputs for stage 3 ADRs

- ~~**Playback mechanism ADR:** SR-PLAY-03 needs a server-side `GET /me/player` call at recalculation, which exists only with the Web API mechanism; with App Remote the server has no such call. FR-NOW-01's data source (App Remote locally, or the clock estimate) is decided there too. SR-PLAY-02 (clock time) holds either way.~~
- ~~**Playback mechanism ADR:** FR-EXT-02's `GET /me/player` call on confirming an Extend also needs the Web API mechanism.~~
- **Resolved 2026-12-15 by [ADR 0001](adr/0001-playback-mechanism.md):** Web API Player endpoints called from Edge Functions. SR-PLAY-03, SR-PLAY-07 and FR-EXT-02 hold as written. The 6 scopes are requested up front from everyone. The SR-PLAY-07 `404` is recognised by status only. FR-NOW-01 is computed on the host's phone from the clock.
- **Languages:** a track's language is determined in one place (SR-LANG-02), so corrections can be added later without changing the algorithm.
- **Spotify facts for every ADR:** notes §6.1 (recorded 2026-12-15): error handling on structured fields only, OAuth callback rules, refresh-token rotation, playlist `snapshot_id` merging, `null` player items, image URL expiry, the consent screen's app name and description, the Android SDK licences.
- **Retries (decided 2026-12-15; this is the single statement of the rule, the research note points here):**
  - **Rate-limit `429`** (no `reason`): up to **3** retries, each only if `Retry-After` is at most **5 s**, with at most **10 s** of total waiting per logical operation. Otherwise the Edge Function returns a typed "rate limited, retry after N s" error. 5 s and 10 s are initial values: the ADR checks them against the window before a track change (track changes came 7 to 9 s early with Crossfade, notes §1.9), and implementation tests confirm them. *(2026-12-16, [ADR 0004](adr/0004-server-side-spotify-connection.md) §2.5: checked and kept; the worst case is one track from the old plan playing before the new plan takes over.)*
  - **Quota `429`** (`QUOTA_EXCEEDED`): never retried automatically.
  - **`5xx` and network failures:** retried only for repeatable calls, as below. *(2026-12-16, ADR 0004: `5xx` retried once, after 1 s.)*
  - **The app adds no automatic retries of its own;** only the user's Retry tries again. *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §6.3:)* calling the server again at the time it named (`nextInMs`) isn't a retry: the first call succeeded, and its answer was "not yet". A call that failed isn't repeated.
  - **Retrying an append whose response was lost** (a connection-level failure): before retrying, the server reads the playlist to see whether the first attempt already added the tracks, and appends only what is missing. A normal append doesn't read first. *(Decided 2026-12-15.)* For that read, `GET /playlists/{id}` is used, without `playlist-read-private`: the scope list stays at 4 always-on scopes (plus 2 for Web API playback). *(Decided 2026-12-15 after probe test (a), definition §14 item 20: `200`, items returned as a page of up to 100, notes §1.9. A rerun on a playlist made private by hand returned `200` with `public=false` and the items, so the earlier caveat (the first test playlist was public) is resolved and the decision is final.)* ~~A playlist over 100 tracks is an open point (notes §5 item 15).~~ *(2026-12-17, ADR 0005 §8.1 item 10: `playlist-read-private` is now requested from everyone (7 scopes, FR-ACC-02), and playlists over 100 tracks are read page by page with `GET /playlists/{id}/items`; notes §5 item 15 closed. The scope reasoning above is superseded.)*
- **Retries:** the retry limit for failing playlist edits and what happens after it (§5). *(Resolved 2026-12-17 by [ADR 0005](adr/0005-session-concurrency.md) §8.1 items 7–8; see §5.)*
  - Connection-level failures (e.g. a connection closed before the response) are retried **once** for repeatable calls only: `GET`, a `PUT` with the same body, and `DELETE` of playlist items by URI. Appends (`POST /playlists/{id}/items`) are **never** retried blindly: a retry after a lost response could add a track twice. ~~A repeated `DELETE` must run before the recalculation's `POST`, because a recalculation may re-pick a track it removed.~~ *(2026-12-17, ADR 0005: replaced by the insert-first order of SR-PLAY-06; a track that stays in the plan is moved, never removed and re-added.)*
  - A retried playback start could restart a track that already started. So before retrying a start, the server makes one `GET /me/player`: if the intended track is already playing, the start counts as accepted.
  - This is general resilience, not a probe finding. The error was seen in the probe's Dart client (notes §1.9), while the server runs on Supabase Edge Functions.
- **Concurrency (ADR 0005, decided 2026-12-16 to come before the data model ADR):** how extensions and recalculations are serialised so neither overwrites the other and nothing is computed twice (SR-CONC-01). Input: Remove Items and reorder merge by `snapshot_id` (up to 20 changes old), Add Items always applies to the latest version, so remove by URI (notes §1.6). *(Resolved 2026-12-17 by [ADR 0005](adr/0005-session-concurrency.md): a per-session job queue with one runner; see SR-CONC-01. The edit uses insert, remove by URI, reorder (SR-PLAY-06).)*
- **Tokens** (resolved 2026-12-16 by [ADR 0004](adr/0004-server-side-spotify-connection.md) for the mechanism; storage in the data model ADR, 0006): one refresh per user and "Disconnect wins" (SR-TOKEN-03): lock or compare-and-swap on the token record; the re-read after `invalid_grant` (SR-TOKEN-01). Stored per connection: `account_id`, tokens, expiry, granted scopes (FR-ACC-02).
- **403 handling** (resolved 2026-12-16 by [ADR 0004](adr/0004-server-side-spotify-connection.md): 5-minute window, flag in a table): the Client Credentials check (SR-SPOT-01) is a `GET /search` with a made-up query and `limit=1` (decided 2026-12-15), so no Spotify ID has to be stored (CLAUDE.md rule 2); its quota cost isn't documented (notes §1.10); the safety-net window; the app-wide flag's storage and its 5-minute initial value (SR-SPOT-02).
- **OAuth callback** (resolved 2026-12-16 by [ADR 0004](adr/0004-server-side-spotify-connection.md)): `state` stored, compared and rejected before the code exchange, and deleted either way; a repeated callback never disconnects (FR-ACC-07).
