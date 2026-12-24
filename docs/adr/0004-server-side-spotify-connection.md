# ADR 0004: Server-side Spotify connection

**Status:** Accepted (decided by the project owner on 2026-12-16, CLAUDE.md rule 9). §8 records the decision. §2–§5 are kept as they were proposed, so the reasoning stays visible.
**Date:** 2026-12-16
**Stage:** 3 (Architecture & data model), fourth ADR
**Inputs:** [`requirements.md`](../requirements.md) FR-ACC-02, FR-ACC-03, FR-ACC-05, FR-ACC-07, SR-TOKEN-01…03, SR-SPOT-01…03, §5, NFR-SEC-01…03, NFR-COST-01, §11 (Retries, Tokens, 403 handling, OAuth callback); [`project-definition.md`](../project-definition.md) D2, D15, D16, D17, D25, §9, §13 ("Spotify OAuth technical details" row); [ADR 0001](0001-playback-mechanism.md) (§5 derived points, §6.1, §7.2), [ADR 0002](0002-shared-clock-function.md), [ADR 0003](0003-app-sign-in-method.md) (§5 derived points, §7.2); [`spotify-api-notes.md`](../spotify-api-notes.md) §1.1, §1.5, §1.9, §1.10, §4.3 (Annex II), §6.1; [`research/spotify-client-review.md`](../research/spotify-client-review.md) §1–§3; [`architecture-principles.md`](../architecture-principles.md) §3–§5, §8; CLAUDE.md rules 3, 4, 5.

---

## 1. Context

### 1.1 What this ADR covers

How the Edge Functions hold and use each user's Spotify connection:

1. **Connect Spotify:** the start, Spotify's redirect to our callback (`state` bound to the user ID), and the way back into the app.
2. **Token storage and encryption.**
3. **Refresh:** when it runs, one refresh at a time per user, "Disconnect wins" (SR-TOKEN-01…03).
4. **Calling Spotify:** the §11 retry rules in one place, including the open check of the `429` limits.
5. **403 handling:** SR-SPOT-01…03, the safety-net window and where the app-wide flag lives.

Not covered: the tables, columns and RLS policies themselves (data model ADR, 0006; this ADR only names the fields each mechanism needs), playlist-edit concurrency SR-CONC-01, the anchor transaction of ADR 0002 and the retry limit for failing playlist edits (ADR 0005, §8 item 10), and the dormant-token step of the cleanup job (D16, ADR 0006).

### 1.2 What is already decided

- **D2 (final):** Authorization Code flow; the code is exchanged in an Edge Function with the client secret; Spotify redirects to an HTTPS Edge Function URL. Tokens never reach the phone.
- **D15 / SR-TOKEN-02:** tokens encrypted at rest, unreadable by clients, used only by Edge Functions; kept until Disconnect, Spotify's 6-month expiry or 30 days without a session.
- **FR-ACC-02:** all 6 scopes at the first connection (ADR 0001 §8 item 2); the Spotify account is identified by `account_id` from `GET /me`; the granted `scope` is stored with the tokens.
- **SR-TOKEN-01:** definitive failure = `invalid_grant` for the refresh token still stored (after a re-read), or a second `401` right after a renew. `invalid_client`, network, timeouts, `5xx` and `429` are never definitive.
- **SR-TOKEN-03:** at most one refresh per user at a time; a waiting request uses its result; a result is written only if the token record it started from still exists unchanged. The mechanism is this ADR.
- **SR-SPOT-01…03:** the 403 classification with a fresh Client Credentials token and one `GET /search` (status only); the safety net "within a few minutes (window set in the ADR)"; the app-wide flag for 5 minutes (initial value) with two reasons; the player-403 path. ADR 0001 §7.2 draws it.
- **FR-ACC-07:** declined consent, other failures and a repeated callback; no tokens stored in any of them; a repeated callback never disconnects anyone.
- **§11 Retries:** rate-limit `429`: up to 3 retries, each only if `Retry-After` ≤ 5 s, at most 10 s of waiting per logical operation (initial values, "the ADR checks them against the window before a track change"); quota `429` never retried; connection-level failures retried once, only for repeatable calls; appends never retried blindly; the app adds no automatic retries.
- **ADR 0003 derived points (approved):** every function the app calls verifies the Supabase JWT and takes the user from it; the Spotify callback is the one function with JWT checking off and identifies the user through the stored `state`; Connect Spotify starts from a call made with the user's session; signing out of the app does not disconnect Spotify.
- **CLAUDE.md rule 5:** branch only on HTTP status, `reason` and the token endpoint's `error`.

### 1.3 Facts checked for this ADR (2026-12-16)

| Fact | Source |
|---|---|
| Edge Functions: wall clock 150 s per request on the Free plan, **2 s of CPU time** per request (async I/O such as waiting for Spotify doesn't count), 256 MB memory, 150 s idle timeout. So a 10 s `Retry-After` wait fits easily; the limit on waiting is the user, not the platform. | [Supabase: Edge Functions limits](https://supabase.com/docs/guides/functions/limits) |
| Edge Functions **can't serve HTML** without a custom domain: `GET` responses with `text/html` are rewritten to `text/plain`. So the Spotify callback can't show a "you can go back now" page; it can redirect (a `302` with a `Location` header) or return plain text. | same page; [Development tips](https://supabase.com/docs/guides/functions/development-tips) |
| JWT checking is per function in `supabase/config.toml` (`[functions.<name>] verify_jwt = false`); the default is `true`. For a caller that sends no Supabase credentials, Supabase says to turn it off and authenticate the caller inside the handler. | [Development tips](https://supabase.com/docs/guides/functions/development-tips), [Securing Edge Functions](https://supabase.com/docs/guides/functions/auth) |
| Every Edge Function gets `SUPABASE_URL`, `SUPABASE_DB_URL`, `SUPABASE_SECRET_KEYS` (bypass RLS; functions only) and `SUPABASE_JWKS`; custom secrets are set in the Dashboard or with `supabase secrets set` and read with `Deno.env.get`. 100 secrets per project. | [Supabase: Environment variables](https://supabase.com/docs/guides/functions/secrets) |
| **Supabase Vault** stores secrets with authenticated encryption; the key is "never stored in the database alongside the encrypted data" but is kept by Supabase per project; "anyone that has access to the view has access to decrypted secrets". The page describes project-level secrets (API keys), not per-user tokens. Vault is not marked deprecated; the related `pgsodium` extension is "pending deprecation". | [Supabase: Vault](https://supabase.com/docs/guides/database/vault), [pgsodium](https://supabase.com/docs/guides/database/extensions/pgsodium) |
| `flutter_web_auth_2` 6.1.0 (pub.dev, read 2026-12-16): opens Chrome's Auth Tab where supported, else a Custom Tab, and returns when the page is redirected to the app's callback scheme (`myscheme://...`); query parameters come back in the result. Needs one callback activity with an intent filter for the scheme in `AndroidManifest.xml`. Scheme: lower-case letters, digits, `+`, `-`, `.`. | [pub.dev: flutter_web_auth_2](https://pub.dev/packages/flutter_web_auth_2) |
| Spotify facts used here are already in the notes: `state` stored, compared, rejected before the exchange and deleted either way (§1.5, §6.1); `invalid_grant` also means "code already exchanged" and "refresh token already replaced" (§1.5); rotation makes the old refresh token stop working (§1.5); `show_dialog=true` always shows the consent screen (§1.5); the token response's `scope` (§1.5); Annex II asks for tokens encrypted in transit and at rest and access limited to those who need it (§4.3). | notes |
| **[Not tested]** whether Chrome follows our callback's `302` to a custom scheme when Spotify skips its consent page (no tap in the page). Auth Tab is built for exactly this redirect; `show_dialog=true` (derived point in §5) always puts a tap before it. Checked on the first real setup. | — |

---

## 2. Options

Five sub-decisions. Each has its own options; §3 collects the recommendations.

### 2.1 The way back into the app after Spotify's callback

In every option, the callback does the whole job on the server (check `state`, exchange the code, store the tokens) and the app then asks the server for the **connection status**, which is the source of truth. The way back only says "done" and carries a result code (`connected`, `denied`, `failed`, `not_allowlisted`, `app_unavailable`), never a code or token.

**A. Custom-scheme redirect, caught by `flutter_web_auth_2` (recommended).** The app opens the authorize URL with `flutter_web_auth_2`; the callback ends with a `302` to `vibetogether://spotify-connect?result=connected`; the package closes the tab and returns that URL to the waiting `connect()` call.
- Pros: one call that returns a result, so the connect screen is a simple `await`; Auth Tab on recent Chrome, Custom Tab otherwise; no domain needed; the user cancelling (closing the tab) comes back as a distinct outcome (FR-ACC-07 item 2).
- Cons: a new dependency (approval needed); a custom scheme can be claimed by another installed app, which would only learn a result code (nothing secret travels in the link).

**B. Custom-scheme redirect, received as a normal deep link.** The app opens the URL with `url_launcher` (Custom Tab) and receives `vibetogether://...` through Flutter's deep-link handling (or `app_links`).
- Pros: general deep-link support that later features could reuse; `url_launcher` is a common, Flutter-team package.
- Cons: still at least one new dependency; the result arrives as an incoming route, not as the return value of `connect()`, so the screen has to correlate it; the tab may stay open behind the app.

**C. Verified HTTPS App Link.** The callback redirects to `https://<our domain>/spotify-connect?...`, which Android opens in the app after verifying `/.well-known/assetlinks.json` on that domain.
- Pros: no other app can claim the link.
- Cons: needs a domain we control for `assetlinks.json` (the Supabase project domain isn't ours; a free GitHub Pages site would do, but it is one more thing to set up and keep in step with the signing keys); protects only a result code.

**D. No link back.** The callback returns plain text ("Done. Go back to VibeTogether."); the user switches back by hand and the app reads the status when it resumes.
- Pros: no dependency beyond opening a URL.
- Cons: the weakest experience, and the plain-text page can't be styled (§1.3).

### 2.2 Token encryption at rest

**A. Encrypted in the Edge Function, key in a function secret (recommended).** AES-256-GCM through Deno's built-in Web Crypto; a random 12-byte IV per value; the key (`SPOTIFY_TOKEN_KEY`) in Edge Function secrets; ciphertext, IV and a key version in the token row.
- Pros: the database, its backups and anyone with SQL access see only ciphertext; the key lives somewhere else (function secrets), which is the point of encryption at rest; no extension, no dependency; fully unit-testable with a test key; key rotation is a key version plus a re-encrypt job.
- Cons: we write the small encryption module ourselves (and its tests); losing the key means everyone reconnects; the key is a second secret to manage.

**B. Supabase Vault.** Each user's tokens as a Vault secret; functions read `vault.decrypted_secrets` with the service role.
- Pros: Supabase manages the key and the encryption.
- Cons: the docs describe Vault for project-level secrets, not one secret per user (§1.3); anything that can read the view reads every token in plain text, so the protection against SQL access depends entirely on privileges; refresh writes go through Vault functions, which makes the compare-and-swap of §2.3 harder; it sits next to `pgsodium`, which is pending deprecation.

**C. `pgcrypto` in SQL, key passed in by the function.**
- Pros: encryption next to the data.
- Cons: the key travels inside SQL statements, where query logs and statistics can capture it. Not recommended.

*(Supabase's disk encryption alone is not an option: it protects lost disks, not SQL access or backups taken through the platform, and D15 asks for more.)*

### 2.3 One refresh at a time per user, Disconnect wins (SR-TOKEN-03)

The token record carries a `version` number that every write increases.

**A. Short lease plus compare-and-swap (recommended).** To refresh, a function claims a lease with one atomic update (`refresh_lease_until = now + 10 s`, only if no live lease), noting the `version` it read. It calls Spotify, then writes the new tokens with `version + 1` **only where `version` is still the one it read** (a SQL function). Zero rows updated means the record was deleted or changed (Disconnect, Delete account, cleanup, a newer connection), so the result is discarded. A request that finds a live lease re-reads the record a few times over at most ~3 s and uses the new access token once `version` changes.
- Pros: no database connection is held open while waiting for Spotify; works through the normal Supabase client calling small SQL functions; Disconnect is a plain delete that never waits; this is the Optimistic Locking pattern already named in principles §5.
- Cons: a crashed refresh blocks others until its lease runs out (10 s); waiting requests poll.

**B. Row lock held during the Spotify call.** A direct Postgres connection (`SUPABASE_DB_URL`): `BEGIN`, `SELECT … FOR UPDATE`, call Spotify, update, `COMMIT`.
- Pros: textbook mutual exclusion; waiting requests simply block.
- Cons: a database connection and a lock held across an HTTP call (up to the Spotify timeout); Disconnect's delete waits behind it, so Disconnect is no longer immediate; needs a Postgres driver in the functions (a new dependency).

**C. Postgres advisory lock.** Like B with `pg_advisory_xact_lock(user)`; same costs.

### 2.4 The app-wide flag and the safety net (SR-SPOT-01, SR-SPOT-02)

Edge Function workers are short-lived and many, so a flag in a worker's memory isn't seen by the next request.

**A. A small table, read before every Spotify call (recommended).** One row per reason (`owner_premium`, `invalid_client`) with `until` and `set_at`; the shared Spotify client reads it once per function call. The safety net records each classified 403 (user ID, time) in a second table and counts distinct users inside the window; rows older than the window are deleted.
- Pros: shared by all workers; testable SQL; no Spotify data stored (CLAUDE.md rule 2); logs carry the reason.
- Cons: one extra database read per function call that talks to Spotify.

**B. In memory per worker.** Rejected: workers don't share memory, so most requests wouldn't see the flag.

The **window** is question 6; how users who aren't calling anything learn about the flag is question 5.

### 2.5 Retry limits for `429` (the §11 check)

§11 asked this ADR to check 5 s / 10 s against the time before a track change. What the probe showed (notes §1.9): edits are picked up within about 1 s, track changes come about 8 s early with Crossfade, and there is no safety margin before a change (accepted, SR-PLAY-06). A recalculation is triggered by votes, not by the track change, so a `429` wait only matters when it happens to fall in the last seconds of a track. The worst case then is that one track from the old plan plays before the new plan takes over: the replaced track keeps playing and its replacement comes next (SR-RECALC-03).

**A. Keep 3 retries / `Retry-After` ≤ 5 s / ≤ 10 s in total (recommended).** Within the Edge Function limits (§1.3); the worst case above is one track and rare.
**B. Shorter: 2 retries / ≤ 2 s / ≤ 4 s.** Fewer late edits, but more "rate limited, retry" errors, and a recalculation has nobody to tap Retry.

---

## 3. Recommendation

- **2.1 A:** custom-scheme redirect caught by `flutter_web_auth_2`, with the server status as the truth. Simplest flow for the connect screen; nothing secret in the link.
- **2.2 A:** AES-256-GCM in the Edge Function, key in function secrets. The only option where the database alone never reveals a token.
- **2.3 A:** lease plus compare-and-swap. Disconnect stays immediate, as SR-TOKEN-03 asks.
- **2.4 A:** flag and 403 events in tables.
- **2.5 A:** keep the §11 values; implementation tests confirm them.

---

## 4. What changes with each option

### 4.1 As recommended

- `requirements.md`: SR-TOKEN-03 names the mechanism (lease + compare-and-swap); SR-SPOT-01 step 2 gets the window; SR-SPOT-02 says where the flag lives; FR-ACC-07 gets the result codes and the `state` expiry; §11's Tokens, 403 handling and OAuth callback bullets and the `429` check are marked resolved by ADR 0004.
- `project-definition.md` §13: the "Spotify OAuth technical details" row resolved; roadmap inputs on the "Work breakdown" row (Spotify Dashboard redirect URI = the callback URL; the two Edge Function secrets; the first-setup check of the custom-scheme redirect).
- `architecture-principles.md` §5: Circuit Breaker and Optimistic Locking get a "where" (this ADR).
- New dependency, approved in principle and added in the implementation stage: `flutter_web_auth_2`.
- The data model ADR receives the fields listed in §6.3.

### 4.2 With the other options

- 2.1 B: `url_launcher` (and maybe `app_links`) instead; a route for the incoming link. C: a domain and `assetlinks.json` as a setup task. D: no dependency; resume handling only.
- 2.2 B: Vault setup and privileges instead of the key secret. C: not recommended.
- 2.3 B/C: a Postgres driver dependency for the functions; SR-TOKEN-03's "Disconnect stays immediate" becomes "Disconnect waits for a refresh in flight".

---

## 5. Questions for the project owner

Each question first checks whether an existing decision already answers it.

1. **Way back into the app (§2.1):** A, B, C or D? Not covered: D2 fixes the HTTPS callback but not what happens after it, and definition §13 sends "the deep link back to the app" here. **Recommendation: A**, with `flutter_web_auth_2` approved in principle.
2. **Token encryption (§2.2):** A, B or C? D15 says "encrypted at rest" but not how. **Recommendation: A.**
3. **One refresh at a time (§2.3):** A, B or C? SR-TOKEN-03 leaves "lock or compare-and-swap" to this ADR. **Recommendation: A.**
4. **Where the app-wide flag lives (§2.4):** A table (A) is the only workable option I found; please confirm. SR-SPOT-02 says "a flag in the database" but not its form. **Recommendation: A.**
5. **How users learn about the flag.** SR-SPOT-02 says "every user sees a message" but not how someone who isn't calling the server finds out.
   - *On their next call (recommended):* any function returns the typed "app unavailable" error and the app shows the message. Pro: nothing extra. Con: someone looking at a quiet screen sees nothing until they act.
   - *Pushed to everyone at once:* the flag change goes out over Realtime. Pro: everyone sees it within seconds. Con: depends on the realtime ADR (principles §7 item 5), not decided yet.
   - **Recommendation: on the next call now;** the realtime ADR can add the push later without changing this.
6. **Safety-net window (SR-SPOT-01 step 2).** "A few minutes" is all the requirement says. The trade-off: a longer window catches spread-out failures, but if the owner forgot to add two friends and both join within it, both see the generic message instead of the allowlist screen and keep their (useless) tokens until the next check.
   - *2 minutes:* least risk of hiding a real allowlist problem; misses failures spread over a join phase.
   - *5 minutes (recommended):* covers a typical join phase; same length as the flag, so one number to reason about.
   - *15 minutes:* catches slow-spreading failures; hides allowlist problems more often.
   - **Recommendation: 5 minutes.** Stage 4 input: the generic message could add "If this keeps happening, ask the app owner to check you're on the allowlist."
7. **The §11 `429` values (§2.5):** keep (A) or shorten (B)? §11 asked this ADR to check them. **Recommendation: A.**
8. **`5xx` retries.** §11 says `5xx` are "retried only for repeatable calls" and connection-level failures "once", but no count or delay for `5xx`.
   - *Once, after 1 s (recommended):* same as connection-level failures; short for the user. Con: a longer Spotify hiccup still fails.
   - *Up to 3, after 1, 2 and 4 s:* rides out longer hiccups. Con: up to 7 s extra wait, and more load on a struggling service.
   - **Recommendation: once, after 1 s.**
9. **One Spotify account per app account?** Not covered: FR-ACC-02 stores `account_id` but says nothing about the same Spotify account on two app accounts (for example a second Google account on another phone).
   - *Unique (recommended):* connecting a Spotify account that is already linked elsewhere fails with "This Spotify account is connected to another VibeTogether account." Pro: one person never counts twice in a session (two pools, two votes); the allowlist is per Spotify account anyway. Con: someone who lost access to their first app account has to delete it, or ask the owner.
   - *Allowed:* Pro: nothing to explain. Con: the same listening data in two places, double weight in a session.
   - **Recommendation: unique.**
10. **Playlist-edit concurrency (SR-CONC-01) and the anchor transaction (ADR 0002).** ADR 0001 and 0002 left them to "the Edge Functions ADR", but your brief for this ADR doesn't list them, and they are about sessions, not the connection.
    - *A separate ADR right after this one (recommended):* keeps this ADR about the connection; that ADR also sets the retry limit for failing playlist edits (§5 of the requirements).
    - *Here:* one ADR for everything the Edge Functions do; much longer.
    - **Recommendation: a separate ADR (0005).**

**Points I derived myself, for your review (one line each):**

- `state` is 32 random bytes (base64url), stored only as its SHA-256 hash with the user ID and an expiry of **10 minutes**; one pending state per user (a new Connect replaces it); the callback consumes it with one atomic delete-and-return, so it can be used once.
- The callback's order: consume `state` (missing, unknown or expired → `failed`, logged), then Spotify's `error` (`access_denied` → `denied`, anything else → `failed`), then the code exchange, then `GET /me`, then store. No step before "store" writes or deletes tokens, so a repeated or forged callback can never disconnect anyone (FR-ACC-07 item 3).
- The code exchange is never retried (a code works once); a lost response is `failed` and the user taps Try again.
- A `403` on the connect-time `GET /me` goes through SR-SPOT-01; if it is "not on the allowlist", no tokens are stored and the result is `not_allowlisted` (the allowlist screen, FR-ACC-05).
- The authorize URL uses `show_dialog=true`, so the user always sees which Spotify account they are connecting (Custom Tabs share Chrome's Spotify login) and there is always a tap before the redirect (§1.3).
- Connect Spotify for a user who is already connected replaces the old connection (new tokens, new `account_id`) only after the new one succeeds.
- The callback answers only with `302` redirects to `vibetogether://spotify-connect?result=…` (no HTML, §1.3). The scheme name follows the final package name, chosen at implementation.
- The client ID is public and may appear in the authorize URL; the client secret and the token key are Edge Function secrets (`SPOTIFY_CLIENT_SECRET`, `SPOTIFY_TOKEN_KEY`), never in `.env.example` values, the app or the repo (CLAUDE.md rule 3).
- Both tokens are encrypted; `account_id`, scopes, expiry, `authorized_at` and `version` are not (none is a secret, and the cleanup job and the 180-day reminder in requirements §10 need them).
- The access token is refreshed when less than **60 s** of its life is left, at the moment a function needs it (Spotify's server guide, notes §1.5); no scheduled refresh job, which would spend quota on idle users.
- If a refresh's response is lost after Spotify already rotated the token, the next refresh gets `invalid_grant` for the token still stored, which SR-TOKEN-01 counts as definitive. This can't be told apart from a revoked token and is accepted: the user reconnects.
- A missing `Retry-After` on a rate-limit `429` counts as 1 s (Spotify's example helper, notes §1.1).
- The safety net counts distinct users including the current one, and doesn't set the flag; each later 403 runs the check again.
- The 5-minute flag duration is a named constant; every flag change is logged with its reason, which is how the initial value is checked in use.
- Disconnect, Delete account and the cleanup job delete the token row in one statement and never wait for a refresh (SR-TOKEN-03, with §2.3 A).

---

## 6. Interfaces and patterns assumed

Working names; `docs/design.md` brings them together (principles §8). Shown for the recommended options.

### 6.1 Server (Edge Functions, TypeScript)

Three functions are involved: `spotify-connect-start` (JWT on), `spotify-callback` (JWT off, `state` instead) and `spotify-status` (JWT on, used by the app after the way back and on resume). Disconnect already exists as a requirement (FR-ACC-03) and uses the same token store. *(2026-12-23, [ADR 0008](0008-code-structure-and-di.md) §8.1 item 3: `spotify-connect-start`, `spotify-status` and Disconnect are routes of one function, `spotify-connection`; `spotify-callback` stays separate.)*

- **`SpotifyAccounts`** (Adapter around `accounts.spotify.com/api/token`): `exchangeCode(code)`, `refresh(refreshToken)`, `clientCredentials()` → `Tokens(access, refresh?, expiresIn, scope) | InvalidGrant | InvalidClient | RateLimited(retryAfter) | ServerError | ConnectionLost`. Branches on the `error` field only.
- **`TokenCipher`**: `seal(plain) → {ciphertext, iv, keyVersion}`, `open(...)`. AES-GCM implementation and a fake for tests.
- **`TokenStore`** (Repository, Optimistic Locking): `read(userId)`, `claimRefresh(userId) → Claimed(version) | Busy | Missing`, `saveIfUnchanged(userId, version, tokens) → Saved | Discarded`, `replace(userId, connection)`, `delete(userId)`. Backed by small SQL functions so each step is atomic.
- **`AccessTokens`**: `forUser(userId) → Token | NotConnected | Disconnected | AppUnavailable | TryLater(retryAfter)`. Refresh-ahead, lease, waiting, the `invalid_grant` re-read (SR-TOKEN-01). The only caller of `TokenStore.claimRefresh`.
- **`SpotifyRequester`**: sends one Web API request marked `repeatable` or not and applies, in one place: the 401 renew-and-retry-once, the `429` rules (quota vs rate limit), the `5xx`/connection retry for repeatable requests, and the app-wide flag check before sending. Returns typed results; ADR 0001's `SpotifyPlayback` and the listening-data and playlist interfaces sit on top of it (ISP).
- **`AppStatus`** (Circuit Breaker): `current() → Open | Blocked(reason, until)`, `block(reason, until)`.
- **`ForbiddenClassifier`** (ADR 0001 §6.1): SR-SPOT-01 using `SpotifyAccounts.clientCredentials`, a `ForbiddenEvents` store for the safety net, and `AppStatus`.
- **`OAuthStates`**: `create(userId) → state`, `consume(state) → userId | Invalid`.
- `requireUser` (ADR 0003 §6.2), `Clock` and a random source injected everywhere they are used.

Every interface above has a real implementation and a fake that can produce every listed result, checked by shared contract tests (principles §3.2).

### 6.2 App (Flutter, Dart)

```
abstract interface class SpotifyConnectionGateway {
  Future<ConnectResult> connect();      // Connected | Declined | NotOnAllowlist | AppUnavailable | Cancelled | Failed
  Future<ConnectionStatus> status();    // Connected(scopes) | NotConnected
  Future<void> disconnect();
}
```

`WebAuthSpotifyConnectionGateway` wraps `flutter_web_auth_2` and the Supabase functions client (Adapter); after the way back it always calls `status()`, which wins over the link's result code. `FakeSpotifyConnectionGateway` lives in test code.

### 6.3 Fields the data model ADR (0006) receives

- Token record (one per user): user ID (key), `account_id` (unique, §8 item 9), encrypted access and refresh tokens with IV and key version, `expires_at`, `scope`, `authorized_at`, `version`, `refresh_lease_until`. No client role may read it (RLS denies all; only the functions' secret key).
- OAuth state: hash, user ID, `expires_at`.
- App status: reason, `until`, `set_at`.
- 403 events: user ID, time (deleted after the window).

### 6.4 Packages (principles §4.2)

| Package (server folder) | Depends on | Depended on by | Rough I |
|---|---|---|---|
| `_shared/spotify` (accounts, requester, classifier, interfaces) | `_shared/core` (Clock, result types) | every function that talks to Spotify | low |
| `_shared/tokens` (cipher, store, access tokens) | `_shared/spotify` interfaces, `_shared/core` | `_shared/spotify` requester through an interface it owns (`AccessTokenSource`) | medium |
| `spotify-connect-start`, `spotify-callback`, `spotify-status` | the two above | nobody | 1 |

The requester owns the `AccessTokenSource` interface and `_shared/tokens` implements it, so the two folders don't depend on each other in a loop (ADP, DIP).

---

## 7. Diagrams

### 7.1 Connect Spotify

```mermaid
sequenceDiagram
    actor U as User
    participant App as VibeTogether app
    participant CS as spotify-connect-start
    participant DB as Database
    participant S as Spotify accounts
    participant CB as spotify-callback
    participant API as Spotify Web API
    participant ST as spotify-status

    U->>App: Connect Spotify
    App->>CS: POST with the Supabase JWT
    CS->>CS: Verify JWT, read user ID, check app status
    CS->>DB: Store hash of a new state with user ID, expires in 10 min
    CS-->>App: Authorize URL (6 scopes, state, show_dialog=true)
    App->>S: flutter_web_auth_2 opens the URL in an Auth Tab or Custom Tab
    S->>U: Consent screen
    U->>S: Agree
    S->>CB: GET callback with code and state (no JWT)
    CB->>DB: Consume state (delete and return user ID)
    alt state missing, unknown or expired
        CB-->>App: 302 to vibetogether://spotify-connect?result=failed
    else Spotify sent error
        CB-->>App: 302 with result=denied (access_denied) or failed
    else code present
        CB->>S: Exchange code with client secret (never retried)
        S-->>CB: access token, refresh token, expires_in, scope
        CB->>API: GET /me
        alt 403
            Note over CB: SR-SPOT-01 (diagram 7.4)
            CB-->>App: 302 with result=not_allowlisted or app_unavailable
        else 200
            CB->>DB: Store encrypted tokens, account_id, scope, expiry (replaces any old connection)
            CB-->>App: 302 with result=connected
        end
    end
    App->>ST: GET status with the Supabase JWT
    ST-->>App: Connected or NotConnected (wins over the link result)
```

### 7.2 Getting an access token (SR-TOKEN-01, SR-TOKEN-03)

```mermaid
sequenceDiagram
    participant F as Edge Function
    participant AT as AccessTokens
    participant DB as Token store
    participant S as Spotify accounts

    F->>AT: forUser(userId)
    AT->>DB: Read token record
    alt no record
        AT-->>F: NotConnected
    else more than 60 s left
        AT-->>F: Token
    else expiring
        AT->>DB: Claim lease (only if no live lease), note version v
        alt Busy
            AT->>DB: Re-read a few times, up to about 3 s
            AT-->>F: Token once version changes, else TryLater
        else Claimed(v)
            AT->>S: Refresh with the stored refresh token
            alt new tokens
                AT->>DB: Save only if version is still v, then version v+1
                alt Saved
                    AT-->>F: Token
                else Discarded (record deleted or changed)
                    AT-->>F: NotConnected or the newer token
                end
            else invalid_grant
                AT->>DB: Re-read the record
                alt refresh token changed (lost race)
                    AT-->>F: Use the new token
                else unchanged
                    AT->>DB: Delete record (definitive, D19 leave)
                    AT-->>F: Disconnected
                end
            else invalid_client
                AT->>DB: App status blocked for token requests, 5 min
                AT-->>F: AppUnavailable (tokens kept)
            else 429, 5xx or network
                AT-->>F: TryLater (tokens kept)
            end
        end
    end
```

### 7.3 One Web API request (§11)

```mermaid
flowchart TD
    A[Request, marked repeatable or not] --> B{App status blocked<br/>for API calls?}
    B -- yes --> X[AppUnavailable]
    B -- no --> C[Send with access token]
    C --> D{Status}
    D -- 2xx --> OK[Typed success]
    D -- 401 --> E{Already renewed<br/>once?}
    E -- no --> F[Renew token, send again] --> D
    E -- yes --> DEF[Disconnected, definitive]
    D -- 429 with reason QUOTA_EXCEEDED --> Q[QuotaExceeded, never retried]
    D -- 429 without reason --> G{Retries < 3, Retry-After ≤ 5 s<br/>and total wait ≤ 10 s?}
    G -- yes --> H[Wait Retry-After, 1 s if missing] --> C
    G -- no --> RL[RateLimited, retry after N s]
    D -- 5xx or connection lost --> I{Repeatable and<br/>not yet retried?}
    I -- yes --> J[Wait 1 s, send again] --> D
    I -- no --> FAIL[Failed]
    D -- 403 --> K[ForbiddenClassifier, diagram 7.4]
```

### 7.4 A 403 on a non-player call (SR-SPOT-01, SR-SPOT-02)

The player path (SR-SPOT-03) enters here after its `GET /me/player` check, as drawn in ADR 0001 §7.2.

```mermaid
sequenceDiagram
    participant F as Edge Function
    participant DB as Database
    participant ACC as Spotify accounts
    participant SP as Spotify Web API

    F->>ACC: Client Credentials token (fresh, not cached)
    ACC-->>F: token
    F->>SP: GET /search with a made-up query, limit=1 (status only, body never stored or logged)
    alt 403
        F->>DB: App status blocked, reason owner Premium, 5 min, logged
        F-->>F: AppUnavailable (nobody disconnected)
    else 200
        F->>DB: Record 403 event (user, time), delete events older than the window
        F->>DB: Count distinct users in the window
        alt 2 or more
            F-->>F: SpotifyUnavailable (generic message, nobody disconnected)
        else 1
            F->>DB: Delete the user's tokens (FR-ACC-05)
            F-->>F: NotOnAllowlist
        end
    end
```

---

## 8. Decision

Decided by the project owner on 2026-12-16. Every recommendation in §3 and §5 was chosen.

1. **Way back into the app: option A (§2.1).** Spotify's callback ends with a `302` to a custom scheme (`vibetogether://spotify-connect?result=…`), caught by `flutter_web_auth_2`. The dependency is approved in principle; it is added in the implementation stage. Only a result code travels in the link; the server's connection status stays the source of truth.
2. **Token encryption: option A (§2.2).** AES-256-GCM in the Edge Function through Web Crypto, with the key in Edge Function secrets.
3. **One refresh at a time: option A (§2.3).** A 10-second lease plus compare-and-swap on the token record's `version`. Disconnect, Delete account and the cleanup job never wait for a refresh.
4. **App-wide flag: option A (§2.4).** A table, read before every Spotify call; 403 events for the safety net in a second table.
5. **How users learn about the flag:** on their next call, through the typed "app unavailable" error. The realtime ADR (0007) may add a push later.
6. **Safety-net window: 5 minutes** (SR-SPOT-01 step 2).
7. **`429` limits: option A (§2.5).** The §11 values stay: up to 3 retries, each only if `Retry-After` is at most 5 s, at most 10 s of waiting per logical operation.
8. **`5xx`:** retried **once, after 1 s**, for repeatable calls only.
9. **One Spotify account per app account.** `account_id` is unique. Connecting a Spotify account already linked to another app account fails with the message "This Spotify account is connected to another VibeTogether account."
10. **Playlist-edit concurrency (SR-CONC-01), the anchor transaction (ADR 0002) and the retry limit for failing playlist edits go into a separate ADR 0005,** written next and **before** the data model ADR. Like this ADR, it decides the mechanisms and hands the data model ADR the fields they need. The ADR order from here: **0005** concurrency, **0006** data model and RLS (collecting the fields from 0004 and 0005), **0007** Realtime, **0008** code structure and DI, **0009** tests and CI, then `docs/design.md`.
11. **All fifteen derived points in §5 are approved as written.**

**Applied in this PR (§4.1):** `requirements.md` FR-ACC-07, SR-TOKEN-02, SR-TOKEN-03, SR-SPOT-01, SR-SPOT-02, §5 and §11; `project-definition.md` §13 (OAuth row resolved, roadmap inputs on the "Work breakdown" row); `architecture-principles.md` §5 (Circuit Breaker and Optimistic Locking).

## 9. Consequences

*For the options as decided.*

- **Positive:** the database never holds a readable token; Disconnect is always immediate; every §11 rule lives in one requester, so no function can get them wrong; the app's connect screen is one `await` with typed outcomes; nothing secret travels back to the phone.
- **Negative:** a new app dependency (`flutter_web_auth_2`); a second Edge Function secret (the token key) whose loss means everyone reconnects; one extra database read per Spotify call for the flag; a refresh lost after rotation disconnects the user (accepted, §5).
- **Follow-ups:** ADR 0005 (SR-CONC-01, the anchor transaction, the retry limit for playlist edits), written next; ADR 0006, data model and RLS (the fields in §6.3, RLS that denies clients the token table, the dormant-token cleanup step of D16); ADR 0007, Realtime (a possible push of the flag, §8 item 5); the roadmap (Spotify Dashboard redirect URI set to the callback URL, the two secrets, the first-setup check of the custom-scheme redirect and of `show_dialog`); stage 4 (connect screen, result messages, the generic-message wording of question 6).

## 10. Principles applied

- **DIP / Abstract Server:** functions depend on `AccessTokens`, `SpotifyRequester` and `TokenStore` interfaces they own; HTTP, Postgres and Web Crypto are details (principles §3.3). The requester owns `AccessTokenSource`, which breaks the loop between the Spotify and token folders (ADP, §4.2).
- **SRP:** one class per reason to change: the token endpoint (`SpotifyAccounts`), encryption (`TokenCipher`), storage (`TokenStore`), refresh policy (`AccessTokens`), retry policy (`SpotifyRequester`), 403 policy (`ForbiddenClassifier`).
- **ISP:** listening data, playlist writing and playback stay separate interfaces on top of one requester (§3.4).
- **LSP:** every fake produces every typed result its interface lists and passes the same contract tests (§3.2).
- **Patterns:** Adapter (token endpoint, Web Crypto, `flutter_web_auth_2`), Repository and Optimistic Locking (`TokenStore`), Circuit Breaker (`AppStatus`), Retry (`SpotifyRequester`), all from the list in principles §5.

## 11. Deliberate trade-offs

- **Polling over blocking** for requests that find a refresh in flight (§2.3 A): a few short re-reads in exchange for never holding a connection or delaying Disconnect.
- **Our own small encryption module over a managed one** (§2.2 A): more code to test, in exchange for a key that lives outside the database.
- **A custom scheme over a verified link** (§2.1 A): another app could claim the scheme, but it would only see a result code; no domain to buy or maintain.
- **One extra database read per Spotify call** for the flag, instead of a cache that could miss a block (YAGNI on caching until it shows up in measurements, NFR-PERF-01).
