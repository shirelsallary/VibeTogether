# VibeTogether: Design

**Stage:** 3 of 6 (Architecture & data model), last document
**Status:** Proposed. Nothing new in this document is decided until §10 is answered and recorded in §11 (CLAUDE.md rule 9).
**Date:** 2026-12-30
**Inputs:** ADRs [0001](adr/0001-playback-mechanism.md), [0002](adr/0002-shared-clock-function.md), [0003](adr/0003-app-sign-in-method.md), [0004](adr/0004-server-side-spotify-connection.md), [0005](adr/0005-session-concurrency.md), [0006](adr/0006-data-model-and-rls.md), [0007](adr/0007-realtime.md), [0008](adr/0008-code-structure-and-di.md), [0009](adr/0009-tests-and-ci.md); [`architecture-principles.md`](architecture-principles.md) §5, §8; [`requirements.md`](requirements.md); [`project-definition.md`](project-definition.md) §13

This document brings the nine ADRs together: which modules exist, which interfaces connect them, which patterns we use and why, and how code is written. It covers structure only. Screens, wording and visual design are stage 4.

**How to read it**

- **(ADR 0005 §8.1)** after a sentence means it is already decided there. It isn't asked again (rule 10).
- **(point 12)** means it is new here and waits for approval in §10.1.
- **(question 3)** means it is an open choice, explained in §10.2.
- To review, §2 and §10 are enough. The rest shows the result if the derived points are approved.
- It is a living document: a PR that changes the structure during implementation updates it too (definition §13).

---

## 1. Words used here

| Word | In plain words |
|---|---|
| **Interface** | A list of operations without the code behind them. The caller knows only the list. |
| **Adapter** | A small class that implements our interface by calling someone else's library. |
| **Fake** | A simple working stand-in for a real implementation, used in tests. |
| **Contract test** | One test suite that every implementation of an interface must pass, the fake included. |
| **Composition root** | The one place that creates the real objects and connects them. |
| **Typed result** | A returned value that says what happened, chosen from a closed list, instead of an exception. |
| **Pure function** | A function whose answer depends only on its inputs. It reads no clock, network or database. |
| **Job** | One operation on a session, saved as a row and run in turn (ADR 0005). |
| **Lease** | A lock that expires by itself, so a crash can't hold it forever. |
| **RLS** | Row-level security: Postgres filters which rows each user can read. |
| **Signal** | A small "something changed" push without data (ADR 0007). |

---

## 2. What doesn't fit between the ADRs

Found by comparing the "Interfaces assumed" sections (§6) of ADRs 0001–0009 with each other, with their decisions (§8), and with the requirements they serve.

### 2.1 Contradictions

| # | What contradicts what | Why it matters | Way out |
|---|---|---|---|
| C1 | ADR 0005 §6.2 has `doneVoting(sessionId)`, which sends no votes and returns nothing. ADR 0006 §8.1 item 3 stores votes only when "Done voting" is tapped, and §6.1 lists refusals such as `WindowClosed`. | As written, the votes never reach the server, and a refusal is invisible. | Point 3 |
| C2 | ADR 0002 §8 item 3 has the app read the server's time from the database. ADR 0006 §6.8 lets the app execute no function except `my_session_id()`. | The app has no allowed way to read the time. | Point 11 |
| C3 | ADR 0005 §5 says there is one server clock, the database's. ADRs 0002 §6.2, 0005 (`RepairPolicy`) and 0008 §6.3 compare with a `Clock` injected into the Edge Function. | Two clocks can disagree about whether 60 seconds are over. | Point 10 |
| C4 | ADR 0001 §6.1 passes `hostToken` to `SpotifyPlayback` and returns `Unauthorized`. In ADR 0004 §6.1 the requester gets and renews tokens itself. | With only a token, the requester can't renew it: it needs to know whose it is. | Points 12, 13 |
| C5 | ADR 0004 §7.3 draws every 403 going to `ForbiddenClassifier`. SR-SPOT-03, ADR 0001 §7.2 and ADR 0004's own §7.4 first check the player when the 403 is on a player command. | Built from the diagram, a host without Premium could be shown the allowlist screen and be disconnected. | Point 13 |
| C6 | On a definitive token failure, ADR 0004 §7.2 deletes the token record. ADR 0006 §6.6 says it is the same SQL function as Disconnect, which also removes the pool and marks the participant as left. | Deleting only the token leaves someone in the session who should have left it. | Point 16 |
| C7 | In ADR 0005, both `SessionEvents.record…` (§2.6) and `SessionJobs.nextOrRelease(…, result)` (§6.1) write a job's result. | If the runner stops between the two, a finished Extend still looks unfinished, is run again and adds its minutes twice. | Point 17 |
| C8 | SR-START-01 starts the first build when the last undecided participant **leaves**. In ADR 0007 §6.4, leaving signals `participants` and maybe `pool`, not `jobs`. | The phones aren't told that a build was queued. | Point 18 |
| C9 | ADR 0006 §6.1 has `SavedPlaylists.recordAtEnd` as its own operation. §6.6 writes that entry inside `record_ended`, in one transaction. | Two owners for one write. | Point 20 |
| C10 | ADR 0003 §6.1: one file is the only one that imports `supabase_flutter`. ADR 0008 §6.1: each adapter folder imports only the one package it wraps. | Sign-in, the Spotify connection and the readers all need `supabase_flutter`. | Point 26 |
| C11 | ADR 0008 §7.2 draws `_shared/db` implementing interfaces of `session`, `tokens` and `account` only. ADR 0004 §6.1 puts `AppStatus` and `ForbiddenEvents` in `_shared/spotify`, and both are tables. | An import test written from the diagram would fail on correct code. | Point 22 |
| C12 | FR-PLAY-05 detects Premium at the **first** playback command and allows `playback_blocked` then. Requirements §2.2 has no way from `review` to `playback_blocked`, and ADR 0001 §7.1 leaves the state unchanged when a start fails. | The first Premium error, the most likely one, has no defined next state. | Question 5 |

### 2.2 Gaps

| # | What is missing | Needed by | Way out |
|---|---|---|---|
| G1 | No app operation for "Start without waiting", for the lengths Extend may offer, or for the host's Keep / Hand over. `takeOver` has no answer that means "asked, now waiting". | FR-START-03, FR-EXT-01, FR-HOST-03 | Point 4 |
| G2 | No operation, on either side, for "Save to my Spotify". | FR-MYPL-02 (MVP) | Point 6 |
| G3 | `SessionReader` (ADR 0006 §6.2) can't read the user's own votes and languages, the session's jobs, or the revision alone. Nothing reads the profile or the End message. | FR-VOTE-02, ADR 0007 §6.8 and §8.1 item 5, SR-LIFE-02 | Point 5 |
| G4 | No interface for listening data, playlist writing, `GET /me` or the library, although principles §3.4 asks for separate ones. | SR-FETCH-01, SR-PLAY-06, FR-ACC-02, SR-LIFE-03 | Point 14 |
| G5 | `NeedsReconnect`, `NotOnAllowlist` and `QuotaExceeded` (ADR 0001) aren't in `ActionResult` (ADR 0005). `ConnectResult` (ADR 0004 §6.2) has no case for its own §8 item 9, a Spotify account that belongs to another user. | SR-SPOT-03, requirements §5 | Points 2, 7 |
| G6 | `SessionSync` gives out only snapshots, but it must also report "ended" and "your Spotify connection ended". The contents of `SessionSnapshot` aren't listed. | ADR 0007 §8.1 item 7 | Point 9 |
| G7 | SR-SPOT-01's app-wide check can itself fail (a 429, a 5xx). Nothing says what then. | SR-SPOT-01 | Point 15 |
| G8 | Since ADR 0005 §8.1 item 13, the host can hold two copies of a track. "Match on the track" (SR-PLAY-03) then finds two positions. | SR-RECALC-03 | Point 21 |
| G9 | An edit that stopped half-way leaves tracks the database doesn't know. The next read takes them for the host's own edits. | SR-PLAY-08, SR-PLAY-09 | Question 4 |
| G10 | Nine job kinds (ADR 0006 §6.4) but seven handlers (ADR 0005 §6.1): `queue_changed` and `repair` have none. | SR-PLAY-10 | Point 19 |
| G11 | No folder for `PlaybackStarter`, `CurrentTrackResolver`, `HostEditRecorder`, `OAuthStates`, the connection flow or the pool fetch. | ADR 0008 §6.2 | Point 22 |
| G12 | Several "who can do what" rules must hold in SQL (ADR 0006 §6.1) and also decide which buttons the app enables. Nothing keeps the two equal. | Requirements §2.3 | Question 3 |

### 2.3 Naming conflicts

| # | Names | Way out |
|---|---|---|
| N1 | One outcome, two names: `NeedsSpotifyOpen` / `NeedsActivePhone`, and `NeedsPremiumHost` / `PremiumRequired` (ADR 0001 / ADR 0005). Also `Failure(code)` / `Failed`. | Point 1 |
| N2 | `AppStatus` returns `Open` for "calls allowed" (ADR 0004). In the Circuit Breaker pattern, **open means blocked**. | Point 28 |
| N3 | "Events" names three different things: `SessionEvents` (writes), `DueEvents` (a decision), `ForbiddenEvents` (a table). | Point 27 |
| N4 | Codes are written three ways: `NothingDue`, `nothingDue` (ADR 0008) and `first_build` (ADR 0006). | Point 29 |
| N5 | `SessionWrites` (ADR 0006) mixes joining, voting, settings, takeover and the profile, which ADR 0008 places in two folders. | Point 20 |

### 2.4 Already settled by a later ADR

Listed so nobody finds them again. Nothing to decide.

- `PlaybackGateway` (ADR 0001) became part of `SessionActionsGateway` (ADR 0008 §6.1).
- The function names in ADR 0004 §6.1 and ADR 0005 §6.5 became routes of the five functions of ADR 0008 §6.2.
- `SessionGateway` in the principles was a working name. It is now several interfaces (ADR 0008 §6.1).
- **Old text still in place:** 6 scopes in ADR 0004's diagram (now 7, ADR 0005 §8.1 item 10); "DELETE old tail" in ADR 0005's diagrams (now insert-first, item 9); "count" in ADR 0006 §6.2's code comment (removed by its §8.1 item 5); the anchor sent by Realtime in ADR 0002's diagram (now a signal, then a read, ADR 0007). Point 43 adds dated notes.

---

## 3. The system

```mermaid
flowchart LR
    subgraph Phones
        APP["VibeTogether app<br/>(Flutter, every participant)"]
        SPA["Spotify app<br/>(host's phone)"]
    end
    subgraph Supabase
        AUTH["Auth"]
        EF["Edge Functions<br/>(TypeScript)"]
        DB[("Postgres<br/>with RLS")]
        RT["Realtime"]
        CRON["pg_cron"]
    end
    GOOGLE["Google sign-in"]
    SAPI["Spotify Web API<br/>and accounts service"]

    APP -- "ID token" --> AUTH
    APP -. "account picker" .-> GOOGLE
    APP -- "every write" --> EF
    APP -- "reads, filtered by RLS" --> DB
    EF -- "SQL functions" --> DB
    DB -- "signal: something changed" --> RT
    RT -- "signal" --> APP
    CRON -- "every minute: sweeper" --> EF
    CRON -- "hourly: cleanup" --> DB
    EF -- "tokens, playlists, playback" --> SAPI
    SAPI -- "controls" --> SPA
```

Four rules explain most of the structure:

1. **The app reads directly and writes only through the server** (ADR 0006 §8.1 item 2).
2. **Only the server talks to Spotify's API,** and tokens never leave it (NFR-SEC-02).
3. **A push says that something changed; a read says what is true** (ADR 0007 §8.1 item 2).
4. **The server remembers nothing between calls.** Everything that must last is in Postgres (principles §2).

---

## 4. Modules and folders

The layout is ADR 0008 §6.1 and §6.2. New here are the places for parts that had none (point 22) and the test folders (point 38).

```
app/
  lib/
    main.dart                composition root
    providers/               which object each interface gets
    session/                 SessionSync, DueCaller, server time
    data/                    adapters: supabase/ auth/ spotify_connect/ local/
    ui/<feature>/            one folder per feature
    ui/core/                 shared widgets, and the text for each outcome
  packages/core/             types, interfaces, currentTrackAt (pure Dart)
  test/                      mirrors lib/
    support/fakes/           one fake per interface
    support/contracts/       one contract suite per interface
  test_stack/                adapters against the local Supabase
supabase/
  functions/
    account/ spotify-connection/ session/ spotify-callback/ sweep-sessions/
    _shared/  core/ spotify/ tokens/ playlist/ session/ account/ db/
    tests/                   mirrors _shared/, with support/ as in the app
  migrations/   tests/       SQL, and its pgTAP tests
contracts/                   clock/ (ADR 0002), api/ (ADR 0008)
```

**The app** (an arrow means "imports"; the rules are ADR 0008 §6.1):

```mermaid
flowchart TD
    ROOT["main.dart"] --> UI["ui"]
    ROOT --> DATA["data: adapters"]
    ROOT --> PROV["providers"]
    UI --> PROV
    UI --> SES["session"]
    PROV --> SES
    UI --> CORE["package core"]
    PROV --> CORE
    SES --> CORE
    DATA --> CORE
```

**The server,** with the corrections of point 22 (C11, G2):

```mermaid
flowchart TD
    FN["five functions: index.ts"] --> SES["session"]
    FN --> ACC["account"]
    FN --> TOK["tokens"]
    FN --> DB["db"]
    SES --> PL["playlist"]
    SES --> SP["spotify"]
    PL --> SP
    ACC --> TOK
    ACC -- "new: library only" --> SP
    ACC -- "one interface" --> SES
    TOK --> SP
    DB -. "implements" .-> SES
    DB -. "implements" .-> TOK
    DB -. "implements" .-> ACC
    DB -. "implements, new" .-> SP
```

Every folder also imports `_shared/core`, which imports nothing. There is no loop.

---

## 5. The app's interfaces

All of them are in `core`. Each has a real implementation in `lib/data` and a fake in `test/support/fakes`. The suffixes follow point 27: a `Reader` reads under RLS, a `Gateway` asks the server to do something, a `Store` keeps data.

| Interface | Operations (**new** ones in bold) | From |
|---|---|---|
| `AuthGateway` | `authStateChanges`, `signIn`, `signOut` | ADR 0003 |
| `SpotifyConnectionGateway` | `connect`, `status`, `disconnect` | ADR 0004 |
| `AccountGateway` | `createProfile(name, policyVersion)`, `rename`, `deleteAccount`, `markOutcomeShown` | ADR 0008 (no signatures yet) |
| **`AccountReader`** | **`profile`, `sessionOutcome`** | point 5 |
| `SessionMembershipGateway` | `create(settings)`, `join(code)`, `leave`, `saveSettings(name, save)`, `ownLanguages` | ADR 0008 (no signatures yet) |
| `SessionActionsGateway` | Host: `startPlaying`, `rebuild`, `extend`, `transferHost`, `endSession`, `queueChanged`, `tryRepair`, **`startWithoutWaiting`, `extensionOptions`, `answerTakeover`**. Anyone: `takeOver`, `doneVoting(`**`choices`**`)`, `resolveDue` | ADRs 0005, 0008; points 3, 4 |
| `SessionReader` | `session`, `participants`, `tracks`, `trackSources`, `sharedArtists`, `job`, **`jobs`, `ownChoices`, `revision`, `serverTime`** | ADR 0006; points 5, 11 |
| `SessionSignals` | `watch(sessionId)` | ADR 0007 |
| `MyPlaylistsReader` | `entries` | ADR 0006 |
| **`MyPlaylistsGateway`** | **`saveToMySpotify(entryId)`** | point 6 |
| `DraftChoicesStore` | `read`, `save`, `deleteAllFor` | ADR 0008 |
| `Clock` | `nowMs` | principles §3.1 |

```mermaid
classDiagram
    direction LR
    class SessionSync {
        +updates Stream~SessionUpdate~
        +dispose()
    }
    class DueCaller {
        -planNextCall()
        +dispose()
    }
    class SessionReader { <<interface>> }
    class SessionSignals { <<interface>> }
    class SpotifyConnectionGateway { <<interface>> }
    class SessionActionsGateway { <<interface>> }
    class Clock { <<interface>> }
    class SupabaseSessionReader
    class FakeSessionReader
    class SupabaseSessionSignals
    class FakeSessionSignals
    SessionSync --> SessionReader : reads parts
    SessionSync --> SessionSignals : listens
    SessionSync --> SpotifyConnectionGateway : status when no session
    DueCaller --> SessionSync : follows
    DueCaller --> SessionActionsGateway : resolveDue
    DueCaller --> Clock
    SessionReader <|.. SupabaseSessionReader
    SessionReader <|.. FakeSessionReader
    SessionSignals <|.. SupabaseSessionSignals
    SessionSignals <|.. FakeSessionSignals
```

**What `SessionSync` gives out** (point 9). `SessionUpdate` is one of:

- `Active(snapshot)`: the session as last read. The snapshot is immutable and holds the revision, session, participants, shared artists, own choices, tracks, jobs, and whether the connection is live.
- `Ended`: the session is over.
- `SpotifyDisconnected`: the user was removed because their Spotify connection ended (ADR 0007 §8.1 item 7).

**What can come back from a call.** This lists what can happen. How it becomes types is question 6.

| Calls | Can end with |
|---|---|
| Every call to the server | success, `AppUnavailable`, `Unreachable` (no answer; it may or may not have happened), `Unexpected` |
| Every call about a session | also `SessionEnded`, `NotMember`, `WindowClosed` (not possible in this state) |
| Host actions | also `NotHost`, `StillWorking` |
| Calls that reach Spotify | also `RateLimited(retryAfter)`, `QuotaExceeded`, `SpotifyUnavailable`, `NeedsReconnect`, `NotOnAllowlist` |
| Calls that start playback | also `NeedsSpotifyOpen`, `NeedsPremiumHost` |
| `join`, `create` | also `AlreadyInSession`; for `join`, `NoSuchCode` |
| `takeOver` | `Transferred` or `TakeoverRequested(until)`; also `RequestPending`, `TooSoon(retryAfter)` |
| `tryRepair` | also `TooSoon(retryAfter)` |
| `leave`, `disconnect`, `deleteAccount` | also `MustTransferFirst` (point 8) |
| `connect` | also `Cancelled`, `Declined`, `AccountInUse` (point 7) |

---

## 6. The server's interfaces

### 6.1 Pure rules, in `_shared/core`

Functions, with no fakes, because there is nothing to replace (point 24): the build algorithm, `currentTrackAt`, the clock anchor rules, `fillHoles`, `planUpcomingEdit`, `detectHostEdits`, `resolveCurrentTrack` and `repairDecision`. `LanguageDetector` stays an interface, because requirements §10 names its second version (principles §3.1).

### 6.2 Spotify, in `_shared/spotify` and `_shared/tokens`

| Interface | Does | Used by |
|---|---|---|
| **`SpotifyListening`** | top tracks, recently played | join |
| **`SpotifyProfile`** | `GET /me` for `account_id` | connect |
| **`SpotifyPlaylists`** | create, find by marker, read items, insert, remove, reorder, rename, make public and confirm | `PlaylistEditor`, session handlers |
| **`SpotifyLibrary`** | save a playlist, remove a playlist | End, transfer, "Save to my Spotify" |
| `SpotifyPlayback` | start, read player, list devices (ADR 0001) | `PlaybackStarter`, session handlers |
| `SpotifyAccounts` | code exchange, refresh, client credentials (ADR 0004) | connect, `AccessTokens`, `ForbiddenClassifier` |
| `AccessTokenSource` | a valid token for a user; owned by the requester (ADR 0004 §6.4) | `SpotifyRequester` |
| `AppStatusStore`, `ForbiddenEventStore` | the app-wide flag, recent 403s | `SpotifyRequester`, `ForbiddenClassifier` |
| `TokenStore`, `OAuthStateStore`, `TokenCipher` | storage and encryption (ADR 0004) | `AccessTokens`, connect |

The first four are new (point 14). They all take a **user ID**, never a token (point 12).

```mermaid
classDiagram
    direction LR
    class SpotifyPlayback { <<interface>> }
    class SpotifyPlaylists { <<interface>> }
    class SpotifyListening { <<interface>> }
    class AccessTokenSource { <<interface>> }
    class AppStatusStore { <<interface>> }
    class TokenStore { <<interface>> }
    class HttpSpotifyPlayback
    class HttpSpotifyPlaylists
    class HttpSpotifyListening
    class SpotifyRequester {
        +send(userId, request)
    }
    class ForbiddenClassifier
    class AccessTokens {
        +forUser(userId)
    }
    class DbTokenStore
    SpotifyPlayback <|.. HttpSpotifyPlayback
    SpotifyPlaylists <|.. HttpSpotifyPlaylists
    SpotifyListening <|.. HttpSpotifyListening
    HttpSpotifyPlayback --> SpotifyRequester
    HttpSpotifyPlaylists --> SpotifyRequester
    HttpSpotifyListening --> SpotifyRequester
    SpotifyRequester --> AccessTokenSource
    SpotifyRequester --> AppStatusStore
    SpotifyRequester --> ForbiddenClassifier : non-player 403
    AccessTokenSource <|.. AccessTokens
    AccessTokens --> TokenStore
    TokenStore <|.. DbTokenStore
```

### 6.3 Sessions and accounts

| Name here | Name in the ADR | Folder | Does |
|---|---|---|---|
| `SessionJobStore` | `SessionJobs` (0005) | session | enqueue, claim the runner, next or release, wait for a job |
| `SessionCommitStore` | `SessionEvents` (0005) | session | one operation per finished job, each one transaction |
| `BuildInputReader` | `BuildInputs` (0005) | session | all inputs of a build, from one moment |
| `HostEditStore` | the writing half of `HostEditRecorder` (0005) | session | saves what `detectHostEdits` found |
| `ParticipantStore`, `SessionSettingsStore`, `TakeoverStore` | `SessionWrites` (0006), split | session | join, leave, choices; name and toggle; request and answer |
| `ProfileStore` | `SessionWrites` (0006), split | account | create the profile, rename |
| `DisconnectStore` | `AccountDeletion` (0006) | tokens | everything Disconnect deletes, in one transaction (point 16) |
| `AccountDeletionStore` | `AccountDeletion` (0006) | account | what Delete account adds to that |
| `SessionRunner`, `JobHandler`, `DueEvents`, `PlaybackStarter`, `PlaylistEditor` | unchanged | session; `PlaylistEditor` in playlist | as in ADRs 0001, 0005, 0008 |

```mermaid
classDiagram
    direction LR
    class SessionRunner {
        +drain(sessionId)
    }
    class JobHandler {
        <<interface>>
        +run(job, inputs)
    }
    class SessionJobStore { <<interface>> }
    class SessionCommitStore { <<interface>> }
    class BuildInputReader { <<interface>> }
    class PlaylistEditor { <<interface>> }
    class SpotifyPlayback { <<interface>> }
    class PlaybackStarter
    class RecalculationHandler
    class ExtendHandler
    class RepairHandler
    SessionRunner --> SessionJobStore
    SessionRunner --> BuildInputReader
    SessionRunner --> JobHandler : one per kind
    JobHandler <|.. RecalculationHandler
    JobHandler <|.. ExtendHandler
    JobHandler <|.. RepairHandler
    RecalculationHandler --> PlaylistEditor
    ExtendHandler --> PlaylistEditor
    ExtendHandler --> PlaybackStarter
    RepairHandler --> PlaylistEditor
    PlaybackStarter --> SpotifyPlayback
    RecalculationHandler --> SessionCommitStore
    ExtendHandler --> SessionCommitStore
    RepairHandler --> SessionCommitStore
```

Three of the nine handlers are drawn. The others have the same shape: first build, rebuild, start playing, transfer, end, queue changed.

---

## 7. The session's states

From requirements §2.2. A deleted session row means `ended` (ADR 0006 §5), so the database stores five states. "Updates paused" is a condition inside a state, not a state (requirements §2.4).

```mermaid
stateDiagram-v2
    [*] --> collecting: Create session
    collecting --> review: everyone done, or Start without waiting
    review --> review: Rebuild
    review --> playing: Start playing, accepted by Spotify
    playing --> playback_blocked: Premium needed, no Premium host
    playback_blocked --> playing: transfer, start accepted
    playing --> finished_playback: clock passes the end
    playback_blocked --> finished_playback: clock passes the end
    finished_playback --> playing: Extend
    collecting --> ended
    review --> ended
    playing --> ended
    playback_blocked --> ended
    finished_playback --> ended
    ended --> [*]
    note right of review
        Not defined yet (question 5)
        Start playing fails because
        the host has no Premium
    end note
```

`ended` is reached by End session, by a lone host leaving, or after 12 hours without activity. Host transfer and Extend can also happen without a state change.

---

## 8. Pattern catalogue

Every entry is the project owner's decision. The **status** says what is already behind it:

- **Decided:** an ADR's §8 or the principles already chose it. Approving the entry only confirms the description.
- **Assumed:** accepted ADRs use it in their §6, but it was never put to a decision of its own.
- **Open:** a question in §10.2 decides whether, or in which form, we use it.

### Connecting parts

**P1. Abstract Server** · *Decided: principles §5, ADRs 0001, 0003, 0008*
- **Problem:** code that calls Supabase directly can't be tested without Supabase.
- **In our words:** the caller owns a list of operations it needs. The real thing implements the list.
- **Where / why:** every interface in §5 and §6. Rules stay independent of the services around them.
- **Without it:** testing "a lost signal is noticed" would need a real Realtime server that loses one on demand.
- **Example:** `SessionSync` knows `SessionSignals`. In the app that is Supabase, and in a test it is a fake that skips revision 7.

**P2. Adapter** · *Decided: principles §5, ADR 0003 §8 item 1*
- **Problem:** a library has its own types and errors, and they spread through the code.
- **In our words:** a translator around one library. Our words on one side, theirs on the other.
- **Where / why:** everything in `lib/data`, the `Http…` classes, `_shared/db`. A library update touches one folder.
- **Without it:** a new major version of `google_sign_in` could change every screen that asks who is signed in.
- **Example:** Avi closes Google's account picker. The library reports it its own way; the adapter returns `Cancelled`.

**P3. Composition Root** · *Decided: principles §2, ADR 0008 §8.1 item 2*
- **Problem:** if classes create what they need, nobody can swap it.
- **In our words:** objects are created and connected in one place, then handed over.
- **Where / why:** `main.dart` and each `index.ts`. It replaces the paper's Abstract Factory.
- **Without it:** a voting screen that creates its own Supabase client can't run in a test.
- **Example:** `main.dart` gives the app `SupabaseSessionReader`. A widget test gives the same screen `FakeSessionReader`.

**P4. Repository** · *Assumed: ADRs 0004 §6.1, 0005 §6.1, 0006 §6.3 (point 41)*
- **Problem:** queries and table names spread through the rules.
- **In our words:** a storage class with operations in the language of the app, not of the database.
- **Where / why:** the `…Reader` and `…Store` interfaces. The rules don't change when a table does.
- **Without it:** every screen that shows participants would build its own query and its own row mapping.
- **Example:** the "2 of 5 done" line uses `participants()`. It doesn't know that leaving is stored in `left_at`.

### Keeping shared state correct

**P5. Command, in a queue per session** · *Decided: ADR 0005 §8.1 item 1*
- **Problem:** two people act in the same second and overwrite each other.
- **In our words:** an action becomes a row, "do this". One worker takes the rows in order.
- **Where / why:** `session_jobs`, `SessionRunner`, one `JobHandler` per kind. A new action is a new handler.
- **Without it:** Noa's "Done voting" and Dana's Extend run together, and the extension is deleted as "old upcoming tracks".
- **Example:** Dana's Extend is running when Noa finishes voting. The recalculation waits, then starts from the extended playlist.

**P6. Lease** · *Decided: ADR 0004 §8 item 3, ADR 0005 §8.1 item 2*
- **Problem:** an ordinary lock stays closed forever if its holder crashes.
- **In our words:** a lock with an expiry time.
- **Where / why:** 10 s for a token refresh, 150 s for the session runner. Edge Functions can stop at any moment.
- **Without it:** one crash during a recalculation would freeze that session's playlist for the evening.
- **Example:** a runner dies at 21:10:00. By 21:12:30 its lease is over, and the sweeper's next run starts a new one.

**P7. Optimistic Locking and fencing** · *Decided: ADR 0004 §8 item 3, ADR 0005 §8.1 item 6*
- **Problem:** a slow worker comes back and writes over newer data.
- **In our words:** nobody is blocked. At writing time we check that things are still as we left them, and otherwise write nothing.
- **Where / why:** the token's `version`, and the job ID in every commit. Disconnect never has to wait.
- **Without it:** a refresh that was already on its way would put back tokens the user just deleted.
- **Example:** Lior taps Disconnect during a refresh. The new tokens arrive, the record is gone, and they are discarded.

**P8. Unit of Work** · *Decided: ADR 0005 §8.1 item 6, ADR 0006 §6.1*
- **Problem:** one event changes several tables, and a crash in the middle leaves half of it.
- **In our words:** all of it or none of it.
- **Where / why:** one SQL function per event, each one transaction.
- **Without it:** the state says `playing` but there is no clock anchor, so "Now playing" shows nothing.
- **Example:** `record_ended` saves the "My playlists" entry, writes the host's message and deletes the session together.

**P9. Idempotency key** · *Decided: ADR 0005 §5 (derived points), §8.1 item 11*
- **Problem:** after a lost answer, the app can't know whether the action happened.
- **In our words:** every tap carries its own number. The same number is done only once.
- **Where / why:** `RequestId` on host actions, unique per session. It makes the user's Retry safe.
- **Without it:** a Retry after a network failure could extend twice.
- **Example:** Dana extends by 15 minutes and loses reception. Retry sends the same number and gets the first result: "15 minutes added".

### Living with an unreliable service

**P10. Retry with limits** · *Decided: requirements §11, ADR 0004 §8 items 7–8*
- **Problem:** Spotify sometimes answers "not now", and repeating blindly makes it worse.
- **In our words:** try again only when repeating is harmless, a few times, and only for a short while.
- **Where / why:** only in `SpotifyRequester`. `PlaybackStarter` adds one check of its own before repeating a start (requirements §11).
- **Without it:** either every short hiccup reaches the user, or a repeated append adds tracks twice.
- **Example:** Spotify answers 429 with "wait 2 s". The server waits and tries again, and Dana notices nothing.

**P11. Circuit Breaker** · *Decided: SR-SPOT-02, ADR 0004 §8 item 4*
- **Problem:** when Spotify refuses the whole app, every further call is wasted and may look like abuse.
- **In our words:** like an electrical fuse. After a serious failure, calls stop for a while and then get another chance.
- **Where / why:** `AppStatusStore`, 5 minutes, read before every Spotify call.
- **Without it:** each vote during an outage would send more refused calls, and a user could be disconnected by mistake.
- **Example:** the owner's Premium lapses at 20:00. Everyone sees "app unavailable", and the first call after 20:05 checks again.

**P12. Typed results** · *Assumed: ADRs 0001–0008 §6 (point 41; its form is question 6)*
- **Problem:** an exception doesn't appear in an operation's signature, so nobody is reminded to handle it.
- **In our words:** the answer is a closed list of outcomes, and the compiler points at the ones we forgot.
- **Where / why:** every interface. "Premium needed" is a normal outcome here, not a crash.
- **Without it:** a new refusal, such as "the session just ended", would show up as a red error screen.
- **Example:** Dana taps Start playing with Spotify closed. The answer is `NeedsSpotifyOpen`, and the app shows what to do.

### Showing the current state

**P13. Observer, with "notify, then read"** · *Decided: ADR 0007 §8.1 items 1–2*
- **Problem:** six phones must notice a change that one person made.
- **In our words:** whoever cares subscribes. The news says only that something changed, and the subscriber then reads.
- **Where / why:** `SessionSignals` to `SessionSync` to the screens. Reading always goes through RLS.
- **Without it:** each phone would ask the server every few seconds, or pushes would carry personal data.
- **Example:** Noa joins. Avi's phone hears "participants and pool changed", reads them, and the artist list grows.

**P14. Immutable snapshot, one direction** · *Assumed: ADR 0007 §6.2 (point 41)*
- **Problem:** if several screens can change shared data, nobody knows which version is right.
- **In our words:** data flows down to the screens as a finished picture. Actions flow up to the server. Nobody edits the picture.
- **Where / why:** `SessionSnapshot`. A failed action has nothing to undo on the phone.
- **Without it:** a screen shows "Done" although the server refused.
- **Example:** Dana taps Extend. The app shows that it is working, and the new tracks appear only when they arrive in a new snapshot.

**P15. MVVM (Model, View, ViewModel)** · *Open: question 1*
- **Problem:** a screen that also holds logic can be tested only by drawing it.
- **In our words:** the view draws. A view model prepares what to draw and receives the taps.
- **Where / why:** it would be in `lib/ui/<feature>`. The ADRs mention view models, but none decided their shape.
- **Without it:** screens read the shared data and call the gateways themselves.
- **Example:** "Done voting" is enabled only with a language selected (FR-LANG-05). The question is where that sentence lives.

**P16. State** · *Open: question 3*
- **Problem:** what is allowed depends on the session's state, and such checks tend to spread.
- **In our words:** one class per state, and each class knows what is allowed in it.
- **Where / why:** it would hold the rules of requirements §2.3 on the server.
- **Without it:** the state is a plain value that the rules look at.
- **Example:** Rebuild is allowed in `review` and refused in `playing`.

### Checking that parts agree

**P17. Contract tests and shared examples** · *Decided: principles §3.2, ADR 0002 §8 item 1, ADR 0009 §6.3*
- **Problem:** a fake that is kinder than reality makes tests pass and the app fail.
- **In our words:** one exam for every implementation. For two languages, one file of questions and answers.
- **Where / why:** each interface with a fake; `contracts/clock` and `contracts/api` between Dart and TypeScript.
- **Without it:** the phone could show song 5 while the server protects song 4.
- **Example:** a position exactly between two songs belongs to the next one. Both languages must answer that the same way.

### Not used

| Pattern | Why not | What would change it |
|---|---|---|
| **Decorator** (wrap an object to add behaviour) | Its planned use is manual language correction, which isn't in the MVP (point 42). | Adding corrections: a detector that checks them first, wrapped around today's. |
| **Bridge** | Nothing varies in two directions (principles §5). | A second way to play **and** a second kind of session. |
| **Abstract Factory** as in the paper | P3 does its job (principles §5). | Nothing expected. |

---

## 9. Coding conventions

### 9.1 Naming (points 27–31)

| What | Convention | Example |
|---|---|---|
| Dart and TypeScript files | `snake_case`, named after the main thing inside | `session_sync.dart`, `playlist_editor.ts` |
| Types | `UpperCamelCase`, by role: `…Reader`, `…Gateway`, `…Store`, `…Handler` | `SessionReader` |
| Real implementation | technology, then the interface's name | `SupabaseSessionReader`, `HttpSpotifyPlayback`, `DbTokenStore` |
| Fake | `Fake`, then the interface's name | `FakeSessionReader` |
| Functions, variables | `lowerCamelCase`; yes/no names read as a statement | `isHost`, `canExtend` |
| Quantities | the unit is in the name | `durationMs`, `retryAfterSeconds` |
| Constants | Values listed in the requirements keep that spelling; others are `lowerCamelCase` | `MAX_OVERRUN_MINUTES` |
| Tables, columns, SQL functions | `snake_case`; tables plural, functions start with a verb | `session_tracks`, `record_extended` |
| Codes between app and server | `snake_case`, listed in `contracts/api` | `nothing_due` |
| Requirement links | the ID in a comment only where the rule isn't obvious | `// SR-PLAY-07: one devices lookup` |

SQL functions that an Edge Function calls live in `public`, because the Data API can't reach `private`. Helpers called only from SQL live in `private` (ADR 0006 §6.8, §7.2).

### 9.2 Error handling (points 32–36)

1. **Expected outcomes are returned. Exceptions mean a bug.** "Not the host" is expected; a missing column isn't.
2. **Adapters translate at the edge.** They catch only the errors their library documents. Anything else keeps going to the global handler.
3. **A `switch` over our own closed lists has no `default`,** so a new case shows every place that must handle it.
4. **The server answers 200 with a code for every outcome it understood.** 401 is only for a missing or bad login, 400 for a malformed request, 500 for a bug.
5. **Codes travel, sentences don't.** The text for each code lives in `lib/ui/core`. Spotify's messages are never shown or used for a decision (CLAUDE.md rule 5).
6. **The app never repeats a failed call by itself** (requirements §11). The user's Retry sends the same `RequestId`.
7. **Logs hold** the operation, the code, the job ID and a time. Never names, track or artist data, tokens or Spotify's response (NFR-PRIV-02).

### 9.3 Tests (points 37–40)

- **Name:** requirement ID, then the behaviour in words: `FR-LANG-05: Done voting is refused with no language selected`.
- **Shape:** prepare, act, check, with a blank line between. One behaviour per test.
- **Data:** invented and obviously so: `Artist A`, `track-1` (CLAUDE.md rule 2). Small builder functions give defaults, so a test shows only the values that matter to it.
- **Fakes** behave like a tiny real version, and a test can also tell one to answer with a given failure. A fake can't produce an answer the contract doesn't list.
- **Contract suites** are named `run<Interface>Contract(create)` (ADR 0009 §6.3).
- **Check results, not calls.** "The playlist now has 12 tracks", not "`insert` was called twice". Counting calls is right only when the number is the requirement, for example one `GET /me/player`.

---

## 10. Open points

### 10.1 Points derived for review

Technical points with a clear best answer. None is decided until the project owner approves it and it is recorded in §11. Any line can become a full question. **Points marked ◆ change something an accepted ADR says;** §10.1.1 gives what rule 10 asks for.

**Between the app and the server**

1. **One name per outcome:** `NeedsSpotifyOpen`, `NeedsPremiumHost` and `Failed`, because the first two say what the user has to do (N1; ADR 0001 §6.2).
2. **Host actions can also return** `NeedsReconnect`, `NotOnAllowlist`, `QuotaExceeded`, `SpotifyUnavailable`, `NotMember`, `NotHost` and `WindowClosed`, because each already has required behaviour (G5; SR-SPOT-01, SR-SPOT-03, ADR 0006 §6.1).
3. **`doneVoting` sends the choices and returns a typed result** (C1; ADR 0006 §8.1 item 3). ◆
4. **New operations:** `startWithoutWaiting`, `extensionOptions` and `answerTakeover`. The server computes the lengths Extend may offer, because the app has no language detector and can't read other people's languages (G1; ADR 0008 §5.1 point 8, ADR 0006 §6.7).
5. **The readers get the missing reads:** own choices, jobs and revision in `SessionReader`; profile and End message in a new `AccountReader`. RLS already allows all of them (G3; ADR 0006 §6.7).
6. **"Save to my Spotify" is a route of the `account` function,** behind `MyPlaylistsGateway`, because it belongs to a user and works after the session is gone (G2; FR-MYPL-02).
7. **`connect` gets the outcome `AccountInUse`,** and the callback the code `account_in_use`; otherwise the message decided in ADR 0004 §8 item 9 can never be shown (G5).
8. **A host who isn't alone and leaves, disconnects or deletes the account gets `MustTransferFirst`.** The app then runs the transfer and repeats the request, so there is one way to transfer (FR-HOST-02).
9. **`SessionSync` gives out `Active`, `Ended` or `SpotifyDisconnected`,** as listed in §5 (G6; ADR 0007 §8.1 item 7).

**Time**

10. **Decisions about time use the database's clock.** Each read that feeds one also returns the database's current time, and the pure functions receive it as `nowMs`. The Edge Function's `Clock` stays for waiting between retries (C3; ADR 0005 §5). ◆
11. **The app reads the server's time from a one-column view,** `public.server_time`, that only signed-in users can select, and it does so with every full read. A view needs no function permission. Tested on a plain Postgres 16 with ADR 0006's default revoke: `authenticated` could read it, `anon` couldn't (C2; ADR 0002 §8 item 3). ◆

**Server structure**

12. **Spotify interfaces take a user ID,** and the requester finds and renews the token (C4; ADR 0004 §6.1). ◆
13. **All Spotify interfaces share one list of failures.** For a player command the requester returns the 403 as it is and `PlaybackStarter` handles it; any other 403 goes to the classifier (C4, C5; SR-SPOT-03). ◆
14. **Four new interfaces:** `SpotifyListening`, `SpotifyProfile`, `SpotifyPlaylists` and `SpotifyLibrary`, because they have different callers (G4; principles §3.4).
15. **If the app-wide check itself fails, nobody is disconnected.** The user sees the generic "Spotify isn't available" message, because a failed check proves nothing about the allowlist (G7; the same reasoning as "never definitive" in SR-TOKEN-01).
16. **Every forced disconnect runs the SQL function of Disconnect,** through `DisconnectStore`. The `tokens` folder owns that interface, because `account` already imports `tokens` and the reverse would be a loop (C6; ADR 0006 §6.6, principles §4.2). ◆
17. **The commit function also marks its job as done,** in the same transaction. `nextOrRelease` writes a result only for a job that failed without a commit (C7; ADR 0005 §8.1 item 6). ◆
18. **Leaving also signals `jobs`** when it queued a first build (C8; SR-START-01). ◆
19. **Two more handlers,** `QueueChangedHandler` and `RepairHandler` (G10; ADR 0006 §6.4).
20. **`SessionWrites` is split** as in §6.3, and `SavedPlaylists` is dropped, since other functions already do its two jobs in their own transactions (C9, N5; principles §3.4, ADR 0006 §6.6). ◆
21. **If the playing track appears twice in the playlist,** the copy closest to the clock's estimate counts as the current one (G8; SR-PLAY-02, SR-PLAY-03).
22. **Places for the parts without one:** `PlaybackStarter`, the pool fetch and `HostEditStore` in `session`; the connection flow and `OAuthStateStore` in `tokens`; the pure parts in `core`. `db` may implement `spotify`'s storage interfaces, and `account` may use `SpotifyLibrary` (C11, G11; ADR 0008 §6.2). ◆
23. **`plan_version` is dropped.** Nothing reads it since `rev` was added (ADR 0007 §8.1 item 5). ◆
24. **Pure rules are functions, without an interface or a fake** (principles §2, YAGNI). ADR 0005 §6.1 asked for a fake of everything it lists, including `RepairPolicy`. ◆
25. **No special "ticker" interface.** `SessionSync` uses Dart's own timer, and tests control it with `fake_async` (ADR 0007 §6.2 assumed a ticker; ADR 0009 §5.1 point 9). ◆
26. **`supabase_flutter` may be imported anywhere in `lib/data`,** and every other wrapped package in exactly one folder. The import test checks both (C10; ADR 0008 §6.1). ◆

**Naming**

27. **Suffixes say the role:** `…Reader`, `…Gateway`, `…Store`, `…Handler`. The renames are in §6.2 and §6.3 (N3). ADRs called their names working names, so they keep their text.
28. **`AppStatus` answers `Available` or `Blocked`,** and is asked separately for API calls and for token requests, because the two flags block different things (N2; SR-SPOT-02).
29. **Codes between app and server are `snake_case`** and identical in the database, in TypeScript and in `contracts/api`, so no translation can go wrong (N4; ADR 0008 §5.1 point 9).
30. **The other naming rules of §9.1,** which follow each language's usual style.
31. **IDs have their own types in Dart** (`SessionId`, `UserId`, `TrackUri`), so mixing two up is a compile error. Dart's extension types do this at no cost.

**Error handling**

32. **The rules of §9.2,** which put requirements §11 and CLAUDE.md rule 5 into code conventions.
33. **The app waits 35 s for a host action** before it reports `Unreachable`, because the server itself may wait up to 25 s (ADR 0005 §8.1 item 4). A named constant and an initial value.
34. **An unexpected error in the app** goes to one global handler that writes it to the phone's log and shows a general message. No crash-reporting service (NFR-COST-01, NFR-PRIV-02).
35. **SQL functions return a code for an expected refusal** and raise an error only for a bug, like the rest of the code (ADR 0006 §6.1).
36. **After every wait, a view model or screen checks that it still exists** before it changes anything, because the user may have left the screen meanwhile.

**Tests and tools**

37. **The test style of §9.3** (ADR 0009 §9).
38. **Shared fakes and contract suites are in a `support` folder** inside the tests of each side, because fakes stay out of the app itself (principles §2, ADR 0009 §9).
39. **An interface, its fake and its contract suite arrive in the same PR** (principles §6 item 4).
40. **`flutter_lints` as the base lint set,** plus `depend_on_referenced_packages` as an error in `core` (ADR 0008 §6.1). It is a new development dependency, maintained by the Flutter team, approved in principle here and added at implementation.

**Patterns and this document**

41. **P4 Repository, P12 Typed results and P14 Immutable snapshot are confirmed as used** (the form of P12 is question 6), because several accepted ADRs already build on them.
42. **Decorator isn't used in the MVP,** because its only planned use, language correction, is a future idea (principles §2; requirements §10).
43. **After the decisions, each ADR with outdated text gets a dated note** that points here. Its decisions stay as written, except where a ◆ point is approved.

#### 10.1.1 What changes in accepted ADRs (rule 10)

| Point | What is clearer now | Gain | Cost | Affects |
|---|---|---|---|---|
| 3 | Votes are stored only on "Done voting" (decided after ADR 0005) | Votes arrive; refusals are visible | None | 0005 §6.2 |
| 10 | Three ADRs compare times taken from two clocks | "60 seconds are over" has one answer | One more value in each such read | 0002 §6.2, 0005 §6.1, 0008 §6.3 |
| 11 | The app can't call functions (0006), and every return already does a full read (0007) | It works at all, and the clock is corrected after each return | One view and one `SELECT` grant (**a schema change**); one tiny read per full read | 0002 §8 item 3, 0006 §6.8 |
| 12, 13 | The requester owns tokens and retries (0004 came after 0001) | One place for tokens; no wrong disconnect | None | 0001 §6.1, 0004 §7.3 |
| 16 | 0006 defined what a forced disconnect must delete | Nobody stays in a session without a connection | None | 0004 §7.2 |
| 17 | Two operations write one result | An Extend can't run twice after a crash | None | 0005 §6.1 |
| 18 | Leaving can start the first build | Phones hear about it at once, not at the next 15 s check | None | 0007 §6.4 |
| 20, 22, 26 | 0008's folders came after the interfaces | Import rules that correct code can pass | None | 0003 §6.1, 0006 §6.1, 0008 §6.1, §6.2, §7.2 |
| 23 | `rev` (0007) replaced its purpose | One column and one rule fewer | None: nothing is built yet (**a schema change**) | 0005 §6.4, 0006 §6.4 |
| 24, 25 | The test tools are chosen (0009) | Fewer interfaces and fakes to keep | None | 0005 §6.1, 0007 §6.2 |

### 10.2 Questions

The examples use the session of ADR 0006 §2.3: Dana (host), Avi, Noa and Lior.

#### Question 1. What stands between a screen and the data?

**The problem.** ADR 0008 chose Riverpod and left the structure of the view models to this document. A screen needs data from several places, small rules ("is the button enabled?") and a reaction to each outcome. This decides P15.

- **A. One view model per screen, as a Riverpod `Notifier`.** It holds one immutable state object. The screen draws that state and calls methods such as `toggleArtist()`.
  - Pros: every screen has the same shape; the logic is tested without drawing anything; it is Riverpod's own way, and Flutter's architecture guide strongly recommends view models.
  - Cons: a class and a state type even for a very simple screen; view models depend on Riverpod; their tests need a Riverpod container.
- **B. No view models.** Screens watch the shared data directly and call the gateways. Shared rules are plain functions.
  - Pros: the least code; nothing is copied between the data and the screen.
  - Cons: logic about waiting, errors and buttons ends up in the screen; testing it means drawing the screen; larger screens become hard to read.
- **C. A plain Dart view model, with a thin Riverpod wrapper.** The class knows nothing about Riverpod, and a small provider connects it.
  - Pros: tests need no Riverpod; the logic would survive a change of library.
  - Cons: two pieces per screen; we write the "state changed" notification that Riverpod already has; less common, so harder to find examples for.

**Example.** On the voting screen, Noa has chosen three artists and no language, so "Done voting" is disabled with a reason. With A, a test creates the view model with fakes, selects a language and checks the state. With B, the test draws the screen, taps and looks at the button. With C, the test is like A without the container, and the wrapper needs its own small test.

**Recommendation: A.** One shape for every screen is worth the small extra class, and it uses the library you chose the way it is meant to be used. Rules used by more than one screen still go into plain functions in `core`.

#### Question 2. How does the app move between screens?

**The problem.** Some moves are the user's (open the profile), but many are forced: signed out, no profile yet, Spotify not connected, the session ended while another screen was open. No ADR covers this. The app needs no links from outside: the QR code holds only the 6 characters (ADR 0006 §8.1 item 7), and `flutter_web_auth_2` catches the return from Spotify itself.

- **A. Flutter's own `Navigator`.** Each screen opens the next one.
  - Pros: no dependency; the simplest to learn; Flutter's page on navigation says small apps without complex links can use it directly.
  - Cons: every forced move is code somewhere that must also close whatever is on top; the rules for who may see which screen are spread out.
- **B. `go_router`.** All screens are listed in one place, with one `redirect` function that says where the user must be now.
  - Pros: forced moves are one function that can be tested without screens; screens on top are closed by it too; Flutter's architecture guide recommends it.
  - Cons: a new dependency that needs your approval; one more library to learn; a little code to connect it to Riverpod.
- **C. The state picks the screen.** One widget at the top switches between "sign in", "connect", "home" and "session". `Navigator` is used only for pages on top.
  - Pros: no dependency; the main screen always matches the state.
  - Cons: pages on top still have to be closed by our own code; two mechanisms side by side.

**Example.** Avi is reading "Track sources" when Dana ends the session. With A, code that listens for the end closes the page and opens the home screen. With B, the redirect function sees "no session" and shows the home screen, whatever was open. With C, the session screen underneath changes by itself, and our code closes the page above it.

**Recommendation: B.** Forced moves are the hard part of this app's navigation, and B puts them in one tested function.

#### Question 3. How do we keep "who can do what, and when" the same everywhere?

**The problem.** Requirements §2.3 is a table: state × role × action. ADR 0006 §6.1 decided that the SQL functions check it, because only the database can check and write in one step. But the app needs the same rules to enable the right buttons, so they exist at least twice, in two languages (G12). This decides P16.

- **A. The State pattern on the server.** One TypeScript class per state decides what is allowed, before the SQL function checks again.
  - Pros: the rules of one state are read in one place; a well-known pattern.
  - Cons: the SQL check must stay, so there is now a third copy; the state can change between the class's answer and the write.
- **B. One shared table, tested against both sides.** The table of §2.3 becomes a file in `contracts/`. SQL and Dart each keep their own check, and tests go through every row on both.
  - Pros: a difference between the button and the server fails a test; the same method as the clock (ADR 0002); the requirement itself becomes a test.
  - Cons: one more contract file; it covers only state and role, so conditions such as "the host tapped Done voting first" still need their own tests.
- **C. Separate checks, separate tests.** SQL and the app each have their own checks, tested by requirement ID.
  - Pros: nothing new to build.
  - Cons: both can pass their own tests and still disagree.

**Example.** After stage 4 you decide that Rebuild is also allowed in `playback_blocked`. With A, you change a class, the SQL function and the app. With B, you change one row in the file, and the tests fail in SQL and in Dart until both follow. With C, you change SQL and may forget the app: the button stays disabled, and no test notices.

**Recommendation: B.** It adds no third copy of the rules, and it reuses a method the project already has.

#### Question 4. How does the server recognise its own half-finished edit?

**The problem.** This is a new case in ADR 0005 (rule 10). Before every edit, the server reads the playlist and treats what it doesn't know as the **host's** edits: an unknown track is pinned, and a missing track is blocked for the rest of the session (ADR 0005 §8.2). But if the server itself stops half-way, the playlist also contains tracks the database doesn't know, and nobody but the server put them there. In addition, ADR 0005 §6.4 replaced the stored plan with a table that is rewritten from the real playlist at every read. So the repair 3 minutes later has no record of what the playlist should have been.

- **A. Write down the intention first.** Before the first Spotify call, the server saves the track order it is about to create. The next read compares with it: a track from that list is ours. The list is deleted when the edit is complete.
  - Pros: our tracks and the host's are told apart exactly; the repair knows its target.
  - Cons: a new server-only table or column (a schema change); one more database write per edit.
- **B. Only mark "an edit is running".** If the next read finds the mark, it records no host edits and builds the upcoming part again from the current votes.
  - Pros: a single yes/no value; no list to store.
  - Cons: an edit the host made in that time is undone, against SR-PLAY-08; the upcoming songs may all change because of a crash.
- **C. Accept it.**
  - Pros: nothing to build; it needs a crash or a longer Spotify failure at the wrong moment.
  - Cons: when it happens, the server's own songs are pinned and removed songs are blocked for the rest of the evening; the repair of ADR 0005 §8.1 item 8 still has no target.

**Example.** At 21:10 a recalculation adds 8 new songs, and the server stops before it removes the 8 old ones. At 21:13 the sweeper runs the job again. With A, it sees that the 8 new songs are its own, removes the old ones and finishes. With B, it throws away both sets and builds again; the birthday song Dana moved at 21:11 loses its place. With C, the 8 songs count as Dana's: they stay for the rest of the evening, even if every vote changes.

**Recommendation: A.** The rule "the host's edits win" only works if the server is never mistaken for the host, and the repair you decided on needs a target anyway.

#### Question 5. When exactly does a session become `playback_blocked`?

**The problem.** Premium can be checked only by trying to play (D21), so the first Premium error usually comes from Start playing, in `review`. FR-PLAY-05 then offers a transfer and, "if no Premium host is available", continues in `playback_blocked`. But no transition leads there from `review` (C12), and the server can't know whether someone has Premium. So neither the path nor the moment is defined.

- **A. At once, on the Premium error,** from `review` or from `playing`. The host sees the offer to transfer at the same time.
  - Pros: the server decides alone, and everyone sees the same thing immediately; a successful transfer already leads from `playback_blocked` to `playing`.
  - Cons: leaving `review` means no more Rebuild; every "Done voting" now recalculates a playlist nobody hears yet.
- **B. When the host answers the offer.** The state stays as it is until the host chooses "continue without playback".
  - Pros: the host can still Rebuild while looking for someone with Premium.
  - Cons: a new action and a state that waits for one phone; if the host closes the app, the others don't learn why nothing plays.
- **C. Never from `review`.** A failed first start stays in `review` with a message. `playback_blocked` exists only after music has played.
  - Pros: no new transition; the draft stays editable.
  - Cons: it changes FR-PLAY-05 and D21, because a group without any Premium host can't continue as a voted playlist.

**Example.** Dana doesn't have Premium and taps Start playing at 21:00. With A, all four phones show "Playback needs a host with Spotify Premium", Avi takes over, and the music starts. With B, only Dana sees the offer until answering it. With C, Dana gets a message and the group is still in review.

**Recommendation: A.** Everyone learns at once what is missing, which is when someone with Premium can step in, and the server never waits for a phone.

#### Question 6. What does a typed result look like?

**The problem.** The ADRs all use typed results, each with its own list. Put together (§5), some failures can happen in nearly every operation, and others only in one. In Dart, a closed list (`sealed`) must be written in one file, so a case can't simply be shared between lists in different files. This decides the form of P12.

- **A. One complete list per operation.** `ExtendResult` contains everything that can happen to an Extend, shared failures included.
  - Pros: the signature says everything; the compiler checks every screen completely.
  - Cons: the shared failures are repeated in about fifteen lists; a new one changes all of them.
- **B. One general `Result`:** either a value or a failure from one list for the whole app.
  - Pros: the least code; one familiar shape.
  - Cons: every screen must deal with failures that can't happen there, or use a `default`, which hides the ones that can.
- **C. A list per operation for its own outcomes, plus one case that carries a shared failure.**
  - Pros: special outcomes stay visible in the signature; shared failures are defined and shown in one place.
  - Cons: two levels to understand; someone has to decide which level a new outcome belongs to.

**Example.** Dana taps Start playing. `NeedsSpotifyOpen` needs its own screen with Retry. `RateLimited` needs the same short message as everywhere else. With A, the Start playing screen handles both, and so does every other screen for `RateLimited`. With B, the End session screen also has to say what it does with `NeedsSpotifyOpen`. With C, the screen handles `NeedsSpotifyOpen` and passes the shared failure to the common message.

**Recommendation: C.** It matches how the outcomes really divide, and a new shared failure is then one change instead of fifteen.

---

## 11. Decision

*Empty until the project owner decides (CLAUDE.md rule 9).*

## 12. After the decisions, in the same PR

- **This document:** §11 filled in, status Accepted, the open notes in §5, §7 and §8 replaced by the answers.
- **ADRs 0001–0008:** dated notes (point 43 and the approved ◆ points).
- **[`requirements.md`](requirements.md):** §2.2 and FR-PLAY-05 (as question 5 is answered), SR-SPOT-01 (point 15), SR-PLAY-03 (point 21), FR-MYPL-02 (point 6), and §5 if question 4 changes the repair.
- **[`architecture-principles.md`](architecture-principles.md):** §5 points to the catalogue here.
- **[`project-definition.md`](project-definition.md) §13:** the design document row, and stage 4 reminders for new outcomes such as `AccountInUse` and `MustTransferFirst`.
- **[`README.md`](../README.md):** stage 3 done (CLAUDE.md rule 11).

## Sources

Read on 2026-12-30; everything else comes from this repository.

- Flutter: [Navigation and routing](https://docs.flutter.dev/ui/navigation) (when `Navigator` is enough) and [Architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations) (view models "strongly recommend", `go_router` "recommend").
- Riverpod: [What's new in 3.0](https://riverpod.dev/docs/whats_new) (`Notifier`; `ChangeNotifierProvider` moved to "legacy"; `ref.mounted`, behind point 36).
- pub.dev: `go_router` 18.2.1 (2026-12-14), `flutter_lints` 6.0.0.
