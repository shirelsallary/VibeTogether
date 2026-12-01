# Review of an open-source Spotify client: input for the Edge Functions ADR

**Status:** Research note. Input for the future ADR on how our Supabase Edge Functions call Spotify (HTTP client, token handling, OAuth). It is not itself a decision.
**Reviewed:** [francoborrelli/spotify-react-web-client](https://github.com/francoborrelli/spotify-react-web-client), MIT, React/TypeScript, commit `c48ed78` (2026-07-21). Files read: `src/axios.ts`, `src/utils/spotify/login.ts`, `src/utils/localstorage.ts`, `src/services/artist.ts`.
**Spotify facts checked:** 2026-12-01, against developer.spotify.com. They live in `docs/spotify-api-notes.md` (source IDs S11, S16, S22–S31 refer to that file).

We take **ideas only**. No code or UI is copied: the stack is different (browser React vs Deno Edge Functions + Flutter), and the client imitates Spotify's own UI, which Developer Policy §III.11 forbids for us (notes, section 4.1).

---

## 1. HTTP patterns worth keeping (`src/axios.ts`)

| Pattern | What the client does | What we should do in Edge Functions |
|---------|----------------------|-------------------------------------|
| Concurrency limit | A global semaphore: at most 3 requests in flight, the rest wait in a FIFO queue (lines 24–44). The slot is released before any retry, so retries don't deadlock the queue. | Same idea, but note the difference: an in-memory limit only holds **inside one function invocation**. Spotify counts the rate limit per app (rolling 30 s, S23) and the Dev Mode quota per developer account (notes 1.1), across all our users and invocations. So: a small per-invocation limit (e.g. 3–5) for fan-out, **and** avoid bursts by design (fetch each participant's data once when they join, not on every screen). |
| 429 + `Retry-After` | Reads `Retry-After` (seconds, S23), waits, retries **once** only; comment: retrying many times during a cooldown "prolongs the penalty window" (lines 120–132). | Keep: one retry, honour `Retry-After`. Two changes: (1) the client caps the wait at 10 s and floors it at 0.5 s. A server function should not sleep long (function time limits), so if `Retry-After` is longer than a few seconds, **fail fast** with a typed "rate limited, retry after N s" error and let the app or a job retry. (2) Check the body for `"reason": "QUOTA_EXCEEDED"` (notes 1.1): that is the Dev Mode quota, not the short rate limit, and retrying soon won't help. |
| 401 → refresh → retry | On 401, gets a new access token with the refresh token, updates the header, replays the request (lines 106–118). | Keep the idea, but **refresh proactively**: store `expires_at = now + expires_in` seconds and refresh when less than ~60 s remain. Treat 401 as a fallback that triggers one refresh and **one** retry. |
| Response cache | Caches catalog GETs (`/artists`, `/albums`, `/tracks`) for 24 h in IndexedDB; never caches `/me/*` or writes. | Only if we need it. Developer Terms T IV.3.2 allow caching metadata and cover art only as "strictly necessary" for performance, and T IV.3.1.i forbids building databases of Spotify Content (notes 4.3). A per-session cache that is deleted with the session fits; a shared long-lived catalog cache does not. |

### Bugs in that same file that our version must not repeat

- **The 401 path swallows the failure.** If the refresh fails, `.catch()` removes the tokens and returns nothing, so the caller gets a *successful* `undefined` response instead of an error (lines 114–117).
- **No retry guard on 401.** The 429 path counts retries, the 401 path does not. If the refreshed token still gets 401, the replay hits the same handler again and can loop.
- **No single-flight refresh.** Five requests that all get 401 at once start five refreshes. With rotating refresh tokens, parallel refreshes can invalidate each other. We need one refresh per user at a time (a lock or a shared in-flight promise, and in the database a compare-and-swap on the token row).

---

## 2. Mistakes our design must avoid

Each row: what the client does, why it is a problem, and the rule for VibeTogether.

| # | Mistake in the client | Why it matters | Our rule |
|---|-----------------------|----------------|----------|
| 1 | **Tokens in `localStorage`** (`login.ts` lines 114–120, 180–184). | Any script on the page (XSS, a bad dependency) can read them. A refresh token stays valid for 6 months (S11), so a leak is long-lived. | Tokens never reach the Flutter app. Edge Functions do the exchange and store tokens server-side in a table no client role can read (RLS denies all; only the service role used inside functions). Project rule and decision already made. |
| 2 | **`expires_in` treated as hours.** `expires_in * 60 * 60` is passed as a TTL in milliseconds (`login.ts` lines 117, 180). With `expires_in = 3600` that is 12,960,000 ms = 3.6 h, so the app keeps using a token for 2.6 h after it expired, and every call in that window fails with 401. | `expires_in` is in **seconds** (S24). | `expires_at = now + expires_in * 1000` ms (or store seconds). A unit test pins this. |
| 3 | **Rotated refresh token never saved.** After a refresh it checks `response.refreshToken` (camelCase), but Spotify returns `refresh_token` (snake_case, S11). The condition is always false, so a new refresh token is silently dropped. | If Spotify rotates the token, the old one stops working and the user is logged out with no clear reason. | Parse the response with typed field names matching the docs; if `refresh_token` is present, save it in the same write as the new access token; if absent, keep the old one (S11). Test both cases. |
| 4 | **No OAuth `state` parameter** (`login.ts` lines 70–77). | `state` protects against CSRF on the redirect: an attacker could make a victim's browser finish the attacker's login. Spotify calls it "Optional, but strongly recommended" (S24). | The function that starts login creates a random, single-use `state` bound to the signed-in app user, with a short expiry; the callback rejects missing, reused or mismatched values. This also tells the callback which app account to link the Spotify account to. |
| 5 | **Overly broad scopes:** 17 scopes, including library, follow, playback control and `ugc-image-upload` (`login.ts` lines 11–39). | Policy §I.1.1: request only the data the app needs (notes 4.1). More scopes means a scarier consent screen and more damage if a token leaks. | The minimal list in section 3. Any new scope needs a reason in the PR that adds it. |
| 6 | **No tests.** No test files in the repo, and the bugs above are exactly what a unit test would catch. | | Every function ships with tests (project rule). Minimum for the token code: unit conversion, rotation with and without a new refresh token, `invalid_grant` → disconnect state, 401 → one refresh → one retry, 429 → one retry or fail fast, state mismatch rejected. |

Also noted: on `invalid_grant` the docs say to discard the refresh token and start login again (S11). The client instead starts login whenever the refresh returns no access token, from inside an HTTP interceptor. For us, `invalid_grant` marks the Spotify connection as "needs reconnect" and the app shows a "Reconnect Spotify" prompt.

---

## 3. Proposed minimal OAuth scopes

What we call (decisions so far): top artists and top tracks for all three time ranges, recently played, create **one private** playlist on approve and add tracks, and live `GET /playlists/{id}` for history. Scopes per endpoint are verified in notes section 1.6.

| Scope | Needed for | Verdict |
|-------|-----------|---------|
| `user-top-read` | `GET /me/top/artists`, `GET /me/top/tracks` | **Request** |
| `user-read-recently-played` | `GET /me/player/recently-played` | **Request** |
| `playlist-modify-private` | `POST /me/playlists` with `public: false`, `POST /playlists/{id}/items` | **Request** (host's playlist is private) |
| `playlist-modify-public` | Public playlists only | Don't request. Note `public` defaults to `true` (S28), so we must always send `public: false`; otherwise we would be asking for a public playlist, which this scope covers. |
| `playlist-read-private` | Listed only for `GET /me/playlists` (S22) | Don't request. We read our own playlist by ID. **Test** that `GET /playlists/{id}` works on it without this scope (open question 6 in the notes). |
| `user-read-private`, `user-read-email` | `GET /me` per its reference, but the fields they unlock (`product`, `country`, `email`) were removed in February 2026 (S2) | Don't request by default. **Test** whether `GET /me` (to get the Spotify user ID) works without them. If it doesn't, add `user-read-private` only, with that reason recorded. |
| `app-remote-control`, `streaming`, player scopes | Playback | Not in the MVP (notes section 3). |

**Proposal: `user-top-read user-read-recently-played playlist-modify-private`**: three scopes, every participant grants the same set. Any participant can host, so asking everyone for `playlist-modify-private` at connect time is simplest. The alternative is to ask for it only when someone first hosts (incremental consent, a second Spotify consent screen). That is a choice for the ADR, not made here.

Two items must be tested with our own Development Mode app before the ADR is final: `GET /me` without `user-read-private`, and `GET /playlists/{id}` on a private owned playlist without `playlist-read-private`.

---

## 4. Spotify limit found in the client's code

`src/services/artist.ts` clamps `GET /artists/{id}/albums` to `limit` ≤ 10 and says February 2026 reduced it from 50. The reference page confirms **max 10, default 5** (S25), but the February 2026 changelog and migration guide do not mention a change for this endpoint, so the history is unconfirmed. Recorded in notes section 1.4.
