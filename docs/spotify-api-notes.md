# Spotify API Notes

**Status:** Reference document for every Spotify integration decision in VibeTogether.
**Last checked:** 2026-12-01 (every item below was read on this date unless stated otherwise).
**Rule:** If a decision depends on Spotify behaviour, check it against this file. If this file is silent or older than the decision, re-check the live docs first and update this file in the same PR.

Legend used in this file:

- **[Verified]** stated on the cited page as of 2026-12-01. The whole page was read; the tables here are paraphrases with short exact quotes, not verbatim copies. Check the source for full wording.
- **[Not stated]** we looked on the cited pages and the docs do not say. Do not design around an assumption here; verify first (usually by testing with our own app in the dashboard).
- **[Inference]** our reading of what a verified rule means for VibeTogether. Open for discussion.

## Sources

| ID | Page | Checked |
|----|------|---------|
| S1 | [February 2026 migration guide](https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide) | 2026-12-01 |
| S2 | [Changelog, February 2026](https://developer.spotify.com/documentation/web-api/references/changes/february-2026) | 2026-12-01 |
| S3 | [Changelog, March 2026](https://developer.spotify.com/documentation/web-api/references/changes/march-2026) | 2026-12-01 |
| S4 | [Changelog, July 2026](https://developer.spotify.com/documentation/web-api/references/changes/july-2026) | 2026-12-01 |
| S5 | [Web API overview](https://developer.spotify.com/documentation/web-api) | 2026-12-01 |
| S6 | [Concepts: Apps](https://developer.spotify.com/documentation/web-api/concepts/apps) | 2026-12-01 |
| S7 | [Concepts: Authorization](https://developer.spotify.com/documentation/web-api/concepts/authorization) | 2026-12-01 |
| S8 | [Concepts: Redirect URIs](https://developer.spotify.com/documentation/web-api/concepts/redirect_uri) | 2026-12-01 |
| S9 | [Concepts: Quota modes](https://developer.spotify.com/documentation/web-api/concepts/quota-modes) | 2026-12-01 |
| S10 | [Tutorial: Authorization Code with PKCE](https://developer.spotify.com/documentation/web-api/tutorials/code-pkce-flow) | 2026-12-01 |
| S11 | [Tutorial: Refreshing tokens](https://developer.spotify.com/documentation/web-api/tutorials/refreshing-tokens) | 2026-12-01 |
| S12 | [Android SDK overview](https://developer.spotify.com/documentation/android) | 2026-12-01 |
| S13 | [Android SDK: Getting started](https://developer.spotify.com/documentation/android/tutorials/getting-started) | 2026-12-01 |
| S14 | [Android SDK: Authorization](https://developer.spotify.com/documentation/android/tutorials/authorization) | 2026-12-01 |
| S15 | [spotify/android-sdk releases (GitHub)](https://github.com/spotify/android-sdk/releases) | 2026-12-01 |
| S16 | [Spotify Developer Policy](https://developer.spotify.com/policy) (effective 15 May 2025) | 2026-12-01 |
| S17 | [pub.dev: spotify_sdk](https://pub.dev/packages/spotify_sdk) | 2026-12-01 |
| S18 | [pub.dev: spotikit](https://pub.dev/packages/spotikit) | 2026-12-01 |
| S19 | [pub.dev: flutter_spotify_remote](https://pub.dev/packages/flutter_spotify_remote) | 2026-12-01 |
| S20 | [Spotify Developer Terms](https://developer.spotify.com/terms) (Version 10, effective 15 May 2025) | 2026-12-01 |
| S21 | [Design & Branding Guidelines](https://developer.spotify.com/documentation/design) | 2026-12-01 |
| S22 | [Concepts: Playlists](https://developer.spotify.com/documentation/web-api/concepts/playlists) | 2026-12-01 |
| S23 | Library reference: [Save to Library](https://developer.spotify.com/documentation/web-api/reference/save-library-items), [Remove from Library](https://developer.spotify.com/documentation/web-api/reference/remove-library-items), [Check Library Contains](https://developer.spotify.com/documentation/web-api/reference/check-library-contains) | 2026-12-01 |
| S24 | Playlist reference: [Create Playlist](https://developer.spotify.com/documentation/web-api/reference/create-playlist), [Change Playlist Details](https://developer.spotify.com/documentation/web-api/reference/change-playlist-details), [Add Items](https://developer.spotify.com/documentation/web-api/reference/add-items-to-playlist), [Update Items](https://developer.spotify.com/documentation/web-api/reference/reorder-or-replace-playlists-items), [Remove Items](https://developer.spotify.com/documentation/web-api/reference/remove-items-playlist) | 2026-12-01 |
| S25 | Player reference: [Start/Resume Playback](https://developer.spotify.com/documentation/web-api/reference/start-a-users-playback), [Add to Queue](https://developer.spotify.com/documentation/web-api/reference/add-to-queue), [Get Available Devices](https://developer.spotify.com/documentation/web-api/reference/get-a-users-available-devices), [Transfer Playback](https://developer.spotify.com/documentation/web-api/reference/transfer-a-users-playback), [Get Playback State](https://developer.spotify.com/documentation/web-api/reference/get-information-about-the-users-current-playback), [Skip to Next](https://developer.spotify.com/documentation/web-api/reference/skip-users-playback-to-next-track), [Seek](https://developer.spotify.com/documentation/web-api/reference/seek-to-position-in-currently-playing-track) | 2026-12-01 |
| S26 | [Concepts: Scopes](https://developer.spotify.com/documentation/web-api/concepts/scopes) | 2026-12-01 |
| S27 | [Android SDK reference](https://developer.spotify.com/documentation/android/reference) | 2026-12-01 |
| S28 | [Concepts: Rate limits](https://developer.spotify.com/documentation/web-api/concepts/rate-limits) | 2026-12-01 |
| S29 | [Tutorial: Authorization Code flow](https://developer.spotify.com/documentation/web-api/tutorials/code-flow) | 2026-12-01 |
| S30 | [Reference: Get Artist's Albums](https://developer.spotify.com/documentation/web-api/reference/get-an-artists-albums) | 2026-12-01 |
| S31 | [Reference: Get User's Top Items](https://developer.spotify.com/documentation/web-api/reference/get-users-top-artists-and-tracks) | 2026-12-01 |
| S32 | [Reference: Get Recently Played Tracks](https://developer.spotify.com/documentation/web-api/reference/get-recently-played) | 2026-12-01 |
| S33 | [Reference: Get Playlist](https://developer.spotify.com/documentation/web-api/reference/get-playlist) (scopes section not confirmed, see 1.8) | 2026-12-01 |
| S34 | [Reference: Get Current User's Profile](https://developer.spotify.com/documentation/web-api/reference/get-current-users-profile) | 2026-12-01 |

None of the Spotify pages show their own "last updated" date (only "© 2026 Spotify AB"), which is why the check date matters.

S28–S34 were added on 2026-12-01 for `docs/research/spotify-client-review.md`.

**Not read yet** (linked from the pages above, needed later): the Android application-fingerprints page, the App Remote Javadoc on spotify.github.io, and endpoint reference pages other than those in S23–S25.

---

## 1. Web API

### 1.1 Development Mode rules

| Rule | Detail | Source |
|------|--------|--------|
| Owner needs Premium | The app owner must have active Spotify Premium. If it lapses, the app stops working until they resubscribe. **[Verified]** | S1, S9 |
| 5 users per app | Up to 5 authenticated Spotify users, each added by hand to the allowlist (Dashboard > Settings > Users Management). Users not on the list may get through login but their API calls return **403**. **[Verified]** | S1, S9 |
| Apps per developer | Was 1 (Feb 2026), raised to **25** in July 2026. **[Verified]** | S1, S4, S6 |
| Quota per developer account | Development Mode quota is counted per developer account, shared by all its Client IDs, in endpoint "buckets". Exceeding it returns `429` with `"reason": "QUOTA_EXCEEDED"`. Groupings and numbers are not published and "subject to change". **[Verified]** | S4, S9 |
| Timeline | New apps restricted from 2026-02-11; existing apps migrated 2026-03-09. Older apps keep users/Client IDs they already had. **[Verified]** | S1 |
| Extended Quota Mode | Removes the user cap and allowlist. Since 2025-05-15 only organizations can apply: registered business, launched service, **at least 250k MAU**, key markets, commercial viability. Review up to 6 weeks. **[Verified]** | S9 |

**[Inference] for VibeTogether:** Extended Quota is out of reach for a student portfolio project. The app is permanently limited to 5 allowlisted people (you plus up to 4 friends), and your own Premium must stay active. Recruiters cannot log in with their own Spotify accounts, so a Demo Mode or video is required, as the handoff already suspected. Splitting into several Client IDs does not add quota, because quota is shared per developer account (S4).

### 1.2 Endpoints still available

Spotify publishes an explicit "Endpoints still available" list (S2). Treat **anything not on this list as unavailable** in Development Mode.

| Group | Endpoints | Relevance to us |
|-------|-----------|-----------------|
| Personalisation | `GET /me/top/{type}` (artists or tracks) | **Core.** Top artists and top tracks per participant. |
| Player | `GET /me/player/recently-played` | **Core.** Recently played per participant. |
| Player | `GET /me/player`, `GET /me/player/currently-playing`, `GET /me/player/devices`, `GET /me/player/queue`, `POST /me/player/queue`, `PUT /me/player/play`, `PUT /me/player/pause`, `POST /me/player/next`, `POST /me/player/previous`, `PUT /me/player/seek`, `PUT /me/player/repeat`, `PUT /me/player/shuffle`, `PUT /me/player/volume`, `PUT /me/player` (transfer) **Core for MVP live playback** if the ADR picks the Web API mechanism (see 1.7). |
| Library | `POST /me/playlists` (create), `PUT /playlists/{id}` (details), `GET /me/playlists`, `GET /me/tracks`, `GET /me/albums`, `GET /me/following`, `GET /me/episodes`, `GET /me/shows`, `GET /me/audiobooks`, `PUT /me/library`, `DELETE /me/library` **Core:** create the session playlist; save / remove playlists in a user's library (see 1.6). |
| Playlist | `GET /playlists/{id}`, `GET /playlists/{id}/images`, `PUT /playlists/{id}/images` | Read back / customise the session playlist. |
| Playlist items (new paths, listed as added in S2) | `POST /playlists/{id}/items`, `GET /playlists/{id}/items`, `PUT /playlists/{id}/items`, `DELETE /playlists/{id}/items`, `GET /me/library/contains` | **Core:** add tracks to the session playlist. |
| Metadata | `GET /artists/{id}`, `GET /artists/{id}/albums`, `GET /albums/{id}`, `GET /albums/{id}/tracks`, `GET /tracks/{id}`, `GET /search`, plus single-item shows/episodes/audiobooks/chapters Not used for the shared list's images: those come only from top artists, with no extra calls (requirements FR-ART-01). We do **not** use search or artist albums as track sources (see 1.3). |
| User | `GET /me` | Identify the logged-in Spotify user. |

All verified in S2 on 2026-12-01.

### 1.3 Endpoints removed

**Removed in February 2026 (S1, S2) [Verified]:**

- Batch metadata: `GET /tracks`, `GET /albums`, `GET /artists`, `GET /episodes`, `GET /shows`, `GET /audiobooks`, `GET /chapters`. Replacement: one call per item (`GET /tracks/{id}` and so on).
- `GET /artists/{id}/top-tracks`: no replacement.
- `GET /browse/new-releases`, `GET /browse/categories`, `GET /browse/categories/{id}`: no replacement.
- `GET /users/{id}` (use `GET /me`), `GET /users/{id}/playlists` (use `GET /me/playlists`), `POST /users/{user_id}/playlists` (replaced by `POST /me/playlists`), `GET /markets`.
- Per-type library and follow endpoints (`PUT/DELETE /me/tracks`, `/me/albums`, `/me/following`, `/playlists/{id}/followers`, the `.../contains` checks, etc.). Replaced by `PUT/DELETE /me/library` and `GET /me/library/contains`, which take **Spotify URIs** (`spotify:track:...`) instead of IDs.
- `POST/GET/PUT/DELETE /playlists/{id}/tracks`, renamed to `/playlists/{id}/items`. On `DELETE`, the body parameter `tracks` is renamed `items`. `GET .../items` works only for playlists the user owns or collaborates on.

**Not on the "still available" list (S2), so unavailable [Inference from S2]:** recommendations, audio features / audio analysis, related artists, genre seeds. The pages read today do not describe when these were removed, only that they are absent from the list. The handoff's assumption that we cannot design around them holds.

**[Inference] for VibeTogether:** We cannot ask Spotify for "more songs like this", for an artist's top tracks, or for audio mood features. **Decided (decisions update, 2026-12-01):** tracks come **only** from the participants' own top tracks (all three time ranges) and recently played tracks. We do not use artist albums or search as track sources.

### 1.4 Field and parameter changes

| Object / endpoint | Change | Source |
|-------------------|--------|--------|
| Search `GET /search` | `limit` max 50 → **10**; default 20 → **5**. Paginate with `offset` for more. | S1, S2 |
| Artist albums `GET /artists/{id}/albums` | `limit` **max 10, default 5** on the reference page. **[Verified]** The page is inconsistent on the minimum ("Minimum: 1" and "Range: `0` - `10`"). An open-source client says this was cut from 50 to 10 in February 2026 and that a higher value returns `400 "Invalid limit"`; that history is **[Not stated]** in S1 or S2, which list only Search as having a new limit. Not a track source for us (1.3), but relevant if we ever read it. | S30 |
| Top items `GET /me/top/{type}` | `limit` max 50, default 20; `time_range` = `short_term`, `medium_term` (default), `long_term`. **[Verified]** | S31 |
| Recently played `GET /me/player/recently-played` | `limit` max 50, default 20; cursors `after` / `before` (Unix ms), mutually exclusive. **[Verified]** | S32 |
| Track | Removed `available_markets`, `linked_from`, `popularity`. `external_ids` (ISRC) was removed in February, then **reverted** in March: still available. | S1, S2, S3 |
| Album | Removed `album_group`, `available_markets`, `label`, `popularity`. `external_ids` reverted (still available). | S1, S2, S3 |
| Artist | Removed `followers`, `popularity`. | S1, S2 |
| User (`GET /me`) | Removed `country`, `email`, `explicit_content`, `followers`, `product`. | S1, S2 |
| Playlist | `tracks` → `items`, `tracks.tracks` → `items.items`, `tracks.tracks.track` → `items.items.item`. `items` is absent for playlists the user neither owns nor collaborates on. | S1, S2 |
| Show / Audiobook / Chapter | Removed `available_markets`; show and audiobook also lose `publisher`. | S1, S2 |

**[Inference] for VibeTogether:**

- No `popularity` and no `followers`, so the artist weighting must use **our own signals** (how many participants have the artist, rank in their top lists, recency), not Spotify's popularity.
- `product` is gone from `GET /me`, so the app **cannot check via the Web API whether a participant has Premium**. Any feature that needs Premium must handle the failure when it happens.
- `email` is gone from `GET /me`. If we ever want an app account separate from Spotify, Spotify will not give us the email. Relevant to the open sign-in question.
- **Updated 2026-12-06 (Get Artist reference, checked by the project owner):** the Artist object still has `images`; `genres`, `followers` and `popularity` are deprecated. Track objects carry simplified artists **without** images, so real artist images are available only for artists returned by `GET /me/top/artists`; others get generated covers (requirements FR-ART-01).

### 1.5 OAuth requirements

| Topic | Detail | Source |
|-------|--------|--------|
| Supported flows | Authorization Code, Authorization Code with PKCE, Client Credentials. Implicit grant is not listed. **[Verified]** | S7 |
| Which flow | Authorization Code (with secret) for long-running servers that can keep the secret; PKCE where a secret can't be stored (mobile, SPA). Client Credentials has no user, so no `/me` data. **[Verified]** | S7 |
| PKCE details | `GET https://accounts.spotify.com/authorize` with `response_type=code`, `code_challenge_method=S256`, `code_challenge`, `state` (recommended), `scope`. Exchange at `POST https://accounts.spotify.com/api/token` with `code_verifier` (43–128 chars) and no secret. **[Verified]** | S10 |
| Token lifetime | Access token 1 hour. Refresh token valid **6 months from the user's authorization**, not extended by refreshing; then the user must log in again. A refresh may or may not return a new refresh token (store it if returned). Revoked/expired returns `invalid_grant`. **[Verified]** | S11 |
| Redirect URIs | Must match the registered URI exactly. HTTPS required, except loopback IP literals (`http://127.0.0.1:PORT`, `http://[::1]:PORT`). **`localhost` is not allowed.** Enforced for new apps since 2025-04-09. **[Verified]** | S8 |
| Custom URI schemes (e.g. `vibetogether://callback`) | **[Not stated]** on the Web API redirect page. **No longer blocking:** D2 is final (Authorization Code flow, Spotify redirects to an HTTPS Edge Function URL). Only relevant again if App Remote's own authorization needs a redirect URI on the phone. | S6, S8, S14 |
| Authorization Code flow (server) | `state` is "Optional, but strongly recommended" against CSRF; on mismatch the app "should reject the request and stop the authentication flow." Token exchange: `POST /api/token` with `Authorization: Basic <base64 client_id:client_secret>`, form-encoded `grant_type=authorization_code`, `code`, `redirect_uri`. `expires_in` is in **seconds**. **[Verified]** | S29 |
| Refresh request | `POST /api/token`, `grant_type=refresh_token`, `refresh_token`; Basic header for Authorization Code apps, `client_id` in the body only for PKCE. Response fields are snake_case (`access_token`, `expires_in`, `refresh_token`, `scope`). If `refresh_token` is absent, keep the old one. **[Verified]** | S11 |
| Rate limits | Counted per app over a **rolling 30-second window**; exceeding it returns `429`, normally with `Retry-After` **in seconds**. Lower in Development Mode (no numbers given). Dev Mode quota is a separate mechanism (see 1.1). Suggested strategies: back off for `Retry-After`, store playlist `snapshot_id` to skip refetches, lazy loading. (The page still recommends batch endpoints such as Get Multiple Albums, which S2 lists as removed.) **[Verified]** | S28 |
| Android registration | Dashboard needs the Android package name and app fingerprint (SHA). **[Verified]**, details on a page not yet read. | S6, S13 |

**Decided (D2, final):** Authorization Code flow with the token exchange in a Supabase Edge Function (secret in function secrets, never in the app), redirecting to an HTTPS Edge Function URL. Also, the 6-month refresh limit means stored tokens expire on their own, which is good for privacy.

### 1.6 Playlists and library: what the lifecycle needs

Checked 2026-12-01 against S22, S23, S24. None of these pages mention Development Mode, and all are on the "still available" list (S2), so they should work in Development Mode. Final proof is a test with our own app.

| Need | Answer | Source |
|------|--------|--------|
| Create the playlist **private** at playback start | `POST /me/playlists` with `public: false`. Default is **public**, so we must send `false`. Private needs scope `playlist-modify-private`. Fields: `name` (required), `public`, `collaborative`, `description`. **[Verified]** | S24 |
| Rename, make public, set description at session end | `PUT /playlists/{id}` with `name`, `public`, `description`. "The user must, of course, own the playlist." Scopes `playlist-modify-public` / `playlist-modify-private`. **[Verified]** | S24 |
| Replace only unplayed tracks (recalculation) | `DELETE /playlists/{id}/items` (up to 100 per call, body `items: [{uri}]`, optional `snapshot_id`) then `POST /playlists/{id}/items` (up to 100, optional zero-based `position`). `PUT .../items` with `uris` **overwrites the whole playlist** (max 100), so it is not the tool for a partial rebuild. **[Verified]** | S24 |
| **Remove the playlist from the host's library** (toggle off) | **Supported.** `DELETE /me/library` accepts `spotify:playlist:{id}` URIs (max 40). Spotify has no true delete: "Even if you are the playlist's owner and you choose to manually remove it from your own list of playlists, you are simply unfollowing it." Scopes listed for the endpoint: `user-library-modify`, `user-follow-modify`, `playlist-modify-public`. **[Verified]**, Development Mode behaviour **[Not stated]**. | S22, S23 |
| **"Save to my Spotify"** (a participant saves the host's playlist) | **Supported.** `PUT /me/library` accepts `spotify:playlist:{id}` (max 40), with the same three scopes. The playlist must be public by then (it is, once saved at session end). **[Verified]**, Development Mode behaviour **[Not stated]**. | S23 |
| Check whether a user already saved it | `GET /me/library/contains` accepts playlist URIs (scopes `user-library-read`, `user-follow-read`, `playlist-read-private`). **[Verified]** | S23 |
| Transfer playlist ownership | **No endpoint.** **[Verified by absence]** in S22–S24. | S22, S24 |
| Add collaborators | Not possible: S22 says adding/removing collaborators "is currently not possible through the WebAPI." **[Verified]** | S22 |
| Collaborators editing via the API | **[Not stated]**: S22 says that on a collaborative playlist "anyone with the link can add to or remove a track from it", and the item endpoints do not say "owner only". The claim that collaborators get 403 is **not** in the docs. It does not change the host-transfer design, because we cannot add collaborators via the API anyway. | S22, S24 |
| Playlist limit | "Each user is generally limited to a maximum of 11000 playlists." | S24 |

**[Inference]:** Every scope the lifecycle needs must be requested at the first Spotify connection, or the user must reconnect later: `playlist-modify-private`, `playlist-modify-public`, `user-library-modify`, `user-follow-modify`, `user-library-read` (plus the read and playback scopes in 1.7).

### 1.7 Live playback: what each mechanism needs

The mechanism is a decision for the architecture ADR. Facts checked 2026-12-01.

**Option A: Web API Player endpoints (server or app calls Spotify Connect)** (S25, S26)

| Topic | Detail |
|-------|--------|
| Premium | Start/Resume, Add to Queue, Skip to Next, Seek and Transfer each say: "This API only works for users who have Spotify Premium." Get Playback State and Get Available Devices do not. **[Verified]** |
| Error for non-Premium | **[Not stated]**: the pages list only 204/401/403/429 and do not name a reason like `PREMIUM_REQUIRED`. The decision to detect Premium "at the first playback command" must be tested to learn the actual response. |
| Scopes | `user-modify-playback-state` (play, queue, skip, seek, transfer); `user-read-playback-state` (state, devices); `user-read-currently-playing`. **[Verified]** |
| Device | Commands target the user's **currently active device** unless a `device_id` is given. Transfer needs exactly one `device_id`. Device IDs are "not guaranteed" to be persistent, so fetch them fresh. The host's Spotify app must be open on some device. **[Verified]** |
| Playing the playlist | `PUT /me/player/play` with `context_uri` = the playlist and `offset.position` (zero-based) to start at a given track. Add to Queue accepts only track/episode URIs. **[Verified]** |
| Ordering | "The order of execution is not guaranteed when you use this API with other Player API endpoints." **[Verified]** |
| Stability | Not marked beta. Can run from an Edge Function, so it fits "tokens server-side". |
| State after the playlist ends | **[Unverified, user reports only]** Without Autoplay, Spotify jumps back to the playlist's first track and stops; with Autoplay it plays tracks outside the playlist. The reference doesn't document `GET /me/player` in these cases, or after a long pause. Requirements SR-PLAY-03 and FR-EXT-01 rely on this; to test (definition §14 item 14). |

**Option B: Android SDK App Remote on the host's phone** (S12, S13, S27)

| Topic | Detail |
|-------|--------|
| Status | **Beta** ("Android SDK Reference Beta"). **[Verified]** |
| Requirements | Spotify app installed and logged in on the host's phone; scope `app-remote-control` ("currently available to Spotify iOS and Android SDKs"); package name + fingerprint in the dashboard. **[Verified]** |
| Premium | **[Not stated]** on the Android pages, and free-user behaviour is not described. |
| API | `playerApi.play("spotify:playlist:...")` and `subscribeToPlayerState()` are shown. Queue, skip, skip-to-index are **not named** on the developer.spotify.com pages (only in the GitHub release notes, S15); the Javadoc was not read. |
| Flutter | Needs a community package or our own platform channel (section 2.3), which is a new dependency. |
| Tokens | Its own authorization on the phone, separate from our server-side Web API tokens (D2 unchanged). |

**Untested behaviour that matters for either option:** what the Spotify client does when the playlist it is playing is edited mid-playback (our recalculation does that). No page describes it. Test it early.

### 1.8 Scopes per endpoint we plan to use

Consolidated from the reference pages and the Scopes page (S26), checked 2026-12-01. The proposed minimal list, with reasoning, is in `docs/research/spotify-client-review.md` section 3.

| Endpoint | Scope(s) listed | Source |
|----------|-----------------|--------|
| `GET /me/top/{type}` | `user-top-read` **[Verified]** | S26, S31 |
| `GET /me/player/recently-played` | `user-read-recently-played` **[Verified]** | S26, S32 |
| `POST /me/playlists`, `POST`/`DELETE /playlists/{id}/items` | `playlist-modify-public`, `playlist-modify-private`; private creation needs `playlist-modify-private` **[Verified]** | S24 |
| `PUT /playlists/{id}` (make public at end) | `playlist-modify-public`, `playlist-modify-private`. The page does not say which one a private → public change needs. **[Verified list; mapping Not stated]** | S24 |
| `PUT /me/library`, `DELETE /me/library` | `user-library-modify`, `user-follow-modify`, `playlist-modify-public`. Neither page says whether all are required or which applies to playlist URIs, and S26 does not map these unified endpoints to any scope. **[Verified list; mapping Not stated]** | S23, S26 |
| `GET /me/library/contains` | `user-library-read`, `user-follow-read`, `playlist-read-private` **[Verified]** | S23 |
| Player: play, queue, skip, seek, transfer | `user-modify-playback-state` **[Verified]** | S25, S26 |
| `GET /me/player` (state: item, `progress_ms`, device), `GET /me/player/devices` | `user-read-playback-state` **[Verified]** | S25, S26 |
| `GET /me/player/currently-playing`, `GET /me/player/queue` | `user-read-currently-playing` **[Verified]** | S26 |
| App Remote (Android SDK) | `app-remote-control`, "currently available to Spotify iOS and Android SDKs" **[Verified]** | S13, S26 |
| `GET /playlists/{id}` | **[Not stated]**: the scopes section could not be confirmed. S26 lists `playlist-read-private` only for the *list* endpoints. Test on a private playlist the user owns. | S26, S33 |
| `GET /me` | Reference lists `user-read-private` and `user-read-email`, which grant `product`/`country` and `email`, all removed from the response in February 2026 (S2). Whether `GET /me` works with neither is **[Not stated]**; test. | S2, S26, S34 |

The Scopes page does not itself say "request only what you need"; that rule is Developer Policy §I.1.1 (S16, see 4.1). A few endpoint links on S26 point to the wrong reference page (e.g. Add to Queue links to Seek), so the reference pages win where they differ.

---

## 2. Android SDK

### 2.1 What it is

| Item | Detail | Source |
|------|--------|--------|
| Status | **Beta.** "The content and functionality is likely to change significantly without warning." **[Verified]** | S12, S13, S14 |
| Parts | **Authorization library** (gets a token or code for Web API use) and **App Remote library** (controls playback in the installed Spotify app). **[Verified]** | S12 |
| App Remote can | Read metadata of the current track and context, basic playback commands (play, pause, etc.), start playback of a URI (e.g. a playlist), subscribe to `PlayerState`. Release notes also mention skip-to-index, crossfade state, and volume via `ConnectApi`. Spotify app handles audio, caching, audio focus, lock screen. **[Verified]** | S12, S13, S15 |
| Latest version | App Remote **v0.8.0**, Auth **v2.1.0** (GitHub, marked "Latest", released "04 Jul"; year not shown on the page). **[Verified, year unclear]** | S15 |

### 2.2 Requirements

| Requirement | Detail | Source |
|-------------|--------|--------|
| Spotify app installed | "App Remote SDK requires the Spotify app to be installed on the device," logged in. **[Verified]** | S13 |
| Auth without the app | The auth library falls back to a WebView login at accounts.spotify.com if Spotify is not installed. **[Verified]** | S14 |
| Dashboard | Client ID, redirect URI, select "Android", add package name and app fingerprint. **[Verified]** | S13 |
| Scope | App Remote requests `app-remote-control`. **[Verified]** | S13 |
| Premium for the user | **[Not stated]** on the Android pages (S12, S13, S27). The Policy says streaming of music recordings is only for Premium subscribers (S16 §IV.1), the Web API Player endpoints require Premium (S25), and the community package README says free accounts cannot play single-track URIs (S19). Decided: only the host needs Premium. | S13, S16, S19, S25, S27 |
| Min Android version | Overview says min SDK 14 (S12). Community packages require API 21+. **[Verified]** | S12, S18, S19 |
| Development Mode | The host is a Spotify user of our app, so they count toward the 5-user limit. **[Inference]** | S9 |

### 2.3 Using it from Flutter

There is **no official Spotify Flutter SDK**. All options are community packages (checked 2026-12-01):

| Package | Version / activity | Platforms | Supports | Limitations | Source |
|---------|-------------------|-----------|----------|-------------|--------|
| [`spotify_sdk`](https://pub.dev/packages/spotify_sdk) | 4.3.4, 2026-10-23; 162 likes; verified publisher | Android, iOS, web | Connect, `getAccessToken`, play/pause/resume, **queue**, skip, seek, shuffle/repeat, player state & context streams, images, `isSpotifyInstalled` | "Same features and limitations" as native SDKs. iOS token reuse buggy. No volume API. Native SDK versions not stated. | S17 |
| [`spotikit`](https://pub.dev/packages/spotikit) | 2.0.3, ~9 months old; 1 like | Android only | Connect, play URI, pause/resume, skip, seek, playback state stream | No queue, shuffle, repeat or volume (roadmap). Requires Spotify installed. | S18 |
| [`flutter_spotify_remote`](https://pub.dev/packages/flutter_spotify_remote) | 0.0.5, ~49 days old; unverified uploader; 3 likes | Android, iOS | Auth with backend token swap, play, pause, skip, seek, shuffle/repeat, volume (via Web API), event stream | AAR added manually. No queue. Free accounts cannot play single tracks. Very new. | S19 |

Other options (no source needed, standard Flutter): write our own thin **platform channel** around the official Android AAR, or skip the SDK and control playback through the **Web API Player endpoints** from the server.

**[Inference]:** Adding any of these is a new dependency, which needs your approval. `spotify_sdk` is the only one with meaningful adoption.

---

## 3. Web API vs Android SDK

| | Web API | Android SDK (App Remote) |
|---|---------|--------------------------|
| What it is | HTTPS REST API, called from anywhere with a token | Library inside our app that talks to the Spotify app on the same phone |
| Data | Top artists/tracks, recently played, search, metadata, playlists, remote player control | Only the current playback (what's playing now, player state) |
| Needs Spotify app on device | No | Yes |
| Can run on our server | Yes (Edge Functions) | No, phone only |
| Playback control | Yes, on any of the user's active devices (Spotify Connect) | Yes, on this phone's Spotify app only |
| Stability | Stable, but Dev Mode limits | Beta |

**Which parts of VibeTogether need which:**

| Feature | Needs | Why |
|---------|-------|-----|
| Each participant logs in with Spotify | Web API OAuth (Auth Code via Edge Function, or PKCE) | Tokens must reach the server. |
| Fetch top artists, top tracks, recently played | **Web API** | Only available there. Server-side, per participant. |
| Build the shared artist list | Our backend | Spotify has no such feature. |
| Artist names/images for selection | **Web API**, from data already fetched: names from track objects, images only from `GET /me/top/artists` | *(2026-12-07)* No extra `GET /artists/{id}` calls; artists not in anyone's top artists get generated covers (requirements FR-ART-01). |
| Create, edit, save and remove the session playlist | **Web API** (1.6) | Server-side with the host's token. |
| "Save to my Spotify" for participants | **Web API** (`PUT /me/library`) | Server-side with the participant's token. |
| **MVP live playback on the host's phone** | Web API Player endpoints **or** App Remote (1.7) | Architecture ADR. Web API: not beta, server-side, but async ordering. App Remote: local and in sync, but beta and a community Flutter package. |
| Show "now playing" to all participants | App Remote on host, or Web API `GET /me/player` | Either; synced through Supabase Realtime. *(2026-12-06: MVP shows it on the host's screen only; all participants is a future idea.)* |

**[Inference]:** Live playback is now in the MVP (D1 revised). Everything except playback is Web API only. Whether the Android SDK enters the MVP depends on the playback ADR.

---

## 4. Developer Policy, Terms and Branding rules relevant to us

Sources: [Spotify Developer Policy](https://developer.spotify.com/policy), effective 15 May 2025 (S16, "§"), and [Spotify Developer Terms](https://developer.spotify.com/terms), Version 10, effective 15 May 2025 (S20, "T"), both checked 2026-12-01. The Policy delegates data handling to the Terms, so section 4.3 is the stricter, more detailed source.

### 4.1 Storing and handling data

| Rule | What it says | Meaning for us |
|------|--------------|----------------|
| §I.1.1 Transparency | Privacy policy describing how user data is accessed, used, processed and disclosed. Only request and process data needed for the app. No emails without consent. | We need a privacy policy, even for a portfolio app. Request the minimum scopes. The privacy policy and the join notice must say that session members see which artists a participant voted for and which tracks come from their music ("Track sources", D11). |
| §I.1.2 User control | Data may be stored "as long as is necessary." Users must have an easy way to disconnect at any time. On disconnect, **delete their personal data** and stop processing. | A "Disconnect Spotify" action that deletes tokens and the user's listening data. Fits the plan to delete session data when a session ends. |
| §I.1.4 Security | Industry-standard security, including at third parties we use (Supabase). | RLS, server-side tokens, as already planned. |
| §III.9 No transfer | No transferring data to another service, except users moving their own data. | Do not export listening data anywhere else. |
| §III.13 No analysis | Do not analyse Spotify Content "for any purpose," including "creating new or derived listenership metrics," user metrics, or "building profiles of users." | **Risk to discuss.** Weighting artists from several people's listening could be read as a derived metric. **[Inference]:** keep computation per session, ephemeral, used only to build that session's playlist, never stored as long-term taste profiles or shown as stats. **Decided (stage 2, 2026-12-02):** see "Internal ranking score" below this table. |
| §III.14 No ML/AI | No training or ingesting Spotify Content into ML/AI models. | The language detection must be rule-based (e.g. Unicode script), not an ML model fed Spotify data. Sending artist names to an LLM is a grey area; avoid. |
| §III.10 Personal use | Not for business use or public playback (bars, stores). | A private group of friends is fine. |
| §III.4 Webcasting | No non-interactive webcasting (one source to many simultaneous listeners). | Playing on the host's phone in the room is normal use. Streaming audio to each participant's phone would not be. |
| §III.11 Core experience | Must not mimic or replace a core Spotify experience; must add independent value. | Our value is the group taste blend. Spotify's own "Blend" / Jam exist, so the portfolio story should stress what's different. |
| §III.8 Children | No products aimed at children. | Fine. |

**Internal ranking score (decided in stage 2, 2026-12-02).** To choose and order tracks within an artist, the build combines each track's ranks across all participants and all three time ranges into one score. The artist weight is designed so the same score, aggregated per artist, can be added as an "intensity" component; its factor is a named constant that starts at **0 (off)** and is only turned on after the simulation harness shows results. Both the track score and any artist intensity component are bound by five limits:

1. Computed in memory during a build only, then discarded.
2. Never stored in the database.
3. Never shown to anyone (including in "Track sources").
4. Never exported or sent anywhere.
5. Used only to select and order tracks within the current session.

**Conscious risk decision (2026-12-02). [Inference], not legal advice.** Under a strict reading of §III.13's "for any purpose", any playlist built from listening data involves some analysis, including counting overlap and choosing top tracks, so no design option is risk-free. We accept that risk on these grounds: the app uses Spotify data only to operate its core feature (T III.1.ii, "for the sole purpose of operating the SDA"), it creates no data product (nothing is kept, shown as statistics, profiled or shared), and the five limits above contain the risk. Any change to the limits needs a new decision.

The Policy itself gives no retention periods or cache limits; those are in the Terms (section 4.3).

### 4.2 Display and branding

| Rule | What it says |
|------|--------------|
| §II.4.1 Attribution | Spotify content shown must be clearly attributed with the Spotify Marks per the Branding Guidelines. |
| §II.4.2 Link back | Metadata and cover art must link back to the item on Spotify. |
| §II.4.3 Not standalone | Metadata/cover art must not be offered as a standalone product. |
| §II.5 Streaming display | When playing, show the relevant cover art and metadata. |
| §II.1 Endorsement | Do not imply Spotify or any artist endorses the app. |
| §II.3 Misleading use | Do not confuse anyone about which artist, creator or user is associated with Spotify Content. (Relevant to Demo Mode personas and to manual language corrections: we must never show content under the wrong artist.) |
| §VI.2 Naming | App name must not start with "Spot" or be confusable with Spotify. "VibeTogether" is fine. |
| §IV.2 Commercial | A streaming app may not be commercial (no selling, ads, in-app payments). Fine for a portfolio project. |

### 4.3 Developer Terms (data, storage, licence)

Source: [Spotify Developer Terms](https://developer.spotify.com/terms), Version 10, effective 15 May 2025 (S20), checked 2026-12-01. All rows **[Verified]**: the full Terms, including Section IX.4 to the end and Appendix A, were read on 2026-12-01. Rows are paraphrases with short exact quotes, not a verbatim copy.

| Section | What it says | Meaning for us |
|---------|--------------|----------------|
| T III.1.i | The licence covers SDAs that follow the Branding Guidelines, "for private personal use," on Approved Devices, under the Developer Policy. | A friends-only portfolio app fits. Anything public or commercial would not. |
| T III.1.ii | Spotify Content may be used only "for the sole purpose of operating the SDA." | No reuse of data for anything else (e.g. analytics for the portfolio). |
| T IV.2.1.i | No training or feeding ML/AI models with Spotify Content. | Same as Policy §III.14: rule-based language detection only. |
| T IV.2.1.ii | No modifying or derivative works of Spotify Content. "You may adjust the size of metadata or cover art as necessary." | Cover art may only be **resized**. No crops, blurs, overlays. (The coordinator's note cited this as IV.2.2.ii; on the page it is IV.2.1.ii. IV.2.2 is "Unauthorized access".) |
| T IV.2.5 | No transfer of Spotify Content or derived data, "including aggregate, anonymous or derivative data," to ad networks or data brokers, even with consent. Hosting providers as processors are allowed. | Supabase as our host is fine. No analytics/ads SDKs that receive listening data. |
| T IV.3.1.i | Do not "store, aggregate or create compilations or databases of Spotify Content, other than as strictly necessary to operate your SDA." Keep data current, delete older data. "Do not store Spotify Content indefinitely." | **Key constraint for the data model.** Store only what a live session needs and delete it when the session ends. No permanent artist catalogue. Per-artist language corrections need a retention rule we must justify (to discuss in the data-model ADR). |
| T IV.3.1.ii | Spotify Personal Data is stored and deleted per Section V. | |
| T IV.3.2 | Caching only as "strictly necessary to enhance the performance" of the SDA, and only for (i) metadata and cover art or (ii) Premium-only Conditional Downloads. | Only temporary caching of metadata and cover art. Audio is never cached. |
| T V.8 | A working, easily accessible way to disconnect Spotify at any time; on disconnect, "delete and no longer request or process any of that user's Spotify Personal Data." | A "Disconnect Spotify" feature is mandatory, not optional. |
| T V.10 | Industry-standard security before using the Platform. | |
| T V.12 | "You must display a privacy policy to end users before they install or signup to your SDA." It must cover data collected, use, sharing, contact, and cookies. | The privacy policy must be shown **before sign-up**, so it is an MVP screen/link, not a later add-on. |
| T IX.7 | No suggestion of partnership or endorsement by Spotify without written approval. | |
| T IX.8.5 | Spotify may suspend access for permissions unused for a "90-day period." | If the demo app sits idle for 3 months, the real Spotify integration may stop working. Plan to log in now and then. |
| T IX.8.7 | On termination, stop using the Platform and "delete all Spotify Content (including Spotify Personal Data)," including on servers. | |
| T IX.4–IX.6, IX.9–IX.11, X | Export law, no assignment, affiliates as third-party beneficiaries, severability, California/Swedish law, no waiver, individual arbitration with class-action waiver. | Legal boilerplate; no design impact. |

**Appendix A (Data Protection Appendix)** applies to anyone who processes Spotify Personal Data. Read in full on 2026-12-01; key lines below (paraphrased, quotes exact). The source text has two apparent typos ("Spotify Party" in A.4, "Personnel Data" in A.8), reproduced here as their evident meaning.

| Section | What it says |
|---------|--------------|
| A.2 | We are an **independent controller** and must meet GDPR-level obligations wherever we are. |
| A.3 | Transfers outside the EEA/UK must be lawful (EU SCCs). Retention is "As set out in your privacy policy." |
| A.4 | Process "only as is strictly necessary for the provision of your SDA." Notify Spotify immediately of a breach or suspected breach. |
| A.5 | (a) Tell users what data is accessed and why. (b) Easy disconnect. (c) On disconnect or Spotify's request, stop access and "delete the applicable Spotify Personal Data in your possession or control within five (5) days." |
| A.6 | Appropriate technical, administrative and organisational security measures. |
| A.8 | No processing outside the Developer Agreement, and no making Personal Data available "for any valuable consideration (monetary or otherwise)." |
| A.9 | Notify security@spotify.com "without undue delay (and in any event within twenty-four (24) hours)" of suspected loss or unauthorised access. |

**[Inference] for VibeTogether:**

- **Deletion within 5 days of disconnect** is a hard requirement. Simplest compliant design: delete immediately and synchronously on disconnect (tokens, listening data, session rows), with a scheduled cleanup job as a safety net.
- Session data should be deleted when the session ends, which satisfies "no indefinite storage" and "strictly necessary."
- Our privacy policy must state retention periods, because A.3 points to it.
- **Demo Mode (decided, D18 in `docs/project-definition.md`):** the demo uses real artist names and track titles **typed by hand** (from the author's knowledge or Wikipedia), never fetched from the Spotify API or copied from the Spotify app, with no Spotify IDs, audio or lyrics, and **generated covers** drawn in-app. Our reading (not legal advice): hand-typed public facts are not "Spotify Content", so T IV.3.1.i (no stored compilations) and the attribution and link-back rules (§II.4, section 4.4) do not apply to demo screens. Because demo screens carry no Spotify content, they also carry no Spotify branding. What still applies: no implied endorsement by artists (Policy §II.1) and no confusion about which artist is associated with content (§II.3), so demo data is clearly labelled as demo data. If the demo ever shows real Spotify cover art or data pulled from the API, all of section 4.3 and 4.4 applies again.

### 4.4 Branding Guidelines

Source: [Design & Branding Guidelines](https://developer.spotify.com/documentation/design) (S21), checked 2026-12-01. No date on the page. All rows **[Verified]**: the whole page was read; rows are paraphrases with short exact quotes.

| Topic | Rule |
|-------|------|
| Attribution | Any Spotify metadata (artist, album, track names, artwork, playback) "must always be accompanied by the Spotify brand," using the logo, in browsing and playing views. |
| Logo | Use the full logo (icon + wordmark); icon alone only when space is short or the brand is established. Green logo only on black or white; otherwise monochrome (black on light, white on dark). Clear space = half the icon's height. Minimum 70px (logo) / 21px (icon). Never rotate, stretch, recolour, or use in a sentence. Official logo files are downloadable from the page. |
| Cover art | Only Spotify-provided artwork, in original form: no cropping, animation, distortion, blur, overlays, text or controls on top. Corner radius 4px (small/medium screens) or 8px (large). Omitting artwork is OK when space is short. |
| Linking back | Metadata and playback must link to Spotify, opening the Spotify app when installed. Button text: "OPEN SPOTIFY", "PLAY ON SPOTIFY" or "LISTEN ON SPOTIFY"; "GET SPOTIFY FREE" if not installed. |
| Metadata | Show names as Spotify provides them, legible and unaltered. Truncation allowed if users can see the full text. Design for 25 chars (playlist/album), 18 (artist), 23 (track). Show explicit badges using the `explicit` field (required in South Korea). |
| App name and logo | Name must not include or sound like "Spotify"; "for Spotify" is acceptable without implying endorsement. Our logo must not use Spotify Green, the circle, or the waves. No co-branding. |
| Fonts | Platform default sans-serif, then Helvetica Neue / Helvetica / Arial. |

**[Inference] for VibeTogether:** Every screen that shows artist names or art (shared artist list, voting, preview playlist) needs Spotify attribution and links back to Spotify. The final playlist screen gets an "OPEN SPOTIFY" button. Our app's colour palette should avoid Spotify Green as the primary colour.

---

## 5. Open questions to verify later

1. ~~Custom-scheme redirect URIs~~: no longer blocking, D2 uses an HTTPS Edge Function redirect.
2. ~~Does the Artist object still include `genres` and `images`?~~ Answered 2026-12-06: `images` yes; `genres`, `followers`, `popularity` deprecated (section 1.4).
3. Web API Player endpoints require Premium (S25, verified). Still open: does App Remote require Premium, and what exact error does each mechanism return for a free host? (Test.)
4. Exact Development Mode quota numbers (not published, S9).
5. ~~Is `GET /me/top/{type}` limit/time-range unchanged?~~ Answered 2026-12-01: max 50, three time ranges (S31, section 1.4).
6. Test in Development Mode: `DELETE /me/library` and `PUT /me/library` with a playlist URI (1.6).
7. Test: how the Spotify client behaves when the playing playlist is edited (1.7).
8. Test: does `GET /me` work without `user-read-private`? Does `GET /playlists/{id}` on the user's own private playlist work without `playlist-read-private`? (1.8)
9. Test: which of `user-library-modify`, `user-follow-modify`, `playlist-modify-public` does `PUT`/`DELETE /me/library` with a playlist URI actually need? Drop the ones it doesn't. (1.8)
10. Was the artist-albums `limit` really lowered from 50 in February 2026? (1.4; no design impact.)
