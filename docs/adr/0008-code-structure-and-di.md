# ADR 0008: Code structure, dependency injection and the time-based trigger

**Status:** Accepted (decided by the project owner on 2026-12-23, CLAUDE.md rule 9). §8 records the decisions; §2, §4 and §5.2 are kept as they were proposed, so the reasoning stays visible.
**Date:** 2026-12-23 (accepted the same day: §8 filled in, points 2 and 4 updated and point 22 added in §5.1, §6, §7 and §9–§11 rewritten for the options as decided, the Riverpod pausing check in §6.5)
**Stage:** 3 (Architecture & data model), eighth ADR
**Inputs:** [`requirements.md`](../requirements.md) SR-LANG-01/02, FR-LANG-04, FR-VOTE-02, FR-HOST-03/04, SR-PLAY-02, FR-END-01, SR-DATA-01/03, §2.2, §11, NFR-SEC-01/03, NFR-PORT-01, NFR-PERF-01; [`project-definition.md`](../project-definition.md) D10, D13, D16, §9, §13; [ADR 0001](0001-playback-mechanism.md) §6; [ADR 0002](0002-shared-clock-function.md) §6, §8; [ADR 0003](0003-app-sign-in-method.md) §6; [ADR 0004](0004-server-side-spotify-connection.md) §6; [ADR 0005](0005-session-concurrency.md) §6, §9; [ADR 0006](0006-data-model-and-rls.md) §6, §8.1 item 3, §9; [ADR 0007](0007-realtime.md) §6, §9; [`architecture-principles.md`](../architecture-principles.md) §2–§8; CLAUDE.md rules 1–5, 9–12.

This is the first ADR in the format of CLAUDE.md rule 12: there is no §3, and each question in §5 ends with its recommendation on a line of its own.

---

## 1. Context

### 1.1 What this ADR covers

1. **How the app's code is divided**, and what stops the core from importing Flutter or Supabase (principles §7 item 2; question 1).
2. **How objects get their dependencies in the app**, and whether a library helps (principles §7 item 3; question 2).
3. **How the Edge Functions are divided** (question 3).
4. **What acts on time-based events** when nobody calls the server: the 60-second takeover deadline and the clock passing the end of the playlist (handed over by ADR 0005 §9, ADR 0006 §1.1 and ADR 0007 §9; question 4).
5. **Three smaller inputs from ADR 0006:** where the app gets the languages of its own pool, where unsubmitted choices are kept on the phone, and whether the SQL also exists as generated types (§5.1).

Not covered: tests and CI (ADR 0009); view models, navigation, naming, coding conventions and the full class diagrams (`docs/design.md`); screens and wording (stage 4).

### 1.2 What is already decided

Nothing below is asked again (CLAUDE.md rule 10).

- **One composition root, constructor injection, no global factory;** the app and its tests differ only in what the root builds. Interfaces only where there are two implementations today or a requirement names the variation. Fakes live in test code. (Principles §2.)
- **The direction of dependencies** is UI → app logic → core ← adapters (principles §4.2).
- **The build algorithm runs only on the server.** In the app, the core is small: `currentTrackAt`, our own data types and the interfaces the app owns. `currentTrackAt` exists in Dart and TypeScript, checked by `contracts/clock/` (ADR 0002).
- **The app reads through RLS and writes only through Edge Functions** (ADR 0006 §8.1 item 2).
- **The server is stateless** (principles §2). Playlist work goes through the per-session job queue; a sweeper runs every minute and already starts orphaned jobs and the one automatic repair (ADR 0005 §8.1).
- **Unsubmitted votes and languages stay in local storage on the phone** until "Done voting" (ADR 0006 §8.1 item 3). Only the place in the code is open.
- **The app adds no automatic retries of its own** (requirements §11).
- **No app code before stages 1–5 are approved.** This ADR adds none.

### 1.3 Facts checked for this ADR (2026-12-23)

| Fact | Source |
|---|---|
| Flutter's architecture guide **strongly recommends** dependency injection, abstract repository classes and fakes. For DI it names the `provider` package. It lists `ChangeNotifier` as **conditional**: "There are many options to handle state-management, and ultimately the decision comes down to personal preference." | [Architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations) |
| Its case study groups the UI **by feature** and the data layer **by type**, "because repositories and services can be used across different features", with a `domain/` folder for shared types. | [Architecture case study](https://docs.flutter.dev/app-architecture/case-study) |
| Current versions: `provider` 6.1.6 (2026-12-10), `flutter_riverpod` 3.5.0 (2026-11-06), `flutter_bloc` 9.1.4 (2026-12-16; it depends on `provider`), `shared_preferences` 2.5.6 (2026-10-05). `supabase_flutter` 2.18.6 already depends on `shared_preferences`. | pub.dev, package pages |
| **Riverpod 3 retries by default:** a provider that fails is run again automatically, up to 10 times with a growing delay. A `retry` callback on the root `ProviderScope` can stop it. Listeners in widgets that aren't visible are paused. | [What's new in Riverpod 3.0](https://riverpod.dev/docs/whats_new) |
| **Pub workspaces** (Dart 3.6 and later) let several packages in one repository share one dependency resolution and one lockfile. | [Pub workspaces](https://dart.dev/tools/pub/workspaces) |
| **Edge Functions:** Supabase advises "fat functions": "Develop few, large functions by combining related functionality. This minimizes cold starts." Shared code goes in `_shared`, and each function's bundle includes what it imports. | [Development environment](https://supabase.com/docs/guides/functions/development-environment) |
| JWT verification is set **per function** in `config.toml`. | [Development tips](https://supabase.com/docs/guides/functions/development-tips) |
| Limits: 100 functions per project on Free; 150 s wall clock and **2 s CPU per worker**; one worker can serve several requests. | [Edge Functions limits](https://supabase.com/docs/guides/functions/limits) |
| **`pg_cron`** accepts `[1-59] seconds` as a schedule. Its history table `cron.job_run_details` gets a row per run and is **never cleaned automatically**. | [Cron quickstart](https://supabase.com/docs/guides/cron/quickstart) |
| `supabase gen types` produces TypeScript, Go, Swift and Python types; the page lists no Dart output. | [Local development workflow](https://supabase.com/docs/guides/local-development/cli-workflows) |
| `shared_preferences` gives no guarantee that a write has reached the disk when the call returns, and "must not be used for storing critical data". `SharedPreferencesAsync` is one of the APIs recommended for new code. | [shared_preferences](https://pub.dev/packages/shared_preferences) |
| Android's Auto Backup is **on by default** and includes shared preferences and the app's files. `allowBackup="false"` stops cloud backup, but on some Android 12+ devices not phone-to-phone transfer, which needs its own `data-extraction-rules`. | [Auto Backup](https://developer.android.com/identity/data/autobackup) |

**Tested for this ADR** (Dart 3.14.5, two throwaway packages, `app` and `core`, where `core` imports `package:http` without declaring it):

| Setup | `dart analyze` in `core` | The app that uses `core` |
|---|---|---|
| Pub workspace, no lint | **No issues found** | Compiles and runs |
| Pub workspace, lint `depend_on_referenced_packages` set to error | Error | Compiles and runs |
| Separate packages without a workspace, no lint | Error (the import can't be resolved) | Compiles and runs |

So a separate package is **not a wall by itself**: the app builds in all three setups, and the check comes from running the analyzer on `core` (with the lint, in a workspace). Principles §3.3 says that with a separate package "the compiler enforces the rule for us"; that sentence needs a correction whatever question 1's answer is (§4.1).

---

## 2. Options

The full options, with pros, cons and an example, are in §5.2. In short:

| Question | A | B | C |
|---|---|---|---|
| 1. Dividing the app's code | Folders in one package | A pure Dart `core` package plus the app | A package per layer |
| 2. Wiring and screen updates in the app | Flutter's own classes only | `provider` | Riverpod |
| 3. Dividing the Edge Functions | One per operation | One per area | One for everything it can hold |
| 4. Acting on time-based events | The one-minute sweeper | The phones, with the sweeper behind them | A database check every 5 seconds |

`bloc` isn't listed in question 2: its Flutter package uses `provider` for dependency injection, so for wiring it is option B with a different way to write view models. `get_it` isn't listed because it is a global registry, which principles §2 rules out.

---

## 4. What changes with each option

### 4.1 In any case

- **In this PR:** this ADR and the README's Status section (CLAUDE.md rule 11). Nothing else changes before the decisions.
- **After the decisions, in this PR:**
  - `architecture-principles.md`: §7 items 2 and 3 (resolved), §3.3 (the "compiler enforces" sentence corrected with §1.3's test), §2 (which DI tool), §6 (a checklist line for the import tests on both sides).
  - `requirements.md`: FR-VOTE-02 and FR-LANG-04 (where drafts and languages come from), FR-HOST-03 (a late "Keep", and how exact the 60 seconds are), §2.2 (what triggers `finished_playback`), SR-DATA-03 (trimming the cron history).
  - `project-definition.md`: §9 (a row for the draft choices on the phone), §13 (this ADR on the data model row).
- **New dependencies are only approved in principle here** and added in the implementation stage: `shared_preferences` as a direct dependency (§5.1), plus whatever question 2 brings.

### 4.2 By question

| Question | A | B | C |
|---|---|---|---|
| **1** | One `pubspec.yaml`. An import test guards `lib/domain/`. | Two pubspecs and a workspace root. The lint and an analyzer run on `core` guard it. | A pubspec per layer. The lint guards each one. |
| **2** | No dependency. We write one small `InheritedWidget` for scoping. | `provider` added. | `flutter_riverpod` added, with its automatic retry turned off at the root (requirements §11). |
| **3** | About 25 folders under `supabase/functions/`. | Five folders. ADR 0004's `spotify-connect-start` and `spotify-status` become routes of one function. | Three folders. |
| **4** | The sweeper calls `DueEvents` (§6.3). No schema change. | The sweeper and a new app operation call `DueEvents`. No schema change. | A second cron job, a SQL check and a new column `pub.sessions.playback_ends_at` (a schema change to ADR 0006 §6.4). |

---

## 5. Open points

### 5.1 Points derived for review

Not decided until the project owner approves them and they are recorded in §8. Any line can become a full question.

**Structure**

1. **Top-level folders:** `app/` (Flutter), `supabase/` (functions, migrations, config), `contracts/`, `docs/`, `tools/`. The Supabase CLI expects `supabase/`, and `contracts/` is already decided (ADR 0002 §8 item 4).
2. **Inside the app** *(updated with decision 1)*: UI by feature and adapters by the thing they wrap, in the app package; shared types, interfaces and `currentTrackAt` in the separate `core` package, so there is no `domain/` folder. Otherwise this is Flutter's own layout (§1.3), and it keeps what changes together in one place (principles §4.1, CCP).
3. **Server folders** follow ADR 0004 §6.4 and ADR 0005 §6.5 (`_shared/core`, `spotify`, `tokens`, `playlist`, `session`), plus `_shared/account` and `_shared/db`; only `_shared/db` imports the Supabase client (DIP, principles §3.3).
4. **Import tests on both sides:** a Dart test and a Deno test read the source files and fail on an import that breaks §6.1 or §6.2, because the compiler doesn't catch it (§1.3; principles §3.3, §4.2). *(Updated with decision 1:)* the separate `core` package doesn't replace the Dart test: it is still needed for the rules inside the app, and for `dart:io` in `core`, which the lint can't see because it isn't a package.
5. **Server wiring is plain code:** each function's `index.ts` is its composition root and passes dependencies through constructors, with no DI library (principles §2, YAGNI).
6. **Nothing that belongs to a user or a session is kept in a module-level variable** in a function, since a worker can serve several requests (§1.3; stateless server, principles §2).
7. **One `SessionSync` per open session,** created when the user enters it and disposed when they leave it, so no session data outlives the session in memory (ADR 0007 §6.2, SR-DATA-01).

**Data on the way between app and server**

8. **The languages of a user's own pool come from the server:** the join answer includes them, and a read operation returns them again when the app restarts. The app has no detector, so SR-LANG-02's single place holds, and nothing is stored (D10). The app then no longer needs the 18 KB of titles in ADR 0007 §6.8's full read.
9. **Result codes and state names are listed once** in `contracts/api/`, and a Dart test and a Deno test compare their own types with the list, as ADR 0002 does for the clock. The app treats an unknown code as a general failure (principles §3.2).
10. **SQL lives only in migrations.** TypeScript types are generated from them, committed and never edited by hand. Dart rows are mapped by hand in the Supabase adapter, because the CLI has no Dart output (§1.3).
11. **No code generation in the app** (`freezed`, `json_serializable`): Dart 3 sealed classes cover the typed results, and it would add dependencies and a build step (YAGNI, principles §2).
12. **Build settings** (Supabase URL, publishable key, Google Web client ID) are passed at build time with `--dart-define-from-file`, from a file that isn't committed. None of them is a secret (NFR-SEC-01, CLAUDE.md rule 3).

**Unsubmitted choices on the phone**

13. **`DraftChoicesStore`** keeps them, keyed by user and session, as artist URIs and language names only; it is an interface because it has a real and a fake version (FR-VOTE-02, principles §2).
14. **The real version uses `shared_preferences`,** added as a direct dependency (it is already installed through `supabase_flutter`). Its weak write guarantee is acceptable here: the worst case is choosing again (§1.3).
15. **A draft is deleted** after a successful "Done voting", on leave, Disconnect, sign-out and Delete account, and when the app finds that session gone (SR-DATA-01, SR-DATA-02). **What remains:** on a phone where the app is never opened again, the draft stays until the app is uninstalled, because no server can reach it.
16. **Android backup is turned off for the app,** for cloud and phone-to-phone transfer, so drafts and the sign-in session aren't copied to Google Drive or a new phone (§1.3; NFR-PRIV-01). On a new phone the user signs in again.

**Time-based events (the same for every answer to question 4)**

17. **One server routine, `DueEvents`, handles both events.** It decides by the server's clock, never by the caller's, and running it twice changes nothing, so an early, late or repeated call is harmless (SR-CONC-01).
18. **A "Keep" that arrives after the 60 seconds is refused,** even if the transfer hasn't started yet, and it starts the transfer itself, because FR-HOST-03 says the role moves when the host doesn't answer within 60 seconds.
19. **The move to `finished_playback` waits while a playlist job is pending or running,** so it can't overtake an Extend that is about to add tracks (SR-CONC-01). Joining and voting still close on time, because each write checks the clock itself (FR-SES-04).
20. **Neither event counts as activity** for the 12-hour limit, since nobody did anything (D13, SR-END-04).
21. **The hourly cleanup job also trims `cron.job_run_details` to 7 days.** The one-minute sweeper alone adds 1,440 rows a day that nothing deletes (§1.3; new fact, SR-DATA-03).
22. *(Added 2026-12-23 by the project owner.)* **When `DueEvents` answers `nothingDue` with `nextInMs`, the phone calls again after that time;** otherwise a call that arrives slightly early would fall back to the sweeper (question 4 B). This isn't an automatic retry in the sense of requirements §11: see §6.3.

### 5.2 Questions

Each question says why existing decisions don't settle it (CLAUDE.md rule 10). The examples use the session of ADR 0006 §2.3: Dana (host), Avi, Noa and Lior, on Friday 18 December 2026.

#### Question 1. How is the app's code divided?

**The problem.** The rules in the app's core must not depend on Flutter or Supabase (principles §3.3), and something has to notice when they do. Principles §7 item 2 leaves the choice between folders and separate packages open. Two things are new since that was written: the build algorithm left the app (ADR 0002 §1.1), so the core is now one function, our data types and the interfaces; and a separate package turned out not to be a wall by itself (§1.3).

- **A. Folders in one package.** `lib/domain/`, `lib/data/`, `lib/session/`, `lib/ui/`, with the import test guarding the direction.
  - Pros: one `pubspec.yaml` and one test command; moving a file is just a move; the import test can express any rule, including "one feature's UI doesn't import another's".
  - Cons: the rule lives in a test we write and maintain; a wrong import shows up when tests run, not while typing; the separation is less visible to someone browsing the repository.
- **B. A pure Dart `core` package plus the app,** in a pub workspace.
  - Pros: the boundary is visible in the folder tree and in `core/pubspec.yaml`; the editor marks a wrong import while typing (with the lint on); the core's tests run with `dart test`, without Flutter.
  - Cons: two packages to configure, analyze and test; it depends on a lint staying on; it guards only the core, so the rules inside the app still need the import test.
- **C. A package per layer** (`core`, `data`, `session`, `ui`, and the app that joins them).
  - Pros: every layer boundary is declared in a pubspec; closest to how large teams divide an app.
  - Cons: the most setup for an app of about ten screens; most features touch several packages in one PR; adding a dependency means deciding in which pubspec it goes.

**Example.** While writing "Now playing", someone adds `import 'package:supabase_flutter/supabase_flutter.dart'` to the file that holds `currentTrackAt`. With A, the app runs, and the import test fails with the file and the line. With B or C, the editor underlines the import and the analyzer fails, and the app still runs if nobody looks. With B or C and the lint switched off, nothing reports it.

**Recommendation: A.** The app's core is now too small to earn its own package, and all three options rely on a check we have to run anyway; `domain/` can become a package later without changing its contents.

#### Question 2. How do objects reach the screens, and how do screens hear about changes?

**The problem.** The composition root builds the gateways once and passes them through constructors (principles §2). In Flutter, two gaps remain: a screen deep in the widget tree needs its view model without every widget in between passing it on, and it must redraw when that view model changes. Objects such as `SessionSync` must also live exactly as long as a session. Principles §7 item 3 leaves the tool open, and a library is a new dependency, which needs approval. The structure of the view models themselves stays with `docs/design.md`.

- **A. Flutter's own classes only.** View models extend `ChangeNotifier`, screens listen with `ListenableBuilder`, and one `InheritedWidget` of ours hands objects down.
  - Pros: no dependency; nothing hidden, so every step can be explained in an interview; nothing to upgrade.
  - Cons: we write and test the scoping and disposal code that the libraries already have; a screen that needs only one field of a view model redraws on every change unless we add code for it.
- **B. `provider`.** The same `ChangeNotifier` view models; the package hands them down, creates and disposes them with their part of the tree, and can redraw on a single field (`context.select`).
  - Pros: named in Flutter's own guide for DI; view models stay plain classes with constructor parameters, so their tests don't touch the package; small, with few concepts to learn.
  - Cons: a missing provider is found when the screen opens, not when compiling; loading and error states have to be modelled by us; `ChangeNotifier` relies on remembering to call `notifyListeners()`.
- **C. Riverpod.** Dependencies and view models are declared as top-level providers; screens watch them; tests override them.
  - Pros: no runtime "provider not found"; loading, data and error come as one type (`AsyncValue`); dependencies between providers are tracked and disposed automatically; more downloads per month than `provider` (4.9 against 1.6 million).
  - Cons: the largest set of concepts to learn; the wiring is spread over top-level declarations rather than one root, which stretches principles §2, although the objects themselves live in a container; view models extend Riverpod's classes; its automatic retry and its pausing of hidden screens must be understood, and the retry turned off, to respect requirements §11.

**Example.** Noa opens the voting screen, which needs the shared artist list (`SessionSync`), her saved draft (`DraftChoicesStore`) and "Done voting" (`SessionActionsGateway`). With A, the session scope we wrote builds `VotingViewModel(sync, drafts, actions)`, and we make sure it is disposed when she leaves. With B, a `ChangeNotifierProvider` above the screen makes the same constructor call and disposes it. With C, a `votingProvider` watches three other providers, and the test replaces them with overrides instead of passing constructor arguments. If the artist list can't be read, A and B show the error that the view model sets, while C would by default try again up to 10 times first.

**Recommendation: B.** It fits the decided composition root and constructors without stretching them, saves the scoping code of A, and leaves view models that don't depend on the library.

#### Question 3. How are the Edge Functions divided?

**The problem.** The ADRs name about 25 operations: profile, delete account, Spotify connect, status and disconnect, create, join, leave, "Done voting", save settings, Start playing, Rebuild, Extend, transfer, takeover and its answer, End and others. ADRs 0004 and 0005 used working names for some functions and left the layout to this ADR. A function that hasn't run recently has to boot first (a cold start), and the person who tapped waits for it. Two entry points must stand apart in every option, because JWT verification is set per function and they are called without a user's JWT: `spotify-callback` and `sweep-sessions`.

- **A. One function per operation.**
  - Pros: each function is small, and its name in the logs says what happened; a deployment touches one operation; a crash or a CPU limit in one can't affect another.
  - Cons: rarely used operations boot nearly every time; about 25 entry points repeat the same wiring; against Supabase's "fat functions" advice.
- **B. One function per area:** `account`, `spotify-connection`, `session`, plus the two above.
  - Pros: during an evening, the frequent calls keep `session` running for the rare ones; the wiring exists once per area; an area maps to the folders of §6.2.
  - Cons: a small router inside each function; a mistake in `session` can take down all session operations; requests that share a worker share its 2 s of CPU.
- **C. One `api` function for everything with a JWT,** plus the two above.
  - Pros: the fewest cold starts and one place for the JWT check, error mapping and logging.
  - Cons: every change deploys everything; a broken import takes down sign-up, sessions and Disconnect together; the largest bundle to boot.

**Example.** At 21:40 Dana taps Extend for the first time that evening. With A, `extend` has never run, so it boots while Dana waits. With B, Noa's "Done voting" a minute earlier probably left `session` running, so Extend usually starts at once; the first Disconnect of the evening still boots `spotify-connection`. With C, nearly everything after the first call is already running. How long a boot takes for our code isn't known yet: Supabase's pages give no figure, and it will be measured in implementation (NFR-PERF-01).

**Recommendation: B.** It removes the wait where people would notice it, during a session, while a mistake in session code can't stop someone from disconnecting Spotify or deleting their account.

#### Question 4. What acts on time-based events when nobody calls the server?

**The problem.** Two things happen because time passes, not because someone taps: the host doesn't answer a takeover request within 60 seconds (FR-HOST-03), and the clock passes the end of the playlist (§2.2). An Edge Function runs only when called. The decisions so far say **what** happens at those moments but not **who** starts it; ADR 0005 §9 named the sweeper as one candidate.

- **A. The one-minute sweeper.** Each run also calls `DueEvents` for sessions that are due.
  - Pros: nothing new to build or schedule; works with every phone locked.
  - Cons: up to a minute late, so a 60-second countdown can end in up to 60 more seconds of waiting, and the End / Extend screen can appear up to a minute after the music.
- **B. The phones, with the sweeper behind them.** When the countdown reaches zero, the phone that asked to take over calls the server; when the clock passes the end, the host's phone does. If they are locked or offline, the sweeper acts within a minute.
  - Pros: on time, within a second or two, whenever the person waiting has the app open; no schema change; nothing runs when nobody is there.
  - Cons: two paths to the same event to build and test; with the phone locked it is as late as A; the app calls the server without a tap (one call per event, not a retry).
- **C. A database check every 5 seconds.** A second `pg_cron` job runs a short SQL check and calls the server only when something is due.
  - Pros: at most about 5 seconds late, whatever the phones do; one path only.
  - Cons: 17,280 runs a day, all year, for an app used on some evenings, each adding a history row to trim; SQL needs the end time as a stored column, kept in step with every change to the playlist or the clock.

**Example.** At 21:15:10 Avi taps "Take over as host". Dana's phone is locked, and at 21:16:10 Avi's countdown reaches zero. With A, the next sweep after that is at 21:17:00, so Avi looks at a finished countdown for 50 seconds. With B, Avi's phone calls at 21:16:10 and the transfer starts about a second later; if Avi had locked the phone, it would start at 21:17:00, as with A. With C, it starts by about 21:16:15 either way.

**Recommendation: B.** It is on time exactly when someone is looking at the countdown or waiting for the End / Extend screen, and it adds no schedule and no column; when nobody is looking, a minute's delay is hardly noticed.

---

## 6. Interfaces and modules assumed

*For the options as decided (§8).* Working names; `docs/design.md` brings them together.

### 6.1 The app

```
app/                     the Flutter app, and the root of the pub workspace
  pubspec.yaml           workspace: [packages/core]
  lib/main.dart          composition root
  lib/providers/         Riverpod declarations, typed by core's interfaces
  lib/session/  lib/data/  lib/ui/
  packages/core/         the pure Dart package
```

The workspace root is `app/`, not the repository root, so the top-level folders of §5.1 point 1 stay as approved and `tools/spotify-probe` keeps its own setup. Tested on 2026-12-23 with Flutter 3.50.4: one lockfile, both packages' tests pass, and an undeclared import in `core` is an error from either folder.

| Module | Holds | May import | Rough I |
|---|---|---|---|
| `core` (package) | `currentTrackAt`, our data types and typed results, the interfaces below, `Clock` | nothing of ours; no Flutter, Riverpod, Supabase or `dart:io` | 0 |
| `lib/data/supabase`, `auth`, `spotify_connect`, `local` | The real implementations: one folder per wrapped package (Adapter) | `core` and the package it wraps | medium |
| `lib/session` (app logic) | `SessionSync`, `DueCaller` (§6.3), server-time correction | `core` | low |
| `lib/providers` | One provider per interface, with no implementation until the root overrides it; the providers that build `lib/session` objects | `core`, `lib/session`, Riverpod | medium |
| `lib/ui/<feature>` | Screens, view models and their providers | `core`, `lib/session`, `lib/providers`, `lib/ui/core`, Riverpod | high |
| Composition root (`main.dart`) | Overrides each provider with its real implementation, turns retry off, holds the open session (§6.5) | everything | 1 |

**What guards the rules:**
- **`core`:** the lint `depend_on_referenced_packages`, set to error in `core/analysis_options.yaml`, reports a package that isn't declared. The import test covers `dart:io`.
- **Inside the app:** the import test. No feature imports another feature, `lib/ui` never imports `lib/data`, only `lib/data` imports the wrapped packages, `lib/session` never imports Riverpod, and nothing imports the composition root.

**Riverpod rules:**
- Our classes take their dependencies through constructors, and a provider only calls the constructor. So principles §2 holds, and most tests need no Riverpod at all.
- Automatic retry is off on the root container (`retry: (_, _) => null`), and in tests that build a container (requirements §11).
- Providers are written by hand, without `riverpod_generator` (§5.1 point 11).

**Interfaces the app owns** (in `core`), split by who uses them (ISP):

| Interface | From | Used for |
|---|---|---|
| `AuthGateway` | ADR 0003 | Sign in, sign out, who is signed in |
| `SpotifyConnectionGateway` | ADR 0004 | Connect, status, Disconnect |
| `SessionReader`, `MyPlaylistsReader` | ADR 0006 | Reads under RLS |
| `SessionSignals` | ADR 0007 | Pushes |
| `SessionActionsGateway` | ADR 0005 | Host actions, "Done voting", and `resolveDue` (§6.3); it absorbs ADR 0001's `PlaybackGateway`, whose operations are the same calls |
| `SessionMembershipGateway` (new) | this ADR | Create, join, leave, save settings, the languages of the user's own pool |
| `AccountGateway` (new) | this ADR | Profile, delete account, mark the End message as shown |
| `DraftChoicesStore` (new) | this ADR | Unsubmitted choices on the phone |

```
abstract interface class DraftChoicesStore {
  Future<DraftChoices?> read(UserId user, SessionId session);
  Future<void> save(UserId user, SessionId session, DraftChoices choices);
  Future<void> deleteAllFor(UserId user);
}
```

### 6.2 The server

**Five functions:** `account`, `spotify-connection`, `session` (with a JWT), `spotify-callback` and `sweep-sessions` (without a user's JWT).

**Each `index.ts` holds wiring and routing only:** check the caller, build the objects, pick the route, turn the typed result into a response. Every rule and every decision is in `_shared`. No function folder imports another.

| Folder under `supabase/functions/` | Holds | May import | Rough I |
|---|---|---|---|
| `_shared/core` | Build algorithm, `LanguageDetector`, `currentTrackAt`, `ClockAnchorRules`, `fillHoles`, `planUpcomingEdit`, `RepairPolicy`, `Clock`, result types | nothing | 0 |
| `_shared/spotify` | `SpotifyRequester` and the Spotify interfaces with their HTTP implementations | `core` | low |
| `_shared/tokens` | `AccessTokens`, `TokenCipher`, the `TokenStore` interface | `core`, `spotify` interfaces | medium |
| `_shared/playlist` | `PlaylistEditor` | `core`, `spotify` interfaces | medium |
| `_shared/session` | Jobs, runner, handlers, `DueEvents`, the storage interfaces they need | `core`, `playlist` and `spotify` interfaces | medium |
| `_shared/account` | Profile, Disconnect and Delete account flows | `core`, `tokens`, one `session` interface (a lone host's Disconnect ends the session, FR-HOST-07) | medium |
| `_shared/db` | Every storage interface implemented over SQL functions; the generated types | the interfaces it implements, the Supabase client | high |
| Each function's `index.ts` | Wiring and routing | everything in `_shared` | 1 |

To keep the parts loosely connected, one part uses another only through an interface, and `index.ts` passes the implementation in. `_shared/db` depends on the interfaces, never the other way round, so there is no loop (ADP). The Deno import test checks all of this.

### 6.3 `DueEvents` and who calls it

```
interface DueEvents {
  resolve(sessionId): Promise<
    | { kind: "nothingDue"; nextInMs?: number }
    | { kind: "transferQueued"; jobId: string }
    | { kind: "playbackFinished" }>;
}
```

**On the server** it reads the session, compares the takeover request time and the clock (`currentTrackAt`) with the server's `Clock`, and then either queues a transfer job (ADR 0005) or calls one SQL function that moves the session to `finished_playback`. Both writes lock the session row first and send one signal (ADR 0007 §6.6). The `session` function offers it to members of the session (`resolveDue`), and `sweep-sessions` runs it every minute for sessions that are due.

**On the phone,** `DueCaller` in `lib/session` plans one call at a time:
- the phone that asked to take over calls when the countdown reaches zero; the host's phone calls when the clock passes the end;
- a change to the request, the anchor or the playlist replaces the planned call, and leaving the session cancels it;
- on `nothingDue` with `nextInMs`, it calls again after that time (§5.1 point 22);
- on `nothingDue` without `nextInMs` (for example, a playlist job is still running, point 19), or if the call fails, it does nothing more, and the sweeper takes over.

**Why calling again after `nextInMs` isn't an automatic retry.** Requirements §11 forbids the app to repeat a call **that failed**, because repeating it blindly could multiply Spotify calls or run an action twice. Here nothing failed: the server answered, and the answer was "not yet, come back in this many milliseconds". The next call is a new, planned question at a time the server chose. It is also bounded: one planned call at a time, only while an event is ahead, and a call that does fail is never repeated.

### 6.4 Patterns

Composition Root and constructor injection (the root's provider overrides choose the implementations), Adapter, Abstract Server, Repository, and Observer (`SessionSync`), all from principles §5 or earlier ADRs.

### 6.5 Riverpod's pausing and `SessionSync` *(checked 2026-12-23 at the project owner's request)*

**The question:** can Riverpod's pausing of hidden widgets stop `SessionSync`, its signals or the 15-second check while another screen covers the session screen?

**The answer:** yes, if the signals or the timer run inside providers that only a widget listens to. Not with the structure below.

**How it works** (source of `flutter_riverpod` and `riverpod` 3.5.0): a widget's `ref.watch` is paused when a full screen covers it. A provider whose listeners are all paused is paused too; it then pauses the stream it listens to and the providers it depends on. A plain Dart object that a provider created isn't touched, so its own timers and subscriptions go on.

**Tested** with widget tests (Flutter 3.50.4, `flutter_riverpod` 3.5.0). The session screen was covered by a full-screen route for 60 seconds, which is four checks, and one or two signals were sent meanwhile:

| Structure | Signals received while covered | Checks run while covered |
|---|---|---|
| Signals and the timer as `StreamProvider`s watched by the screen | **0 of 1** (delivered on return) | **0 of 4** |
| A sync provider that listens to a signals provider | **0 of 1** | not tested |
| `SessionSync` as a plain object with its own subscription and timer | 2 of 2 | 4 of 4 |
| The same, also held from outside the widget tree | 1 of 1 | 4 of 4 |

With the last structure, `SessionSync` kept running when no widget used it at all, and was disposed as soon as the hold was released. A dialog on top of the screen pauses nothing.

**The rules that follow:**
1. `SessionSync` and `DueCaller` are plain Dart classes that own their subscription to `SessionSignals` and their timers. Neither signals nor timers go through a provider on the way in.
2. The composition root **holds** the open session with `ProviderContainer.listen`, from entering the session to leaving it, so its life doesn't depend on any screen.
3. Screens watch the resulting `SessionSnapshot` through providers. Pausing those is harmless and saves redraws: when the screen returns, it shows the latest snapshot.

This is about screens inside the app. When the whole app goes to the background, ADR 0007 §8.1 item 4 holds unchanged: the socket closes, and the app reads everything when it returns. A widget test with a covering screen goes to ADR 0009 (§9), so a later Riverpod version can't change this unnoticed.

---

## 7. Diagrams

### 7.1 The app's modules (an arrow means "imports")

```mermaid
flowchart TD
    ROOT["main.dart: composition root"] --> UI["lib/ui: features"]
    ROOT --> DATA["lib/data: adapters"]
    ROOT --> PROV["lib/providers"]
    UI --> PROV
    UI --> SES["lib/session: SessionSync, DueCaller"]
    PROV --> SES
    subgraph PKG["package core (pure Dart)"]
        CORE["currentTrackAt, types, interfaces"]
    end
    UI --> CORE
    PROV --> CORE
    SES --> CORE
    DATA --> CORE
    DATA --> EXT["supabase_flutter, google_sign_in,<br/>flutter_web_auth_2, shared_preferences"]
```

### 7.2 The server's modules

```mermaid
flowchart TD
    FN["Functions: index.ts<br/>wiring and routing only"] --> SES["_shared/session"]
    FN --> ACC["_shared/account"]
    FN --> DB["_shared/db"]
    SES --> PL["_shared/playlist"]
    PL --> SP["_shared/spotify"]
    SES --> SP
    ACC --> TOK["_shared/tokens"]
    ACC -- "one interface" --> SES
    TOK --> SP
    DB -. "implements interfaces of" .-> SES
    DB -. "implements interfaces of" .-> TOK
    DB -. "implements interfaces of" .-> ACC
    SES --> CORE["_shared/core"]
    PL --> CORE
    SP --> CORE
    TOK --> CORE
    ACC --> CORE
```

### 7.3 A takeover deadline passes

```mermaid
sequenceDiagram
    participant A as Avi's phone (DueCaller)
    participant SW as sweep-sessions
    participant DE as DueEvents
    participant DB as SQL functions
    participant RT as Realtime
    Note over A: countdown reaches zero
    A->>DE: resolveDue
    DE->>DB: read request time, anchor, durations
    opt 60 s not over by the server's clock
        DE-->>A: nothingDue, nextInMs 300
        Note over A: waits 300 ms, as told
        A->>DE: resolveDue
    end
    DE->>DB: queue transfer job, session row locked first
    DB-->>RT: changed (jobs, session)
    DE-->>A: transferQueued
    SW->>DE: resolve, every minute
    Note over SW,DE: nothing left to do, or the first to act if Avi's phone was locked
```

---

## 8. Decision

*Decided by the project owner on 2026-12-23 (CLAUDE.md rule 9). §2, §4 and §5.2 are kept as they were proposed; where a decision differs from the recommendation, this section wins.*

### 8.1 Decisions

1. **Dividing the app's code: B.** A pure Dart `core` package plus the app, in a pub workspace.
2. **Wiring and screen updates: C, Riverpod,** with its automatic retry turned off (§4.2, §6.1). *The project owner's reason:* it is the successor of `provider` and does more by itself. `flutter_riverpod` is approved in principle and added in the implementation stage.
3. **Edge Functions: B, one per area.** *The project owner's reason:* no repeated code, and no strong dependencies between the parts. **Addition:** each `index.ts` holds wiring and routing only; the logic is in `_shared` (§6.2).
4. **Time-based events: B.** The phones call, with the sweeper behind them (§6.3).
5. **Derived points (§5.1): 1–21 approved, with two changes.** Point 2 follows the separate `core` package (§6.1, §7.1). Point 4: the import tests are still needed for the rules inside the app. This includes `shared_preferences` as a direct dependency (point 14), approved in principle and added in the implementation stage.
6. **New point 22, approved:** on `nothingDue` with `nextInMs`, the phone calls again after that time. §6.3 says why this isn't an automatic retry.
7. **Riverpod's pausing must not stop `SessionSync`,** its signals or the 15-second check while another screen covers the session screen. Checked, with the rules in §6.5.

### 8.2 Applied in this PR

- **[`architecture-principles.md`](../architecture-principles.md):** §2 (the DI tool), §3.3 (the wrong "compiler enforces" sentence), §4 and §4.2 (the `core` package), §6 checklist items 1 and 12, §7 items 2 and 3 resolved.
- **[`requirements.md`](../requirements.md):** §2.2, FR-LANG-04, FR-VOTE-02, FR-HOST-03, SR-DATA-01, SR-DATA-03, §11.
- **[`project-definition.md`](../project-definition.md):** D16, §9 (unsubmitted choices on the phone), §13 (data model and UI/UX rows).
- **Dated notes** in ADR 0004 §6.1 (its functions as routes) and ADR 0007 §8.1 item 5 (what "visible" means for the check).
- **`README.md`:** Status and "What's next" (CLAUDE.md rule 11).

---

## 9. Consequences

*For the options as decided (§8).*

- **Positive:** the core's boundary is visible in the folder tree and reported while typing; each external package is imported in one place; loading, data and error states come from Riverpod; every operation can be tested with fakes on both sides; a mistake in session code can't stop someone from disconnecting Spotify; a countdown ends on time when the person who asked is looking at it.
- **Negative:** two packages to configure, and a lint that must stay on; Riverpod is the largest set of concepts to learn, and its pausing needs the rules of §6.5; a mistake in `session` can affect all session operations; two paths lead to each time-based event; with the phone locked, an event can be up to a minute late; users sign in again on a new phone.
- **Inputs for ADR 0009 (tests and CI):**
  - the import tests on both sides, and the analyzer on `core` with the lint as an error;
  - a widget test that covers the session screen with another screen and checks that signals and the 15-second check go on (§6.5);
  - a test that a failing provider isn't run again (retry off);
  - `DueEvents` tests: early, late, repeated, a late "Keep", a pending Extend; `DueCaller` tests: `nextInMs`, a failed call isn't repeated, a replaced plan, leaving;
  - `DraftChoicesStore` contract tests, including every deletion case; the `contracts/api/` tests; a check that the committed TypeScript types match the migrations;
  - in a workspace, `core`'s tests need the Flutter SDK installed, because dependencies are resolved together (tested: `dart pub get` fails without it).
- **Inputs for `docs/design.md`:** the view model structure with Riverpod, navigation, naming, error handling, and the class diagrams of §6's interfaces.
- **Inputs for stage 4:** what a screen shows between a countdown reaching zero and the transfer's result, and when a "Keep" came too late.

## 10. Principles applied

- **DIP / Abstract Server:** UI and session logic depend on interfaces in `core`; the server's logic owns its storage interfaces and `_shared/db` implements them (principles §3.3).
- **Composition root:** real implementations are named only in `main.dart` and in each function's `index.ts` (§2).
- **ISP:** the backend is split into gateways by who uses them (§3.4).
- **SRP:** `index.ts` routes, `_shared` decides, `_shared/db` stores.
- **ADP and SDP:** §6.1 and §6.2 have no loops, and dependencies point towards the most stable module (§4.2).
- **OCP:** manual language corrections (requirements §10) mean a new `LanguageDetector` on the server and no change in the app (§3.1).
- **Stateless server:** `DueEvents` keeps nothing between calls (§2).

## 11. Deliberate trade-offs

- **A separate package for a small core:** more setup than folders, in exchange for a boundary that is visible and checked while typing.
- **A larger library than the app strictly needs:** more to learn, in exchange for less state handling written by us.
- **Our classes don't depend on Riverpod,** except view models and provider declarations: a little more wiring, in exchange for session logic that its life cycle can't pause.
- **Two callers for one event over a frequent schedule:** more to test, in exchange for being on time without a check every few seconds all year.
- **Interfaces for testing:** several have one real implementation and a fake. Principles §2 counts that as two.
- **Hand-written mapping over code generation** in the app: some repetition, in exchange for no build step and no extra dependencies.
- **A server call for the user's own languages** instead of a detector in the app: one more read when the app restarts, in exchange for one implementation.
