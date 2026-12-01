# Spotify API Notes

**Status:** Reference document for every Spotify integration decision in VibeTogether.
**Last checked:** 2026-12-01 (every item below was read on this date unless stated otherwise).
**Rule:** If a decision depends on Spotify behaviour, check it against this file. If this file is silent or older than the decision, re-check the live docs first and update this file in the same PR.

Legend used in this file:

- **[Verified]** stated on the cited page as of 2026-12-01.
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

None of the Spotify pages show their own "last updated" date (only "© 2026 Spotify AB"), which is why the check date matters.

**Not read yet** (linked from the pages above, needed later): [Developer Terms](https://developer.spotify.com/terms) (the Policy delegates data rules to it), [Scopes](https://developer.spotify.com/documentation/web-api/concepts/scopes), [Rate limits](https://developer.spotify.com/documentation/web-api/concepts/rate-limits), the Branding Guidelines, the Android application-fingerprints page, and the individual endpoint reference pages (including the Premium requirement on Player endpoints).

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
| Player | `GET /me/player`, `GET /me/player/currently-playing`, `GET /me/player/devices`, `GET /me/player/queue`, `POST /me/player/queue`, `PUT /me/player/play`, `PUT /me/player/pause`, `POST /me/player/next`, `POST /me/player/previous`, `PUT /me/player/seek`, `PUT /me/player/repeat`, `PUT /me/player/shuffle`, `PUT /me/player/volume`, `PUT /me/player` (transfer) | Live queue on the host's device (if we ever add it). |
| Library | `POST /me/playlists` (create), `PUT /playlists/{id}` (details), `GET /me/playlists`, `GET /me/tracks`, `GET /me/albums`, `GET /me/following`, `GET /me/episodes`, `GET /me/shows`, `GET /me/audiobooks`, `PUT /me/library`, `DELETE /me/library` | **Core for MVP output:** create the saved playlist in the host's account. |
| Playlist | `GET /playlists/{id}`, `GET /playlists/{id}/images`, `PUT /playlists/{id}/images` | Read back / customise the session playlist. |
| Playlist items (new paths, listed as added in S2) | `POST /playlists/{id}/items`, `GET /playlists/{id}/items`, `PUT /playlists/{id}/items`, `DELETE /playlists/{id}/items`, `GET /me/library/contains` | **Core:** add tracks to the session playlist. |
| Metadata | `GET /artists/{id}`, `GET /artists/{id}/albums`, `GET /albums/{id}`, `GET /albums/{id}/tracks`, `GET /tracks/{id}`, `GET /search`, plus single-item shows/episodes/audiobooks/chapters | Artist names/images for the shared list; search is limited (see 1.4). |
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

**[Inference] for VibeTogether:** We cannot ask Spotify for "more songs like this", for an artist's top tracks, or for audio mood features. All tracks in a session must come from the participants' own top tracks and recently played tracks, plus (sparingly) artist albums / search. That matches the idea as written in the handoff.

### 1.4 Field and parameter changes

| Object / endpoint | Change | Source |
|-------------------|--------|--------|
| Search `GET /search` | `limit` max 50 → **10**; default 20 → **5**. Paginate with `offset` for more. | S1, S2 |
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
- Whether the Artist object still has `genres` and `images` is **[Not stated]** on the pages read; check the Get Artist reference before relying on them. This matters for the language-detection design.

### 1.5 OAuth requirements

| Topic | Detail | Source |
|-------|--------|--------|
| Supported flows | Authorization Code, Authorization Code with PKCE, Client Credentials. Implicit grant is not listed. **[Verified]** | S7 |
| Which flow | Authorization Code (with secret) for long-running servers that can keep the secret; PKCE where a secret can't be stored (mobile, SPA). Client Credentials has no user, so no `/me` data. **[Verified]** | S7 |
| PKCE details | `GET https://accounts.spotify.com/authorize` with `response_type=code`, `code_challenge_method=S256`, `code_challenge`, `state` (recommended), `scope`. Exchange at `POST https://accounts.spotify.com/api/token` with `code_verifier` (43–128 chars) and no secret. **[Verified]** | S10 |
| Token lifetime | Access token 1 hour. Refresh token valid **6 months from the user's authorization**, not extended by refreshing; then the user must log in again. A refresh may or may not return a new refresh token (store it if returned). Revoked/expired returns `invalid_grant`. **[Verified]** | S11 |
| Redirect URIs | Must match the registered URI exactly. HTTPS required, except loopback IP literals (`http://127.0.0.1:PORT`, `http://[::1]:PORT`). **`localhost` is not allowed.** Enforced for new apps since 2025-04-09. **[Verified]** | S8 |
| Custom URI schemes (e.g. `vibetogether://callback`) | **[Not stated]** on the Web API redirect page. The Apps page (S6) gives iOS custom-scheme rules, and the Android docs (S14) use `yourcustomprotocol://callback`. Must be tested in our dashboard before we design the Android login around it. | S6, S8, S14 |
| Android registration | Dashboard needs the Android package name and app fingerprint (SHA). **[Verified]**, details on a page not yet read. | S6, S13 |

**[Inference] for VibeTogether:** The project rule "tokens are managed server-side" fits the plain Authorization Code flow done by a Supabase Edge Function (secret in function secrets, never in the app). PKCE from the app is the alternative if we want no secret at all, but then refresh tokens would need to be sent to the server anyway. This is a decision for the architecture ADR. Also, the 6-month refresh limit means stored tokens expire on their own, which is good for privacy.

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
| Premium for the user | **[Not stated]** on the Android pages. The Policy says streaming of music recordings is only for Premium subscribers (S16 §IV.1), and the community package README says free accounts cannot play single-track URIs (S19). Treat Premium as required for the host who plays music until we test. | S13, S16, S19 |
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
| Artist names/images for selection | **Web API** (`GET /artists/{id}`) | Metadata. |
| **MVP output: saved playlist in host's account** | **Web API** (`POST /me/playlists`, `POST /playlists/{id}/items`) | Can be done entirely from the server with the host's token. **No Android SDK needed.** |
| Live queue / playback on the host phone (later, optional) | Either Web API Player endpoints or App Remote | App Remote gives smoother local control and state; Web API avoids a beta dependency. A future ADR. |
| Show "now playing" to all participants (optional) | App Remote on host, or Web API `GET /me/player` | Either; would sync through Supabase Realtime. |

**[Inference]:** With the MVP decision (saved playlist), **the Android SDK is not needed for the MVP**. This keeps us off a beta SDK and a community Flutter package for now.

---

## 4. Developer Policy rules relevant to us

Source: [Spotify Developer Policy](https://developer.spotify.com/policy), effective 15 May 2025, checked 2026-12-01 (S16). Data-handling details are delegated to the [Developer Terms](https://developer.spotify.com/terms), **not read yet**.

### 4.1 Storing and handling data

| Rule | What it says | Meaning for us |
|------|--------------|----------------|
| §I.1.1 Transparency | Privacy policy describing how user data is accessed, used, processed and disclosed. Only request and process data needed for the app. No emails without consent. | We need a privacy policy, even for a portfolio app. Request the minimum scopes. |
| §I.1.2 User control | Data may be stored "as long as is necessary." Users must have an easy way to disconnect at any time. On disconnect, **delete their personal data** and stop processing. | A "Disconnect Spotify" action that deletes tokens and the user's listening data. Fits the plan to delete session data when a session ends. |
| §I.1.4 Security | Industry-standard security, including at third parties we use (Supabase). | RLS, server-side tokens, as already planned. |
| §III.9 No transfer | No transferring data to another service, except users moving their own data. | Do not export listening data anywhere else. |
| §III.13 No analysis | Do not analyse Spotify Content "for any purpose," including "creating new or derived listenership metrics," user metrics, or "building profiles of users." | **Risk to discuss.** Weighting artists from several people's listening could be read as a derived metric. **[Inference]:** keep computation per session, ephemeral, used only to build that session's playlist, never stored as long-term taste profiles or shown as stats. |
| §III.14 No ML/AI | No training or ingesting Spotify Content into ML/AI models. | The language detection must be rule-based (e.g. Unicode script), not an ML model fed Spotify data. Sending artist names to an LLM is a grey area; avoid. |
| §III.10 Personal use | Not for business use or public playback (bars, stores). | A private group of friends is fine. |
| §III.4 Webcasting | No non-interactive webcasting (one source to many simultaneous listeners). | Playing on the host's phone in the room is normal use. Streaming audio to each participant's phone would not be. |
| §III.11 Core experience | Must not mimic or replace a core Spotify experience; must add independent value. | Our value is the group taste blend. Spotify's own "Blend" / Jam exist, so the portfolio story should stress what's different. |
| §III.8 Children | No products aimed at children. | Fine. |

No specific retention periods or cache limits appear in the Policy itself. **[Not stated]**, check the Developer Terms.

### 4.2 Display and branding

| Rule | What it says |
|------|--------------|
| §II.4.1 Attribution | Spotify content shown must be clearly attributed with the Spotify Marks per the Branding Guidelines. |
| §II.4.2 Link back | Metadata and cover art must link back to the item on Spotify. |
| §II.4.3 Not standalone | Metadata/cover art must not be offered as a standalone product. |
| §II.5 Streaming display | When playing, show the relevant cover art and metadata. |
| §II.1 Endorsement | Do not imply Spotify or any artist endorses the app. |
| §VI.2 Naming | App name must not start with "Spot" or be confusable with Spotify. "VibeTogether" is fine. |
| §IV.2 Commercial | A streaming app may not be commercial (no selling, ads, in-app payments). Fine for a portfolio project. |

---

## 5. Open questions to verify later

1. Do custom-scheme redirect URIs (e.g. `vibetogether://callback`) work for our Development Mode app? (S8 silent, S14 uses one.)
2. Does the Artist object still include `genres` and `images`? (Check the Get Artist reference.)
3. Do Web API Player endpoints and App Remote require Premium for the *user*? (Reference pages not read.)
4. What do the Developer Terms say about caching and retention of user data?
5. Exact Development Mode quota numbers (not published, S9).
6. Is `GET /me/top/{type}` limit/time-range unchanged? (Reference page not read.)
