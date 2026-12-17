# ADR 0001: Playback mechanism (Web API Player endpoints vs App Remote)

**Status:** Accepted (decided by the project owner on 2026-12-15, CLAUDE.md rule 9). §8 records the decision. §2–§5 are kept as they were proposed, so the reasoning stays visible. *(2026-12-16: Demo Mode was postponed to after the MVP (definition §10). The decision is unchanged; Demo Mode and its web build are mentioned below only as later possibilities. Dated notes in §6.2, §7.2, §8 item 4, §9 and §10 say so; mentions in §1–§5 are left as proposed.)*
**Date:** 2026-12-15
**Stage:** 3 (Architecture & data model), first ADR
**Inputs:** [`requirements.md`](../requirements.md) §11, SR-PLAY-02, SR-PLAY-03, SR-PLAY-06, SR-PLAY-07, FR-PLAY-04, FR-PLAY-05, FR-EXT-02, FR-NOW-01, SR-SPOT-01…03, FR-HOST-05; [`spotify-api-notes.md`](../spotify-api-notes.md) §1.7, §1.9, §1.10, §2, §3, §6.1; [`research/spotify-client-review.md`](../research/spotify-client-review.md) §3 (scopes); [`project-definition.md`](../project-definition.md) D1, D2, D7, D22; [`architecture-principles.md`](../architecture-principles.md) §3, §5, §7 item 4, §8.

---

## 1. Context

D1 puts live playback in the MVP: the session playlist is created in the host's Spotify account and plays on the host's phone. D1 left open **how** VibeTogether tells Spotify to play. Spotify offers two ways for an Android app (notes §1.7, §3):

- **Web API Player endpoints**: HTTPS calls such as `PUT /me/player/play` and `GET /me/player`, made with the host's token. They can run on our server (Edge Functions), so tokens stay server-side (D2, NFR-SEC-02).
- **Android SDK App Remote**: a library inside our app that talks to the Spotify app installed on the same phone. It runs only on that phone, while our app is connected to it.

### 1.1 What the requirements already assume

Three requirements were written for the **Web API mechanism** and say so (requirements §11):

| Requirement | What it assumes | Why it needs the Web API |
|---|---|---|
| **SR-PLAY-03** | On every recalculation the **server** makes one `GET /me/player` call to find the playing track, so it is never replaced. | Recalculations are triggered by **other participants** ("Done voting", SR-RECALC-01), usually while the host's phone is locked and our app isn't in the foreground. Only a server-side call can see the player then. |
| **SR-PLAY-07** | Every playback start is issued by the **server**: sent without a device, then on `404` one `GET /me/player/devices` lookup and one retry with the phone's `device_id`. | Device lookup and `device_id` are Spotify Connect concepts of the Web API. The "inactive phone" problem was observed with the Web API (notes §1.9 T5). |
| **FR-EXT-02** | On confirming an Extend, the **server** makes one `GET /me/player` call to decide between "append only" and "append and start". | The decision and the start both happen on the server. |

Two more depend on the mechanism without assuming it:

- **SR-PLAY-02** (elapsed playback is clock time from the last start the server issued and Spotify accepted) holds either way. With App Remote, "the server issued it" would become "the host's app issued it and reported it" (§4.2).
- **FR-NOW-01** leaves its data source to this ADR: App Remote locally, or the clock estimate plus the playlist.

### 1.2 What we know about each mechanism

Facts are from the notes unless a newer check is named. **Checked again on 2026-12-15 for this ADR:**

- The Personal-tier OpenAPI spec (S55, the stored copy of 2026-12-12 served by the fetch tool) contains every Web API path this ADR uses: `PUT /me/player/play` (body: `context_uri`, `uris`, `offset` with `position` or `uri`, `position_ms`; responses 204, 401, 403, 429), `GET /me/player`, `GET /me/player/devices`. CLAUDE.md rule 4 is met for option A.
- The Android SDK overview (S12, stored copy of 2026-12-14) is listed under the Personal docs and still says the SDK "is currently in Beta" and may change significantly without warning. It names no Premium requirement and no scopes.
- pub.dev: `spotify_sdk` latest is **4.4.0, published 2026-11-28** (S17 recorded 4.3.4 on 2026-12-01).

| | Web API Player endpoints | App Remote |
|---|---|---|
| Status | Stable, in the Personal spec (S55) | **Beta** (S12) |
| Where it runs | Server (Edge Function) or app | Host's phone only, while our app is connected to the Spotify app |
| Tested by us | **Yes:** probe runs of 2026-12-14 and -15 (notes §1.9): edits picked up locked or not, `204` after the end, `NO_ACTIVE_DEVICE`, "Device not found" after a long pause, device lookup + `device_id` works | **No.** Nothing in this project has run App Remote. |
| Premium | Player commands need Premium (S25, S45) | **Not stated** (notes §2.2) |
| Errors | HTTP status (+ `reason` on quota 429): fits our error rules (requirements §11, SR-SPOT-01…03) | The SDK's own exception types, not HTTP statuses; a separate error mapping (not re-checked for this ADR) |
| Reads player state | `GET /me/player` at any time, phone locked or not | `subscribeToPlayerState()` while connected (S13) |
| Order guarantees | "Not guaranteed" with other player endpoints; a read right after a command can show the previous track (S45) | Local to the phone; ordering not documented |
| Scopes | `user-modify-playback-state`, `user-read-playback-state` (notes §1.8) | `app-remote-control`, requested by the SDK's own authorization on the phone (D2 unchanged) |
| Setup | Nothing new | Dashboard: Android package name + SHA-1 fingerprint per signing key (S13). Ships Jackson and Gson (Apache 2.0) licence notices (S54, notes §6.1) |
| Flutter | Nothing: the app calls our Edge Functions | A community package (`spotify_sdk` is the only one with real adoption) or our own platform channel (notes §2.3): **a new dependency** |
| Web build of Demo Mode (D7) | Unaffected: no Spotify code in the app | Android-only code, must stay behind an interface (principles §3.3) |

---

## 2. Options

### Option A: Web API Player endpoints, called from Edge Functions

Every playback action is a server-side call with the host's token: starting playback (`PUT /me/player/play` with `context_uri` = the session playlist and `offset.position`), the device step of SR-PLAY-07 (`GET /me/player/devices`, then a retry with `device_id`), and reading the player (`GET /me/player`) for SR-PLAY-03, FR-EXT-02, SR-SPOT-03 and the retry check of §11. The app never talks to Spotify; it calls our Edge Functions and gets typed results.

**Pros**
- **Every current requirement holds as written.** SR-PLAY-03, SR-PLAY-07 and FR-EXT-02 were designed for it; nothing has to be re-decided.
- **Tested.** The probe exercised exactly these calls on a locked and an unlocked phone (notes §1.9). Option A is the only option whose failure modes we have seen.
- **Works with the host's phone locked and our app closed**, which is the common case (O-16): a recalculation triggered by another participant still sees the real current track.
- **Tokens stay server-side** (D2, project rule) and errors arrive as HTTP statuses, so the rules already written (requirements §11, SR-SPOT-01…03) apply unchanged.
- **No new dependency, no Dashboard Android setup, no licence notices, no Android-only code in the app.** The web build of Demo Mode stays trivially possible (D7).
- **Stable API**, not beta.

**Cons**
- **Device trouble is visible to the host.** After the playlist ends or after a long pause the phone becomes inactive, and sometimes the host must open Spotify and tap Retry (SR-PLAY-07, with its accepted trade-off when they press Play in Spotify instead).
- **No live player state.** "Now playing" (FR-NOW-01) comes from the clock estimate, which drifts with Crossfade (about 8 s per track change, accepted in SR-PLAY-02). The fresh album image is available only after a recalculation's `GET /me/player`.
- **Ordering isn't guaranteed** and a read right after a command can show the previous track (S45), so the retry check before a repeated start (§11) can miss and restart a track. Rare, and a restart is not silence.
- **Two more scopes** for everyone (`user-modify-playback-state`, `user-read-playback-state`), 6 in total (research note §3), unless they are requested only at first hosting (§5, question 2).
- Uses the host's rate limit and quota on our app's shared budget: one play call per start (two with the device step), one `GET /me/player` per recalculation or Extend. Small next to the data fetches.

### Option B: App Remote on the host's phone

The host's app connects to the Spotify app through App Remote (via `spotify_sdk` or our own platform channel) and issues starts locally (`playerApi.play` with the playlist URI). The server keeps creating and editing the playlist with the Web API (that part is Web API only, notes §3).

**Pros**
- **Live player state on the host's screen** while our app is open (`subscribeToPlayerState`): FR-NOW-01 could show the real current track, position and cover instead of the clock estimate.
- **Talks to the Spotify app on the same phone**, so the "no active device" path of SR-PLAY-07 may not exist. [Not verified: nothing documents what App Remote does when the Spotify app has gone inactive after a long pause, and we haven't tested it.]
- Two fewer Web API scopes; `app-remote-control` is requested on the phone only.
- A portfolio point: a native SDK integration behind an Adapter.

**Cons**
- **SR-PLAY-03 can't be met as written.** Recalculations are triggered by other participants, typically while the host's phone is locked and our app is in the background. App Remote can't be asked from the server; Android limits background work, so we can't count on the host's app being connected. The server would fall back to the clock estimate every time, or the host's app would have to report player state to the server, which reverses the decision "no position reports" (SR-PLAY-02, O-16).
- **Starts move from the server to the host's phone.** A start then needs the host's app open and connected. Host transfer (FR-HOST-05) needs the **new** host's app to start playback; with "Transfer host" the new host may not have the app open. The clock (SR-PLAY-02) would start on a report from the client, which the server has to trust.
- **Untested.** Choosing it means a new probe (an Android test app) before any implementation: locked phone, inactive Spotify app, long pause, free account, playlist edits under App Remote.
- **Beta**, with "likely to change significantly without warning" (S12). Premium behaviour is not stated; with a free account the Spotify app may shuffle and play ads, which would break the playlist order and the clock (not stated, not tested).
- **New dependency** (needs approval) or our own Kotlin platform channel; Dashboard package name + fingerprint for each signing key; Jackson and Gson licence notices; Android-only code that must be kept out of the web Demo build (D7).
- **A second error world.** SDK exceptions (Spotify not installed, not logged in, user not authorised, connection lost) need their own mapping next to SR-SPOT-01…03, and Premium detection (FR-PLAY-05) has no documented signal.

### Option C: Hybrid: Web API for control, App Remote for "Now playing" only

Option A for everything the requirements need, plus App Remote on the host's phone only to show live player state on the host's screen (FR-NOW-01).

**Pros**
- Keeps every requirement as written (like A) **and** gives the host a live, drift-free "Now playing" while the app is open.

**Cons**
- **All the costs of B** (beta SDK, new dependency, Dashboard Android setup, licences, Android-only code, a second authorization on the phone) for one screen that only the host sees.
- Two sources of truth for "what is playing" (clock on the server, App Remote on the host's screen) that will visibly disagree with Crossfade on: the host's screen says one thing while joining and voting close on the clock.
- Starting playback still goes through the Web API, so the device trouble of SR-PLAY-07 stays.
- It can be added later behind the same interface (OCP) if the clock-based "Now playing" turns out to be a real problem. Adding it now is YAGNI (principles §2).

---

## 3. Recommendation

**Option A (Web API Player endpoints from Edge Functions).**

The deciding fact is the **locked phone**. The recalculation that most needs to know the current track (SR-PLAY-03) is triggered by someone else, while the host's phone is in a pocket. Only a server-side call can see the player then, and only option A has one. Option A is also the only one we have tested end to end (notes §1.9), it keeps tokens and error handling where the requirements already put them, and it adds no dependency. Its real costs, the "open Spotify, tap Retry" moment and a "Now playing" driven by the clock, are already accepted trade-offs in SR-PLAY-07 and SR-PLAY-02.

B buys a nicer host screen and possibly fewer device problems, but it breaks SR-PLAY-03 and moves starts onto a phone that is usually locked. C keeps the requirements but pays B's whole cost for one screen. If live "Now playing" is wanted later, C can be added behind the interface in §6 without touching the session logic.

---

## 4. What changes with each option

### 4.1 With option A

Nothing in the requirements changes. Follow-ups once decided (same PR, principles §8):

- `requirements.md`: SR-PLAY-03 and FR-EXT-02 "Depends on the playback ADR" → "Web API mechanism, ADR 0001". FR-NOW-01 "the data source is decided in the ADR" → the clock estimate plus the playlist (the details in §5 question 4). §11: the two playback-mechanism bullets resolved.
- `research/spotify-client-review.md` §3: the two Web API playback scopes move from "only if the ADR picks Web API" to requested (when: §5 question 2); `app-remote-control` dropped.
- `architecture-principles.md` §7 item 4 resolved; §5 Adapter row: "no Spotify Flutter package; the Adapter is the server-side Spotify client".
- `project-definition.md` D1: mechanism recorded.

### 4.2 With option B (what would change)

- **SR-PLAY-03:** rewritten. Either the server never reads the player (the clock estimate always decides the current track at recalculation; the cost of a mistake is a repeated slot, not silence, notes §1.9 T2), or the host's app reports player state to the server while connected, which reopens O-16 and the "no position reports" part of SR-PLAY-02.
- **SR-PLAY-07:** replaced. Starts run on the host's phone through App Remote; the device lookup and `device_id` retry don't exist. A new rule is needed for "App Remote can't connect" (Spotify not installed, not logged in, not authorised, connection lost), each with its own message. Whether an inactive Spotify app still needs "open Spotify" has to be tested.
- **SR-PLAY-02:** the clock starts when the **host's app reports** that App Remote accepted the start. The server must trust that report (an integrity question for RLS and the Edge Functions ADR).
- **FR-EXT-02:** the host's app reads the player state locally when the host confirms (the host is in the app then), then reports it with the Extend; "a failed call" becomes "not connected". The start runs on the phone.
- **FR-HOST-05:** a transfer's start runs on the new host's phone, only once their app is open and connected; until then the session stays in its state, as with SR-PLAY-07 today.
- **FR-PLAY-05, SR-SPOT-03:** Premium detection needs a new rule; App Remote errors aren't 403s.
- **FR-NOW-01:** live from `subscribeToPlayerState` while the host's screen is open; the clock estimate when not connected.
- **D2, scopes, Dashboard, licences:** `app-remote-control` via the SDK's authorization; Android package name + fingerprints in the Dashboard; Jackson/Gson notices in the app; the two Web API playback scopes dropped.
- **New probe** (an Android app with App Remote) before implementation, and approval of a new dependency.

### 4.3 With option C

As A, plus from B only the FR-NOW-01 line, the dependency, the Dashboard setup, the licences and the phone-side authorization.

---

## 5. Questions for the project owner

Per your rule, I checked first whether an existing decision already answers each one. These four don't have one.

1. **Mechanism: A, B or C?** Recommendation **A** (§3). Existing decisions only say the ADR decides (D1, requirements §11).
2. **When the two playback scopes are requested (option A or C).**
   - *Up front, from everyone* (6 scopes at first connection). Pro: any participant can become host at any time (D22 host transfer, including "Take over as host"), with no consent screen mid-session. Con: non-hosts grant two scopes they may never use; still within Policy §I.1.1 because a feature needs them.
   - *At first hosting* (4 scopes, then a second consent screen when someone first hosts or takes over). Pro: fewer scopes for most users. Con: a consent screen exactly when a takeover must be quick; a takeover can fail if the new host declines; more states to handle.
   - **Recommendation: up front.** The research note §3 left this open and said up front fits D22 better.
3. **How a `404` on a playback start is recognised.** The probe saw `NO_ACTIVE_DEVICE` in the body, but no error schema in the spec has a `reason` field and that value is documented nowhere (notes §1.10); the spec doesn't even list `404` for `PUT /me/player/play`. The Control playback guide says a `404` on a player command means no active device (S45).
   - *Status only:* a `404` on a start **without** `device_id` → the devices lookup; a `404` on the retry **with** `device_id` → "Open Spotify on your phone, then tap Retry". Pro: uses only the documented, structured field (CLAUDE.md rule 5); "Device not found" needs no text match because it only appears on the `device_id` retry. Con: an unrelated `404` (a wrong playlist URI) would also trigger a devices lookup before failing, at the cost of one extra call.
   - *Status + `reason == NO_ACTIVE_DEVICE`:* Pro: precise. Con: relies on an undocumented value that can disappear without notice, and SR-PLAY-07 would silently stop working.
   - **Recommendation: status only.** SR-PLAY-07's wording ("On `404` `NO_ACTIVE_DEVICE`") would then read "On `404`".
4. **"Now playing" details with A (FR-NOW-01 says "the ADR decides the details").**
   - *Computed on the host's phone* from the session's last accepted start time, the playlist and the track durations, with the same pure function the server uses for the clock estimate (SR-PLAY-02), re-evaluated at each estimated track boundary with the injected `Clock`. The cover is the URL stored for that track, replaced by the fresh image when a recalculation's `GET /me/player` returned our track. No Spotify calls. Pro: no extra traffic, works with any backend, Demo Mode gets it for free. Con: shows the clock's drift.
   - *Pushed by the server* (it writes "current track" rows on a timer). Pro: one place computes. Con: needs a scheduler and writes every few minutes for something the phone can compute; still the same drift.
   - **Recommendation: computed on the phone.** Where the shared clock function physically lives (Dart, TypeScript or both) is principles §7 item 1, a later ADR.

**Points I derived myself, for your review (one line each):**

- "Accepted" means `PUT /me/player/play` returned `204`; that is the moment the clock starts (SR-PLAY-02).
- A start always sends `context_uri` (the playlist) plus `offset.position`, never `uris`, because the probe showed edits are picked up in playlist-context playback (notes §1.9) and `uris` would freeze the track list.
- An Extend that starts playback uses the position of the first new track; a host transfer uses the estimated next track (SR-HOST-09).
- `GET /me/player` is sent without `additional_types`, so a podcast episode or an ad gives `item = null`; for SR-PLAY-03 and FR-EXT-02 that counts as "a track that isn't in our playlist".
- The retry check of §11 compares `item.uri` with the intended track; the S45 lag can make it miss, and the cost (a restarted track) is accepted.
- "Exactly one smartphone" in SR-PLAY-07 is read from the device's `type` field, a structured value.
- The `429` limits of §11 (`Retry-After` ≤ 5 s, ≤ 10 s in total) concern playlist edits before a track change more than playback starts; their check belongs to the Edge Functions ADR, not this one.

---

## 6. Interfaces and patterns assumed

Working names; `docs/design.md` brings them together and settles conflicts (principles §8). Shown for option A; §6.3 says what B and C would add.

### 6.1 Server (Edge Functions, TypeScript)

- **`SpotifyPlayback`** (Abstract Server, ISP): the playback slice of the server's Spotify client, separate from listening data and playlist writing (principles §3.4). Three operations, each returning a typed result, never a raw HTTP response:
  - `start(hostToken, playlistUri, offsetPosition, deviceId?)` → `Accepted | NoActiveDevice (404) | Forbidden (403) | RateLimited(retryAfter) | QuotaExceeded | Unauthorized (401) | ConnectionLost | ServerError`
  - `readPlayer(hostToken)` → `Nothing (204) | Playing(itemUri?, isPlaying) | Forbidden | RateLimited | QuotaExceeded | Unauthorized | Failed`
  - `listDevices(hostToken)` → `Devices([id, type, isActive]) | <the same failures>`
  - A real HTTP implementation (the Adapter: Spotify statuses become our types, branching on structured fields only) and a **fake** that can produce every result above, checked by one shared contract test suite (LSP, principles §3.2).
- **`PlaybackStarter`**: the one place that implements SR-PLAY-07 and the §11 retry check. Used by Start playing, host transfer and Extend, so the device step can't be implemented three times. Returns `Started(at) | NeedsSpotifyOpen | PlayerForbidden | …` to its caller.
- **`CurrentTrackResolver`**: the SR-PLAY-03 / FR-EXT-02 rule (match on the track, never on `context`; `null` item or a foreign track → "not ours"; failure → clock). Pure given the `readPlayer` result and the playlist, so it is unit-tested without Spotify.
- **`ForbiddenClassifier`**: SR-SPOT-01…03 (diagram 2). Shared with all other Spotify calls; this ADR only fixes that a player 403 enters it through SR-SPOT-03. Its storage (the app-wide flag) and the safety-net window are the Edge Functions ADR.
- **`Clock`** injected wherever time is read (principles §3.1).

### 6.2 App (Flutter, Dart)

- The app does not know the mechanism. It calls our backend through the playback part of the backend interface (working name `PlaybackGateway`, principles §3.3), which returns the same typed outcomes (`Started`, `NeedsSpotifyOpen`, `NeedsReconnect`, `NeedsPremiumHost`, `AppUnavailable`, `RateLimited(retryAfter)`…). The Supabase implementation calls the Edge Function; ~~the Demo Mode implementation simulates playback with the accelerated clock (definition §10)~~ *(2026-12-16: Demo Mode postponed; the tests use a fake instead, and a simulated playback could be added the same way if Demo Mode returns)*. No Spotify package in the app.
- "Now playing" (§8 item 4) uses a pure core function `currentTrackAt(now, lastStart, playlist)` with the injected `Clock`.

### 6.3 With option B or C

- B: a `LocalPlayer` interface on the app side (start, player-state stream) with an **Adapter** over `spotify_sdk` (or a platform channel), the only file that imports it, plus a fake; the server-side `start` and `listDevices` disappear and `readPlayer` becomes a report from the app.
- C: A's interfaces plus an app-side `PlayerStateSource` stream with the App Remote Adapter, used by the "Now playing" view model only.

### 6.4 Patterns

Abstract Server, Adapter, Result types (typed outcomes instead of exceptions), the Circuit Breaker already chosen in SR-SPOT-02 (reached from the player 403 path) and Retry per §11. All of them are proposed for the catalogue in `docs/design.md`; none is new to this ADR.

---

## 7. Diagrams

Both diagrams show **option A**.

### 7.1 Start playing, with SR-PLAY-07

Covers FR-PLAY-04 after the playlist exists (its ID is stored, so a retry reuses it). The same `PlaybackStarter` path runs for a host transfer and for an Extend that starts playback; only the offset differs.

```mermaid
sequenceDiagram
    autonumber
    actor Host
    participant App as VibeTogether app
    participant EF as Edge Function (PlaybackStarter)
    participant DB as Database
    participant SP as Spotify Web API

    Host->>App: Tap "Start playing"
    App->>EF: startPlaying(session)
    Note over EF,DB: Playlist created and filled earlier in this call (FR-PLAY-04),<br/>or reused if its ID is stored
    EF->>SP: PUT /me/player/play {context_uri, offset.position} (no device_id)
    alt 204
        EF->>DB: Record accepted start time, state = playing (SR-PLAY-02)
        EF-->>App: Started
    else 404 (no active device, S45)
        EF->>SP: GET /me/player/devices
        alt exactly one device with type Smartphone
            EF->>SP: PUT /me/player/play?device_id=… {same body}
            alt 204
                EF->>DB: Record accepted start time, state = playing
                EF-->>App: Started
            else 404 ("Device not found" after a long pause)
                EF-->>App: NeedsSpotifyOpen
            end
        else empty list, no smartphone, or several
            EF-->>App: NeedsSpotifyOpen
        end
    else 403
        Note over EF: SR-SPOT-03, diagram 7.2
        EF-->>App: NeedsReconnect / NeedsPremiumHost / AppUnavailable / NotOnAllowlist
    else connection lost before the response (§11)
        EF->>SP: GET /me/player
        alt item is the intended track
            EF->>DB: Record accepted start time, state = playing
            EF-->>App: Started
        else anything else
            EF->>SP: PUT /me/player/play (retried once, same path)
        end
    else 429
        Note over EF: §11: rate limit retried up to 3 times (Retry-After ≤ 5 s, ≤ 10 s total).<br/>QUOTA_EXCEEDED never retried
        EF-->>App: RateLimited(retryAfter) / QuotaExceeded
    end
    alt NeedsSpotifyOpen
        App->>Host: "Open the Spotify app on your phone, then tap Retry here in VibeTogether."
        Note over DB: Clock stays stopped, state unchanged,<br/>joining and voting stay closed
        Host->>App: Tap Retry (repeats the whole start, device step included)
    end
```

### 7.2 403 on a player command (SR-SPOT-03, then SR-SPOT-01 and SR-SPOT-02)

```mermaid
sequenceDiagram
    autonumber
    participant EF as Edge Function
    participant DB as Database
    participant SP as Spotify Web API
    participant ACC as Spotify accounts (token endpoint)

    EF->>SP: PUT /me/player/play (host token)
    SP-->>EF: 403
    EF->>SP: GET /me/player (host token)
    alt 200 or 204
        EF->>DB: Read the host's stored granted scopes (FR-ACC-02)
        alt user-modify-playback-state missing
            EF-->>EF: NeedsReconnect (host asked to connect Spotify again)
        else scope present
            EF-->>EF: NeedsPremiumHost: "Playing needs Spotify Premium on the host's account,<br/>or the device doesn't accept commands" → FR-PLAY-05 (offer transfer, else playback_blocked)
        end
    else 403
        Note over EF: SR-SPOT-01: classify the 403
        EF->>ACC: POST /api/token (Client Credentials, fresh, not cached)
        ACC-->>EF: access token
        EF->>SP: GET /search?q=(made-up query), type=track, limit=1 (status only, body never stored or logged)
        alt 403
            EF->>DB: Set app-wide flag, 5 min, reason "owner Premium / app-wide" (SR-SPOT-02)
            EF-->>EF: AppUnavailable (nobody disconnected)
        else 200
            EF->>DB: Record this 403 (user, time) for the safety net
            alt 2+ different users got a 403 within the window (window: Edge Functions ADR)
                EF-->>EF: SpotifyUnavailable (generic message, nobody disconnected)
            else otherwise
                EF->>DB: Delete the host's tokens (FR-ACC-05)
                EF-->>EF: NotOnAllowlist (allowlist screen, no Demo Mode offer since 2026-12-16)
            end
        end
    end
```

---

## 8. Decision

Decided by the project owner on 2026-12-15.

1. **Mechanism: option A**, Web API Player endpoints called from Edge Functions with the host's token. Reason (§3): the recalculation that most needs the current track (SR-PLAY-03) is triggered by another participant while the host's phone is usually locked, and only a server-side call can see the player then. A is also the only option the probe tested (notes §1.9). Option C (App Remote for "Now playing" only) can be added later behind the interface (§6) if the clock-based "Now playing" turns out to be a problem.
2. **Playback scopes: requested up front from everyone.** Every user grants 6 scopes at the first connection: the 4 always-on scopes plus `user-modify-playback-state` and `user-read-playback-state`. Any participant can then become host at any time (D22), and a takeover never shows a consent screen. `app-remote-control` is not requested.
   - *Amendment 2026-12-17 ([ADR 0005](0005-session-concurrency.md) §8.1 item 10, decided by the project owner):* a seventh scope, `playlist-read-private`, is now also requested up front from everyone, for the same reason (any participant can become host, and a takeover must not show a consent screen). It lets the server read the session playlist past 100 items before every app edit. The text above is kept as accepted.
3. **"No active device" is recognised by HTTP status only.** A `404` on a start sent **without** `device_id` leads to the one `GET /me/player/devices` lookup. A `404` on the retry **with** `device_id` leads to "Open the Spotify app on your phone, then tap Retry here in VibeTogether." Reason: `NO_ACTIVE_DEVICE` isn't documented anywhere. No error schema in the Personal spec has a `reason` field, and the spec doesn't list `404` for `PUT /me/player/play` (notes §1.10, S55). If Spotify changed or dropped that value, a rule that depends on it would make SR-PLAY-07 stop working without any error. A misleading message in the rare case of an unrelated `404` is the smaller risk. This also follows CLAUDE.md rule 5 (branch only on structured fields). SR-PLAY-07 now says "On `404`" instead of "On `404` `NO_ACTIVE_DEVICE`".
4. **"Now playing" is computed on the host's phone.** It uses the same pure clock function as the server's estimate (working name `currentTrackAt`, with the injected `Clock`), fed with the last accepted start and the playlist. It makes no Spotify calls. The cover is the URL stored for that track. It is replaced by the fresh image when a recalculation's `GET /me/player` returned our track. Where the shared function physically lives (Dart, TypeScript or both) is decided in the later core-placement ADR (principles §7 item 1). *(2026-12-16: with Demo Mode postponed, the build algorithm runs only on the server, so `currentTrackAt` exists in both TypeScript and Dart; ADR 0002 decides how the two stay identical.)*
5. **All seven derived points in §5 are approved as written.**

**Applied in this PR (§4.1):** requirements FR-PLAY-04, SR-PLAY-03, SR-PLAY-07, FR-NOW-01, FR-EXT-02 and §11. Research note §3 (scopes). Architecture principles §3.1, §3.3, §5 (Adapter row) and §7 item 4. Definition D1, D2, §13 and §14 item 6.

## 9. Consequences

*For option A, as decided.*

- **Positive:** every requirement holds as written and was tested by the probe; the app stays free of Spotify code (web Demo build stays possible, D7; *2026-12-16: that build moved to the future with Demo Mode*); one place (`PlaybackStarter`) owns the inactive-phone logic; no new dependency.
- **Negative:** the host sometimes has to open Spotify and tap Retry (SR-PLAY-07); "Now playing" follows the clock and drifts with Crossfade (SR-PLAY-02); two extra scopes; a pressed Play in Spotify is invisible to the server (accepted in SR-PLAY-07).
- **Follow-ups:** the documents listed in §4.1; the Edge Functions ADR (safety-net window, app-wide flag storage, the §11 `429` limits, SR-CONC-01 for Extend vs recalculation); the build-algorithm-placement ADR (where `currentTrackAt` and the clock estimate live). *(2026-12-16: narrowed to ADR 0002, keeping `currentTrackAt` identical in Dart and TypeScript; principles §7 item 1.)*

## 10. Principles applied

- **DIP / Abstract Server:** session logic depends on `SpotifyPlayback` and `PlaybackGateway`, owned by their callers; Spotify HTTP and Supabase are details behind them (principles §3.3).
- **ISP:** playback is its own interface, separate from listening data and playlist writing, so the join flow never depends on it (§3.4).
- **OCP:** Demo Mode's simulated playback *(postponed 2026-12-16)* and a possible later App Remote "Now playing" (option C) plug in as new implementations without editing the session logic (§3.1).
- **LSP:** the fake `SpotifyPlayback` produces every result in §6.1, including `NoActiveDevice`, `Forbidden` and `RateLimited`, and passes the same contract tests as the real one (§3.2).
- **ADP / SDP:** with no Spotify package in the app, no Android-only code enters the dependency graph of the app or the core (§4.2).

## 11. Deliberate trade-offs

- **YAGNI over a live player:** no App Remote and no polling for "Now playing"; the clock estimate is accepted (SR-PLAY-02). Revisit if testing shows the drift bothers hosts.
- **One status, not an undocumented `reason`** for the device step (§8 item 3): an occasional extra devices lookup in exchange for not depending on an undocumented value.
- **No app-side playback abstraction for App Remote** beyond `PlaybackGateway`: there is no second app-side implementation today (principles §2).
