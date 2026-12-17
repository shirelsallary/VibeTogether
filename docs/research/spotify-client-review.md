# Review of an open-source Spotify client: input for the Edge Functions ADR

**Status:** Research note. Input for the future ADR on how our Supabase Edge Functions call Spotify (HTTP client, token handling, OAuth). It is not itself a decision.
**Reviewed:** [francoborrelli/spotify-react-web-client](https://github.com/francoborrelli/spotify-react-web-client), MIT, React/TypeScript, commit `c48ed78` (2026-07-21). Files read: `src/axios.ts`, `src/utils/spotify/login.ts`, `src/utils/localstorage.ts`, `src/services/artist.ts`.
**Spotify facts checked:** 2026-12-01, against developer.spotify.com. Terminology and the rate-limit facts updated 2026-12-12 (Development Mode is now the Personal tier; S28 and the Dev Mode quota page were replaced by S38). Retry, token-error and scope facts updated 2026-12-14 against the Personal docs (notes 1.5, 1.8, 1.10); the 2026-12-14 changes are marked in place. They live in `docs/spotify-api-notes.md` (source IDs such as S11 or S28 refer to that file; scopes per endpoint are in its section 1.8).

We take **ideas only**. No code or UI is copied: the stack is different (browser React vs Deno Edge Functions + Flutter), and the client imitates Spotify's own UI, which Developer Policy §III.11 forbids for us (notes, section 4.1).

---

## 1. HTTP patterns worth keeping (`src/axios.ts`)

| Pattern | What the client does | What we should do in Edge Functions |
|---------|----------------------|-------------------------------------|
| Concurrency limit | A global semaphore: at most 3 requests in flight, the rest wait in a FIFO queue (lines 24–44). The slot is released before any retry, so retries don't deadlock the queue. | Same idea, but note the difference: an in-memory limit only holds **inside one function invocation**. Spotify counts the rate limit per app ("within a short period of time", S38; the rolling 30 s window of S28 is no longer stated) and the Personal-tier quota per developer account (notes 1.1), across all our users and invocations. So: a small per-invocation limit (e.g. 3–5) for fan-out, **and** avoid bursts by design (fetch each participant's data once when they join, not on every screen). |
| 429 + `Retry-After` | Reads `Retry-After` (seconds, S28), waits, retries **once** only; comment: retrying many times during a cooldown "prolongs the penalty window" (lines 120–132). | **Decided 2026-12-15: the rule is in `docs/requirements.md` §11 (Retries) and is stated only there.** In short: rate-limit 429s get up to 3 retries with short waits, then a typed "retry after N s" error; quota 429s are never retried; 5xx and network failures only for repeatable calls. The original analysis (one retry, fail fast on long waits, check `reason`) led to that rule. |
| 401 → refresh → retry | On 401, gets a new access token with the refresh token, updates the header, replays the request (lines 106–118). | Keep the idea, but **refresh proactively**: store `expires_at = now + expires_in` seconds and refresh when less than ~60 s remain. Treat 401 as a fallback that triggers one refresh and **one** retry. *2026-12-14:* this is now Spotify's documented rule: renew, retry once, and a second 401 means reauthorize (S47, S48). |
| Response cache | Caches catalog GETs (`/artists`, `/albums`, `/tracks`) for 24 h in IndexedDB; never caches `/me/*` or writes. | Only if we need it. Developer Terms T IV.3.2 allow caching metadata and cover art only as "strictly necessary" for performance, and T IV.3.1.1 forbids building databases of Spotify Content (notes 4.3). A per-session cache that is deleted with the session fits; a shared long-lived catalog cache does not. |

### Bugs in that same file that our version must not repeat

- **The 401 path swallows the failure.** If the refresh fails, `.catch()` removes the tokens and returns nothing, so the caller gets a *successful* `undefined` response instead of an error (lines 114–117).
- **No retry guard on 401.** The 429 path counts retries, the 401 path does not. If the refreshed token still gets 401, the replay hits the same handler again and can loop.
- **No single-flight refresh.** Five requests that all get 401 at once start five refreshes. With rotating refresh tokens, parallel refreshes can invalidate each other. We need one refresh per user at a time (a lock or a shared in-flight promise, and in the database a compare-and-swap on the token row). *2026-12-14:* Spotify's browser guide does exactly this: one refresh at a time, and a waiting call that sees a new access token uses it instead of resending the old refresh token (S10). The server guide also drops a refresh result that arrives after sign-out (S29). Both are sample code, not stated rules (notes 1.5).

---

## 2. Mistakes our design must avoid

Each row: what the client does, why it is a problem, and the rule for VibeTogether.

| # | Mistake in the client | Why it matters | Our rule |
|---|-----------------------|----------------|----------|
| 1 | **Tokens in `localStorage`** (`login.ts` lines 114–120, 180–184). | Any script on the page (XSS, a bad dependency) can read them. A refresh token stays valid for 6 months (S11), so a leak is long-lived. | Tokens never reach the Flutter app. Edge Functions do the exchange and store tokens server-side in a table no client role can read (RLS denies all; only the service role used inside functions). Project rule and decision already made. |
| 2 | **`expires_in` treated as hours.** `expires_in * 60 * 60` is passed as a TTL in milliseconds (`login.ts` lines 117, 180). With `expires_in = 3600` that is 12,960,000 ms = 3.6 h, so the app keeps using a token for 2.6 h after it expired, and every call in that window fails with 401. | `expires_in` is in **seconds** (S29). | `expires_at = now + expires_in * 1000` ms (or store seconds). A unit test pins this. |
| 3 | **Rotated refresh token never saved.** After a refresh it checks `response.refreshToken` (camelCase), but Spotify returns `refresh_token` (snake_case, S11). The condition is always false, so a new refresh token is silently dropped. | If Spotify rotates the token, the old one stops working and the user is logged out with no clear reason. | Parse the response with typed field names matching the docs; if `refresh_token` is present, save it in the same write as the new access token; if absent, keep the old one (S11). Test both cases. |
| 4 | **No OAuth `state` parameter** (`login.ts` lines 70–77). | `state` protects against CSRF on the redirect: an attacker could make a victim's browser finish the attacker's login. Spotify calls it "Optional, but strongly recommended" (S29). | The function that starts login creates a random, single-use `state` bound to the signed-in app user, with a short expiry; the callback rejects missing, reused or mismatched values. This also tells the callback which app account to link the Spotify account to. |
| 5 | **Overly broad scopes:** 17 scopes, including library, follow, playback control and `ugc-image-upload` (`login.ts` lines 11–39). | Policy §I.1.1: request only the data the app needs (notes 4.1). More scopes means a scarier consent screen and more damage if a token leaks. | The minimal list in section 3. Any new scope needs a reason in the PR that adds it. |
| 6 | **No tests.** No test files in the repo, and the bugs above are exactly what a unit test would catch. | | Every function ships with tests (project rule). Minimum for the token code: unit conversion, rotation with and without a new refresh token, `invalid_grant` → disconnect state, 401 → one refresh → one retry, 429 → one retry or fail fast, state mismatch rejected. *2026-12-14 additions:* `invalid_client` keeps the tokens; token endpoint 429/5xx keeps the tokens; a quota 429 is not retried; two concurrent refreshes for one user produce one refresh. |

Also noted: on `invalid_grant` the docs say to discard the refresh token and start login again (S11). *2026-12-14:* `invalid_grant` also covers a refresh token that "has already been replaced by a new one" (S11) and an authorization code already exchanged (S7), so it is only definitive once a lost refresh race is ruled out (notes 1.5, 6.1). The client instead starts login whenever the refresh returns no access token, from inside an HTTP interceptor. For us, `invalid_grant` marks the Spotify connection as "needs reconnect" and the app shows a "Reconnect Spotify" prompt.

---

## 3. Proposed minimal OAuth scopes

What we call, per the decisions updated on 2026-12-01 (`docs/project-definition.md` D1, D21–D24): top tracks in all three time ranges and recently played (every participant; top artists dropped on 2026-12-07); create the playlist **private** at playback start, replace unplayed tracks, and at session end either make it public with a name and description or remove it from the host's library (host); "Save to my Spotify" (any participant); live playback on the host's side (mechanism decided in the ADR). Scopes per endpoint are verified in notes section 1.8.

**Everyone grants the same set at first connection.** Any participant can become host at any time (D22 host transfer), and adding a scope later means sending the user through Spotify's consent screen again (notes 1.6). So "host-only" scopes are still requested from everyone.

| Scope | Needed for | Verdict |
|-------|-----------|---------|
| `user-top-read` | `GET /me/top/tracks` (top artists are no longer fetched, 2026-12-07) | **Request** |
| `user-read-recently-played` | `GET /me/player/recently-played` | **Request** |
| `playlist-modify-private` | Create with `public: false` (required for private), add/remove items while private | **Request** |
| `playlist-modify-public` | `PUT /playlists/{id}` making it public at session end (the page lists both playlist scopes without saying which one this change needs), and listed for `PUT`/`DELETE /me/library` | **Request** |
| `user-library-modify`, `user-follow-modify` | `PUT /me/library` ("Save to my Spotify") and `DELETE /me/library` (remove an unsaved playlist), which list these two plus `playlist-modify-public` | ~~Request both for now.~~ **2026-12-14: drop both (proposed).** The Scopes page and the OpenAPI spec map them by item type: playlists need only `playlist-modify-public`; `user-follow-modify` is for artists and users, `user-library-modify` for tracks, albums and other library items (S26, S55; notes 1.8, open question 9). Confirm with the first real call. |
| `user-modify-playback-state`, `user-read-playback-state` | Web API Player: play the playlist, skip, seek, transfer (modify); now-playing item, `progress_ms` and devices from `GET /me/player` (read) | ~~Only if the ADR picks the Web API mechanism.~~ **Request** (ADR 0001, 2026-12-15: Web API mechanism, requested up front from everyone). |
| `app-remote-control` | Android SDK App Remote | ~~Only if the ADR picks App Remote.~~ **Don't request** (ADR 0001 chose the Web API mechanism, 2026-12-15). |
| `user-read-currently-playing` | `GET /me/player/currently-playing`, `GET /me/player/queue` | Don't request. `GET /me/player` already returns the current item and progress under `user-read-playback-state`. Add it only if the ADR needs to read the queue. |
| `playlist-read-private` | `GET /playlists/{id}/items` (pages past the first 100 items) and `GET /me/playlists` | ~~Don't request.~~ **Request (2026-12-17, [ADR 0005](../adr/0005-session-concurrency.md) §8.1 item 10).** Every app edit now reads the session playlist first, and `GET /playlists/{id}` returns at most 100 items without it; also used to find the session playlist after a lost create response. Used for nothing else. |
| `user-library-read`, `user-follow-read`, ~~`playlist-read-private`~~ | `GET /me/library/contains` (show "already saved") | Don't request. Not part of any decision; "Save to my Spotify" can just call `PUT` again. `playlist-read-private` also isn't listed for `GET /playlists/{id}`, which we use for history; **test** that it works on our own private playlist without it (open question 8). |
| `user-read-private`, `user-read-email` | No endpoint (S26, 2026-12-14); Personal apps never receive that data. `GET /me` needs no scope (S26, S29, S34, S55; notes 1.8) | **Don't request.** *2026-12-14:* answered in the docs; confirm with the first real call. |
| `streaming` | Web Playback SDK (browser) | Not applicable (Android app). |

**Proposal:**

- **Always (4, decided 2026-12-15; probe test (a) returned `200` with the items, so `playlist-read-private` is not added, requirements §11; a rerun on 2026-12-15 on a playlist made private by hand also returned `200` with `public=false` and the items, so the earlier caveat (the first test playlist was public) is resolved and the decision is final, notes §1.9):** `user-top-read user-read-recently-played playlist-modify-private playlist-modify-public`. (The 2026-12-01 list had 6, adding `user-library-modify user-follow-modify`; the Scopes page shows they don't apply to playlists.)
- **Plus the Web API playback scopes (2), decided 2026-12-15 in ADR 0001:** `user-modify-playback-state user-read-playback-state`. Requested up front from everyone at first connection, so **6 scopes** in total.
- **Plus `playlist-read-private` (1), decided 2026-12-17 in ADR 0005 §8.1 item 10:** requested from everyone at first connection, so **7 scopes** in total. Reason: every app edit reads the session playlist with the host's token, and a playlist over 100 tracks can be read past the first page only with this scope; any participant can become host, and a second consent screen during a host transfer is what ADR 0001 avoided. Rejected: capping the playlist at 100 tracks through the Extend picker; reading only the first 100. Justification under Developer Policy §I.1.1 ("Only request and process the data that is needed"): notes §4.1. This supersedes the "final" 4 + 2 above.
- ~~**Or, if the ADR picks App Remote:** `app-remote-control` in the phone-side SDK authorization only.~~ Not used (ADR 0001).

That is 7 scopes since 2026-12-17 (6 before; 4–6 before ADR 0001 chose the Web API mechanism, 2026-12-15) against the reviewed client's 17 (6–8 before 2026-12-14). The first real calls confirm it (notes open questions 8 and 9, now answered in the docs).

~~Still a choice for the ADR: whether the host's playback scopes are requested from everyone up front (simplest, matches host transfer) or only when someone first hosts (fewer scopes for non-hosts, but a second consent screen at the moment a host transfer happens mid-session). The up-front option fits D22 better.~~ **Decided 2026-12-15 (ADR 0001 §8):** up front, from everyone, so any participant can become host at any time (D22) with no consent screen during a takeover.

---

## 4. Spotify limit found in the client's code

`src/services/artist.ts` clamps `GET /artists/{id}/albums` to `limit` ≤ 10 and says February 2026 reduced it from 50. The reference page confirms **max 10, default 5** (S30), but the February 2026 changelog and migration guide do not mention a change for this endpoint, so the history is unconfirmed. Recorded in notes section 1.4.
