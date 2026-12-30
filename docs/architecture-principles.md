# VibeTogether: Architecture Principles

**Stage:** 3 of 6 (Architecture & data model), first document
**Status:** Draft for approval
**Date:** 2026-12-07 (updated 2026-12-29: [ADR 0009](adr/0009-tests-and-ci.md) applied in §3.2, §6 checklist item 13 and §7 item 6; 2026-12-23: [ADR 0008](adr/0008-code-structure-and-di.md) applied in §2, §3.3, §4, §4.2, §6 checklist items 1 and 12 and §7 items 2–3; [ADR 0007](adr/0007-realtime.md) applied in §5 Observer row, §6 checklist item 11 and §7 item 5; 2026-12-15: ADR 0001 applied in §3.1, §3.3, §5 Adapter row and §7 item 4; 2026-12-16: Demo Mode postponed to after the MVP (definition §10): Demo Mode examples replaced in §1–§5, §2 fakes moved to the test code (owner's decision), §7 item 1 narrowed to the clock function; 2026-12-16: ADR 0002 applied in §4.2 and §7 item 1; 2026-12-16: ADR 0004 applied in §5 (Circuit Breaker, Retry, Optimistic Locking); 2026-12-17: §2 stateless server, §5 patterns and §6 checklist item 9 from ADR 0005; 2026-12-21: §6 checklist item 10 from ADR 0006)
**Source:** Robert C. Martin, *Design Principles and Design Patterns* (2000). The paper is kept in the project's private files, not in this repo. Everything below is our own summary and adaptation; no text is copied from it.
**Inputs:** [`project-definition.md`](project-definition.md) (D1–D25), [`requirements.md`](requirements.md) (§11 lists the stage 3 ADR inputs), [`spotify-api-notes.md`](spotify-api-notes.md).

This document says which design principles VibeTogether follows, what each one means for this app, and how we check that the code actually follows it. Every ADR in [`adr/`](adr/) names the principles it applies and any trade-off it makes on purpose (§8).

It does **not** decide the architecture. Names such as `LanguageDetector` or `SessionGateway` below are working names to make the examples concrete; the ADRs decide the real structure, and §7 lists what is still open.

---

## 1. Why we care: how designs rot

The paper starts from a familiar story: a clean first design slowly turns into something nobody wants to touch. It names four warning signs. In our own words:

| Symptom | What it feels like | What it would look like here |
|---|---|---|
| **Rigidity** | A small change spreads into many files. | Changing how a track's language is detected means editing the build algorithm, the voting screen and the tests. |
| **Fragility** | A change breaks something unrelated. | Tweaking the Spotify retry logic breaks the playlist view. |
| **Immobility** | Code you'd like to reuse drags too much with it, so you rewrite it instead. | The build algorithm can't be tested without a database because it imports Supabase. |
| **Viscosity** | The hack is easier than the right fix. | It's quicker to call Spotify straight from a widget than to go through the proper layer. |

The paper's diagnosis is that all four come from **dependencies nobody manages**. Requirements will keep changing (they already did many times in stage 2), so the design has to absorb change instead of blaming it. The tools for that are the principles in §3 and §4 and the patterns in §5. All of them are about one thing: **which code is allowed to know about which other code.**

## 2. Ground rules for applying the paper

The paper uses C++ examples from 2000. We adapt rather than copy:

- **Interfaces in Dart.** Dart has no `interface` keyword before Dart 3, and every class already defines an implicit interface. We write contracts as `abstract interface class` (Dart 3), and implementations use `implements`, not `extends`, so no behaviour is inherited by accident.
- **Dependency injection, not a global factory.** The paper's Abstract Factory keeps the factory in a global variable. We build the object graph **once**, at startup (the *composition root*), and pass dependencies in through constructors. The app and its tests differ only in what the composition root builds (real implementations or fakes). ~~Which DI tool we use, if any, is an ADR (it may be a new dependency, which needs approval).~~ *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §8.1 item 2:)* the app uses **Riverpod**. Its providers only declare how objects are connected; our own classes still take their dependencies through constructors, and only the composition root names real implementations, as overrides on the root container. The server uses no DI library.
- **TypeScript on the server.** Edge Functions run on Deno, so the same principles apply there in TypeScript: Spotify and the database are reached through small interfaces, so the handlers can be tested with fakes.
- **Abstractions have to earn their place (YAGNI).** We add an interface only when there is a second implementation **today** (real and fake) or a requirement already names the variation (for example, manual language correction in requirements §10). "We might need it one day" is not enough. When an ADR skips an abstraction on purpose, it says so.
- **The server side is stateless.** *(Decided 2026-12-17 by the project owner, [ADR 0005](adr/0005-session-concurrency.md) §8.3.)* Any state that must outlive one invocation lives in Postgres; memory is used only within one invocation. An Edge Function invocation lives seconds, may stop at any time, and several can run in parallel with separate memory, while a session lasts an hour or more across hundreds of invocations. Examples: the app-wide flag table ([ADR 0004](adr/0004-server-side-spotify-connection.md)), and the session job queue, the session track table and the blocked tracks (ADR 0005). An in-memory structure such as a map is fine as a helper inside one invocation.
- **Fakes live in the test code, and are reviewed like production code.** *(Decided 2026-12-16 by the project owner.)* The app's fakes live in `test/` or a test-support package, not in `lib/`. They must behave correctly and pass the same contract tests as the real implementations (see LSP). ~~Demo Mode runs on the same fake layer as the tests (D8, FR-DEMO-01), so fakes live in the app's source.~~ If Demo Mode returns after the MVP, the fakes move into `lib/` in that PR.

## 3. Class design principles

### 3.1 Open–Closed Principle (OCP)

**In our words:** you should be able to add new behaviour by adding new code, not by editing code that already works and is already tested. The paper calls this the most important principle; abstraction is how you get there.

**In VibeTogether:**
- **Language detection.** The MVP detects a script bucket from the track title, falling back to the artist name (D10). Manual corrections are planned for later. Requirements §11 says a track's language is determined in one place, so the build algorithm asks a `LanguageDetector` and never looks at titles itself. Adding corrections later means a new implementation (one that checks corrections and otherwise falls back to the script detector), not an edit to the algorithm.
- **Playback.** Playback uses the Web API Player endpoints from Edge Functions (ADR 0001, 2026-12-15). Code that starts or extends playback depends on a playback interface, so the real mechanism, the fake used by the tests and a possible later App Remote "Now playing" (ADR 0001 option C) each plug in without touching the session logic. *(2026-12-16:)* A simulated playback for Demo Mode (definition §10) would plug in the same way if Demo Mode returns after the MVP.
- **Time and randomness.** The playback clock (SR-PLAY-02) and the 60-second takeover countdown read time through an injected `Clock`. The build algorithm gets its random source from the seed (SR-BUILD-01). Tests change the behaviour by passing a different clock or seed, with no change to the code that uses them.

**What OCP doesn't mean:** no module is closed against every change. We choose which changes to protect against, based on what the requirements already say varies. Everything else stays simple until a real change shows up.

**How we check:**
- In review: if adding a variant (a new detector, a new playback mechanism) requires editing an `if`/`switch` over the variants in more than one place, that's an OCP smell.
- `switch` over a `sealed` type is fine and encouraged: the compiler flags every place that must handle a new case, so nothing is missed silently.

### 3.2 Liskov Substitution Principle (LSP)

**In our words:** anything that claims to implement a contract must be usable wherever that contract is expected, with no surprises. A subtype may not demand more from its callers or promise less to them. The paper's circle/ellipse example shows that "is a" in everyday language is not enough: what counts is behaviour the caller can rely on.

**In VibeTogether:** the fakes are the real risk. A fake that never fails, never returns an empty pool, or returns tracks in a different order would let tests pass against behaviour the real system doesn't have.
- A fake honours the **same contract, errors included**: it can produce the same failures the real implementation produces (Premium required, no active device, 429, token gone), as typed results, so tests can exercise them.
- Each contract documents its preconditions, results and failures in its doc comment, not only in the real implementation.

**How we check:**
- **Shared contract tests.** For each interface with more than one implementation, one test suite is written against the interface and run against every implementation (for example `runSessionGatewayContract(createGateway)`). It always runs against the fakes; it runs against a real implementation wherever a test environment exists ~~(which ones, and whether they run in CI, is a testing ADR; CI changes need approval)~~. *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md):)* the Supabase adapters and the server's storage run against the local Supabase stack, in CI and on the agent's machine; the Spotify HTTP client runs against a local stub server with invented responses, never against Spotify; Google sign-in and the Spotify connection in the browser are checked by hand.
- In review: a fake with behaviour the contract doesn't allow, or a real implementation that throws something the contract doesn't list, is a bug.

### 3.3 Dependency Inversion Principle (DIP)

**In our words:** the code that holds the important decisions shouldn't depend on the details that carry them out. Both should depend on an abstraction, and the abstraction belongs to the side that uses it. If OCP is the goal, DIP is the main way to reach it.

**In VibeTogether:**
- **The rules are the high-level policy.** The build algorithm (requirements §4), the session state machine (§2) and the elapsed-playback rules (SR-PLAY-02, -03) are what make VibeTogether VibeTogether. They must not import Flutter, Supabase, an HTTP client or a Spotify package. They define the interfaces they need (`LanguageDetector`, `Clock`, a source of the session pool), and the details implement them.
- **The app depends on a backend abstraction, not on Supabase.** Screens and view models talk to an interface (working name `SessionGateway`, likely split per §3.4), with a Supabase implementation for the app and an in-memory one for the tests. *(2026-12-16: Demo Mode, which would also use the in-memory one (D8), is postponed.)*
- **Spotify is reached through an interface on the server.** Edge Functions call Spotify through a small client interface with a real HTTP implementation and a fake for Deno tests. The client never talks to Spotify's Web API directly: tokens are server-side only (NFR-SEC-02).
- **Android-only code is behind interfaces.** ADR 0001 chose no App Remote, so the app has no Spotify Android code today. If App Remote is added later, it lives behind the playback interface and is the only code that imports the Spotify Android package. It also keeps that code out of unit tests, which run without a phone. *(2026-12-16: the Flutter web build of Demo Mode moved to the future with Demo Mode (D7); NFR-PORT-01 is narrowed to "platform-specific code behind interfaces".)*

**How we check:**
- **Import rules, tested.** A plain Dart test reads the source files and fails if a core file imports `package:flutter`, `package:supabase_flutter`, `dart:io` or a Spotify package. No new dependency is needed. ~~If the ADR makes the core a separate Dart package, its `pubspec.yaml` simply won't list those dependencies, and the compiler enforces the rule for us.~~ *(Corrected 2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §1.3:)* the app's core is a separate Dart package, but the compiler does **not** enforce the rule: an undeclared import still compiles into the app. The analyzer reports it, with the lint `depend_on_referenced_packages` set to error in `core`. The import test stays, for the rules inside the app and for `dart:io` in `core`.
- In review: a `new` of a concrete Supabase, HTTP or Spotify class outside the composition root or an adapter is a DIP violation.

### 3.4 Interface Segregation Principle (ISP)

**In our words:** don't make a client depend on methods it never uses. Several small interfaces, each shaped for one kind of caller, beat one big interface that everyone depends on, because a change for one caller then forces nobody else to change or retest.

**In VibeTogether:**
- **Server side, Spotify:** reading listening data (top tracks and recently played, D5), writing playlists (create, replace upcoming tracks, append, rename, remove from library, D23) and controlling playback (start, read the player, SR-PLAY-03) are three separate interfaces. The join flow needs only the first; Extend needs the second and third. One real class may implement all three.
- **Client side, backend:** a voting screen doesn't need host transfer or "My playlists". The backend abstraction is split along the requirement areas that change independently (for example session lifecycle, voting and languages, playlist view, "My playlists"), so the tests' fakes implement only what a feature uses.
- **Privacy side effect:** a narrow interface also limits what data a feature can reach, which supports "a user only sees what's needed" (NFR-SEC-03). RLS remains the real enforcement; the interface just keeps the code honest.

**How we check:**
- In review: a fake full of `throw UnimplementedError()` for methods the test never calls means the interface is too wide.
- An interface whose methods are used by disjoint sets of callers is a candidate for a split.

## 4. Package design principles

In Dart a "package" can mean a pub package (its own `pubspec.yaml`) or, more loosely, a top-level folder. The paper's package principles apply to both, but ~~only pub packages give a compile-time wall. Whether we use separate pub packages or folders inside one app is an ADR (§7)~~ *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md):)* only pub packages declare their dependencies, which the analyzer can then check. The app is two packages, a pure Dart `core` and the app itself, in one pub workspace. VibeTogether is small, so we expect **a handful** of packages at most.

### 4.1 Cohesion: what goes in a package

- **Release–Reuse Equivalence (REP).** *In our words:* the unit you reuse is the unit you version and release, so group things that are reused together. *Here:* we don't publish packages, so REP matters only in a weak form: the code that both the app and its tests reuse (the core rules) should be one unit that can be used as a whole.
- **Common Closure (CCP).** *In our words:* things that change for the same reason belong together, so a change touches as few packages as possible. *Here:* all Supabase-specific code changes together when the schema or RLS changes, so it sits together; the build algorithm and its named constants (§4.10 of the requirements) change together during tuning, so they sit together.
- **Common Reuse (CRP).** *In our words:* don't put things together that aren't used together, because depending on a package means depending on all of it. *Here:* the core must not drag in Supabase or Flutter widgets.

These pull against each other: CCP makes packages bigger (fewer packages per change), CRP and REP make them smaller (fewer unwanted dependencies). Early on we lean towards CCP, because convenience matters more than reuse while the code is changing fast, and split later only when a real dependency problem appears.

### 4.2 Coupling: how packages depend on each other

- **Acyclic Dependencies (ADP).** *In our words:* package dependencies must never form a loop. With a loop, you can't build, test or understand one package without all the others in it. Two ways to break a loop: introduce an interface owned by the package that should be on top (DIP), or move the shared part into a new package both depend on.
- **Stable Dependencies (SDP).** *In our words:* depend in the direction of stability. "Stable" here means hard to change because many others depend on you, not "rarely changes". The paper measures it with **instability**, I = outgoing ÷ (incoming + outgoing): 0 means everyone depends on you and you depend on nobody; 1 means the reverse. A package should only depend on packages with a lower I than its own.
- **Stable Abstractions (SAP).** *In our words:* the more stable a package is, the more abstract it should be, so it can be extended without being changed (this is OCP at package level). The paper measures **abstractness**, A = abstract types ÷ all types, and the distance from the ideal line, D = |A + I − 1|. Packages near (A=0, I=0) are concrete and depended on by everyone, so they are painful to change; packages near (A=1, I=1) are abstract and used by no one, so they are useless.

**In VibeTogether:** the intended direction is roughly *UI → app logic → core ← adapters*, where the core (rules plus the interfaces it owns) depends on nothing of ours, and the Supabase, Spotify and platform adapters depend on the core's interfaces, not the other way round. The core is therefore the most stable part. One honest adaptation: our core is not mostly abstract, because the build algorithm is concrete code. That's acceptable because it's **pure** (no I/O, deterministic given a seed, SR-BUILD-01), so it's cheap to test and change, which is the pain SAP is really protecting against. We note this as a deliberate trade-off rather than add abstractions to move a metric.

*(2026-12-16, ADR 0002)* Physically, "the core" is now two parts. On the server, the build algorithm and the clock event rules (`ClockAnchorRules`), in TypeScript. In the app, one small pure Dart function, `currentTrackAt`, kept identical to its TypeScript twin by the shared test vectors in `contracts/clock/`. The `contracts/` folder depends on nothing, and neither side imports the other's code. ~~Whether the Dart function sits in a separate pure-Dart package is still §7 item 2.~~ *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md):)* the Dart function sits in the separate pure Dart package `core`, with the app's data types and interfaces.

**How we check:**
- The import test in §3.3 also fails on any import that points the wrong way between top-level folders or packages.
- Each architecture ADR that adds or changes a package includes a small table: the package, what it depends on, what depends on it, and its rough I. With a handful of packages this takes minutes by hand; we don't add a metrics tool.

## 5. Patterns

The paper presents patterns as well-tried shapes for keeping these dependencies in order. We use a pattern when it solves a problem we have, not to tick a box.

| Pattern | In our words | In VibeTogether | Status |
|---|---|---|---|
| **Abstract Server** | A client depends on an interface it owns; the server implements it. The simplest form of DIP. | The core's `LanguageDetector`, `Clock` and pool interfaces; the app's backend interface with Supabase and in-memory (test) implementations; the Edge Functions' Spotify interface with real and fake implementations. | Use |
| **Adapter** | When you can't (or shouldn't) make a third-party class implement your interface, wrap it in a small class that does, and translates between the two. | Thin wrappers around the Supabase client and around any Spotify Flutter package, so their types, exceptions and naming never leak into our code. Spotify's errors are translated into our own failure types at the wrapper. | Use. No Spotify Flutter package and no Flutter-side Spotify wrapper: ADR 0001 chose the Web API mechanism (2026-12-15), so the Spotify Adapter is the server-side Spotify client in the Edge Functions. |
| **Observer** | Objects that care about a change register with the thing that changes and are notified, so the thing that changes doesn't know who is listening. | Live updates that everyone sees: the done counter, votes, the playlist after a recalculation, the takeover countdown. The likely mechanism is Supabase Realtime, exposed to the app as a stream from the backend interface; the in-memory fake emits the same stream in tests. *(2026-12-23, [ADR 0007](adr/0007-realtime.md):)* the subject is `SessionSignals`, a stream of signals ("these parts changed", a revision number) sent as private Broadcasts by the SQL write functions; the app then reads the parts (notify, then pull); `FakeSessionSignals` in tests. | Use ([ADR 0007](adr/0007-realtime.md)) |
| **Bridge** | Separate an abstraction from its implementation when both need to vary independently, so you don't get one class per combination. | No case yet. Playback varies by mechanism only, which Abstract Server already covers. | Not used (YAGNI) |
| **Abstract Factory** | Keep the knowledge of which concrete classes to create in one place. | The composition root plays this role: it is the only place that knows whether to build real implementations or fakes. Passed by constructors, not held in a global (§2). | Use, adapted |

Patterns we'll likely use that the paper doesn't cover (Repository, Decorator for language corrections, typed results for failures) are introduced in their own ADRs with the same "in our words / where / why" treatment.

*(2026-12-15)* Patterns are not limited to the paper. The full catalogue is **proposed** in `docs/design.md` at the end of stage 3 (definition §13), with the same "in our words / where / why" treatment, and every pattern in it is the project owner's decision. It must include the patterns already chosen implicitly: Circuit Breaker (the 5-minute app-wide flag, requirements SR-SPOT-02; *2026-12-16, [ADR 0004](adr/0004-server-side-spotify-connection.md):* a table row per reason, read before every Spotify call), Retry with backoff (requirements §11; *ADR 0004:* one `SpotifyRequester` applies every rule), Optimistic Locking (the token record, SR-TOKEN-03; *ADR 0004:* a 10-second refresh lease plus compare-and-swap on `version`; *[ADR 0005](adr/0005-session-concurrency.md):* the job-ID fence on every commit), Command (*ADR 0005:* a session job), Lease (*ADR 0004* refresh lease, *ADR 0005* the session runner), Unit of Work (*ADR 0005:* one SQL function per event), State (the session states, requirements §2), Result types (typed failures), Repository, Decorator and MVVM, plus any others the ADRs bring in.

## 6. Review checklist

For every implementation PR, the author (and reviewer) answers these. They are short on purpose.

1. **Dependencies:** does any new import point the wrong way (§4.2)? Do the import tests (Dart and Deno) still pass, and does the analyzer pass on `core` ([ADR 0008](adr/0008-code-structure-and-di.md))?
2. **Core purity:** does any core file touch Flutter, Supabase, `dart:io`, HTTP, Spotify, the real clock or an unseeded random source?
3. **Construction:** are concrete Supabase, Spotify or platform classes created only in the composition root or an adapter?
4. **Contracts:** if an interface changed, did its contract test change too, and do all implementations (fakes included) still pass it?
5. **Fakes:** can the fake produce every failure the contract lists?
6. **Interface size:** does any implementation have methods it only stubs?
7. **Abstraction earned:** does every new interface have two implementations today, or a requirement that names the variation? If not, why is it there?
8. **Secrets and data:** nothing secret in client code; no listening data in logs (NFR-SEC-01, NFR-PRIV-02).
9. **Stateless server** *(2026-12-17)*: does any Edge Function keep state in memory (a module-level variable, a cache) that a later or parallel invocation would need? If so, it belongs in Postgres (§2).
10. **Database access** *(2026-12-21, [ADR 0006](adr/0006-data-model-and-rls.md))*: does any migration add an `INSERT`, `UPDATE` or `DELETE` policy for `authenticated`, or put a server-only table in `public`? Does every new function get revoked from `public`, `anon` and `authenticated`, with `EXECUTE` granted to `service_role` only (ADR 0006 §6.8)?
11. **Realtime signals** *(2026-12-23, [ADR 0007](adr/0007-realtime.md))*: does every new SQL write function that changes a session lock the session row first and call `private.signal_session` exactly once, as its last statement? Does any code send Broadcasts from an Edge Function or the app, or put data in a signal? Does any migration alter `realtime.messages` or add one of our tables to the `supabase_realtime` publication?
12. **Riverpod** *(2026-12-23, [ADR 0008](adr/0008-code-structure-and-di.md) §6.5)*: is automatic retry still off at the root? Does anything that must keep running while its screen is covered (`SessionSync`, its signals, its timers) depend on a provider that only a widget listens to?
13. **Tests** *(2026-12-29, [ADR 0009](adr/0009-tests-and-ci.md))*: do the names of new tests carry the requirement IDs? Were the local stack tests run before the PR, if it touches the server, the database or the Supabase adapters? Does the PR description list the new lines no test runs, and why? Does a refusal test check the reason, so that a timeout fails? Does the PR add an animation that repeats, and if so, is its flash test there (NFR-A11Y-01)?

## 7. Open points for the stage 3 ADRs

These come out of applying the principles to the current requirements. They are listed here so nothing is decided by accident in this document.

1. ~~**Where the build algorithm runs in real mode.** Recalculation is triggered by other participants while the host's phone is often locked, and it needs a server-side `GET /me/player` call (SR-PLAY-03), so in real mode it runs on the server, in a Deno Edge Function (TypeScript). Demo Mode runs fully in the app with no backend (D8), so the same algorithm must also run in Dart. One implementation shared by both (for example Dart compiled for the Edge Function), or two implementations checked against shared test vectors, is a central ADR. It decides what "the core" physically is.~~ **Narrowed 2026-12-16** (Demo Mode postponed, definition §10): the build algorithm runs **only on the server** (TypeScript, Edge Functions). What stays open is the clock function `currentTrackAt`: the server uses it for the clock estimate (SR-PLAY-02) and the host's phone uses it for "Now playing" (ADR 0001 §8 item 4), so it exists in TypeScript and in Dart. **ADR 0002** decides how the two stay identical, and with it what "the core" physically is. **Resolved 2026-12-16 by [ADR 0002](adr/0002-shared-clock-function.md):** two small implementations (TypeScript and Dart), checked against one shared file of hand-written test vectors (`contracts/clock/current_track_at.json`). The server stores an anchor (`anchoredAtMs`, `anchorPositionMs`); every clock event rule is server-only TypeScript that sets it, and `currentTrackAt` only does the arithmetic. The app corrects its clock by the server's time once per visit of the session screen.
2. ~~**Package layout:** separate pub packages (a compile-time wall) or folders inside one app with the import test (§4).~~ **Resolved 2026-12-23 by [ADR 0008](adr/0008-code-structure-and-di.md):** a pure Dart `core` package plus the app, in a pub workspace, guarded by a lint and an import test.
3. ~~**DI mechanism:** plain constructor injection, or a DI/state library (a new dependency, needs approval).~~ **Resolved 2026-12-23 by [ADR 0008](adr/0008-code-structure-and-di.md):** Riverpod in the app, with its automatic retry off; plain constructors in the Edge Functions.
4. ~~**Playback mechanism:** Web API or App Remote (requirements §11); it decides whether a Spotify Flutter package and its Adapter exist at all.~~ **Resolved 2026-12-15 by [ADR 0001](adr/0001-playback-mechanism.md):** Web API Player endpoints from Edge Functions. No Spotify Flutter package.
5. ~~**Realtime mechanism** for the Observer cases (§5).~~ **Resolved 2026-12-23 by [ADR 0007](adr/0007-realtime.md):** Broadcast signals from the SQL write functions on one private topic per session; signals only, never data; a full read of our database after every (re)connection; a revision number plus a check every 15 s for missed signals.
6. ~~**Where contract tests run against real implementations** (local Supabase, a test project, or only manual), and whether CI runs them.~~ **Resolved 2026-12-29 by [ADR 0009](adr/0009-tests-and-ci.md):** on the local Supabase stack, in CI on every PR that touches them, and locally before the PR is opened. Dashboard settings are checked against the real project, weekly and after every deployment.

## 8. How ADRs use this document

Every ADR in `docs/adr/` has the sections *Context, Options, Decision, Consequences*, plus:

> **Principles applied:** which principles from this document the decision relies on, and how.
> **Deliberate trade-offs:** any principle the decision bends on purpose (for example YAGNI over OCP), and why.
> **Interfaces and patterns assumed** *(added 2026-12-15)*: briefly, the interfaces, abstract classes and patterns the decision relies on. `docs/design.md` brings them together across ADRs and settles conflicts.
> **Diagrams** *(added 2026-12-15)*: Mermaid in Markdown (GitHub renders it), for the flows the ADR decides: sequence diagrams (for example Start playing with SR-PLAY-07, 403 handling per SR-SPOT-01…03, token refresh per SR-TOKEN-01/03), and the ER diagram in the data model ADR.

When an ADR's decision changes something in this document (for example, resolving an item in §7), the ADR updates this document in the same PR.

*(2026-12-15)* After the ADRs, `docs/design.md` (the last step of stage 3, definition §13) records the system's structure: modules, interfaces, abstract classes, the pattern catalogue (§5), the coding conventions (naming, folder structure, error handling, test style), and the diagrams in Mermaid: the system diagram (app, Supabase, Edge Functions, Spotify Web API, the Spotify app on the host's phone), the session state diagram, and UML class diagrams for the boundaries (interfaces and their implementations) and the core. For the app's UI it covers only the structure of the presentation layer (for example MVVM); screens and visual design are stage 4, UI/UX (definition §13). It is a living document: a structural change during implementation updates it in the same PR.
