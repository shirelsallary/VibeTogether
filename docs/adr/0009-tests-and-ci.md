# ADR 0009: Tests and CI

**Status:** Accepted (decided by the project owner on 2026-12-29, CLAUDE.md rule 9). §8 records the decisions; §5.2 is kept as it was proposed, so the reasoning stays visible.
**Date:** 2026-12-24 (accepted 2026-12-29: §8 filled in; §2, §4, §6, §7 and §9–§11 updated to the decisions, including the combinations that weren't among the options; points 4 and 10 changed and points 24–25 added in §5.1; five facts added in §1.3; 2026-12-30: §8.1 item 10 and CLAUDE.md rule 13 on merging, applied in §6.4, §7, §8.2, §9 and §11)
**Stage:** 3 (Architecture & data model), ninth ADR
**Inputs:** [`requirements.md`](../requirements.md) NFR-TEST-01, NFR-A11Y-01, NFR-SEC-01/03, NFR-PRIV-02, NFR-COST-01, §7 (TEST-01…03), SR-BUILD-42; [`project-definition.md`](../project-definition.md) §12, §13; [ADR 0002](0002-shared-clock-function.md) §6.3; [ADR 0004](0004-server-side-spotify-connection.md) §6; [ADR 0005](0005-session-concurrency.md) §6; [ADR 0006](0006-data-model-and-rls.md) §6.8, §9; [ADR 0007](0007-realtime.md) §6, §8.1 item 3, §9; [ADR 0008](0008-code-structure-and-di.md) §6.5, §9; [`architecture-principles.md`](../architecture-principles.md) §2, §3.2, §3.3, §6, §7 item 6; CLAUDE.md rules 1–5, 9–13.

In the format of CLAUDE.md rule 12: there is no §3, and each question in §5 ends with its recommendation on a line of its own.

---

## 1. Context

### 1.1 What this ADR covers

1. **Which kinds of tests we write and with which tools** (§5.1, §6.1).
2. **Where the tests against a real database, Realtime and Edge Functions run** (principles §7 item 6; question 1).
3. **How we notice a wrong setting in the real Supabase project** (ADR 0007 §8.1 item 3; question 2).
4. **What CI runs, and what it can block** (questions 3, 5 and 6).
5. **How far automated tests of the whole app go** (question 4).
6. **How migrations and Edge Functions reach the real project** (question 7). No earlier ADR covers this, and it would be a CI workflow if it is automated.

Not covered: the test style and naming conventions in detail (`docs/design.md`); the list of tests per task (roadmap); the visual design and anything that compares screenshots with it (stage 4).

### 1.2 What is already decided

Nothing below is asked again (CLAUDE.md rule 10).

- **Every feature has tests; CI runs format, analyze and tests** (NFR-TEST-01, definition §12). Every acceptance criterion maps to at least one automated test (TEST-01).
- **Fakes live in the test code,** can produce every failure in the contract, and pass the same contract tests as the real implementation (principles §2, §3.2).
- **Import tests on both sides,** and the analyzer on `core` with the lint as an error (ADR 0008 §5.1 point 4, §6.1).
- **`currentTrackAt` is checked in Dart and TypeScript against one file of vectors** (ADR 0002 §6.3); the same idea covers result codes in `contracts/api/` (ADR 0008 §5.1 point 9).
- **Two automated channel tests:** joining a public channel is refused; an active participant can join their session's topic, while someone who isn't in the session, or has left, is refused (ADR 0007 §8.1 item 3).
- **No real Spotify data in AI tools or the repository, and invented fixtures** (CLAUDE.md rules 1 and 2).
- **Free tiers only** (NFR-COST-01). CI changes and new dependencies need the project owner's approval (project rules).
- **No app code before stages 1–5 are approved.** Accepting this ADR adds no workflow, no test and no dependency.

### 1.3 Facts checked for this ADR (2026-12-24)

| Fact | Source |
|---|---|
| **GitHub Actions is free on standard runners for public repositories.** This repository is public. A private one on GitHub Free gets $12 of compute a month, about 2,000 standard Linux minutes by our calculation. | [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions); repository settings |
| **Rulesets** (rules that can block a merge) are available for public repositories on GitHub Free, with an optional bypass list. `main` has no protection today. | [Creating rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository); repository settings |
| A required check whose **workflow** is skipped by a path filter stays "Pending" and blocks the merge. A **job** skipped by a condition reports success. | [Troubleshooting required checks](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/collaborating-on-repositories-with-code-quality-features/troubleshooting-required-status-checks) |
| **Scheduled workflows** run only on the default branch, can be delayed, and are turned off after 60 days without activity in a public repository. | [Events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows) |
| **GitHub environments** can hold secrets for one workflow and ask for an approval before it runs, also for public repositories on GitHub Free. | [Deployments and environments](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments) |
| GitHub advises pinning actions to a commit SHA, giving `GITHUB_TOKEN` the fewest permissions, and avoiding `pull_request_target`. | [Secure use](https://docs.github.com/en/actions/reference/security/secure-use) |
| Secret scanning and push protection are already **on** in this repository. | Repository settings |
| **The Supabase CLI runs the whole stack locally** (Postgres, Auth, Data API, Realtime, Edge Functions). `supabase start` needs a container manager compatible with Docker; on Windows, Docker Desktop is recommended. | [Local development](https://supabase.com/docs/guides/local-development) |
| `supabase test db` runs database tests written with **pgTAP** (a Postgres extension for tests in SQL). Supabase documents running it in GitHub Actions. | [Testing and linting](https://supabase.com/docs/guides/local-development/cli/testing-and-linting), [CI testing](https://supabase.com/docs/guides/deployment/ci/testing) |
| The Free plan includes **two active projects**. Preview branches per PR need the Pro plan. | [Billing](https://supabase.com/docs/guides/platform/billing-on-supabase), [Branching](https://supabase.com/docs/guides/deployment/branching) |
| Deployment from `main`, through Supabase's GitHub integration or the CLI in a workflow, works on **all plans**. In its environments guide, Supabase recommends a CI/CD pipeline over a local machine for production migrations. | [Deployment](https://supabase.com/docs/guides/deployment), [Managing environments](https://supabase.com/docs/guides/deployment/managing-environments) |
| "Allow public access" is a Dashboard setting. When it is off, a client that joins a public channel is rejected with `PrivateOnly`. | [Realtime settings](https://supabase.com/docs/guides/realtime/settings) |
| Flutter's guide: many unit and widget tests, plus enough integration tests for the important use cases; integration tests give the most confidence and cost the most to maintain. It gives no coverage number. | [Testing Flutter apps](https://docs.flutter.dev/testing/overview) |
| Flutter's accessibility checks cover tap target size (48 by 48 on Android), labels on tap targets and text contrast. | [Accessibility testing](https://docs.flutter.dev/ui/accessibility/accessibility-testing) |
| Since Android 14, users can scale text up to 200%. | [Android 14 features](https://developer.android.com/about/versions/14/features) |
| An image made with real fonts on Windows will likely differ from one made on another system, so screenshot tests depend on the machine. | [matchesGoldenFile](https://api.flutter.dev/flutter/flutter_test/matchesGoldenFile.html) |
| Android emulators can use hardware acceleration on GitHub's 2-vCPU Linux runners. | [GitHub changelog, April 2024](https://github.blog/changelog/2024-04-02-github-actions-hardware-accelerated-android-virtualization-now-available/) |
| *(Added 2026-12-29.)* **A Supabase access token can be limited** to one project and to chosen permissions. Deploying functions needs "Edge Functions: read and write". `supabase link` also needs to read the API key secrets. | [Personal access tokens](https://supabase.com/docs/guides/platform/personal-access-tokens) |
| *(Added 2026-12-29.)* **The database password is outside those limits:** a command that connects with it, such as `supabase db push`, isn't restricted by the token's permissions. A token can replace the password, but that feature is a public alpha. | same page; [Database token access](https://supabase.com/docs/guides/platform/database-token-access) |
| *(Added 2026-12-29.)* "Require branches to be up to date" means that a PR must contain the newest `main` before it can merge, so more CI runs are needed. | [Ruleset rules](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets) |
| *(Added 2026-12-29.)* GitHub's dependency graph reads `pubspec.lock` and `deno.lock`. | [Supported ecosystems](https://docs.github.com/en/code-security/reference/supply-chain-security/dependency-graph-supported-package-ecosystems) |
| *(Added 2026-12-29.)* **Dependabot creates no alerts for actions pinned to a commit SHA.** | [Secure use](https://docs.github.com/en/actions/reference/security/secure-use) |

**Tested for this ADR.** A throwaway local stack (Supabase CLI 3.8.0) in a cloud container with 4 cores, holding one table, one RLS policy, `my_session_id()` and the `realtime.messages` policy, all simplified from ADRs 0006 and 0007. Nothing of it is in the repository.

| What was tried | Result |
|---|---|
| First `supabase start`, with image downloads | 88 s. The images take about 9.5 GB. |
| Start again, images already there, without the services we don't need (Studio, Storage and others) | 7 s |
| `supabase db reset` (new database, all migrations) | 13 s |
| `pg_cron` and `pg_net` in the local database | Available, in the versions ADR 0005 names (1.6.4 and 0.20.4) |
| Joining `session:A`: a member, a non-member, a signed-out client, a member who then left | Joined; refused; refused; refused. All in about 13 s |
| Joining a **public** channel on the local stack | **Accepted.** The local config file has no setting for "Allow public access", so this check can't run on the local stack |
| `realtime.send` in a transaction that rolls back, then in one that commits | Only the committed one arrived. This confirms the inference in ADR 0007 §1.3 |
| `realtime.send` with today's partition removed | A warning, not an error: in this version the function catches the failure itself. The protection in ADR 0007 §6.1 does no harm, and ADR 0007's decision stays as it is |
| A Flutter test that calls the local stack through `SupabaseClient` | Works in a plain `test()`. Once Flutter's test binding is on, every HTTP call gets status 400 |
| Deno version inside the local Edge Functions runtime | 2.1.4, while the newest Deno is 2.9.10 |

These times are from one container. GitHub's runners will differ, and we measure them when CI exists.

---

## 2. Options

The full options, with pros, cons and an example, are in §5.2. The last column was added on 2026-12-29. Where it isn't one of the three options, it is a combination chosen by the project owner (§8.1).

| Question | A | B | C | Decided |
|---|---|---|---|---|
| 1. Tests against a real Supabase | Local stack, run by hand before a PR | Local stack, in CI on every PR | A second cloud project for tests | **B**, and the agent also runs them locally before opening the PR |
| 2. Checking the real project's settings | A weekly workflow | A script run by hand | A step in every deployment | **A and C** |
| 3. What can block a merge | Nothing | Required checks, no bypass | Required checks, with a bypass for the owner | **B** |
| 4. Tests of the whole app | Flows with fakes, plus a manual session script | The same, plus one emulator flow in CI | The same, plus one emulator flow run by hand | **A now, B after the MVP works,** and a manual test after each new connection |
| 5. Coverage | Not measured | Reported | A minimum for the core code | **B**, and the PR lists the untested new lines |
| 6. Linking tests to requirements | IDs in test names, checked in review | IDs in test names, checked by a script | A table kept by hand | **B on every PR,** and a reviewer agent when a feature is finished |
| 7. Deploying the server | Commands from the owner's computer | A workflow started by a button | Automatically on every merge | **C during development, B after the MVP** |

---

## 4. What changes

*(Updated 2026-12-29 to the decisions.)*

### 4.1 Now and later

- **In this PR:** the documents listed in §8.2.
- **In the implementation stage,** each in its own PR: the workflows, the scripts, the tests and the development dependencies. Accepting this ADR approves what it describes. Anything beyond it is a new question.
- **Only the project owner can do:** the ruleset on `main` (§6.4), the Supabase token and the database password as GitHub secrets, and the Dashboard settings.

### 4.2 By question

| Question | During development | After the MVP works |
|---|---|---|
| **1** | A database job in CI; the same command run locally by the agent before a PR | The same |
| **2** | A settings check that runs weekly, by button and after every deployment | The same |
| **3** | A ruleset on `main`, nobody on the bypass list | The same |
| **4** | Flow tests with fakes; a written session script; a manual test after each new connection | Also one emulator flow in CI, with a test-only composition root, a password sign-in for the local stack and a stub Spotify server |
| **5** | A coverage summary in CI; a list of untested new lines in the PR description | The same |
| **6** | A script that reports on every PR; a reviewer agent when a feature is finished | The script must be clean before the MVP counts as done |
| **7** | A workflow that deploys after every merge, once the tests on `main` have passed | The same workflow, started by a button |

---

## 5. Open points

### 5.1 Points derived for review

*Approved by the project owner on 2026-12-29 (§8.1 item 8), with the changes and additions marked below.*

**Tools and kinds of tests**

1. **Each language uses its usual test tool:** `package:test` in `core`, `flutter_test` in the app, Deno's built-in runner with `@std/assert` and `@std/testing` on the server, pgTAP for SQL (§1.3). New development dependencies, approved in principle here: `test`, `fake_async`, `@std/assert`, `@std/testing`.
2. **No mocking library.** Fakes are written by hand and pass the contract tests, which a generated mock can't promise (principles §2, §3.2).
3. **pgTAP or Deno for a database test:** pgTAP when one connection inside one transaction is enough (RLS, grants, cascades, each write function). Deno when it needs a commit or several connections (Realtime, two runners racing for a lease, the Data API), because each of our pgTAP files rolls back at the end, and a rolled-back signal is never sent (§1.3).
4. **Security tests ask the database's catalog, not a list we keep.** "No function is executable by `PUBLIC`" and "no table without RLS" are queries, so a new function or table is covered the day it is added (ADR 0006 §9, NFR-SEC-03). *(Added 2026-12-29:)* this includes that **neither `anon` nor `authenticated` can call any write function.** The catalog query checks every function we own in `public` and `private`, with `my_session_id()` for `authenticated` as the only exception. A real call as each role also has to end in a permission error, not in a refusal by our own code.
5. **A refusal test checks the reason.** "Unauthorized" or `PrivateOnly` passes. A timeout or a network error fails, because otherwise a server that is down would look like a secure one (ADR 0007 §8.1 item 3).
6. **No test calls the real Spotify.** The real HTTP implementation is tested against a small local server that returns invented responses in the documented shapes. Checking Spotify itself stays with the probe tool, run by the project owner (CLAUDE.md rules 1–4).
7. **Adapters we can't run automatically,** `google_sign_in` and `flutter_web_auth_2`, get a manual checklist for the first setup and for each version upgrade. Their fakes are still contract-tested (ADR 0003 §2, ADR 0004 §9).
8. **The app's Supabase adapters are tested without Flutter's test binding,** since the binding blocks real HTTP (§1.3).
9. **Tests don't wait for real time.** They use the injected `Clock`, `fake_async` or Deno's `FakeTime`. The exception is a test that waits for a real Realtime message (principles §3.1).
10. **Accessibility in every screen's widget test:** the three Android checks of §1.3, and no overflow at 200% text. Icon contrast, reduce motion, "not by colour alone" and the reason on a disabled button need their own test or a review line, because Flutter's checks don't cover them (NFR-A11Y-01). *(Added 2026-12-29:)* **At most three flashes per second.** Any animation that repeats and changes brightness, colour or visibility gets a widget test: it moves test time forward by one second in small steps, counts how often the animated value goes there and back, and fails above three. A checklist line asks whether a PR adds such an animation, because the test can't find a new one by itself.
11. **No screenshot comparison ("golden") tests in the MVP.** There is no visual design before stage 4, and the images depend on the machine (§1.3). It can be reconsidered after stage 4.
12. **The simulation harness (TEST-02) has two uses.** Its fixed-seed scenarios run as normal tests that check only what requirements §4 guarantees. Its measurements are printed by a separate command for tuning, and never fail a build.
13. **The score and the logs are tested directly.** A test checks that no column and no response type holds the score (TEST-03). Another runs the flows with a marker text as track and artist names, and fails if the marker reaches a log (NFR-PRIV-02).
14. **A test that fails sometimes is a bug.** CI doesn't re-run it automatically, and nobody skips it without the project owner's approval (rule 9).

**CI**

15. **GitHub Actions on standard Linux runners,** because the code is on GitHub and it is free for this repository (§1.3, NFR-COST-01).
16. **One workflow, `ci.yml`, on every PR and on every push to `main`,** with a job per part so they run side by side. A first job looks at which files changed, and the other jobs are skipped by a condition, not by a path filter, so a documentation PR isn't left waiting (§1.3).
17. **CI runs the same commands as we do locally:** `dart format`, `flutter analyze`, `flutter test`, and on the server `deno fmt`, `deno lint`, `deno check` and `deno test` (NFR-TEST-01). The probe tool gets format and analyze only.
18. **A debug APK is built when the app changed,** because tests don't notice a broken Gradle file or manifest. It is built, not published.
19. **Versions are pinned** (Flutter, Supabase CLI, Deno) and lockfiles are committed. Deno follows the version in Supabase's runtime, not the newest one, so a test can't pass on a feature the server doesn't have (§1.3).
20. **Actions are pinned to a commit SHA, the workflow token is read-only, and `ci.yml` uses no secrets** (question 1 C would be the exception). We never use `pull_request_target` (§1.3, NFR-SEC-01).
21. **A merged migration is never edited.** A check compares the PR with `main` and fails if an existing migration file changed, because the real database has already run it (ADR 0008 §5.1 point 10).
22. **Secret scanning and push protection stay on.** They are a safety net and don't recognise every kind of secret, so CLAUDE.md rule 3 still applies.
23. **CI is built early in implementation,** starting with the first code PR, and each part's job is added with that part (roadmap input).

*Added 2026-12-29 by the project owner:*

24. **"Require branches to be up to date before merging" stays on,** and a deployment starts only after the tests on `main` have passed. Two PRs can each be green and still break each other; this way the second one is tested together with the first.
25. **The dependency graph and Dependabot alerts are on, without automatic update PRs.** The project owner has turned both on. They cover our Dart and Deno packages. They don't cover the actions of point 20, because GitHub creates no alerts for actions pinned to a SHA (§1.3), so those are looked at when a workflow is changed.

### 5.2 Questions

Each question says why existing decisions don't settle it (CLAUDE.md rule 10).

#### Question 1. Where do the tests against a real database, Realtime and Edge Functions run?

**The problem.** Fakes can't show that an RLS policy is right, that a function is closed to other users, or that two runners can't hold one lease. Those tests need a real Postgres, Realtime and Edge Functions runtime. Principles §7 item 6 leaves open where they run and whether CI runs them. All three options cost no money.

- **A. The local stack, run by hand before a PR.** CI runs only the tests that need no database.
  - Pros: CI stays short and simple; no waiting for containers on GitHub; problems with the stack never stop a PR.
  - Cons: it relies on someone remembering; the PR shows only a pasted summary; whoever changes the database needs Docker (about 9.5 GB of images, or less without the services we don't use).
- **B. The local stack, in CI on every PR that touches the server, the database or the app's Supabase adapters.** The same command also works locally.
  - Pros: every such PR is tested from an empty database with all migrations; no shared state and no secrets; you can review a PR without Docker on your computer.
  - Cons: a slower job (the first start took 88 s in our test, mostly downloads); it depends on the image registry and on the CLI version; a failure in it is harder to read than a unit test's.
- **C. A second cloud project for tests.** CI applies the migrations there and runs the tests against it.
  - Pros: the closest to the real environment, including Dashboard settings; no containers.
  - Cons: it uses the second of two free projects; it pauses after a week of low activity; two PRs at once would change the same database; its keys must be GitHub secrets; a migration that is later changed in review has already run there.

**Example.** The PR for Extend adds a SQL function and forgets the line that revokes it from signed-in users. With A, the catalog test catches it if the author ran the local tests, and the pasted summary is the only evidence. With B, the PR turns red a few minutes after it opens, with the function's name. With C, the same red result appears, unless another PR's migration broke the shared project first.

**Recommendation: B.** These are the tests that protect other people's data, so they shouldn't depend on memory, and B needs neither secrets nor a shared database.

#### Question 2. How do we notice that a setting in the real Supabase project is wrong?

**The problem.** "Allow public access" for Realtime and the list of exposed schemas are set in the Dashboard, outside the repository. ADR 0007 already requires an automated test that a public channel is refused. What is new is that the local stack accepts public channels and has no setting for it (§1.3), so this test has to run against the real project. It needs only the project's URL and the publishable key, neither of which is a secret, and it changes nothing: it tries to join a public channel, to read the `private` schema and to read a table while signed out, and expects each to be refused. The question is when it runs.

- **A. A weekly GitHub workflow,** which can also be started by a button.
  - Pros: nobody has to remember; a change is noticed within a week; GitHub reports a failed run.
  - Cons: GitHub turns the schedule off after 60 days without activity in the repository; when the free project is paused, the run fails with "couldn't check", which is noise.
- **B. A script run by hand,** listed in the checklist before a release, a demo or a session with friends.
  - Pros: no workflow; it runs exactly when it matters; no messages about a paused project.
  - Cons: it relies on the checklist; a wrong setting can stay for as long as nobody runs it.
- **C. A step in every deployment** (question 7).
  - Pros: tied to the moment the server changes; no schedule.
  - Cons: a setting is changed in the Dashboard, not by a deployment, so a change between two deployments isn't noticed; with question 7 A it becomes the same as B.

**Example.** On Sunday, while looking into a connection problem, you turn "Allow public access" on and forget it. With A, the next weekly run fails and names the setting. With B, you find out the next time you go through the checklist. With C, you find out at the next deployment, which could be the next day or a month later.

**Recommendation: A.** The mistake it looks for happens outside any PR or deployment, so only something that runs by itself notices it in time.

#### Question 3. What can block a merge?

**The problem.** NFR-TEST-01 says what CI runs, not what happens when it fails. Today nothing on GitHub stops a merge or a direct push to `main`. You approve every PR, but with a team of agents in stage 6 (definition §13) there will be many of them. Any rule here is a repository setting that only you can turn on.

- **A. Nothing.** CI shows a result, and you decide.
  - Pros: no setup; an outage of GitHub or a registry never stops you.
  - Cons: a red PR can be merged by mistake; a direct push to `main` stays possible.
- **B. A ruleset on `main`:** changes come only through a PR, every CI job must pass, and nobody is on the bypass list.
  - Pros: `main` always passes its tests; the rule is the same for agents and for you; visible to anyone who looks at the repository.
  - Cons: when CI fails for a reason outside our code, you wait, or switch the ruleset off in the settings and then on again.
- **C. The same ruleset, with you on the bypass list** (for PRs only).
  - Pros: as B in daily work; one click gets past a CI outage, and GitHub records it.
  - Cons: the same click also works when the failure is real; agents that open PRs through your GitHub account may count as you.

**Example.** At 22:30 a PR that fixes a typo in the join screen is red, because the container registry is down and the database job can't start. With A, you merge it. With B, you re-run the job later, or turn the ruleset off for a minute. With C, you choose to bypass and merge. A week later another PR is red because a vote is counted twice: A and C allow the same click, and B doesn't.

**Recommendation: B.** Switching a rule off in the settings is rare and deliberate, while a bypass button is present on every red PR.

#### Question 4. How far do automated tests of the whole app go?

**The problem.** Unit and widget tests cover each part, and contract tests cover the border between the app and the server. Something can still break between them: a wrong provider in `main.dart`, a route that opens the wrong screen, an Android setting. A test of the whole app finds that, but the real Google sign-in and Spotify can't be part of an automated test (§5.1 points 6 and 7). The success criterion already includes a full real session with friends (definition §12), which is done by hand in any case.

- **A. Flow tests with fakes, plus a written script for a manual session.** A flow test runs the real screens, navigation and view models through several steps (join, vote, "Done voting") as a widget test, with fake gateways. The script lists what to try on real phones before a release.
  - Pros: runs in seconds, in the same job as the other tests; no emulator; the manual part covers exactly what can't be automated.
  - Cons: Android itself, the real adapters working together and `main.dart` are checked only by hand.
- **B. The same, plus one flow on an Android emulator in CI,** with the app talking to the local Supabase stack and to a stub Spotify server.
  - Pros: one test proves that app, server and database work together on Android; a strong thing to show in an interview.
  - Cons: the most expensive to keep: a test-only way to sign in, a stub Spotify for the functions, an emulator and the stack in one job; the slowest job; emulators sometimes fail for their own reasons.
- **C. The same emulator flow, run by hand before a release** and not in CI.
  - Pros: the same proof without slowing PRs; emulator problems don't turn a PR red.
  - Cons: the same building work as B; a test that runs rarely is often broken when it is needed.

**Example.** A refactoring of the providers leaves the voting screen with a gateway that was never overridden in `main.dart`. The app starts and fails when Noa opens the voting screen. With A, flow tests pass, because they build their own container, and you find it with the manual script. With B, the PR turns red. With C, you find it at the next emulator run, before the release.

**Recommendation: A.** With contract tests on both sides of the border, the remaining gap is small and the manual session is needed anyway; B can be added after the MVP without changing the other tests.

#### Question 5. Do we measure test coverage?

**The problem.** Coverage is the share of code lines that ran during the tests. It shows code that no test touches, but not whether the tests check anything useful. No document mentions it so far.

- **A. Don't measure.**
  - Pros: nothing to set up; no number to chase.
  - Cons: an untested file can go unnoticed in review.
- **B. Report it in CI,** per folder, with no minimum.
  - Pros: a reviewer sees which files no test touches; nobody writes empty tests to reach a number.
  - Cons: a report is easy to ignore; the number can fall slowly without anyone reacting.
- **C. Report it, and require a minimum for the core code** (`core` and `_shared/core`, for example 90% of lines).
  - Pros: the rules that make up the product can't lose their tests unnoticed; pure code is easy to cover.
  - Cons: the number is arbitrary; it can block a good PR over a line that isn't worth a test; it invites tests that run code without checking it.

**Example.** A PR adds 40 lines to `RepairPolicy` for the 1-2-4-8-10 minute waiting times and tests only the first one. With A, the reviewer has to notice. With B, the report shows the drop in that file, and the reviewer can ask. With C, the PR is red if the folder falls below 90%; if the folder was at 97%, it can still pass.

**Recommendation: B.** It gives review the useful part, a list of untested code, and TEST-01 already sets the real rule: a test per acceptance criterion, not per line.

#### Question 6. How do we know that every requirement has a test?

**The problem.** TEST-01 says every acceptance criterion maps to at least one automated test. Requirements has over 100 requirement IDs, and nothing says how the mapping is kept or checked. A few requirements can't be tested automatically, such as playing music on a locked phone.

- **A. The ID in the test's name, checked in review.** For example `FR-VOTE-02: an unsubmitted vote is not sent`.
  - Pros: no tool; searching for an ID finds its tests.
  - Cons: nothing shows a requirement that has no test at all.
- **B. The same names, plus a script** that compares them with `requirements.md` and lists IDs without a test. It only reports during implementation, and must be clean before the MVP is called done. A short list holds the IDs that are checked by hand, each with its reason.
  - Pros: gaps are visible at any time; the list also shows progress; it can't go out of date.
  - Cons: a script to write and keep; it sees that a test names an ID, not that it covers every criterion under it.
- **C. A table in `docs/`** from each criterion to its test.
  - Pros: the most precise, down to each criterion; easy to read for someone outside the project.
  - Cons: updated by hand in every PR; it goes out of date silently when a test is renamed or deleted.

**Example.** FR-HOST-03 (takeover within 60 seconds) has several criteria. The test for a late "Keep" is deleted by mistake during a refactoring. With A, nobody notices unless the reviewer does. With B, the script stays quiet as long as another test still names FR-HOST-03, and reports it if that was the last one. With C, the table still points to a test that no longer exists.

**Recommendation: B.** It is the only option where a requirement without any test shows up by itself, for the price of one small script.

#### Question 7. How do migrations and Edge Functions reach the real project?

**The problem.** After a merge, the real Supabase project still runs the old migrations and functions until someone deploys. No ADR says how. A deployment changes production, and it can happen while friends are in a session. For the MVP there is one real project.

- **A. From your computer,** with a written procedure (`supabase db push`, then `supabase functions deploy`).
  - Pros: no secret in GitHub; you see each step; nothing to build.
  - Cons: it deploys whatever is on your disk, which may not be `main`; steps can be forgotten or done in the wrong order; there is no record of what was deployed when.
- **B. A GitHub workflow that you start with a button.** It deploys `main`, migrations first and then functions.
  - Pros: always the merged and tested code, in the same order; GitHub keeps the history; you choose the moment.
  - Cons: a Supabase access token and the database password become GitHub secrets, which have to be limited to this workflow with a GitHub environment (§1.3); `main` and the real project can differ until you press the button.
- **C. Automatically on every merge to `main`,** with the same workflow or Supabase's GitHub integration.
  - Pros: the real project always matches `main`; nothing to remember; with the integration, no token is stored in GitHub Actions.
  - Cons: every merge changes production, also during a session; a bad migration reaches the real database without a last look.

**Example.** On Friday at 21:00 a session is running, and you approve a PR that changes how a session's jobs are stored. With A or B, the code waits in `main`, and you deploy on Saturday morning. With C, the migration runs at 21:01 in the middle of the session.

**Recommendation: B.** You choose the moment, but not the content or the order, and that removes the mistakes of A without the surprise of C.

---

## 6. Test structure

*For the options as decided (§8). Working names. "Stack" means the local Supabase stack, in CI and on the agent's machine.*

### 6.1 Kinds of tests

| Kind | Needs | Checks | Where in the repository |
|---|---|---|---|
| Unit | nothing | The rules: `core`, `_shared/core`, jobs and policies with fakes | `app/packages/core/test`, `supabase/functions/tests` |
| Widget and flow | Flutter | Screens, view models, navigation, accessibility | `app/test` |
| Structure | nothing | Imports, `contracts/` against both languages, unchanged migrations | next to each suite |
| Database | stack | RLS, grants, cascades, SQL write functions (pgTAP) | `supabase/tests` |
| Integration | stack | Realtime, races, the server's storage and the app's Supabase adapters through their contract tests | `supabase/functions/tests`, `app/test_stack` |
| Settings check | the real project | Dashboard settings (§6.4) | `tools/` |
| By hand | phones, real accounts | Google and Spotify sign-in, live playback, a full session | a script in `docs/` |
| Emulator flow, **after the MVP works** | emulator, stack, stub Spotify | One flow through the app, the server and the database | `app/integration_test` |

**When the manual test runs:** after each new connection during development, meaning each time a part first works with the real thing (for example Google sign-in, the Spotify connection, playback or Realtime), and with the full script before a release.

### 6.2 Tests handed over by earlier ADRs

| From | Tests | Kind |
|---|---|---|
| ADR 0002 | Every vector in `contracts/clock/`, in both languages, with none skipped | Structure |
| ADR 0004 | `TokenCipher` with a test key; every typed result of the Spotify interfaces; one refresh at a time; the retry rules of requirements §11 | Unit, Integration |
| ADR 0005 | One runner per session with two competing; a dead runner's late write is refused; the edit planner and `RepairPolicy`; one test per event function | Integration, Unit, Database |
| ADR 0006 | Each table as a member, a non-member, a leaver and signed out; `private` not reachable; no function open to `PUBLIC`; **neither `anon` nor `authenticated` can call any write function: each gets a permission error, not a refused result** *(added 2026-12-29)*; `authenticated` can execute only `my_session_id()` in `private`; each write function refuses non-members; the cascades | Database, Integration |
| ADR 0007 | Exactly one signal per write, with the right parts and a higher `rev`; nothing sent after a rollback; a write without today's partition still commits; who can join a topic; nobody can send; none of our tables in `supabase_realtime`; `SessionSync` with gaps, late signals, interruptions, the end, the 15-second check and both "no session" paths | Database, Integration, Unit |
| ADR 0007 | A public channel is refused | Settings check |
| ADR 0008 | Import tests; result codes; committed TypeScript types match the migrations; no automatic provider retry; `DueEvents` and `DueCaller`; `DraftChoicesStore`, with every case that deletes a draft | Structure, Unit, Widget, Database |
| ADR 0008 §6.5 | A full screen covers the session screen for 60 seconds of test time: signals still arrive and the 15-second check still runs | Widget |

### 6.3 Contract tests

One suite per interface takes a function that creates the implementation:

```
void runDraftChoicesStoreContract(Future<DraftChoicesStore> Function() create) { ... }
```

It runs against the fake in every test run, and against the real implementation where a real one can run: `shared_preferences` with its test storage, the Supabase adapters against the stack, and the Spotify HTTP client against the local stub server.

### 6.4 Workflows and the rule on `main`

| Workflow | Runs | Does | Secrets |
|---|---|---|---|
| `ci.yml` | Every PR and every push to `main` | One job per part that changed; the database job when a PR touches the server, the database or the app's Supabase adapters | none |
| `deploy.yml` | **During development:** after `ci.yml` succeeded on `main`. **After the MVP:** by button, and it still refuses a commit whose tests didn't pass | Brings the real project to the tested commit of `main`: migrations first, then functions. One deployment at a time | Supabase token, database password |
| `settings-check.yml` | Weekly, by button, and after every deployment | Tries to join a public channel, to read the `private` schema and to read a table while signed out. Each must be refused for the right reason | none |

- **Retries:** CI may start the local stack again when the start fails, a limited number of times. A failed test is never run again automatically (§5.1 point 14).
- **A paused project** makes the settings check and a deployment fail with "couldn't reach the project", never pass. The project owner resumes it in the Dashboard.
- **The ruleset on `main`:** changes only through a PR; every job of `ci.yml` must pass; the branch must be up to date; the bypass list is empty. The number of required approvals is 0, because PRs are opened through the project owner's account and GitHub doesn't accept an approval from a PR's own author. Merging is covered by CLAUDE.md rule 13: the project owner merges, and an agent does so only with her one-time permission for that PR. Agents never change this ruleset (§8.1 item 10). The checks can be marked as required once `ci.yml` exists.
- **The Supabase token** is limited to this project and to what `deploy.yml` needs, starting from "Edge Functions: read and write". The workflow passes the project explicitly instead of using `supabase link`, which would also need to read the API key secrets (§1.3). The exact list is checked when the workflow is written.
- **The database password** can't be narrowed: it gives access to the whole database of this project (§1.3). Both secrets sit in a GitHub environment that only `deploy.yml` uses and that only accepts `main`.

### 6.5 What a PR and a finished feature must show

**Every PR:**
1. When it touches the server, the database or the Supabase adapters, the agent runs the database and integration tests locally before opening it, and pastes the summary lines.
2. CI reports coverage per folder, with no minimum. The PR description lists the new lines that no test runs, with the reason for each.
3. The requirements script compares the IDs in test names with `requirements.md` and lists the IDs without a test. During implementation it only reports; before the MVP counts as done, its list must be empty. IDs that can only be checked by hand are kept in a short list, each with its reason.

**Every finished feature:** a reviewer agent compares each acceptance criterion with the tests, because the script sees only that a test names an ID. This step is mandatory, and the reviewer must be a different agent from the one that wrote the code.

---

## 7. Diagram

The path of a change, as decided.

```mermaid
flowchart TD
    LOC["Agent runs the tests locally,<br/>with the local stack when needed"] --> PR["Pull request"]
    PR --> CI["ci.yml: app, server and database jobs<br/>reports: coverage, requirement IDs"]
    CI -- "all jobs pass, branch up to date" --> REV["Project owner reviews and merges<br/>(CLAUDE.md rule 13)"]
    REV --> MAIN["ci.yml again on main"]
    MAIN -- "passed, during development" --> DEP["deploy.yml: migrations, then functions"]
    MAIN -- "passed, after the MVP" --> BTN["Project owner presses the button"]
    BTN --> DEP
    DEP --> REAL["Real Supabase project"]
    DEP -- "after every deployment" --> SET["settings-check.yml"]
    WEEK["Weekly, or by button"] --> SET
    SET -. "checks" .-> REAL
```

---

## 8. Decision

*Decided by the project owner on 2026-12-29 (CLAUDE.md rule 9). §5.2 is kept as it was proposed; where a decision differs from an option or a recommendation, this section wins.*

### 8.1 Decisions

1. **Tests against a real Supabase: B.** Database, Realtime and Edge Function tests run on the local stack in CI, on every PR that touches them. **Addition:** the agent also runs them locally before opening the PR. CI may automatically retry **starting the stack** only; a failed test is never re-run automatically.
2. **Settings check: A and C combined.** It runs weekly, by button and after every deployment. The project owner also presses the button before a demo.
3. **Blocking a merge: B.** A ruleset on `main`: changes only through a PR, all CI jobs must pass, nobody on the bypass list.
4. **Tests of the whole app: a new combination.** First A: flow tests with fakes and a manual script. **After the MVP works,** one emulator flow in CI on every relevant PR (B), as a real roadmap task and not an optional idea. The project owner also tests by hand after each new connection during development, not only before a release.
5. **Coverage: B.** Reported, with no minimum. **Addition:** the agent lists in the PR description which new lines are untested and why.
6. **Tests per requirement: a new combination.** B's script runs on every PR; it only reports during implementation and must be clean before the MVP is done. **In addition,** a reviewer agent checks each acceptance criterion against the tests, as a mandatory step when a feature is finished. It must be a different agent from the one that wrote the code. This is an input for defining the subagents.
7. **Deployment: a new combination.** C, automatic on merge, during development. After the MVP, a switch to B, a workflow the project owner starts with a button; the switch is a roadmap task. The Supabase access token is scoped to this project only, with only the permissions the deployment needs.
8. **Derived points (§5.1): 1–23 approved, with two changes.** Point 4: the test that neither `anon` nor `authenticated` can call any write function. Point 10: at most three flashes per second, and how that is checked.
9. **New points 24 and 25, approved:** branches must be up to date before merging, and a deployment waits for the tests on `main`; the dependency graph and Dependabot alerts are on, without automatic update PRs. The project owner has turned both on, and checked that secret protection and push protection are on (point 22).
10. *(Decided 2026-12-30.)* **Merging: one GitHub account and 0 required approvals for now,** with CLAUDE.md rule 13 covering who merges: no agent merges without the project owner's one-time permission for that PR. **This is an instruction, not a technical block:** agents work through the project owner's account, so GitHub can't tell her merge from theirs. A separate machine account for the agents, with 1 required approval, will be reconsidered when the subagents are defined (stage 6).

### 8.2 Applied in this PR

- **[`CLAUDE.md`](../../CLAUDE.md)** *(2026-12-30)*: new rule 13 (the agent never merges) and an addition to rule 10 (when an earlier decision may be raised again).
- **[`architecture-principles.md`](../architecture-principles.md):** §3.2 (where contract tests run), §6 checklist item 13, §7 item 6 resolved.
- **[`requirements.md`](../requirements.md):** NFR-TEST-01, NFR-A11Y-01, §7 (TEST-01…03).
- **[`project-definition.md`](../project-definition.md):** §13, the data model row and the "Work breakdown" row (setup tasks, the two tasks after the MVP, the reviewer agent, and the machine account to reconsider).
- **[ADR 0007](0007-realtime.md) §1.3:** a dated note with the two `realtime.send` results of §1.3. Its decisions don't change.
- **`README.md`:** Status and "What's next" (CLAUDE.md rule 11).

---

## 9. Consequences

*For the options as decided (§8).*

- **Positive:** the rules about other people's data are tested against a real Postgres on every PR that could break them; a fake can't drift from the real implementation unnoticed; `main` always passes its tests, and only tested code is deployed; a wrong Dashboard setting is noticed within a week; a requirement without a test shows up by itself.
- **Negative:** four test tools to learn, and a real part of the implementation time goes into tests and fakes; PRs wait for the database job, and again after another PR was merged; when CI is down for a reason outside our code, nobody can merge until it recovers or the project owner switches the ruleset off; until the MVP is done, a merge changes the real project at once, also during a session; the database password in GitHub can't be narrowed; nothing technical stops an agent from merging, only rule 13 (§8.1 item 10); Google sign-in, Spotify's real behaviour and live playback still need checks by hand.
- **Inputs for `docs/design.md`:** test naming and style (requirement IDs in names), the folder for shared fakes, how a contract test is written.
- **Inputs for the roadmap** (recorded on definition §13, "Work breakdown"): CI together with the first code; the ruleset; the deployment and the settings check when the real project exists; the manual session script; **two tasks after the MVP works:** the emulator flow in CI, and the switch from automatic deployment to the button.
- **Inputs for defining the subagents:** the reviewer agent of §6.5, separate from the author of the code; the agent's duties before a PR (local stack tests, the list of untested lines); whether the agents get a separate machine account, with 1 required approval (§8.1 item 10).
- **Inputs for stage 4:** screens must work at 200% text; no animation above three flashes per second; whether to reconsider screenshot tests.

## 10. Principles applied

- **LSP:** contract tests run against the fake and the real implementation (principles §3.2).
- **DIP:** because rules depend on interfaces, most tests need no database, no phone and no network (§3.3).
- **ADP and SDP:** the import tests keep the direction of dependencies (§4.2).
- **OCP:** time and randomness are injected, so a test changes them without touching the code (§3.1).

## 11. Deliberate trade-offs

- **Hand-written fakes over a mocking library:** more code, in exchange for fakes that follow the contract.
- **A stub instead of the real Spotify:** a change on Spotify's side isn't noticed by tests, in exchange for keeping Spotify data and tokens out of CI. The probe tool and the re-checks of the notes cover that part.
- **No screenshot tests in the MVP (YAGNI):** a purely visual mistake is found by eye.
- **No bypass, even for the owner:** a CI outage can delay a merge, in exchange for a rule that also holds on a red PR that looks harmless.
- **One GitHub account for now:** the merge rule depends on agents following an instruction, in exchange for no second account to set up before the subagents exist.
- **Automatic deployment before the button:** a merge can disturb a running session during development, in exchange for a real project that always matches `main` while it changes every day.
- **Actions pinned to a SHA get no Dependabot alerts:** we accept looking at them by hand, in exchange for a workflow whose code can't change without a PR.
