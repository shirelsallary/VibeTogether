# ADR 0002: Keeping the clock function `currentTrackAt` identical in Dart and TypeScript

**Status:** Accepted (decided by the project owner on 2026-12-16, CLAUDE.md rule 9). §8 records the decision. §2–§5 are kept as they were proposed, so the reasoning stays visible.
**Date:** 2026-12-16
**Stage:** 3 (Architecture & data model), second ADR
**Inputs:** [`requirements.md`](../requirements.md) SR-PLAY-02, SR-PLAY-03, SR-HOST-09, FR-EXT-02, FR-NOW-01, §2.2 (the `finished_playback` transitions), glossary "Elapsed playback"; [ADR 0001](0001-playback-mechanism.md) §6, §8 item 4; [`architecture-principles.md`](../architecture-principles.md) §2, §3.2, §4.2, §7 items 1 and 2, §8; [`project-definition.md`](../project-definition.md) D8, §10 (Demo Mode postponed, 2026-12-16).

---

## 1. Context

### 1.1 Why this ADR is narrow

Until 2026-12-16 the biggest open point of stage 3 was where the **build algorithm** runs: on the server (recalculation needs a server-side `GET /me/player`, SR-PLAY-03) and in the app (Demo Mode, with no backend, D8). Demo Mode was postponed on 2026-12-16 (definition §10), so the project owner decided that **the build algorithm runs only on the server** (TypeScript, Edge Functions; principles §7 item 1).

One piece of logic still has to run in both places: the **clock function**, working name `currentTrackAt`.

| Where | What it is used for | Language |
|---|---|---|
| Server (Edge Functions) | The clock estimate of elapsed playback (SR-PLAY-02): remaining time for a recalculation (duration minus elapsed), the fallback current track when `GET /me/player` fails or shows a foreign track (SR-PLAY-03), the played estimate on a takeover after a token failure (SR-HOST-09), the Extend decision when the player call fails (FR-EXT-02), and the move to `finished_playback` (§2.2). | TypeScript (Deno) |
| Host's phone | "Now playing" (FR-NOW-01, ADR 0001 §8 item 4): which track to show, re-evaluated at each estimated track boundary, with no Spotify calls. | Dart (Flutter) |

If the two disagree, the host's screen shows one track while the server acts on another: for example "Now playing" changes to a track the server already counts as replaced, or joining closes while the host still sees a track playing. The question is **how the two stay identical**.

### 1.2 What the function has to compute

From the requirements, in our words:

- The clock starts only when Spotify **accepts** a start the server issued (SR-PLAY-02, O-17). Before that there is no current track.
- From then on, elapsed playback is **clock time** since the last accepted start, added to the position that start began from. Pauses, skips and blocked time count as played.
- The clock **stops at the end of the playlist**.
- An Extend that **starts playback** makes the clock **jump** to the start of the extension (O-18). An Extend that **only appends** after the clock stopped makes it **resume from the end of the old playlist** at the moment of the Extend (FR-EXT-02).
- A host transfer (SR-HOST-09) estimates the current track with the same rule, then the new start is a new accepted start.
- Played tracks and the current track never change (SR-RECALC-03), so a position inside the played part of the playlist stays valid after a recalculation.

Every one of these rules is an **event** that changes where the clock stands (a start, an Extend, a transfer) plus one **arithmetic** step (how far the clock has run since then, capped at the end). That split matters for the options in §2 and for question 2 in §5.

### 1.3 Constraints

- No new dependency without the project owner's approval; no CI change without approval (project rules). CI does not exist yet.
- Core code is pure: no I/O, the time comes from an injected `Clock` (principles §3.1, §3.3).
- Rule 2 of CLAUDE.md: test data is invented (track durations are made-up numbers, no Spotify IDs or names).

---

## 2. Options

### Option A: Two small implementations, checked against shared test vectors

`currentTrackAt` is written twice, once in TypeScript for the Edge Functions and once in Dart for the app. A single file of **test vectors** in the repo (JSON: inputs and the expected output for each case) is the contract. The Deno test suite and the Dart test suite both read the same file and must produce exactly the expected outputs. A change to the rule means changing the vectors first, then both implementations, in the same PR.

**Pros**
- **No new dependency and no build step.** Each side is idiomatic code in its own language, read and debugged with that language's tools. The JSON file is read with `dart:convert` / `dart:io` in Dart tests and `Deno.readTextFile` in Deno tests.
- **Small.** If the server reduces the event rules to one stored "anchor" (§5 question 2), the shared function is a few lines of arithmetic: elapsed = now minus anchor time, plus anchor position, capped at the playlist's total, then find the track that contains that position.
- **The vectors are the contract test across languages** (principles §3.2, LSP): the same idea as the shared contract tests for fakes, applied to two implementations in two languages.
- A good learning and interview point: one rule, two runtimes, one executable specification.

**Cons**
- **Duplication.** Two implementations can drift if someone changes one without the other. The vectors catch it only for the cases they contain, and only when both suites run (locally now; in CI later, which needs approval).
- Edge cases have to be written into the vectors on purpose (exact boundaries, an empty playlist, a clock that never started).

### Option B: One Dart implementation, compiled to JavaScript for the Edge Functions

The function is written once in Dart. A build step compiles it to JavaScript (`dart compile js`) and the Edge Function imports the generated file.

**Pros**
- **One source**, so the two sides can't drift.

**Cons**
- **A build step and generated code in the server.** Every server change to the clock needs a Dart toolchain run before the Edge Function can be deployed or tested; the generated JavaScript has to be committed or built in CI.
- **Interop is not free.** Dart's compiled JavaScript has its own runtime and calling conventions; using it from TypeScript needs a hand-written wrapper and types. How well it works under Deno and Supabase's Edge runtime is **[not tested]**: nothing in this project has tried it, so choosing B means a probe first.
- Harder to read and debug on the server: a stack trace points into generated code.
- Out of proportion for a function of a few lines.

### Option C: One TypeScript implementation; the phone asks the server

Only the server has `currentTrackAt`. The host's app asks an Edge Function for the current track (on opening the screen and at each estimated boundary), or the server writes a "current track" row that the app reads through Realtime.

**Pros**
- **One source**, in the language where all the other clock rules already live.

**Cons**
- **It reverses part of ADR 0001 §8 item 4**, which the project owner accepted on 2026-12-15: "Now playing" is computed on the host's phone, with no extra traffic. The "server writes the current track" variant was rejected there (ADR 0001 §5 question 4) because it needs a scheduler and repeated writes.
- A call per track change from the host's phone, and "Now playing" stops updating without a connection (in a car, for example), although playback continues.
- The phone still needs to know when to ask, which is the same boundary arithmetic, so a small Dart piece remains anyway.

---

## 3. Recommendation

**Option A, with the anchor model of question 2.**

The deciding fact is the size of what has to be shared. Once the server turns every event (start, Extend, transfer) into one stored anchor, the function both sides need is a few lines of arithmetic with a handful of edge cases. For that, two plain implementations and one file of vectors are cheaper, clearer and easier to test than a cross-compilation step (B), and they keep ADR 0001's decision that the phone computes "Now playing" without asking anyone (C). Drift, A's real risk, is exactly what the vectors are for, and the rules for changing them are in §6.3.

---

## 4. What changes with each option

### 4.1 With option A (as recommended)

- `architecture-principles.md` §7 item 1: resolved by this ADR. §4.2: the core is the server's TypeScript rules plus one small pure Dart function; the package layout stays §7 item 2.
- `requirements.md` FR-NOW-01: "Where the shared function lives is the core-placement ADR" → ADR 0002.
- A new top-level folder for the vectors (name in §5, derived points). No dependency, no CI change.

### 4.2 With option B

The same document changes, plus a probe of Dart-compiled JavaScript under Deno before any implementation, and a build step that a later CI ADR must include.

### 4.3 With option C

ADR 0001 §8 item 4 and FR-NOW-01 are revised (the phone asks the server), and the Edge Functions ADR gains a "current track" endpoint or a scheduled writer.

---

## 5. Questions for the project owner

1. **How the two implementations stay identical:** A, B or C (§2). **Recommendation: A** (§3).

2. **What the shared function takes as input.**
   - *An anchor (recommended):* the server stores where the clock stands as two values, `anchoredAt` (the instant, from the server's clock) and `anchorPositionMs` (the position in the playlist at that instant), or no anchor before the first accepted start. Every event rule of SR-PLAY-02, FR-EXT-02 and SR-HOST-09 is server-only code that **sets** the anchor: an accepted start sets it to (now, start of the started track); an Extend that starts playback sets it to (now, start of the extension); an append-only Extend after the clock stopped sets it to (now, end of the old playlist). `currentTrackAt(now, anchor, trackDurations)` only does the arithmetic. Pro: the shared part is tiny, so drift has almost nowhere to happen; the event rules have one implementation (TypeScript). Con: the anchor must be written in the same transaction as the event that changes it (an Edge Functions ADR concern, SR-CONC-01).
   - *The event history:* the function takes the list of events (starts, Extends, transfers) and applies every rule itself, in both languages. Pro: nothing derived is stored. Con: every clock rule exists twice, which is the duplication this ADR is trying to keep small, and the vectors would have to cover every rule.
   - **Recommendation: the anchor.**

3. **Whose clock the phone uses.** The anchor's instant comes from the server's clock; the phone compares it with its own. Phones are normally synced to network time, but a phone set by hand can be minutes off, and "Now playing" would then be wrong by that much.
   - *Trust the phone's clock:* Pro: nothing to build. Con: a wrong phone clock gives a wrong "Now playing", with no sign of why.
   - *Correct for the difference (recommended):* when the session screen opens, the app reads the server's current time once (one small database call) and keeps the difference; the injected `Clock` the function receives is "phone time plus that difference". Pro: one call, and the function stays pure. Con: a little more code; the difference is only as exact as one network round trip (well under a second, enough for a track-level display).
   - *Send the server's time with every update:* Pro: no separate call. Con: every payload carries an extra field, and the phone still needs the difference between two updates.
   - **Recommendation: correct for the difference once per screen visit.**

**Points I derived myself, for your review (one line each):**

- Times are whole milliseconds since the Unix epoch (UTC), and durations whole milliseconds, on both sides, so there is no floating-point rounding to disagree about.
- A position exactly on a boundary belongs to the **next** track (a track that has run its full length is played).
- A position at or past the playlist's total is `Finished` (the clock has stopped); no anchor is `NotStarted`.
- Before the anchor (a phone clock behind the anchor time, after the correction in question 3), the position counts as the anchor position, never negative.
- `currentTrackAt` returns the track's index in the playlist and the offset into it, never a Spotify ID, so the vectors contain only invented durations (CLAUDE.md rule 2).
- The vectors live in a new top-level folder `contracts/` (`contracts/clock/current_track_at.json`), because they belong to neither the app nor the Edge Functions. The folder structure is otherwise `docs/design.md`'s.
- The vectors are written by hand, with a short comment per case saying which requirement it checks (for example "O-18: Extend jump"). No generator.
- SR-PLAY-03's actual current track from `GET /me/player` does **not** move the anchor ("elapsed time stays clock time"); only the events in question 2 do.

---

## 6. Interfaces and patterns assumed

Working names; `docs/design.md` brings them together (principles §8).

### 6.1 The shared function (both languages)

```
currentTrackAt(nowMs, anchor?, trackDurationsMs[]) →
    NotStarted
  | Playing(index, offsetMs)
  | Finished
```

`anchor = { anchoredAtMs, anchorPositionMs }`. Pure: no I/O, no clock of its own. In Dart, a top-level function in the core with a sealed result type (switches are exhaustive, principles §3.1); in TypeScript, an exported function with a discriminated union.

### 6.2 Server only (TypeScript)

- **`ClockAnchorRules`**: the event rules of SR-PLAY-02, FR-EXT-02 and SR-HOST-09 as pure functions from (event, current anchor, playlist) to the new anchor. Unit-tested in Deno only.
- The clock estimate used by recalculation, Extend and the `finished_playback` move calls `currentTrackAt` with the server's injected `Clock`.

### 6.3 The vectors

- `contracts/clock/current_track_at.json`: a list of cases, each with `nowMs`, `anchor` (or `null`), `trackDurationsMs` and the expected result.
- A Dart test and a Deno test each load the file and assert every case. Neither test may skip a case.
- **Rule for changes:** a change to `currentTrackAt` in either language changes the vectors in the same PR, and both suites are run and their summaries pasted in the PR. Until a CI ADR exists this is a review rule; a CI job that runs both suites is proposed there (CI changes need approval).

### 6.4 Patterns

- **Shared contract tests** (principles §3.2), here across two languages instead of across a real implementation and a fake.
- **Abstract Server:** both sides receive time through an injected `Clock` they own.

---

## 7. Diagram

```mermaid
flowchart LR
    subgraph Server["Edge Functions (TypeScript)"]
        EV["Events: accepted start, Extend, host transfer"] --> RULES["ClockAnchorRules"]
        RULES --> ANCHOR[("Anchor in the database")]
        ANCHOR --> TS["currentTrackAt (TS)"]
        TS --> USES["Recalculation, Extend decision, finished_playback"]
    end
    subgraph Phone["Host's app (Dart)"]
        ANCHOR -. "Realtime" .-> DART["currentTrackAt (Dart)"]
        DART --> NOW["Now playing"]
    end
    VEC["contracts/clock/current_track_at.json"] -. "Deno test" .-> TS
    VEC -. "Dart test" .-> DART
```

---

## 8. Decision

Decided by the project owner on 2026-12-16.

1. **Option A.** `currentTrackAt` is written twice, in TypeScript in the Edge Functions and in Dart in the app, and both are checked against one shared file of hand-written test vectors. Reason (§3): once the event rules are reduced to an anchor, the shared part is a few lines of arithmetic. Two plain implementations and one executable specification are cheaper and clearer than cross-compiling (B), and they keep ADR 0001's decision that the phone computes "Now playing" (C would reverse it).
2. **Input: the anchor.** The server stores `anchoredAtMs` (server clock) and `anchorPositionMs`, or no anchor before the first accepted start. Every event rule (SR-PLAY-02, FR-EXT-02, SR-HOST-09) is server-only TypeScript that sets the anchor (`ClockAnchorRules`, §6.2). `currentTrackAt` only does the arithmetic.
3. **Whose clock:** the app reads the server's time once each time the session screen opens and keeps the difference. The injected `Clock` the Dart function receives is "phone time plus that difference".
4. **All eight derived points in §5 are approved as written**, including the new top-level folder `contracts/` (`contracts/clock/current_track_at.json`).

**Applied in this PR (§4.1):** `architecture-principles.md` §7 item 1 and §4.2; `requirements.md` FR-NOW-01.

## 9. Consequences

*For option A with the anchor, as decided.*

- **Positive:** no dependency, no build step, no change to ADR 0001; the clock rules have one implementation (TypeScript) and only the arithmetic exists twice; a single executable specification of "Now playing".
- **Negative:** two copies of the arithmetic to keep in step; the vectors only protect what they contain; until CI exists, running both suites is a review rule, not an automatic gate.
- **Follow-ups:** the Edge Functions ADR (the anchor is written in the same transaction as its event, SR-CONC-01); the data model ADR (where the anchor and track durations are stored and how the host's app receives them); the package-layout point (principles §7 item 2) decides whether the Dart function sits in a separate pure-Dart package; a later CI ADR runs both suites.

## 10. Principles applied

- **DIP / Abstract Server:** both implementations read time through an injected `Clock`; neither knows about Supabase or Spotify (principles §3.3).
- **LSP, through shared contract tests:** the two implementations are interchangeable for the cases in the vectors, checked by the same data (§3.2).
- **CCP:** the rules that change together (event handling) live together on the server; only the stable arithmetic is shared (§4.1).
- **ADP:** the vectors folder depends on nothing and nothing in the app or server imports the other side's code (§4.2).

## 11. Deliberate trade-offs

- **Duplication over a build step:** a few lines written twice, guarded by vectors, instead of cross-compiling (B). Revisit if the shared part grows beyond simple arithmetic.
- **Tests as the guard, not the compiler:** drift outside the vectors' cases is possible; we accept it for a function this small and add a vector whenever a bug is found.
