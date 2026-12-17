# Spotify API Notes

**Status:** Reference document for every Spotify integration decision in VibeTogether.
**Last checked:** 2026-12-01 (2026-12-17: playlist item, reorder, `GET /me/playlists` and Developer Policy §I.1.1 rows re-read for ADR 0005; probe test (g) in 1.9) (every item below was read on this date unless stated otherwise). **Re-checked 2026-12-12** for Spotify's December 2026 platform update (tier rename, Developer Terms, last updated 2026-12-08, effective for existing developers 2027-01-07, Developer Policy effective 2027-01-07): see the Checked column in Sources and the dated notes in sections 1.1, 1.2, 1.5, 4 and 4.3. Section 1.9 adds observations from probe runs on 2026-12-14 and 2026-12-15 (three runs). **Re-checked 2026-12-14** against the Personal docs (sources S41–S56 added; see the 2026-12-14 note under Sources).
**Rule:** If a decision depends on Spotify behaviour, check it against this file. If this file is silent or older than the decision, re-check the live docs first and update this file in the same PR.

Legend used in this file:

- **[Verified]** stated on the cited page as of 2026-12-01 (or the later date given in the row or in Sources). The whole page was read; the tables here are paraphrases with short exact quotes, not verbatim copies. Check the source for full wording.
- **[Not stated]** we looked on the cited pages and the docs do not say. Do not design around an assumption here; verify first (usually by testing with our own app in the dashboard).
- **[Inference]** our reading of what a verified rule means for VibeTogether. Open for discussion.
- **[Observed]** seen in our own probe run (section 1.9): one run, one account, one Spotify app version, one Android version. Stronger than a user report, weaker than a documented rule: re-check if Spotify's app or API changes.

## Sources

| ID | Page | Checked |
|----|------|---------|
| S1 | [February 2026 migration guide](https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide). *2026-12-12: this URL now opens the February 2026 changelog (S2); the guide is no longer a separate page.* | 2026-12-01 |
| S2 | [Changelog, February 2026](https://developer.spotify.com/personal/documentation/web-api/references/changes/february-2026) (moved from `/documentation/web-api/references/changes/february-2026`). Still has the "Endpoints still available" list, now worded for Personal apps; no longer the authoritative list (see S39, section 1.2). | 2026-12-12 |
| S3 | [Changelog, March 2026](https://developer.spotify.com/documentation/web-api/references/changes/march-2026) | 2026-12-01 |
| S4 | [Changelog, July 2026](https://developer.spotify.com/documentation/web-api/references/changes/july-2026) | 2026-12-01 |
| S5 | [Web API overview (Personal)](https://developer.spotify.com/personal/documentation/web-api) | 2026-12-14 |
| S6 | [Concepts: Apps](https://developer.spotify.com/personal/documentation/web-api/concepts/apps) *2026-12-14:* shows a custom-scheme redirect example for mobile apps, "Android packages" (no fingerprint mentioned) and "Web API tier" on the app overview; the app name and description are shown to users when they authorize (1.5). | 2026-12-14 |
| S7 | [Concepts: Authorization](https://developer.spotify.com/personal/documentation/web-api/concepts/authorization) | 2026-12-14 |
| S8 | [Concepts: Redirect URIs](https://developer.spotify.com/personal/documentation/web-api/concepts/redirect_uri) | 2026-12-14 |
| S9 | Concepts: Quota modes (old URL `/documentation/web-api/concepts/quota-modes`). *Replaced 2026-12-12: the URL now opens Quotas & Rate Limits (S38); tiers are in S37, users in S40.* Rows still citing S9 record what it said on 2026-12-01. | 2026-12-01 |
| S10 | [Guide: Authorize users from a browser](https://developer.spotify.com/personal/documentation/web-api/tutorials/user-authorization-with-pkce) (PKCE; the old `tutorials/code-pkce-flow` URL opens it) | 2026-12-14 |
| S11 | [Concepts: Refresh Tokens](https://developer.spotify.com/personal/documentation/web-api/concepts/refresh-tokens) (the old `tutorials/refreshing-tokens` URL opens it). 6-month (180-day) lifetime re-confirmed. | 2026-12-14 |
| S12 | [Android SDK overview](https://developer.spotify.com/personal/documentation/android). Still "Beta". | 2026-12-12 |
| S13 | [Android SDK: Getting started](https://developer.spotify.com/documentation/android/tutorials/getting-started) | 2026-12-01 |
| S14 | [Android SDK: Authorization](https://developer.spotify.com/documentation/android/tutorials/authorization) | 2026-12-01 |
| S15 | [spotify/android-sdk releases (GitHub)](https://github.com/spotify/android-sdk/releases) | 2026-12-01 |
| S16 | [Spotify Developer Policy](https://developer.spotify.com/policy), "Effective as of 7 January, 2027" (replaces the 15 May 2025 version read on 2026-12-01). Also served at `/personal/documentation/policy`. *2026-12-14:* I.1.1, I.1.2, III.3, III.13, III.14, VI.4 and VII re-read; VI.4 names the forbidden typefaces, VII.1.2 asks for a monitored email (4.2). | 2026-12-14 |
| S17 | [pub.dev: spotify_sdk](https://pub.dev/packages/spotify_sdk) | 2026-12-01 |
| S18 | [pub.dev: spotikit](https://pub.dev/packages/spotikit) | 2026-12-01 |
| S19 | [pub.dev: flutter_spotify_remote](https://pub.dev/packages/flutter_spotify_remote) | 2026-12-01 |
| S20 | [Spotify Developer Terms](https://developer.spotify.com/terms) (nested sub-labels such as IV.3.1.1 taken from the page's complete Markdown version, 2026-12-14; see 4.3), last updated 2026-12-08 ("Last Updated: December 8, 2026"; the page shows **no version number**), effective for existing developers 2027-01-07 (S36). Replaces Version 10 of 15 May 2025. Also served at `/personal/documentation/terms`. Not re-read on 2026-12-14 (the project owner compared it and reports it unchanged). | 2026-12-12 |
| S21 | [Design & Branding Guidelines](https://developer.spotify.com/personal/documentation/design) | 2026-12-14 |
| S22 | [Concepts: Playlists](https://developer.spotify.com/personal/documentation/web-api/concepts/playlists) | 2026-12-14 |
| S23 | Library reference: [Save to Library](https://developer.spotify.com/personal/documentation/web-api/reference/save-library-items), [Remove from Library](https://developer.spotify.com/personal/documentation/web-api/reference/remove-library-items), [Check Library Contains](https://developer.spotify.com/personal/documentation/web-api/reference/check-library-contains) | 2026-12-12 (path) |
| S24 | Playlist reference: [Create Playlist](https://developer.spotify.com/personal/documentation/web-api/reference/create-playlist), [Change Playlist Details](https://developer.spotify.com/personal/documentation/web-api/reference/change-playlist-details), [Add Items](https://developer.spotify.com/personal/documentation/web-api/reference/add-items-to-playlist), [Update Items](https://developer.spotify.com/personal/documentation/web-api/reference/reorder-or-replace-playlists-items), [Remove Items](https://developer.spotify.com/personal/documentation/web-api/reference/remove-items-playlist) | 2026-12-12 (path) |
| S25 | Player reference: [Start/Resume Playback](https://developer.spotify.com/personal/documentation/web-api/reference/start-a-users-playback), [Add to Queue](https://developer.spotify.com/personal/documentation/web-api/reference/add-to-queue), [Get Available Devices](https://developer.spotify.com/personal/documentation/web-api/reference/get-a-users-available-devices), [Transfer Playback](https://developer.spotify.com/personal/documentation/web-api/reference/transfer-a-users-playback), [Get Playback State](https://developer.spotify.com/personal/documentation/web-api/reference/get-information-about-the-users-current-playback), [Skip to Next](https://developer.spotify.com/personal/documentation/web-api/reference/skip-users-playback-to-next-track), [Seek](https://developer.spotify.com/personal/documentation/web-api/reference/seek-to-position-in-currently-playing-track) | 2026-12-12 (path) |
| S26 | [Concepts: Scopes](https://developer.spotify.com/personal/documentation/web-api/concepts/scopes) | 2026-12-14 |
| S27 | [Android SDK reference](https://developer.spotify.com/documentation/android/reference) | 2026-12-01 |
| S28 | Concepts: Rate limits (old URL `/documentation/web-api/concepts/rate-limits`). *Replaced 2026-12-12: the URL now opens Quotas & Rate Limits (S38).* Rows still citing S28 record what it said on 2026-12-01. | 2026-12-01 |
| S29 | [Guide: Authorize users from a server](https://developer.spotify.com/personal/documentation/web-api/tutorials/user-authorization) (Authorization Code flow with a server-side session; replaces the old tutorial `/documentation/web-api/tutorials/code-flow`, read 2026-12-01, whose flow details are now in the Authorization Code Flow concept page, S49) | 2026-12-14 |
| S30 | [Reference: Get Artist's Albums](https://developer.spotify.com/personal/documentation/web-api/reference/get-an-artists-albums) | 2026-12-12 (path) |
| S31 | [Reference: Get User's Top Items](https://developer.spotify.com/personal/documentation/web-api/reference/get-users-top-artists-and-tracks) | 2026-12-12 (path) |
| S32 | [Reference: Get Recently Played Tracks](https://developer.spotify.com/personal/documentation/web-api/reference/get-recently-played) | 2026-12-12 (path) |
| S33 | [Reference: Get Playlist](https://developer.spotify.com/personal/documentation/web-api/reference/get-playlist). *2026-12-14:* lists no scopes, and neither does the OpenAPI spec (S55); see 1.8. Says playlist image URLs are temporary (1.6). | 2026-12-14 |
| S34 | [Reference: Get Current User's Profile](https://developer.spotify.com/personal/documentation/web-api/reference/get-current-users-profile). *2026-12-14:* lists no scopes (1.8); the response now documents `account_id` (1.4). | 2026-12-14 |
| S35 | Our playback probe, [`tools/spotify-probe`](../tools/spotify-probe/README.md): two runs on 2026-12-14 and three on 2026-12-15 (tests (a)–(c); tests (d), (e) and (a) rerun; test (f)) by the project owner (section 1.9) | 2026-12-15 |
| S36 | [Blog: Updates to Spotify for Developers](https://developer.spotify.com/blog/2026-12-08-updates-to-spotify-for-developers) (2026-12-08) | 2026-12-12 |
| S37 | [Concepts: Access tiers (Personal docs)](https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers) | 2026-12-14 |
| S38 | [Concepts: Quotas & Rate Limits (Personal)](https://developer.spotify.com/personal/documentation/web-api/concepts/rate-limits-personal) | 2026-12-14 |
| S39 | [Personal Web API reference](https://developer.spotify.com/personal/documentation/web-api/reference) (index of endpoints) | 2026-12-12 |
| S40 | [Concepts: User Management (Personal docs)](https://developer.spotify.com/personal/documentation/web-api/concepts/user-management) | 2026-12-14 |
| S41 | [Guide: Getting Started](https://developer.spotify.com/personal/documentation/web-api/tutorials/getting-started) | 2026-12-14 |
| S42 | [Guide: Build with agents](https://developer.spotify.com/personal/documentation/web-api/tutorials/building-with-ai) | 2026-12-14 |
| S43 | [Guide: Read your playlist library](https://developer.spotify.com/personal/documentation/web-api/tutorials/read-playlists) | 2026-12-14 |
| S44 | [Guide: Search and browse the catalog](https://developer.spotify.com/personal/documentation/web-api/tutorials/search-catalog) | 2026-12-14 |
| S45 | [Guide: Control playback](https://developer.spotify.com/personal/documentation/web-api/tutorials/control-playback) | 2026-12-14 |
| S46 | [Guide: Build an artist search script](https://developer.spotify.com/personal/documentation/web-api/tutorials/client-credentials-search) | 2026-12-14 |
| S47 | [Concepts: Access Token](https://developer.spotify.com/personal/documentation/web-api/concepts/access-token) | 2026-12-14 |
| S48 | [Concepts: API Calls](https://developer.spotify.com/personal/documentation/web-api/concepts/api-calls) | 2026-12-14 |
| S49 | [Concepts: Authorization Code Flow](https://developer.spotify.com/personal/documentation/web-api/concepts/authorization-code-flow) | 2026-12-14 |
| S50 | [Concepts: Authorization Code with PKCE Flow](https://developer.spotify.com/personal/documentation/web-api/concepts/authorization-code-pkce-flow) | 2026-12-14 |
| S51 | [Concepts: Client Credentials Flow](https://developer.spotify.com/personal/documentation/web-api/concepts/client-credentials-flow) | 2026-12-14 |
| S52 | [Concepts: Spotify URIs and IDs](https://developer.spotify.com/personal/documentation/web-api/concepts/spotify-uris-ids) | 2026-12-14 |
| S53 | [Accessibility guidelines](https://developer.spotify.com/personal/documentation/accessibility) | 2026-12-14 |
| S54 | [Third Party Licenses](https://developer.spotify.com/personal/documentation/third-party-licenses) | 2026-12-14 |
| S55 | [Personal Web API OpenAPI spec](https://developer.spotify.com/reference/web-api/open-api-schema-personal.yaml) ("Spotify Web API", version 1.0.0, server `https://api.spotify.com/v1`), 211,282 characters. On 2026-12-14 our fetch read only the first part; the project owner read it to the end on 2026-12-15 (stored copy of 2026-12-12), which settled the schema facts in 1.4, 1.8 and 1.10. | 2026-12-14; full read 2026-12-15 |
| S56 | [llms.txt](https://developer.spotify.com/llms.txt). The fetch tool served a copy stored on **2026-12-01** that holds only two links (the OpenAPI spec and "Building with AI"), not an index of the docs; the live file could not be read (see 5). | 2026-12-14 (stored copy of 2026-12-01) |

None of the Spotify pages show their own "last updated" date (only "© 2026 Spotify AB"), which is why the check date matters.

S28–S34 were added on 2026-12-01 for `docs/research/spotify-client-review.md`.

**2026-12-12 update.** On 2026-12-08 Spotify reorganised its developer site into three access tiers (S36, S37), and the docs moved under tier-based paths (`/personal/documentation/...`). In the Checked column, **2026-12-12** means the page content was re-read that day; **2026-12-12 (path)** means only the new location was confirmed (it is linked from the Personal docs navigation or the S39 index) and the content summarised here is still as read on 2026-12-01. The fetch tool served copies of the Spotify pages stored between 2026-12-09 and 2026-12-12. S3, S4, S13, S14, S27 and S29 were not re-checked and keep their old URLs. S36–S40 were added on 2026-12-12 (numbered after S35, our probe, which was added on 2026-12-14). S17–S19 are not Spotify pages.

**2026-12-14 update.** The Personal docs were re-read at the project owner's request, after the owner compared about 35 pages with this file. **2026-12-14** in the Checked column means the page content was re-read that day (S5–S8, S10, S11, S16, S21, S22, S26, S29, S33, S34, S37, S38, S40), and S41–S56 were added. S29 now points to the guide that replaced the old Authorization Code tutorial; the old tutorial's facts in 1.5 are re-confirmed on the concept page S49. The fetch tool again served stored copies, dated 2026-12-09 to 2026-12-14 (llms.txt: 2026-12-01). Not re-read on 2026-12-14: the Developer Terms (S20; the owner reports them unchanged), S1–S4, S12–S15, S23–S25, S27, S30–S32, S36 and S39. New sections: 1.10 (errors, retries and HTTP conventions), 4.5 (accessibility) and 6 (inputs for later stages).

**Not read yet** (linked from the pages above, needed later): the Android application-fingerprints page, the App Remote Javadoc on spotify.github.io, and endpoint reference pages other than those in S23–S25.

---

## 1. Web API

### 1.1 Personal tier rules (formerly Development Mode)

**Terminology (2026-12-12, S36, S37).** Spotify now has three access tiers. "Apps previously in Development Mode are now in the Personal Tier" (S36); **Extended Quota Mode / Extended Quota Access is now the Business tier**; a third tier, **Partner**, is listed on the site (the blog presents it as the tier for large strategic partners; S37 lists it without a description). Older rows below that say "Development Mode" describe the same tier as read on 2026-12-01.

| Rule | Detail | Source |
|------|--------|--------|
| Owner needs Premium | The app owner must have active Spotify Premium. If it lapses, the app stops working until they resubscribe. **[Verified]** **2026-12-14:** without the owner's Premium, "every request returns 403" (S42); S6 and S37 still say only that the owner needs Premium. Users who sign in "don't need Premium, except to control playback" (S42), which matches D21. | S1, S9, S6, S37, S42 |
| Owner + 5 users per app | Up to 5 authenticated Spotify users, each added by hand to the allowlist (Dashboard > Settings > Users Management). Users not on the list may get through login but their API calls return **403**. **[Verified 2026-12-01]** **2026-12-12, owner plus 5:** the User Management page says "The app owner is always allowed", the owner does not "count toward the limit", and "Up to 5 other users can be added" (Dashboard > your app > **User Management** tab, which shows a counter such as "2/5 added"); S37 says "The app owner and up to five other Spotify users"; S6 says "A Personal app can have up to five allowlisted users"; the blog says Personal apps "can serve up to 5 users" (S36). The specific pages agree on **the owner plus up to 5 other users**: S6's "up to five allowlisted users" fits, because the owner is always allowed and isn't on the allowlist. Only the blog is less precise. **Confirmed 2026-12-14 in the Dashboard: the probe app's User Management tab shows "0/5 added, 5 slots left" with the owner not listed, and the owner still logged in and ran the probe; the banner says "You can add a maximum of 5 users" without mentioning the owner. So the owner does not count: owner + 5.** **[Observed]** Requirements now allow sessions of up to 6 participants (NFR-SCALE-01, decided 2026-12-14). Non-listed users still get `403 Forbidden`; removing a user can take "up to a couple of hours" and does not revoke their tokens (S40). **2026-12-14 (S40):** the allowlist is checked on every Web API call made with the user's token, not when they authorize, so authorization succeeds either way and only a real request shows it. The non-listed user's 403 body says "the user may not be registered" (with a Dashboard link); the API Calls page says to branch on status, `reason` and the token `error` only, never on message text (S47, S48; see 1.10). The email entered in User Management "must match the one on the user's Spotify account exactly", otherwise that user gets 403. A user who removes our app in their Spotify account settings stays on the allowlist. | S1, S9, S6, S36, S37, S40, S47, S48 |
| Apps per developer | Was 1 (Feb 2026), raised to **25** in July 2026. **[Verified]**, re-confirmed 2026-12-12: "You can create up to 25 apps per developer account" (S6). | S1, S4, S6 |
| Quota per developer account | The Personal-tier quota limits "the total number of requests made across all apps belonging to a single developer account", in endpoint buckets ("Requests to endpoints in the same bucket count toward a shared limit"). Groupings and numbers are "not published and are subject to change". **Quota vs rate limit:** `429` with `"reason": "QUOTA_EXCEEDED"` is the quota; "A `429` response without a `reason` field means you hit a rate limit." Both send `Retry-After`; for a quota error the wait "can be much longer than for a rate limit", and the advice is to "stop sending requests to the affected endpoints and don't retry automatically". **New:** endpoints that fetch several catalog items by ID count "one unit of quota per item" (the page does not name the endpoints). **[Verified 2026-12-12]** **Re-checked 2026-12-14:** same rules; on a quota error also "show the user a clear message" rather than failing silently. The page's example helper retries up to 3 times and waits 1 s when `Retry-After` is missing. 5xx and network retries are not covered there (they are in S48, see 1.10). | S4, S38, S48 |
| Timeline | New apps restricted from 2026-02-11; existing apps migrated 2026-03-09. Older apps keep users/Client IDs they already had. **[Verified]** | S1 |
| Business tier (formerly Extended Quota Mode) | Removes the Personal user cap and allowlist. **2026-12-12:** the 250k MAU requirement is removed (S36: "any registered business can now apply"). It needs "A registered business, business verification, and approval for your integration" (S37); the blog names the verification **Know Your Business (KYB)** (S36). Pending Extended Quota applications must be resubmitted as Business applications (S36). The Policy still calls this "extended access" for a "business entity" (S16 §VII.3.2). Before 2026-12-08 it required a registered business, a launched service, at least 250k MAU, key markets and commercial viability (S9, read 2026-12-01). **[Verified]** | S9, S16, S36, S37 |

**[Inference] for VibeTogether:** The Business tier is out of reach for a student portfolio project: there is no registered business to pass KYB (since 2026-12-08 this, not the old 250k MAU rule, is the reason). The app stays on the Personal tier, limited to the owner plus 5 allowlisted people (you plus up to 5 friends; confirmed 2026-12-14, see the table), and your own Premium must stay active (S37: "The app owner needs Spotify Premium"). Recruiters cannot log in with their own Spotify accounts, so a Demo Mode or video is required, as the handoff already suspected. *(2026-12-16: the project chose a demo video, a README with screenshots and a live demo in the interview; Demo Mode is postponed to after the MVP, definition D6 and §10.)* Splitting into several Client IDs does not add quota, because quota is shared per developer account (S4).

### 1.2 Endpoints available on the Personal tier

**Authoritative list (since 2026-12-12): the Personal Web API reference (S39).** S37 says to "Use the documentation and OpenAPI spec for the tier shown there", and the Personal docs show "You're viewing docs for Personal access" (S5). Treat **anything not in S39 as unavailable** on the Personal tier. The February 2026 "Endpoints still available" list (S2), which this section used before, still exists but is now background.

**Check of every endpoint we plan to use (S39, 2026-12-12): all listed.** `GET /me`, `GET /me/top/{type}`, `GET /me/player/recently-played`, `POST /me/playlists`, `PUT /playlists/{id}`, `POST` and `DELETE /playlists/{id}/items`, `PUT` and `DELETE /me/library`, `GET /me/library/contains`, `GET /me/player`, `GET /me/player/devices`, `PUT /me/player/play`, `PUT /me/player/seek`. Being listed is not proof of Personal-tier behaviour; the open tests in section 5 still apply.

**OpenAPI spec (S55, 2026-12-14).** Build with agents (S42) tells developers to use the Personal OpenAPI spec as the source of truth for paths, parameters and schemas and not to guess; S37 says the same per tier. Every endpoint above is in it, including `GET /playlists/{id}` and `PUT /me/player` (transfer). Use S39 for the human-readable pages and S55 for exact shapes. One gap: the spec's `ErrorObject` has only `status` and `message` (both required) and no `reason` field anywhere, although S48 says some errors carry one (1.10).

The table below was built from S2 on 2026-12-01; every endpoint in it is also in S39 (2026-12-12).

| Group | Endpoints | Relevance to us |
|-------|-----------|-----------------|
| Personalisation | `GET /me/top/{type}` (artists or tracks) | **Core.** Top tracks per participant. *(2026-12-07: top artists are not fetched; the voting list shows names only.)* |
| Player | `GET /me/player/recently-played` | **Core.** Recently played per participant. |
| Player | `GET /me/player`, `GET /me/player/currently-playing`, `GET /me/player/devices`, `GET /me/player/queue`, `POST /me/player/queue`, `PUT /me/player/play`, `PUT /me/player/pause`, `POST /me/player/next`, `POST /me/player/previous`, `PUT /me/player/seek`, `PUT /me/player/repeat`, `PUT /me/player/shuffle`, `PUT /me/player/volume`, `PUT /me/player` (transfer) **Core for MVP live playback** if the ADR picks the Web API mechanism (see 1.7). |
| Library | `POST /me/playlists` (create), `PUT /playlists/{id}` (details), `GET /me/playlists`, `GET /me/tracks`, `GET /me/albums`, `GET /me/following`, `GET /me/episodes`, `GET /me/shows`, `GET /me/audiobooks`, `PUT /me/library`, `DELETE /me/library` **Core:** create the session playlist; save / remove playlists in a user's library (see 1.6). |
| Playlist | `GET /playlists/{id}`, `GET /playlists/{id}/images`, `PUT /playlists/{id}/images` | Read back / customise the session playlist. |
| Playlist items (new paths, listed as added in S2) | `POST /playlists/{id}/items`, `GET /playlists/{id}/items`, `PUT /playlists/{id}/items`, `DELETE /playlists/{id}/items`, `GET /me/library/contains` | **Core:** add tracks to the session playlist. *(Re-checked 2026-12-07: S2 lists the `/items` paths under "added", not under "still available". `POST` and `DELETE /playlists/{id}/items` worked in Development Mode (now the Personal tier) in the probe, **[Observed]** S35, section 1.9.)* |
| Metadata | `GET /artists/{id}`, `GET /artists/{id}/albums`, `GET /albums/{id}`, `GET /albums/{id}/tracks`, `GET /tracks/{id}`, `GET /search`, plus single-item shows/episodes/audiobooks/chapters. *2026-12-12: S39 also lists the "Get Several" endpoints again (`GET /albums`, `/artists`, `/tracks`, `/episodes`, `/shows`, `/audiobooks`, `/chapters`); see 1.3.* Not used for the shared list, which shows names only (requirements FR-ART-01). We do **not** use search or artist albums as track sources (see 1.3). |
| User | `GET /me` | Identify the logged-in Spotify user. |

All verified in S2 on 2026-12-01 and present in S39 on 2026-12-12.

### 1.3 Endpoints removed

**Removed in February 2026 (S1, S2) [Verified]:**

- Batch metadata: `GET /tracks`, `GET /albums`, `GET /artists`, `GET /episodes`, `GET /shows`, `GET /audiobooks`, `GET /chapters`. Replacement: one call per item (`GET /tracks/{id}` and so on). **2026-12-12:** the Personal reference (S39) lists all seven again as "Get Several ...", and the Personal quota page says multi-item catalog requests cost one quota unit per item (S38). Whether they work on the Personal tier is untested; we don't use them (track data comes from top items and recently played).
- `GET /artists/{id}/top-tracks`: no replacement.
- `GET /browse/new-releases`, `GET /browse/categories`, `GET /browse/categories/{id}`: no replacement.
- `GET /users/{id}` (use `GET /me`), `GET /users/{id}/playlists` (use `GET /me/playlists`), `POST /users/{user_id}/playlists` (replaced by `POST /me/playlists`), `GET /markets`.
- Per-type library and follow endpoints (`PUT/DELETE /me/tracks`, `/me/albums`, `/me/following`, `/playlists/{id}/followers`, the `.../contains` checks, etc.). Replaced by `PUT/DELETE /me/library` and `GET /me/library/contains`, which take **Spotify URIs** (`spotify:track:...`) instead of IDs.
- `POST/GET/PUT/DELETE /playlists/{id}/tracks`, renamed to `/playlists/{id}/items`. On `DELETE`, the body parameter `tracks` is renamed `items`. `GET .../items` works only for playlists the user owns or collaborates on.

**Not on the "still available" list (S2), so unavailable [Inference from S2]:** recommendations, audio features / audio analysis, related artists, genre seeds. *(2026-12-12: none of these are in the Personal reference, S39, either.)* The pages read today do not describe when these were removed, only that they are absent from the list. The handoff's assumption that we cannot design around them holds.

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
| User (`GET /me`) | Removed `country`, `email`, `explicit_content`, `followers`, `product`. **2026-12-14:** the response now documents `account_id`: "A public, immutable identifier for the user's account", to be used "rather than `id` for account linking" (S34). S52 calls it pseudonymous and says to send `id` (the Spotify user ID) only where an endpoint asks for a user ID. **2026-12-15 (full OpenAPI read, S55):** `account_id` is in `PrivateUserObject` (`GET /me`) only; `PublicUserObject`, used for example for a playlist's `owner`, has `id` and no `account_id`. So comparing a playlist's owner with a user needs `id`. | S1, S2, S34, S52 |
| Playlist | `tracks` → `items`, `tracks.tracks` → `items.items`, `tracks.tracks.track` → `items.items.item`. `items` is absent for playlists the user neither owns nor collaborates on. | S1, S2 |
| Show / Audiobook / Chapter | Removed `available_markets`; show and audiobook also lose `publisher`. | S1, S2 |

**[Inference] for VibeTogether:**

- No `popularity` and no `followers`, so the artist weighting must use **our own signals** (how many participants have the artist, rank in their top lists, recency), not Spotify's popularity.
- `product` is gone from `GET /me`, so the app **cannot check via the Web API whether a participant has Premium**. Any feature that needs Premium must handle the failure when it happens.
- `email` is gone from `GET /me`. If we ever want an app account separate from Spotify, Spotify will not give us the email. Relevant to the open sign-in question.
- **Updated 2026-12-06 (Get Artist reference, checked by the project owner):** the Artist object still has `images`; `genres`, `followers` and `popularity` are deprecated. Track objects carry simplified artists **without** images. *(2026-12-07: artist images were cut; the voting list shows names only, requirements FR-ART-01.)*

### 1.5 OAuth requirements

| Topic | Detail | Source |
|-------|--------|--------|
| Supported flows | Authorization Code, Authorization Code with PKCE, Client Credentials. Implicit grant is not listed. **[Verified]** **2026-12-14:** S7 maps them: Authorization Code for a server that can keep a secret, PKCE for browser, mobile and desktop apps, Client Credentials for public catalog data only. Client Credentials tokens have no user, no scopes and no refresh token, and can't call `/me` (S46, S51). D2 (Authorization Code, secret on the server) is the documented choice for an app with a server. *2026-12-15:* we also use Client Credentials, only for the app-wide 403 check: one `GET /search` with a made-up query and `limit=1`, status only (requirements SR-SPOT-01; probe test in definition §14 item 20 (b)). | S7, S46, S51 |
| Which flow | Authorization Code (with secret) for long-running servers that can keep the secret; PKCE where a secret can't be stored (mobile, SPA). Client Credentials has no user, so no `/me` data. **[Verified]** | S7 |
| PKCE details | `GET https://accounts.spotify.com/authorize` with `response_type=code`, `code_challenge_method=S256`, `code_challenge`, `state` (recommended), `scope`. Exchange at `POST https://accounts.spotify.com/api/token` with `code_verifier` (43–128 chars) and no secret. **[Verified]** | S10 |
| Token lifetime | Access token 1 hour. Refresh token valid **6 months from the user's authorization**, not extended by refreshing; then the user must log in again. A refresh may or may not return a new refresh token (store it if returned). Revoked/expired returns `invalid_grant`. **[Verified]** **2026-12-14:** if a refresh returns a new `refresh_token`, "the old one stops working" (S11). The 180 days apply "for apps that show a refresh token lifetime in the Dashboard" (S7, S29), so the value is per app and visible in the Dashboard; it counts from authorization. A refresh token also stops working when the user removes the app (S11). | S11, S7, S29 |
| Redirect URIs | Must match the registered URI exactly. HTTPS required, except loopback IP literals (`http://127.0.0.1:PORT`, `http://[::1]:PORT`). **`localhost` is not allowed.** Enforced for new apps since 2025-04-09. **[Verified]** **2026-12-14:** the Dashboard "doesn't accept a loopback address without a port". In a **PKCE** request Spotify accepts any port on a loopback address if the path matches; other URIs, and Authorization Code requests without PKCE, must match the port exactly. The page no longer shows the 2025-04-09 enforcement date. | S8 |
| Custom URI schemes (e.g. `vibetogether://callback`) | **[Verified 2026-12-14]** allowed: "A mobile app can use a custom scheme, like `my-app-login://callback`", using a scheme only our app uses (S8); S6 shows a custom-scheme example too. (On 2026-12-01 the page didn't say.) **Not needed:** D2 is final (Authorization Code flow, Spotify redirects to an HTTPS Edge Function URL). Only relevant again if App Remote's own authorization needs a redirect URI on the phone. | S6, S8, S14 |
| Authorization Code flow (server) | `state` is "Optional, but strongly recommended" against CSRF; on mismatch the app "should reject the request and stop the authentication flow." Token exchange: `POST /api/token` with `Authorization: Basic <base64 client_id:client_secret>`, form-encoded `grant_type=authorization_code`, `code`, `redirect_uri`. `expires_in` is in **seconds**. **[Verified]** **Re-checked 2026-12-14 on S49 and S7** (S29 now points to the server guide): `state` is recommended; store it, compare it on return, reject a mismatch and discard the stored value; "PKCE does not replace this check" (S7). `show_dialog=true` always shows the approval dialog, otherwise a returning user may skip it (S49). The token response has `access_token`, `token_type`, `scope`, `expires_in` and `refresh_token` (S49; S47 and the S29 sample type don't list `scope`). Never send the exchange "from a browser or mobile app" (S49). Whether a code is single-use is not stated on S49; S7 lists an already exchanged code under `invalid_grant`, and the S29 sample says the code works only once. Users see the app name and description when they authorize (S6). | S29, S6, S7, S49 |
| Refresh request | `POST /api/token`, `grant_type=refresh_token`, `refresh_token`; Basic header for Authorization Code apps, `client_id` in the body only for PKCE. Response fields are snake_case (`access_token`, `expires_in`, `refresh_token`, `scope`). If `refresh_token` is absent, keep the old one. **[Verified]** | S11 |
| Token endpoint errors *(row added 2026-12-14)* | Body per RFC 6749: `{"error": "...", "error_description": "..."}` (S48). **`invalid_grant`**: authorization code expired or "already been exchanged" (S7); refresh token expired, revoked or "already been replaced by a new one" (S11). "Retrying the same request won't help": delete the stored tokens and reauthorize (S11). **`invalid_client`**: Client ID or Secret wrong; keep the tokens, don't reauthorize, check the Dashboard (S7, S11; S10 and S29 throw a `ClientConfigError`). **`unsupported_grant_type`**: `grant_type` missing or invalid (S7). **Network error, timeout, `429`, `5xx`**: the refresh token may still be valid; keep the tokens and retry later (S11, S47). Redirect errors: `access_denied`, `invalid_scope`, `server_error`; an invalid Client ID or unregistered redirect URI shows an error on Spotify's page and sends no callback (S7). **[Verified]** | S7, S10, S11, S29, S47, S48 |
| 401 on an API call *(row added 2026-12-14)* | Missing, invalid and expired tokens all return 401; don't branch on the message. Renew the token and retry **once**; if the retry also returns 401, stop and, for user tokens, ask the user to authorize again (S47, S48). **[Verified]** | S47, S48 |
| Refresh concurrency and sign-out *(row added 2026-12-14)* | No concept page discusses parallel refreshes. The browser guide allows "one refresh at a time" (a lock across tabs); a waiting call that sees a new access token uses it instead of resending the old refresh token, and a refresh result for a signed-out or replaced session is discarded (S10). The server guide refreshes one minute before expiry and says "A sign-out while this request was pending wins" (S29). **[Verified]** as sample code, not as a stated rule. | S10, S29 |
| Client secret *(row added 2026-12-14)* | Stays on the server: never in client code, mobile app bundles, public repositories or URLs; if compromised, rotate it in the Dashboard ("Rotate client secret") (S6, S7, S41). **[Verified]** | S6, S7, S41 |
| Revoking access *(row added 2026-12-14)* | Deleting our stored tokens doesn't revoke them at Spotify; users remove the app at https://www.spotify.com/account/apps/ (S40, S47). **No revoke endpoint was found on these pages** (S7, S11, S40, S47); that is not proof that none exists. | S40, S47 |
| Rate limits | **2026-12-12 (S38):** based on "how many requests are sent within a short period of time"; "A sudden burst of requests can be rate limited even when your app's overall traffic is low." `429` without a `reason` field, with `Retry-After` (seconds); retries should be limited "to a small number, such as three to five attempts." The **rolling 30-second window is no longer stated.** As read on 2026-12-01 (S28): counted per app over a rolling 30-second window, lower in Development Mode (no numbers given). The Personal-tier quota is a separate mechanism (see 1.1). Suggested strategies: back off for `Retry-After`, store playlist `snapshot_id` to skip refetches, lazy loading. (The page still recommends batch endpoints such as Get Multiple Albums, which S2 lists as removed.) **[Verified]** **Re-checked 2026-12-14:** unchanged (S38); see 1.10 for the full retry rules. | S28, S38 |
| Android registration | Dashboard needs the Android package name and app fingerprint (SHA). **[Verified]**, details on a page not yet read. *2026-12-14: S6 now mentions only "Android packages", not the fingerprint; S13 (read 2026-12-01) did.* | S6, S13 |

**Decided (D2, final):** Authorization Code flow with the token exchange in a Supabase Edge Function (secret in function secrets, never in the app), redirecting to an HTTPS Edge Function URL. Also, the 6-month refresh limit means stored tokens expire on their own, which is good for privacy.

### 1.6 Playlists and library: what the lifecycle needs

Checked 2026-12-01 against S22, S23, S24. None of these pages mention Development Mode (now the Personal tier), and all are on the "still available" list (S2) and, since 2026-12-12, the Personal reference (S39), so they should work on the Personal tier. Final proof is a test with our own app.

| Need | Answer | Source |
|------|--------|--------|
| Create the playlist **private** at playback start | `POST /me/playlists` with `public: false`. Default is **public**, so we must send `false`. Private needs scope `playlist-modify-private`. Fields: `name` (required), `public`, `collaborative`, `description`. **[Verified]** in the docs. **Observed 2026-12-15 (1.9): not applied.** The probe created a playlist with `"public": false`, yet `GET /playlists/{id}` returned `public=true` and the Spotify app showed it as public. Spotify Community threads report the same for years (on create, sometimes on change too); not a Spotify source. **Confirmed 2026-12-15 by tests (d) and (e) (1.9):** ignored on create and via `PUT /playlists/{id}`, and the create response reports `false` anyway. Test (f) (1.9): `collaborative: true` doesn't keep it private either. **D23 revised 2026-12-15:** the playlist is accepted as public during the session; we still send `public: false`. | S24, S35 |
| Rename, make public, set description at session end | `PUT /playlists/{id}` with `name`, `public`, `description`. "The user must, of course, own the playlist." Scopes `playlist-modify-public` / `playlist-modify-private`. **[Verified]** | S24 |
| Replace only unplayed tracks (recalculation) | `DELETE /playlists/{id}/items` (up to 100 per call, body `items: [{uri}]`, optional `snapshot_id`) then `POST /playlists/{id}/items` (up to 100, optional zero-based `position`). `PUT .../items` with `uris` **overwrites the whole playlist** (max 100), so it is not the tool for a partial rebuild. **[Verified]** | S24 |
| **Remove the playlist from the host's library** (toggle off) | **Supported.** `DELETE /me/library` accepts `spotify:playlist:{id}` URIs (max 40). Spotify has no true delete: "Even if you are the playlist's owner and you choose to manually remove it from your own list of playlists, you are simply unfollowing it." Scopes listed for the endpoint: `user-library-modify`, `user-follow-modify`, `playlist-modify-public`. **[Verified]** Works in Development Mode (now the Personal tier) on the owner's private playlist (`200`), and playback continues **[Observed]**, section 1.9 T4. On a public playlist (1.9, test (e)): `200`, the playlist stays public, and it leaves the owner's public profile only **minutes later** (still shown right after; gone about 25 minutes later). | S22, S23, S35 |
| **"Save to my Spotify"** (a participant saves the host's playlist) | **Supported.** `PUT /me/library` accepts `spotify:playlist:{id}` (max 40), with the same three scopes. The playlist must be public by then (it is, once saved at session end). **[Verified]** In Development Mode (now the Personal tier), the owner re-saving their own private playlist returned `200` **[Observed]**, section 1.9 T4b. A participant saving another user's public playlist is still untested. | S23, S35 |
| Check whether a user already saved it | `GET /me/library/contains` accepts playlist URIs (scopes `user-library-read`, `user-follow-read`, `playlist-read-private`). **[Verified]** | S23 |
| Transfer playlist ownership | **No endpoint.** **[Verified by absence]** in S22–S24. | S22, S24 |
| Add collaborators | Not possible: S22 says adding/removing collaborators "is currently not possible through the WebAPI." **[Verified]** | S22 |
| Collaborators editing via the API | **[Not stated]**: S22 says that on a collaborative playlist "anyone with the link can add to or remove a track from it", and the item endpoints do not say "owner only". The claim that collaborators get 403 is **not** in the docs. It does not change the host-transfer design, because we cannot add collaborators via the API anyway. | S22, S24 |
| Playlist limit | "Each user is generally limited to a maximum of 11000 playlists." | S24 |
| Concurrent edits and `snapshot_id` *(row added 2026-12-14)* | Every change creates a new version with a `snapshot_id`. Remove Playlist Items and Update Playlist Items (reorder) accept a `snapshot_id` and merge the change into the latest version if that snapshot is at most 20 changes old. Add Items always acts on the latest version, and positions are read from the latest version, so removing **by URI** is safer than by position. **[Verified]** | S22 |
| Reorder upcoming tracks *(row added 2026-12-17)* | `PUT /playlists/{id}/items` with `range_start` ("The position of the first item to be reordered"), `insert_before` ("The position where the items should be inserted"), `range_length` ("Defaults to 1 if not set") and optional `snapshot_id`; `200` with a `snapshot_id`. `insert_before` counts positions before the move. The same endpoint with `uris` overwrites the whole playlist (max 100). **[Verified]** in S55. On a playing playlist: **[Observed]** 2026-12-17, probe test (g), 1.9. | S24, S55 |
| Removing one copy of a track that appears more than once *(row added 2026-12-17)* | `DELETE /playlists/{id}/items` takes `items: [{uri}]`; each object has **only** `uri` in the Personal spec and the reference page, no `positions` (S55, read 2026-12-17). S22 mentions removing **local files** by `positions`, but that field isn't in the Personal spec. Whether a delete by URI removes **every** copy of that URI is **[Not stated]** on any page read; we had assumed it. **2026-12-17:** recorded as an undocumented assumption we **no longer rely on**: ADR 0005 §8.1 item 13 never deletes a URI that has another copy. A probe of it is §5 item 17 (a), not blocking. | S22, S24, S55 |
| Local files and unavailable items *(row added 2026-12-14)* | Get Playlist Items returns local files with `is_local: true`: no Spotify ID, link or cover. They can't be added with Add Items, and must be removed by `positions` ("Removing by URI doesn't work"). An item can be `null`, for example when its content is no longer available: skip it. **[Verified]** Our playlists only ever contain catalog tracks we add, so local files appear only if the host adds one by hand. | S22 |
| Image URLs *(row added 2026-12-14)* | On Get Playlist, the image `url` "is temporary and will expire in less than a day". **[Verified]** for playlist images. **[Not stated]** for album cover art or profile images: the OpenAPI `ImageObject.url` (S55, full read 2026-12-15) and S34 say only "The source URL of the image", with no expiry. | S33, S34, S55 |
| Other playlist facts re-checked 2026-12-14 | Collaborative playlists can't be public; only the owner changes name, description or image; Spotify-owned playlists return `404` for their items; managing invited collaborators isn't available in the Web API. **[Verified]** | S22 |

**[Inference]:** Every scope the lifecycle needs must be requested at the first Spotify connection, or the user must reconnect later: `playlist-modify-private`, `playlist-modify-public`, `user-library-modify`, `user-follow-modify`, `user-library-read` (plus the read and playback scopes in 1.7). *2026-12-14: per the Scopes page, the library calls on playlist URIs need only `playlist-modify-public` (1.8), so `user-library-modify` and `user-follow-modify` are not needed, and `user-library-read` is not requested at all (research note §3: "Don't request"). The proposed list (4 always, plus 2 for Web API playback) is in the research note §3, pending a decision.*

### 1.7 Live playback: what each mechanism needs

The mechanism is a decision for the architecture ADR. Facts checked 2026-12-01.

**Option A: Web API Player endpoints (server or app calls Spotify Connect)** (S25, S26)

| Topic | Detail |
|-------|--------|
| Premium | Start/Resume, Add to Queue, Skip to Next, Seek and Transfer each say: "This API only works for users who have Spotify Premium." Get Playback State and Get Available Devices do not. **[Verified]** **2026-12-14:** S45 says player commands "work only for Premium accounts" and the owner needs Premium for every request. |
| Error for non-Premium | **[Not stated]**: the pages list only 204/401/403/429 and do not name a reason like `PREMIUM_REQUIRED`. The decision to detect Premium "at the first playback command" must be tested to learn the actual response. **2026-12-14:** still not named. For player commands S45 lists four 403 causes: the account isn't Premium, the token lacks `user-modify-playback-state`, the device doesn't accept commands, or the user isn't on the allowlist. The OpenAPI spec lists only 204, 401, 403 and 429 for play and next (S55). |
| Scopes | `user-modify-playback-state` (play, queue, skip, seek, transfer); `user-read-playback-state` (state, devices); `user-read-currently-playing`. **[Verified]** |
| Device | Commands target the user's **currently active device** unless a `device_id` is given. Transfer needs exactly one `device_id`. Device IDs are "not guaranteed" to be persistent, so fetch them fresh. The host's Spotify app must be open on some device. **[Verified]** **2026-12-14:** a 404 on a command means no active device; S45's fix is to open Spotify, start playback and try again (matches our probe, 1.9 T5). |
| Playing the playlist | `PUT /me/player/play` with `context_uri` = the playlist and `offset.position` (zero-based) to start at a given track. Add to Queue accepts only track/episode URIs. **[Verified]** |
| Ordering | "The order of execution is not guaranteed when you use this API with other Player API endpoints." **[Verified]** **2026-12-14:** a read right after a command "can still show the previous track for a moment" (S45). |
| `item` in playback state *(row added 2026-12-14)* | `item` is `null` "when the type is an ad or unknown", and for podcast episodes unless the request sends `additional_types=episode` (S45). `GET /me/player` returns `200` or `204` ("Playback not available or active") (S55). The `timestamp` in Get Playback State is Unix milliseconds (S48). **[Verified]** |
| Stability | Not marked beta. Can run from an Edge Function, so it fits "tokens server-side". |
| State after the playlist ends | The reference doesn't document it. **Observed 2026-12-14 (section 1.9 T5):** with Autoplay off, `GET /me/player` returns `204` (no state) and the phone becomes inactive; it does **not** jump back to the first track as user reports said. With Autoplay on, a foreign track plays while `context` still names our playlist. After a long pause, `204` and the device may be unknown until the Spotify app is opened. |

**Option B: Android SDK App Remote on the host's phone** (S12, S13, S27)

| Topic | Detail |
|-------|--------|
| Status | **Beta** ("Android SDK Reference Beta"). **[Verified]** |
| Requirements | Spotify app installed and logged in on the host's phone; scope `app-remote-control` ("currently available to Spotify iOS and Android SDKs"); package name + fingerprint in the dashboard. **[Verified]** |
| Premium | **[Not stated]** on the Android pages, and free-user behaviour is not described. |
| API | `playerApi.play("spotify:playlist:...")` and `subscribeToPlayerState()` are shown. Queue, skip, skip-to-index are **not named** on the developer.spotify.com pages (only in the GitHub release notes, S15); the Javadoc was not read. |
| Flutter | Needs a community package or our own platform channel (section 2.3), which is a new dependency. |
| Tokens | Its own authorization on the phone, separate from our server-side Web API tokens (D2 unchanged). |

**Behaviour that matters for either option:** what the Spotify client does when the playlist it is playing is edited mid-playback (our recalculation does that). No page describes it. **Observed 2026-12-14:** edits are picked up within about 1 s, locked or not, without interrupting the playing track (section 1.9 T1–T3).

### 1.8 Scopes per endpoint we plan to use

Consolidated from the reference pages and the Scopes page (S26), checked 2026-12-01, **re-checked 2026-12-14** against S26, S33, S34 and the OpenAPI spec (S55). The proposed minimal list, with reasoning, is in `docs/research/spotify-client-review.md` section 3.

| Endpoint | Scope(s) listed | Source |
|----------|-----------------|--------|
| `GET /me/top/{type}` | `user-top-read` **[Verified]** | S26, S31 |
| `GET /me/player/recently-played` | `user-read-recently-played` **[Verified]** | S26, S32 |
| `POST /me/playlists`, `POST`/`DELETE /playlists/{id}/items` | `playlist-modify-public`, `playlist-modify-private`; private creation needs `playlist-modify-private` **[Verified]** | S24 |
| `PUT /playlists/{id}` (make public at end) | `playlist-modify-public`, `playlist-modify-private`. The page does not say which one a private → public change needs. **[Verified list; mapping Not stated]** | S24 |
| `PUT /me/library`, `DELETE /me/library` | **By item type (2026-12-14):** playlists need `playlist-modify-public`; `user-follow-modify` is for artists and users; `user-library-modify` is for tracks, albums, episodes, shows and audiobooks (S26). The OpenAPI spec says the same and adds that a request mixing item types needs every applicable scope (S55). So saving or removing a playlist needs only `playlist-modify-public`. **[Verified in the docs; not yet observed with a token that lacks the other two]** (On 2026-12-01 the pages listed the three scopes without a mapping.) | S23, S26, S55 |
| `GET /me/library/contains` | `user-library-read`, `user-follow-read`, `playlist-read-private` **[Verified]** **2026-12-14:** per type, as above: playlists need `playlist-read-private` (S26, S55). | S23, S55 |
| Player: play, queue, skip, seek, transfer | `user-modify-playback-state` **[Verified]** | S25, S26 |
| `GET /me/player` (state: item, `progress_ms`, device), `GET /me/player/devices` | `user-read-playback-state` **[Verified]** | S25, S26 |
| `GET /me/player/currently-playing`, `GET /me/player/queue` | `user-read-playback-state` covers both; Get Currently Playing is also listed under `user-read-currently-playing` **[Verified 2026-12-14]** (the 2026-12-01 row listed only `user-read-currently-playing`). | S26 |
| App Remote (Android SDK) | `app-remote-control`, "currently available to Spotify iOS and Android SDKs" **[Verified]** | S13, S26 |
| `GET /playlists/{id}` | **2026-12-14:** no scope listed on the reference page (S33) or in the OpenAPI spec (S55: `oauth_2_0: []`, confirmed in the full read 2026-12-15, while `GET /playlists/{id}/items` requires `playlist-read-private`). S26 lists `playlist-read-private` for Get Playlist **Items** and the playlist list, not for Get Playlist. Whether reading our own private playlist works with no read scope is still **[Not stated]** as behaviour; test (5, item 8). | S26, S33, S55 |
| `GET /playlists/{id}/items`, `GET /me/playlists` *(row added 2026-12-17)* | `playlist-read-private` for both (S55; reference pages read 2026-12-17). Items: `limit` default 100, max 100, `offset`, `next` for the following page. `GET /me/playlists`: "the playlists owned or followed by the current Spotify user", `limit` max 50, offset up to 100,000. On both `GET /me/playlists` and `GET /playlists/{id}`, `description` is "Only returned for modified, verified playlists, otherwise `null`" (exact quote, 2026-12-17), so a marker in the description may not be readable back: ADR 0005 question 11, §5 item 17. **Requested from 2026-12-17** (ADR 0005 §8.1 item 10). **[Verified]** | S55 |
| `GET /me` | **2026-12-14:** needs no scope. S26 lists `user-read-private` and `user-read-email` with no endpoint and says Personal apps never receive that data; S34 and S55 list no scopes; the server guide requests no scopes and says `GET /me` "returns the user's name without one" (S29). **[Verified in the docs]** (On 2026-12-01 the reference listed both scopes, whose fields were removed in February 2026, S2.) | S2, S26, S29, S34, S55 |

The Scopes page does not itself say "request only what you need"; that rule is Developer Policy §I.1.1 (S16, see 4.1). A few endpoint links on S26 point to the wrong reference page (e.g. Add to Queue links to Seek), so the reference pages win where they differ.

### 1.9 Observed playback behaviour (probe run, 2026-12-14)

**Run:** 2026-12-14, by the project owner, with [`tools/spotify-probe`](../tools/spotify-probe/README.md) (S35). One Premium account, Spotify app 9.2.8.2987, Android 16, one phone. There were two runs: the first stopped in T5c on a probe client error (see "Probe issues" below). The second run used a fresh test playlist for T5c, T4a and T4b. Each result is **[Observed]**: one run, not a guarantee. Call numbers (`#n`) refer to the run's `results.txt`, which isn't committed. Numbering restarts in the second run, which covers T5c, T4 and "Start of the second run". Observations the owner made on the phone are marked *(phone)*.

**Run conditions (phone, Settings > Playback), for every test:** Crossfade **on at 8 s**, Automix **on**, shuffle and repeat off. Autoplay was off except in T5b.

**Edits to the playing playlist (definition §14 items 5, 11, 12)**

| Test | Phone | What we did | Observed |
|---|---|---|---|
| T1a: replace upcoming tracks | Unlocked | While A1 played (more than 1 min left), `DELETE` A2, A3 then `POST` R1, R2 at position 1 (#5, #6). | The queue showed R1 as next after about 1 s *(phone)*. After A1 ended, R1 played (#10). |
| T1b: replace upcoming, late | Locked, not touched *(phone)* | Seeked R1 to 40 s before its end (run sheet said 20 s), then `DELETE` R2, A4 + `POST` R3, R4 about 19 s before its nominal end, so about 11 s before the actual change (see "Track changes come early") (#12–#14). | After R1 ended, R3 played (#15). T1c was skipped because T1b passed. |
| T2a: replace the playing track | Unlocked | While R3 played, `DELETE` R3 + `POST` R5 at R3's position (#17, #18). | R3 kept playing to its end (#19, #20, both `item=R3`, `context` our playlist). Then R5, the track inserted in R3's place, played (#22). |
| T2b: replace the playing track | Locked | The same with R5 → R6 (#24, #25). | R5 kept playing (#26, #27). Then R6 played (#29). |
| T3a: append at the end | Unlocked | Played A6 (last), seeked to 30 s before its end, appended E1 (#30–#32). | E1 showed as next and played after A6 (#33, #34). `is_playing=false` at 0:03 in #33 was probably the owner tapping pause *(phone)*. |
| T3b: append at the end | Locked, not touched *(phone)* | Seeked E1 to 20 s before its end, appended E2 about 15 s before its nominal end, about 7 s before the actual change (#36, #37). | E2 started by itself after E1 (#38). |

**State after the end and after a long pause (item 14)**

| Test | What we did | Observed |
|---|---|---|
| T5a: end, Autoplay **off** *(phone)* | Played E2 (last) from 30 s before its end (#40, #41). | `GET /me/player` → `204` at about 30 s, 1:40 and 3:00 after the end (#42–#44). The phone stopped on E2 with 0:07 shown and a Play button; it did **not** jump back to the first track *(phone)*. The phone became inactive. `play` without `device_id` → `404` `NO_ACTIVE_DEVICE` (#45). `GET /me/player/devices` listed it as inactive (#46). `play` with its `device_id` → `204` and worked (#47). |
| T5b: end, Autoplay **on** *(phone)* | The same from #47–#48. | About 80 s after the end: `200`, `item` a track **not in the playlist**, `is_playing=true`, while `context` still named **our playlist** (#49). |
| T5c: pause over 10 min (second run) | Played A5 with `device_id` (#8), paused on the phone, locked it, waited 11 min. | The first call failed in the probe (see below). `GET /me/player` → `204` (#9, #11). `play` with the phone's `device_id` → `404` "Device not found" (#10), a different error from `NO_ACTIVE_DEVICE`. After the owner only opened the Spotify app (no Play tap), `play` with `device_id` → `204`, and A6 played (#12, #13). |
| Start of the second run | `play` without `device_id` (#4, #6). | `404` `NO_ACTIVE_DEVICE` twice. The phone was missing from `/me/player/devices` at first (#5, only a TV) and appeared 17 s later (#7). `play` with its `device_id` then worked (#8). |

**Removing the playlist from the library while it plays (items 13, 2, part of 3)**

| Test | Phone | What we did | Observed |
|---|---|---|---|
| T4a | Unlocked | Played A5, then `DELETE /me/library` with the playlist URI (#14, #15). | `200`. A5 kept playing, and A6 followed (#16, #18). |
| T4b | Locked | `PUT /me/library` (re-save) → `200` (#19). Played from A1, not R1, because the second run's playlist was fresh (#20). Then `DELETE /me/library` (#21). | `200`. A1 kept playing, and A2 followed (#22, #24). |

**Track changes come early.** At every track change whose timing the log allows us to work out, the next track started 7–9 s before the previous track's nominal end (`duration_ms`). Each estimate is accurate to 1–2 s, because the calls are a second or two apart.

| Change | Seek (position / duration, time) | Nominal end | Next track at (status) | Next track started | Early by |
|---|---|---|---|---|---|
| A1 → R1 (T1a) | 3:09 / 3:29 at 18:10:18 | 18:10:38 | 0:11 at 18:10:40 | 18:10:29 | ~9 s |
| R1 → R3 (T1b) | 2:29 / 3:09 at 18:13:05 | 18:13:45 | 0:28 at 18:14:05 | 18:13:37 | ~8 s |
| R3 → R5 (T2a) | 2:40 / 3:00 at 18:15:46 | 18:16:06 | 0:39 at 18:16:37 | 18:15:58 | ~8 s |
| R5 → R6 (T2b) | 5:29 / 5:49 at 18:22:17 | 18:22:37 | 0:13 at 18:22:42 | 18:22:29 | ~8 s |
| E1 → E2 (T3b) | 2:25 / 2:45 at 18:29:17 | 18:29:37 | 0:50 at 18:30:19 | 18:29:29 | ~8 s |
| E2 → foreign (T5b) | 3:51 / 4:21 at 18:36:19 | 18:36:49 | 1:29 at 18:38:10 | 18:36:41 | ~8 s |
| A5 → A6 (T4a, run 2) | 3:44 / 4:04 at 19:12:31 | 19:12:51 | 0:08 at 19:12:51 | 19:12:43 | ~8 s |
| A1 → A2 (T4b, run 2) | 3:09 / 3:29 at 19:15:35 | 19:15:55 | 0:08 at 19:15:56 | 19:15:48 | ~7 s |

This fits T5a, where the phone showed E2 with 0:07 left and a Play button after the playlist ended *(phone)*: the audio most likely ended about 7 s before `duration_ms`, so the phone wasn't frozen.

**Likely cause: Crossfade.** The phone had Crossfade on at 8 s, which matches the 7–9 s gap. With Crossfade on, the next track starts about the crossfade length before the previous track's nominal end. Automix was also on, so the run can't tell which of the two caused the early starts. With Crossfade off, we expect no drift (not tested).

**[Inference] effect on the clock estimate (SR-PLAY-02):** the clock counts full track durations, so with Crossfade on it falls behind the music by about the crossfade length per track change. At 8 s and a 60-minute playlist (about 17 changes), that is roughly 2 minutes. Accepted as a trade-off on 2026-12-14 (requirements SR-PLAY-02). Its effects:

- The End / Extend screen and the `finished_playback` state come about 2 minutes after the music actually ends. Meanwhile there is silence (Autoplay off) or tracks outside the playlist (Autoplay on).
- Joining and voting close about 2 minutes late.
- An Extend after the music ended could have been append-only, leaving silence through the whole extension, if it had decided a `204` by the clock. So on `204`, FR-EXT-02 now always appends and starts playback (decided 2026-12-14); only a failed call still decides by the clock.
- When `GET /me/player` fails, the clock fallback for recalculation, and the SR-HOST-09 estimate after a token failure, may treat the playing track as upcoming. The music doesn't stop (T2): the track inserted in its place plays next, and the heard track is missing from the saved playlist.

**Other responses seen:** `POST /me/playlists` with `public: false` → `201`. `POST /playlists/{id}/items` → `201`. `DELETE /playlists/{id}/items` → `200`. `PUT /me/player/play` → `204`. `PUT /me/player/seek` → `200`, where the reference lists `204`. `GET /me/top/tracks?limit=50` → `200`.

**Probe issues (not Spotify behaviour):** in both runs, the first call after the 11-minute idle failed in the probe's Dart `HttpClient` with `HttpException: Connection closed before full header was received`. Typing the command again worked. The first run crashed on it; the second logged it. The fix is in PR #10. The cause isn't determined: it could be connection reuse in the client or a drop on the network path.

**[Inference] what this means for VibeTogether:**

- **Recalculation** (`DELETE` + `POST` on the upcoming part, SR-PLAY-06) works without any playback command, locked or not. An edit about 11 s before the actual track change (19 s before the nominal end) was still picked up. Edits in the last few seconds were not tested.
- **Replacing the playing track** doesn't interrupt the music. The client continues by position: the track inserted in its place plays next. SR-RECALC-03 still matters, because otherwise the playlist wouldn't contain a track that was heard. But a mistake costs a repeated slot, not silence.
- **Extend's append-only branch** (FR-EXT-02) works while our track is playing, locked too.
- **"Looks finished"** wasn't seen: after the end, the state is empty (`204`), which the "empty" branch already covers. The rule was removed from the requirements on 2026-12-14.
- **Starting playback after the end, or after a long pause, needs a device step.** Without `device_id`, the call gets `NO_ACTIVE_DEVICE`. After a long pause, even the `device_id` can be unknown until the host opens Spotify. Requirement SR-PLAY-07, added 2026-12-14, covers this.
- **Matching on `context` is not enough** (Autoplay on): the current track must be matched against our playlist's tracks, as SR-PLAY-03 already says.
- **Unfollowing at session end doesn't stop the music** (FR-END-02 holds with the save toggle off), and `DELETE /me/library` works in Development Mode, now the Personal tier (SR-LIFE-03).

#### Probe run 2026-12-15: tests (a)–(c) and `public: false`

By the project owner, on the Personal-tier probe app (definition §14 item 20). `results.txt` stays local; only these answers were reported. **[Observed]**, one run.

| Test | Result |
|------|--------|
| (a) `GET /playlists/{id}` on the owner's own playlist, token **without** `playlist-read-private` (granted scopes confirmed) | `200`. `items` present (`tracks` absent); `items` is a paging object: `limit=100`, `offset=0`, `total=6`, `next=null`, 6 entries returned. So the read works without the scope, for up to 100 items. ~~**Caveat:** this playlist was public at the time (last row), so reading a truly private playlist without the scope is not yet shown.~~ Resolved by the rerun in the second run below. |
| (b) Client Credentials: `POST /api/token`, then `GET /search` with a made-up query and `limit=1` | `200`, `200`. The app-wide check (requirements SR-SPOT-01) works on a Personal-tier app. |
| (c) `GET /me` | `200`; `account_id` present: yes; `id` present: yes. |
| **New finding:** the test playlist was created with `"public": false` (checked in the probe code) | `GET /playlists/{id}` returned `public=true`, and the Spotify app on the phone showed it as public (its menu offered "make private"). The docs say `false` means private (S22, S24). Spotify Community threads report the same bug for years, on create and sometimes on change; they are user reports, not a Spotify source. Probe tests (d) and (e) confirmed it (second run below); D23 is at risk. |

Earlier rows in this section that say `POST /me/playlists` with `public: false` → `201` recorded only the status, not the resulting visibility.

#### Probe run 2026-12-15, second run: tests (d), (e) and (a) rerun

By the project owner, same probe app (definition §14 items 4 and 20). `results.txt` stays local; only these answers were reported. **[Observed]**, one run.

| Test | Result |
|------|--------|
| (d) New playlist with `public: false` (plus A1), then `PUT /playlists/{id}` with `public: false` | Create → `201`, create response `public=false`. `GET` after create → `200`, `public=true`. `PUT /playlists/{id}` with `public: false` → `200`. `GET` after the `PUT` → `200`, `public=true`. The Spotify app still showed "VibeTogether probe (test d)" as **public**. So the `PUT` returns `200` and silently changes nothing. |
| (e) New playlist with `public: false` (plus A1), then `DELETE /me/library` with its URI | Create response: `public=false`. `GET` right after: `public=true`. `DELETE /me/library` → `200`. `GET` after: `public=true`. Right after the `DELETE` the playlist **still appeared** on the owner's public profile; about **25 minutes later it no longer did** (while "(test f)", still in the library, did). So removing it from the library does take it off the profile, with a delay of minutes. |
| (a) rerun: the setup playlist made private **by hand** in the Spotify app, then `GET /playlists/{id}` with a token **without** `playlist-read-private` (granted scopes confirmed) | `200`; `public=false`; items returned, 6 of 6 (`limit=100`, `next=null`). So `GET` reports `public` correctly, and a truly private playlist is readable without `playlist-read-private`. The caveat on (a) above is resolved. |

**What this shows:** Spotify ignores `public: false` when the app writes it, on create and via `PUT /playlists/{id}`; the create response misreports it (`false` while the playlist is public); and removing the playlist from the library takes it off the public profile only after a delay of minutes. A private setting made by hand in the app does stick, and `GET` reports it. The docs (S22, S24) describe the opposite of the first two points.

**Rule for our code (from tests (d) and (e)):** never trust a `2xx` status or the create response for `public`. A `200` from `PUT /playlists/{id}` does not mean the change took effect, and the create response can say `false` for a public playlist. Only a `GET /playlists/{id}` afterwards shows the real value.

#### Probe run 2026-12-15, third run: test (f)

By the project owner, same probe app (definition §14 items 4 and 20). `results.txt` stays local; only these answers were reported. **[Observed]**, one run.

| Test | Result |
|------|--------|
| (f) part 1: new playlist with `collaborative: true` and `public: false` (plus A1) | In the Spotify app the playlist was **public** and appeared on the owner's profile right after creation. (The exact create and `GET` lines were not reported.) |
| (f) part 2: one `PUT /playlists/{id}` with `collaborative: false` and `public: true` | `403`, with an error message matching the documented rule that a collaborative playlist can't be made public (S22). Fallback: `PUT` with `collaborative: false` → `200`; `GET` → `public=true`, `collaborative=false`. `PUT` with `public: true` → `200`; `GET` → `public=true`, `collaborative=false`. App: public, on the profile. |

**What this shows:** `collaborative: true` does not keep a playlist off the profile either. Changing collaborative and public in one call returns `403`, as S22 documents.

#### Probe run 2026-12-17: test (g), reorder on the playing playlist

By the project owner with `tools/spotify-probe` (README, "Test (g)"), phone unlocked, same run conditions as 2026-12-14 (definition §14 item 20). `results.txt` stays local; only labels, status codes and the owner's timings were reported. **[Observed]**, one run.

| Test | What we did | Result |
|------|-------------|--------|
| (g1) | While A1 played: `move A3 A1` (reorder call, `range_start` 2, `insert_before` 1); then `near-end`, `status` | `PUT /playlists/{id}/items` → `200`. A3 shown as next after about **1.5 s** (timed by hand). A3 played at the track change. |
| (g2) | While A3 played: `plan-edit R1 A5 A2 A6` (insert R1 after A3, delete A4, move A5 before A2); then `near-end` and `status` per track | `POST` → `201`, `DELETE` → `200`, reorder `PUT` → `200`. Playback order **R1, A5, A2**, exactly as planned. |

**Queue screen lag:** the phone's queue screen updated the next track quickly, but showed neither the delete (A4 stayed visible) nor the reorder further down (A2 shown after R1 instead of A5), although playback followed the new order. The queue screen can lag for positions beyond the next track. It doesn't affect us: participants see the playlist in our app.

**Owner's reading (2026-12-17):** the threshold set before the run was "shown as next within about 1 s and played at the next change". The 1.5 s was timed by hand, and the owner judged the real delay most likely under 1 s, within hand-timing error. **Decided:** the insert-first edit method (ADR 0005 §8.1 item 9). Accepted cost: if a recalculation lands within about 1.5 s of a track change, one wrong track may play. Not tested: a reorder with the phone locked (T1b covered insert and delete locked).

#### Probe run 2026-12-17: test (h), Spotify Jam, the play queue and the description marker

By the project owner with `tools/spotify-probe` (README, "Test (h)"): 48 calls; Spotify app 9.2.8.2987, Android 16; the host phone plus a second account in the Jam, with "Let others change what's playing" **on**. `results.txt` stays local; only labels, status codes and counts were reported. `X1`, `X2`… are songs the probe didn't pick, numbered by first sighting. Steps 4b, 5b and 5c were added by the owner during the run. **[Observed]**, one run.

| Step | What happened | Playlist (`GET /playlists/{id}`) | Queue (`GET /me/player/queue`) |
|------|---------------|----------------------------------|--------------------------------|
| Baseline | A1 playing | A1–A6 | A2 A3 A4 A5 A6 (5 items) |
| 2 | Guest adds a new song | unchanged | **X1** A2 A3 A4 A5 A6 (X1 right after the playing track, on both phones) |
| 3 | Guest queues a copy of A5 | unchanged | X1 **A5** A2 A3 A4 A5 A6 (A5 twice) |
| 4 | Guest moves X1 below the queued A5 | unchanged | A5 X1 A2 A3 A4 A5 A6 |
| 4b | Guest moves playlist track A4 above A2 | unchanged (matches) | A5 X1 **A4 A2 A3** A5 A6 |
| 5 | Host "Add to queue" | unchanged | A5 X1 **X2** A4 A2 A3 A5 A6 (after the guests' songs, before the playlist part) |
| 5b | Our append: `POST` E1 at the end → `201` | A1–A6 E1 | A5 X1 X2 A4 A2 A3 A5 A6 **E1** (the guest's reorder survives) |
| 5c | Our replace: `DELETE` A3 → `200`, `POST` R1 at 2 → `201` | A1 A2 R1 A4 A5 A6 E1 (matches) | A5 X1 X2 A4 A2 **R1** A5 A6 E1 (our edit lands; the guest's reorder still survives) |
| 6 | Playback | — | Played A1 → A5 (the queued copy) → **X3** → X2 → A4; then queue A2 R1 A5 A6 E1 |

- **Playback follows the queue**, including a guest's move of a playlist track, not the playlist order.
- **The playing URI can differ from the queued URI:** X3 was the song queued as X1 in step 2; it played under a different URI, and X1 left the queue.
- While queued songs played, `GET /me/player` still reported `context` = the test playlist; nothing in it marks a queued song.
- The queue returned up to **9 items** in this run; no maximum is documented (§5 item 18).
- Not part of the test: the owner paused A1 by hand before call 24 and skipped X3 by hand.
- **Step 7, the description marker (ADR 0005 question 11):** returned in the create response, in `GET /playlists/{id}` and in `GET /me/playlists` (listed on page 1), and again about 5 minutes later. All calls `200`/`201`. So the "modified, verified" wording on the reference pages (1.8) didn't stop it for our own playlist.

**Track relinking (docs read 2026-12-17, for the X1 → X3 case).** Spotify's concepts page on track relinking: a track can exist as several instances for different markets; players substitute an available one; apps see it only when they pass `market` on certain read endpoints (including Get Playlist Items), through `linked_from`, which holds the original, and for later operations such as removing from a playlist the original ID should be used. On the Personal tier `linked_from` was removed from the track object (1.4), and the player reference marks it deprecated. **[Inference]** X1 → X3 was most likely relinking, but the run can't prove it. Effects are in ADR 0005 question 12 (c).

### 1.10 Errors, retries and HTTP conventions (2026-12-14)

All **[Verified]** on the cited pages (S38, S42, S45, S47, S48, S55). This is what Spotify documents; how VibeTogether applies it is for the requirements and the stage 3 ADRs (section 6).

**Status codes (S48)**

| Code | Meaning | Spotify's advice |
|------|---------|------------------|
| 200, 201, 204 | Success; 204 has no body | |
| 202 | Accepted, still processing | |
| 304 | Not Modified: the cached copy is current (no body) | Reuse the cached copy (ETag below) |
| 400 | Malformed request | Check the error details |
| 401 | Token missing, expired or invalid | Renew and retry **once** (1.5) |
| 403 | Token valid but lacks the scope, or "the action isn't allowed" | "Retrying won't help" |
| 404 | Resource doesn't exist; for player commands, no active device (S45) | |
| 429 | Rate limit or quota | See "Retries" below |
| 500, 502, 503 | Server or infrastructure problem | Retry with backoff only if the request is safe to repeat |

**Causes of 403 named on the Personal pages.** No page gives a structured field that tells them apart.

| Cause | Scope of the error | Source |
|-------|--------------------|--------|
| User not on the allowlist (body text "the user may not be registered") | Every request for that user | S40, S42 |
| App owner has no Premium | "every request returns 403", for every user | S42, S45 |
| Missing scope | Requests to endpoints that need it; refreshing keeps the original consent, so only signing in again adds it | S42, S43, S45, S48 |
| User not Premium | Player commands | S42, S45 |
| Device doesn't accept commands | Player commands | S45 |
| "the action isn't allowed" | Not specified | S48 |

**Error bodies and branching (S47, S48).** Web API errors: `{"error": {"status": 400, "message": "invalid id"}}`, and some also carry a machine-readable `reason` such as `QUOTA_EXCEEDED`. Token endpoint errors: `{"error": "invalid_client", "error_description": "..."}`. Decide on the HTTP status, the `reason` field and the token endpoint's `error` value; `message` and `error_description` can change, so use them for logs only. The OpenAPI `ErrorObject` (S55, read in full 2026-12-15) has only `status` and `message`, both required; no error schema in the spec has a `reason` field (the only `reason` properties belong to the Track, Episode, Chapter and Album restriction objects, which describe content restrictions, not errors). So `QUOTA_EXCEEDED` is documented only on S38 and S48, and no other `reason` value is listed anywhere.

**Retries**

| Failure | Rule | Source |
|---------|------|--------|
| 429 with `"reason": "QUOTA_EXCEEDED"` | Stop calling the affected endpoints; don't retry automatically; show a clear message; the wait can be much longer than for a rate limit | S38, S42 |
| 429 without `reason` (rate limit) | Wait `Retry-After` seconds; at most "three to five attempts", then treat as failed (S42: "a few times at most") | S38, S42 |
| 401 | Renew the token, retry once; a second 401 means stop (user tokens: reauthorize) | S47, S48 |
| 5xx, network failure | Retry a few times with increasing delay, **only if running the request twice is harmless**; reads are safe | S48 |
| Non-repeatable actions | Don't retry automatically: S48 names Skip to Next, Skip to Previous and **Add Items to Playlist**, because the first attempt may have reached Spotify | S48 |
| Token endpoint 429, 5xx, network | Temporary: keep the tokens, try later | S11, S47 |

S42 adds: "Handle every documented HTTP error and show a clear message to the user", and on a 403, tell the user the likely cause.

**HTTP conventions (S48, S29)**

- Check the status and `Content-Type` before parsing JSON: 204 and 304 have no body.
- `ETag`: send it back as `If-None-Match`; an unchanged resource returns 304.
- Pagination: `limit` and, where supported, `offset`; follow the `next` URL as returned (`null` on the last page).
- Timestamps: date-time fields such as `played_at` are ISO 8601 in UTC; the `timestamp` in Get Playback State is Unix milliseconds; `release_date` has a `release_date_precision`.
- Refresh the access token about one minute before it expires (S29, S10).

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
| Third-party licences *(row added 2026-12-14)* | The Android SDK bundles **Jackson** ("Apache (Software) License, version 2.0") and **Google Gson** ("Apache License, Version 2.0"). The page sets no rule for Web API-only apps; an app that ships the SDK redistributes these components, so their licence notices apply. **[Verified]** list; **[Inference]** obligation. | S54 |
| Personal tier (formerly Development Mode) | The host is a Spotify user of our app, so they count toward the 5-user limit unless they are the app owner, who doesn't count (confirmed 2026-12-14, see 1.1). **[Inference]** | S9, S40 |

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
| Stability | Stable, but Personal-tier limits | Beta |

**Which parts of VibeTogether need which:**

| Feature | Needs | Why |
|---------|-------|-----|
| Each participant logs in with Spotify | Web API OAuth (Auth Code via Edge Function, or PKCE) | Tokens must reach the server. |
| Fetch top tracks, recently played | **Web API** | Only available there. Server-side, per participant. |
| Build the shared artist list | Our backend | Spotify has no such feature. |
| Artist names for selection | **Web API**, from track objects already fetched | *(2026-12-07)* Names only, no images and no extra calls (requirements FR-ART-01). Attribution and link-back rules still apply to names. |
| Create, edit, save and remove the session playlist | **Web API** (1.6) | Server-side with the host's token. |
| "Save to my Spotify" for participants | **Web API** (`PUT /me/library`) | Server-side with the participant's token. |
| **MVP live playback on the host's phone** | ~~Web API Player endpoints **or** App Remote (1.7)~~ **Web API Player endpoints** (1.7) | ~~Architecture ADR. Web API: not beta, server-side, but async ordering. App Remote: local and in sync, but beta and a community Flutter package.~~ **Resolved 2026-12-15 by [ADR 0001](adr/0001-playback-mechanism.md):** Web API Player endpoints called from Edge Functions; no App Remote. |
| Show "now playing" to all participants | App Remote on host, or Web API `GET /me/player` | Either; synced through Supabase Realtime. *(2026-12-06: MVP shows it on the host's screen only; all participants is a future idea.)* |

**[Inference]:** Live playback is now in the MVP (D1 revised). Everything except playback is Web API only. ~~Whether the Android SDK enters the MVP depends on the playback ADR.~~ **Resolved 2026-12-15 by [ADR 0001](adr/0001-playback-mechanism.md):** Web API Player endpoints from Edge Functions; the Android SDK is not in the MVP.

---

## 4. Developer Policy, Terms and Branding rules relevant to us

Sources: [Spotify Developer Policy](https://developer.spotify.com/policy), effective 7 January 2027 (S16, "§"), and [Spotify Developer Terms](https://developer.spotify.com/terms), last updated 2026-12-08 (S20, "T"). Both apply to existing developers from **2027-01-07** and to new developers from sign-up (S36); they replace the Policy of 15 May 2025 and Terms Version 10 (15 May 2025), which this section was first checked against on 2026-12-01. **Re-checked 2026-12-12:** every Policy section number cited in 4.1 and 4.2 is unchanged; changes in wording and new sections are marked *2026-12-12* in the rows and listed after the 4.2 table. Terms section numbers changed: see 4.3. The Policy delegates data handling to the Terms, so section 4.3 is the stricter, more detailed source.

### 4.1 Storing and handling data

| Rule | What it says | Meaning for us |
|------|--------------|----------------|
| §I.1.1 Transparency | Privacy policy describing how user data is accessed, used, processed and disclosed. Only request and process data needed for the app. No emails without consent. | We need a privacy policy, even for a portfolio app. Request the minimum scopes. *(2026-12-17, checked: §I.1.1 says "Only request and process the data that is needed to operate your SDA" (S16); S42 says to request only the scopes the app needs. Our justification for `playlist-read-private` (ADR 0005 §8.1 item 10): needed to read the session playlist past 100 items before every app edit and to find it after a lost create response; requested from everyone because any participant can become host; used for nothing else, and nothing from other playlists is stored or logged. The privacy policy states this.)* The privacy policy and the join notice must say that session members see which artists a participant voted for and which tracks come from their music ("Track sources", D11). |
| §I.1.2 User control | Data may be stored "as long as is necessary." Users must have an easy way to disconnect at any time. On disconnect, **delete their personal data** and stop processing. *2026-12-12:* now says "within five (5) days of disconnection". | A "Disconnect Spotify" action that deletes tokens and the user's listening data. Fits the plan to delete session data when a session ends. |
| §I.1.4 Security | Industry-standard security, including at third parties we use (Supabase). | RLS, server-side tokens, as already planned. |
| §III.9 No transfer | No transferring data to another service, except users moving their own data. *2026-12-12:* the exception now covers a user's own personal data or own playlist metadata. | Do not export listening data anywhere else. |
| §III.13 No analysis | Do not analyse Spotify Content "for any purpose," including "creating new or derived listenership metrics," user metrics, or "building profiles of users." | **Risk to discuss.** Weighting artists from several people's listening could be read as a derived metric. **[Inference]:** keep computation per session, ephemeral, used only to build that session's playlist, never stored as long-term taste profiles or shown as stats. **Decided (stage 2, 2026-12-02):** see "Internal ranking score" below this table. |
| §III.14 No scraping, no ML/AI | No crawling or scraping ("whether manually or by automated means"), and no training or ingesting Spotify Content into ML/AI models. | The language detection must be rule-based (e.g. Unicode script), not an ML model fed Spotify data. Sending artist names to an LLM is a grey area; avoid. |
| §III.10 Business or public use | Not for business use or public playback (bars, stores). *2026-12-12 wording:* "Do not build products or services which are targeted for use by businesses, such as in-store or by retail employees." | A private group of friends is fine. |
| §III.4 Webcasting | No non-interactive webcasting (one source to many simultaneous listeners). | Playing on the host's phone in the room is normal use. Streaming audio to each participant's phone would not be. |
| §III.11 Core experience | Must not mimic or replace a core Spotify experience; must add independent value. | Our value is the group taste blend. Spotify's own "Blend" / Jam exist, so the portfolio story should stress what's different. |
| §III.8 Children | No products aimed at children. *2026-12-12:* also block known child users. | Fine. |
| §III.3 Agents and assistants *(row added 2026-12-12)* | "Do not create an agent or assistant (including any AI agent or AI assistant)", and no voice, eye, haptic or gesture control of Spotify. | VibeTogether is neither; no voice or gesture control. |
| §III.2 Games *(row added 2026-12-12)* | No games, including trivia quizzes. | Not a game. |

**Internal ranking score (decided in stage 2, 2026-12-02).** To choose and order tracks within an artist, the build combines each track's ranks across all participants and all three time ranges into one score. The artist weight is designed so the same score, aggregated per artist, can be added as an "intensity" component; its factor is a named constant that starts at **0 (off)** and is only turned on after the simulation harness shows results. Both the track score and any artist intensity component are bound by five limits:

1. Computed in memory during a build only, then discarded.
2. Never stored in the database.
3. Never shown to anyone (including in "Track sources").
4. Never exported or sent anywhere.
5. Used only to select and order tracks within the current session.

**Conscious risk decision (2026-12-02). [Inference], not legal advice.** Under a strict reading of §III.13's "for any purpose", any playlist built from listening data involves some analysis, including counting overlap and choosing top tracks, so no design option is risk-free. We accept that risk on these grounds: the app uses Spotify data only to operate its core feature (T III.1.3, formerly III.1.ii, "for the sole purpose of operating the SDA"), it creates no data product (nothing is kept, shown as statistics, profiled or shared), and the five limits above contain the risk. Any change to the limits needs a new decision.

The Policy itself gives no retention periods or cache limits; those are in the Terms (section 4.3).

### 4.2 Display and branding

| Rule | What it says |
|------|--------------|
| §II.4.1 Attribution | Spotify content shown must be clearly attributed with the Spotify Marks per the Branding Guidelines. |
| §II.4.2 Link back | Metadata and cover art must link back to the item on Spotify. |
| §II.4.3 Not standalone | Metadata/cover art must not be offered as a standalone product. |
| §II.5 Streaming display | When playing, show the relevant cover art and metadata. |
| §II.1 Endorsement | Do not imply Spotify or any artist endorses the app. |
| §II.3 Misleading use | Do not confuse anyone about which artist, creator or user is associated with Spotify Content. (Relevant to Demo Mode personas (postponed to after the MVP, 2026-12-16) and, if added later, manual language corrections: we must never show content under the wrong artist.) |
| §VI.2 Naming | App name must not start with "Spot" or be confusable with Spotify. "VibeTogether" is fine. |
| §IV.2 Commercial | A streaming app may not be commercial (no selling, ads, in-app payments). Fine for a portfolio project. |
| §II.4.4 Classifiers *(added 2026-12-12)* | "You must comply with relevant local laws and regulations on age and content classifiers": show required age and content classifications and don't alter them. |
| §VI.4 Visually distinct *(added 2026-12-12)* | "Your SDA must be visually distinguishable from the Spotify Service." The same section says the SDA "must not adopt an overall look-and-feel, color scheme, typography, layout, or interface design" of Spotify (our fetch quoted this clause without its full sentence), and Spotify can require changes. *2026-12-14:* the section names the forbidden typefaces: **Spotify Mix** and **Spotify Circular**, or "any other proprietary Spotify typeface". |
| §VI.3 Wrapped *(added 2026-12-12)* | "Wrapped" and confusingly similar names may not be used without written permission. |
| §VII.1.2 Contact email *(added 2026-12-14)* | Register "with an actively monitored email address"; access "may be removed or restricted" if Spotify can't reach the developer. |

**Policy re-check (2026-12-12, S16 effective 7 January 2027).** Section III is still the list of prohibited applications, 1 to 14: ringtones/alarms (1), games including trivia (2), agents or assistants including AI, and voice/eye/haptic/gesture control (3), non-interactive webcasting (4), integration with other services' streams or content such as lyrics (5), syncing recordings with visual media (6), segueing/mixing (7), children (8), transfer of data (9), business or public use (10), core experience (11), news media or commercial offers (12), analysis (13), crawling/scraping and ML/AI (14). II.2 now reads "Don't artificially increase, or claim to artificially increase, play counts, follow counts" and similar metrics (bots, paid arrangements, other manipulation). II.4.1–II.4.3 and II.5 match the rows above; II.4.4 is new. Section VII (Access, usage and quotas) says Spotify may apply quotas (VII.3.1) and that business entities may apply for extended access (VII.3.2). We compared against our 2026-12-01 notes, not the full old text, so a change in a section we never recorded would not show here.

**Policy re-check (2026-12-14).** I.1.1, I.1.2 (delete within five days of disconnection), III.3, III.13, III.14, VI.4 and VII re-read: they match the 2026-12-12 notes above, apart from the two additions (VI.4 typefaces, VII.1.2 email). The Policy says nothing about error handling or accessibility.

### 4.3 Developer Terms (data, storage, licence)

Source: [Spotify Developer Terms](https://developer.spotify.com/terms) (S20), Developer Terms, last updated 2026-12-08, effective for existing developers 2027-01-07 (S36), re-checked 2026-12-12. First checked 2026-12-01 against Version 10 (effective 15 May 2025), when the full Terms including Section IX.4 to the end and Appendix A were read. All rows **[Verified]**. Rows are paraphrases with short exact quotes, not a verbatim copy. **Old number** shows the Version 10 number where it changed.

**Note on sub-item labels (updated 2026-12-14).** The Markdown version of the Terms page ("the complete Markdown version of https://developer.spotify.com/terms", supplied by the project owner on 2026-12-14) uses nested numbered lists, so items below a numbered subsection carry **arabic numerals**: IV.2.1.1, IV.2.1.2, IV.3.1.1, IV.2.4.2 and so on. The rendered page shows no list markers, which is why the 2026-12-12 check could not read them; our own fetch also returned plain "1.", "2." for these lists, which matches. Earlier drafts used letters (IV.2.1.a) or "sub-label unverified"; both are replaced.

| Section | Old number | What it says | Meaning for us |
|---------|------------|--------------|----------------|
| T III.1.1 | III.1.i | The licence covers SDAs that follow the Branding Guidelines, on Approved Devices, under the Developer Policy, "for private personal use by you or your end users." | A friends-only portfolio app fits. Anything public or commercial would not. |
| T III.1.3 | III.1.ii | Spotify Content may be used only "for the sole purpose of operating the SDA." | No reuse of data for anything else (e.g. analytics for the portfolio). |
| T IV.2.1.1 | IV.2.1.i | No crawling or scraping, and no using the Platform or Spotify Content "to train, fine-tune, or otherwise improve a machine learning or AI model." | Same as Policy §III.14: rule-based language detection only. |
| T IV.2.1.2 | IV.2.1.ii | No modifying or derivative works of Spotify Content. "You may adjust the size of metadata or cover art as necessary." | Cover art may only be **resized**. No crops, blurs, overlays. (The coordinator's note once cited this as IV.2.2.ii; IV.2.2 is "Unauthorized access", re-confirmed 2026-12-12.) |
| T IV.2.5 | | "Transfer to third parties": no transfer of Spotify Content or derived data to ad networks, ad exchanges, data brokers or other advertising or monetisation tools, even with consent. Transfers to data processors only as necessary to provide the SDA. | Supabase as our host is fine. No analytics/ads SDKs that receive listening data. |
| T IV.3.1.1 | IV.3.1.i | No persistent copies, storage, compilations or databases of Spotify Content unless the Terms allow it. **2026-12-12 wording:** temporary storage is allowed only "to the extent it is essential for the immediate operation, performance, or delivery of your SDA, or as required by law", and "you must promptly delete such Spotify Content once those specific needs are met". "You may not store Spotify Content indefinitely." Use reasonable efforts to show "the most up to date data available through the Spotify Platform" and delete older data. (Version 10 said "other than as strictly necessary to operate your SDA"; that phrase is no longer in IV.3.1.) | **Key constraint for the data model.** Store only what a live session needs and delete it when the session ends. No permanent artist catalogue. Per-artist language corrections would need a justified retention rule (corrections moved to Later on 2026-12-07; D10 records the planned rule). |
| T IV.3.1.2 | IV.3.1.ii | Spotify Personal Data is stored and deleted per Section V. | |
| T IV.3.2 | | Caching only "as strictly necessary to enhance the performance of your SDA and its functionality", and only for (i) metadata and cover art or (ii) Premium-only Conditional Downloads. | Only temporary caching of metadata and cover art. Audio is never cached. |
| T IV.4 *(new on 2026-12-08)* | | **AI-Assisted Development Tools.** **IV.4.1:** only Documentation, Sample Materials and APIs may be entered into an AI-assisted development tool, "for the sole purpose of assisting you in the development of your SDA"; no other Spotify Content. **IV.4.2:** Platform elements sent to a third-party AI tool provider must not be kept or used beyond the immediate processing session, used to train, fine-tune or otherwise improve any ML or AI model, or further disclosed. **IV.4.3:** on request, disclose which AI tools were used, for what, and provide documentation of compliance. **IV.4.4:** the developer stays responsible for their use of any AI tool. | Applies to how we build VibeTogether with AI assistants (this repo is built with one). No Spotify Content (API responses, real listening data, cover art) goes into an AI tool, the repo or chat; docs and API shapes are fine. Workflow rules not decided yet (open item: definition §14 item 17). |
| T V.8 | | A working, easily accessible way to disconnect Spotify at any time, explained to users; on disconnect, delete and no longer request or process that user's Spotify Personal Data "within five (5) days of disconnection." *(2026-12-12: the five days are now in V.8 itself; Version 10 had them only in Appendix A.5.)* | A "Disconnect Spotify" feature is mandatory, not optional. |
| T V.10 | | Industry-standard security before using the Platform, including for third parties we use. | |
| T V.12 | | A privacy policy shown to end users "before they install or sign up to your SDA." It must cover data collected, use, sharing, contact, and cookies. | The privacy policy must be shown **before sign-up**, so it is an MVP screen/link, not a later add-on. |
| T IX.7 | | No suggestion of partnership or endorsement by Spotify without written approval. | |
| T IX.8.5 | | Spotify may suspend or end access to the Platform or to individual permissions unused for 90 days, with or without notice. | If the demo app sits idle for 3 months, the real Spotify integration may stop working. Plan to log in now and then. |
| T IX.8.7 | | On termination, stop using the Platform and delete all Spotify Content (including Spotify Personal Data), including on servers. | |
| T IX.4–IX.6, IX.9–IX.11, X | | Export control and sanctions, assignment, third parties, severability, governing law with class-action and jury-trial waivers, no waiver, arbitration agreement (headings re-confirmed 2026-12-12). | Legal boilerplate; no design impact. |
| T VI.7.2 | | A business entity that reaches a quota limit may apply for extended access (no numbers). | The Business tier (1.1); not for us. |

**Further facts from the 2026-12-08 Terms (added 2026-12-12 at the project owner's request, each checked against the page).** "Version 10?" says whether our 2026-12-01 notes show Version 10 already had it. We cannot re-read Version 10 itself (the archive copy is not reachable from our tools), so **can't tell** means it is not in our notes, not that it is new.

| Section | Version 10? | What it says | Meaning for us |
|---------|-------------|--------------|----------------|
| T II (Definitions) | Likely new: the term is used by the new IV.4 and is not in our notes | "AI-Assisted Development Tool" explicitly covers "large language model-based coding agents and integrated development environment extensions". | Covers the AI assistants used to build this repo (see IV.4). |
| T III.4 (Sample Materials) | Can't tell | "Sample Materials" include "code snippets, AI prompts, ready-made templates". | Spotify's own sample prompts may go into an AI tool (IV.4.1). |
| T IV.2.4.2 ("Improper use") | Can't tell | No "making excessive service calls that are not strictly required for the proper functioning of your SDA". | Fits the existing plan to fetch each participant's data once and avoid bursts (client review §1). |
| T IV.3.1.1 | New with the rewritten storage clause (our Version 10 note had only "keep current, delete older data") | Temporarily stored Spotify Content: "you must promptly delete such Spotify Content once those specific needs are met" (also recorded in the IV.3.1.1 row above). | |
| T V.4 (consent) | Can't tell | Users may consent to sharing "certain categories of Spotify Personal Data" for specific purposes, "those categories selected by you in advance". For other Spotify Personal Data, the developer needs "explicit consent from the user who provided the data to us" before using it for anything other than displaying it back to that user in the SDA. | Session members see other participants' votes and track sources (D11, FR-SES-06). |
| T V.11 (end user agreement) | Can't tell | "You must display and require end users to agree to an enforceable end user agreement" with at least five terms (V.11.1–V.11.5): warranty disclaimers on Spotify's behalf; no modifying or derivative works of the Platform, Service or Content; no decompiling or reverse engineering "to the full extent allowed by law"; the developer is responsible for its products and third-party (e.g. Spotify) liability is disclaimed; Spotify is a third-party beneficiary entitled to enforce it directly. | The MVP plans a privacy policy (FR-ACC-01) but no end user agreement. **Decided 2026-12-15 (definition §14 item 16): a conscious gap.** No end user agreement in the MVP, because the app is a private portfolio project used only by the owner and up to 5 invited, allowlisted users on the Personal tier, not released to the public. Accepted: from 2027-01-07 this does not meet V.11 once invited users connect their Spotify accounts; the practical risk is judged low. Before any wider release (any user beyond the invited allowlist, or a move to the Business tier) an agreement with at least V.11.1–V.11.5 is added, accepted actively at sign-up next to the privacy policy, with the accepted version and date stored (requirements §10). |
| T V.12 | Version 10 had it | Privacy policy before install or sign-up (row above). | |
| T VI.1 (Security Codes) | Can't tell for the base rule (Policy §VII.2 has a similar one); the AI part is likely new | "You must use a separate Security Code for each SDA. You may not use more than one Security Code for each SDA." (VI.1.2). "You are fully responsible for all activities that occur using your account and Security Codes" (VI.1.4), including activity by an AI-Assisted Development Tool. | One Client ID for the real app; the probe app is a separate SDA with its own (stage 3 probe notes). |
| T VI.3 (App Reviews) | Can't tell | "We may review your SDA for compliance with the Developer Agreement from time to time, in our sole discretion", and may ask for access. | |
| Appendix A ¶5 (Account Linking) | Partly: our notes had "tell users what data is accessed and why", easy disconnect, stop access, delete within five days. Can't tell for the responsibility statement | The linking request must state "the Spotify Personal Data Developer will access and the purposes of that processing", and "that Developer, not Spotify, is responsible for its processing of that data under Developer's own privacy policy". On disconnect: "immediately stop accessing" and delete "within five (5) days". | The Spotify connect screen text. |
| Appendix A, Annex II (security measures) | Can't tell (our notes had only the general A.6 security duty and the 24-hour notice) | Encrypt "Spotify Content and tokens in transit (TLS 1.2 or higher)" and, "where stored, at rest"; "limit access to those who need it"; "require multi-factor authentication on your developer account and on administrative access" to relevant systems; "promptly remediate known vulnerabilities"; "You must not embed client secrets in code distributed to end user devices" or public repositories, and where a secret can't be kept confidential use the flow the Documentation designates "(e.g., PKCE)"; "Spotify may require you to rotate any Security Code at any time"; report Security Incidents, expressly including a compromised token, Security Code or developer account, to security@spotify.com "within twenty-four (24) hours"; on discontinuance or Spotify's request, "immediately delete all Spotify Content (including Spotify Personal Data) and tokens". | D2 already keeps the secret server-side (Authorization Code flow in an Edge Function). MFA on the developer account: done 2026-12-14 (2-step verification at accounts.spotify.com on the owner's regular account, although Spotify's 2-step verification help page still says it is "only available to Spotify for Artists users right now"; definition §14 item 18). Other items: see possible impacts in PR 9. |

**Appendix A (Data Protection Appendix)** applies to anyone who processes Spotify Personal Data. Read in full on 2026-12-01; key lines below (paraphrased, quotes exact). On 2026-12-12 paragraphs 5, 6 and 9 and Annex II were re-checked (notes in those rows and in the added table under 4.3); A.2–A.4 and A.8 were not re-read. The source text has two apparent typos ("Spotify Party" in A.4, "Personnel Data" in A.8), reproduced here as their evident meaning.

| Section | What it says |
|---------|--------------|
| A.2 | We are an **independent controller** and must meet GDPR-level obligations wherever we are. |
| A.3 | Transfers outside the EEA/UK must be lawful (EU SCCs). Retention is "As set out in your privacy policy." |
| A.4 | Process "only as is strictly necessary for the provision of your SDA." Notify Spotify immediately of a breach or suspected breach. |
| A.5 | (a) Tell users what data is accessed and why. (b) Easy disconnect. (c) On disconnect or Spotify's request, stop access and "delete the applicable Spotify Personal Data in your possession or control within five (5) days." | *(2026-12-12: still paragraph 5, "Account Linking"; see the added table under 4.3.)*
| A.6 | Appropriate technical, administrative and organisational security measures. | *(2026-12-12: paragraph 6 is now "Information Security Practices" and also holds the 24-hour notice; Annex II lists the measures.)*
| A.8 | No processing outside the Developer Agreement, and no making Personal Data available "for any valuable consideration (monetary or otherwise)." |
| A.9 | Notify security@spotify.com "without undue delay (and in any event within twenty-four (24) hours)" of suspected loss or unauthorised access. | *(2026-12-12: this notice is now in paragraph 6 and Annex II item 4; paragraph 9 is now "Indemnity". The page numbers the appendix paragraphs 1–10, not "A.1" etc.)*

**[Inference] for VibeTogether:**

- **Deletion within 5 days of disconnect** is a hard requirement. Simplest compliant design: delete immediately and synchronously on disconnect (tokens, listening data, session rows), with a scheduled cleanup job as a safety net.
- Session data should be deleted when the session ends, which satisfies "no indefinite storage" and "strictly necessary."
- Our privacy policy must state retention periods, because A.3 points to it.
- **Demo Mode (decided, D18 in `docs/project-definition.md`; postponed to after the MVP on 2026-12-16, design kept in definition §10):** the demo uses real artist names and track titles **typed by hand** (from the author's knowledge or Wikipedia), never fetched from the Spotify API or copied from the Spotify app, with no Spotify IDs, audio or lyrics, and **generated covers** drawn in-app. Our reading (not legal advice): hand-typed public facts are not "Spotify Content", so T IV.3.1.1 (no stored compilations) and the attribution and link-back rules (§II.4, section 4.4) do not apply to demo screens. Because demo screens carry no Spotify content, they also carry no Spotify branding. What still applies: no implied endorsement by artists (Policy §II.1) and no confusion about which artist is associated with content (§II.3), so demo data is clearly labelled as demo data. If the demo ever shows real Spotify cover art or data pulled from the API, all of section 4.3 and 4.4 applies again.

### 4.4 Branding Guidelines

Source: [Design & Branding Guidelines](https://developer.spotify.com/personal/documentation/design) (S21), checked 2026-12-01, **re-checked 2026-12-12** (every row below confirmed) and **2026-12-14** (every row confirmed again; the colour section still has no scope text, unlike sections that open with "When does this apply?"). No date on the page. All rows **[Verified]**: rows are paraphrases with short exact quotes.

| Topic | Rule |
|-------|------|
| Attribution | Any Spotify metadata (artist, album, track names, artwork, playback) "must always be accompanied by the Spotify brand," using the logo, in browsing and playing views. |
| Logo | Use the full logo (icon + wordmark); icon alone only when space is short or the brand is established. Green logo only on black or white; otherwise monochrome (black on light, white on dark). Clear space (the page calls it the "exclusion zone") = half the icon's height. Minimum 70px (logo) / 21px (icon). Never rotate, stretch, recolour, or use in a sentence. Official logo files are downloadable from the page. |
| Cover art | Only Spotify-provided artwork, in original form: no cropping, animation, distortion, blur, overlays, text or controls on top. Corner radius 4px (small/medium screens) or 8px (large). Omitting artwork is OK when space is short. |
| Linking back | Metadata and playback must link to Spotify, opening the Spotify app when installed. Button text: "OPEN SPOTIFY", "PLAY ON SPOTIFY" or "LISTEN ON SPOTIFY"; "GET SPOTIFY FREE" if not installed. |
| Metadata | Show names as Spotify provides them, legible and unaltered. Truncation allowed if users can see the full text. Design for 25 chars (playlist/album), 18 (artist), 23 (track). Show explicit badges using the `explicit` field (required in South Korea). |
| App name and logo | Name must not include or sound like "Spotify"; "for Spotify" is acceptable without implying endorsement. Our logo must not use Spotify Green, the circle, or the waves. No co-branding. |
| Fonts | Platform default sans-serif, then Helvetica Neue / Helvetica / Arial. |
| Playing views *(row added 2026-12-12)* | Recommended: "Extract artwork color for background"; "If not possible, use Spotify color #191414." The section also covers Spotify Free restricted actions, upgrade information, podcast playback and a "Like" icon. *2026-12-14:* the same section says "It is recommended that no play controls other than play/pause are provided in your app", because Spotify Free restricts some actions. Any extra control must be disabled or hidden when restricted (using the `PlaybackRestrictions` values from the API), and a progress bar must read as information only, with no hint that users can seek. |
| Colours outside the palette *(row added 2026-12-12)* | Under the heading **"Using our colors"**, a DON'T caption: "Don't introduce new colors outside our brand palette". Other captions there: "Do get creative with surprising color combinations", "Do choose colors with high contrast to ensure accessibility", "Don't use over-saturated colors for CMYK printing". The section's intro begins "While embracing a much more colorful language in our brand communications, Spotify Green is our resting color" and says Green is "used whenever Spotify's voice needs to be recognizable". **Scope as written:** the section has no "When does this apply?" text and names no asset or app; it talks about Spotify's own "brand communications". The page does not say whether the rule binds the developer's whole app UI or only Spotify brand elements. Elsewhere, colour rules are scoped to the Spotify logo ("Which color logo to use", "Logo misuse") and to playing-view backgrounds (above). Related: Policy §VI.4 requires the app to be visually distinguishable from Spotify, including its colour scheme (4.2). |

**[Inference] for VibeTogether:** Every screen that shows artist names or art (shared artist list, voting, preview playlist) needs Spotify attribution and links back to Spotify. The final playlist screen gets an "OPEN SPOTIFY" button. Our app's colour palette should avoid Spotify Green as the primary colour.

### 4.5 Accessibility guidelines (added 2026-12-14)

Source: [Accessibility](https://developer.spotify.com/personal/documentation/accessibility) (S53). Guidance for developers, grouped as "Quick Wins" (recommended), "Medium-term Wins" and "Intensive Wins" (strongly recommended). None is stated as a requirement of the Terms or Policy. All rows **[Verified]**, paraphrased.

| Topic | Guidance | Already in NFR-A11Y-01? |
|-------|----------|-------------------------|
| Colour contrast | 4.5:1 for text and background; **3:1 for essential UI icons** (WCAG) | Text yes; icons no |
| Touch targets | At least 44×44 points on iOS and **48×48 on Android** (the page cites Apple's guidelines, not WCAG) | Yes (48 dp) |
| Colour alone | Don't convey important information by colour alone (WCAG 1.4.1) | Yes |
| Buttons | Icon-only buttons need labels; **a disabled button should say why it is disabled** | Labels yes; disabled reason no |
| Animations | Honour the system reduce-motion setting; **at most three flashes per second** (WCAG 2.1); let users pause or hide animations | No |
| Order of actions | Least destructive option first (the rule is recorded; the page's example is not relied on, as the project owner found it inconsistent) | No |
| Headers | Mark headings as headings; don't skip levels | No |
| Modality | Users control opening and closing dialogs; dialogs give screen readers the right information and manage focus | No |
| Alt text | Images need alt text; decorative images an empty one (cover art not mentioned) | Partly (labels on controls) |
| Navigation, grouping, semantics, states | Consistent labelled navigation; lists for groups; elements expose name, role, value and state; announce state changes | Partly |
| Testing | Manual testing with a screen reader is essential; automated tools catch only a small share | Widget tests only |

**[Inference]:** Our NFR-A11Y-01 already covers the numeric minimums. The rest is input for the requirements decision and the UI/UX stage (stage 4, section 6.3).

---

## 5. Open questions to verify later

1. ~~Custom-scheme redirect URIs~~: no longer blocking, D2 uses an HTTPS Edge Function redirect.
2. ~~Does the Artist object still include `genres` and `images`?~~ Answered 2026-12-06: `images` yes; `genres`, `followers`, `popularity` deprecated (section 1.4).
3. Web API Player endpoints require Premium (S25, verified). Still open: does App Remote require Premium, and what exact error does each mechanism return for a free host? (Test.)
4. Exact Personal-tier quota numbers (not published, S9, S38).
5. ~~Is `GET /me/top/{type}` limit/time-range unchanged?~~ Answered 2026-12-01: max 50, three time ranges (S31, section 1.4).
6. ~~Test on the Personal tier (formerly Development Mode): `DELETE /me/library` and `PUT /me/library` with a playlist URI (1.6).~~ Observed 2026-12-14: both return `200` on the owner's playlist (1.9 T4). Still open: `PUT /me/library` by a participant on someone else's public playlist.
7. ~~Test: how the Spotify client behaves when the playing playlist is edited (1.7).~~ Observed 2026-12-14 (1.9 T1–T3).
8. ~~Test: does `GET /me` work without `user-read-private`?~~ Answered in the docs 2026-12-14: it needs no scope (S26, S29, S34, S55; 1.8); confirm when we first call it. Still open: does `GET /playlists/{id}` on the user's own private playlist work without `playlist-read-private`? (1.8) To be tested with the probe: definition §14 item 20 (a).
9. ~~Test: which of `user-library-modify`, `user-follow-modify`, `playlist-modify-public` does `PUT`/`DELETE /me/library` with a playlist URI actually need?~~ Answered in the docs 2026-12-14: only `playlist-modify-public` (S26, S55; 1.8). Not yet observed with a token that lacks the other two.
10. Was the artist-albums `limit` really lowered from 50 in February 2026? (1.4; no design impact.)
11. Do the image URLs of album cover art (used while listening, FR-NOW-01) expire like playlist image URLs? Only playlist images are documented as expiring "in less than a day" (S33; 1.6). Treat every image URL as temporary until known.
12. Which `reason` values exist besides `QUOTA_EXCEEDED`? **2026-12-15:** the full OpenAPI spec has no `reason` in any error schema (S55; 1.10), and no page lists one for 403 (allowlist, owner Premium, scope, user Premium, device). Treat `QUOTA_EXCEEDED` as the only documented value; the 403 causes can't be told apart from the response.
13. **Not verified on 2026-12-14:** the live llms.txt (only a stored copy of 2026-12-01 with two links could be read, S56). ~~The OpenAPI schemas cut off in our read~~ answered 2026-12-15 by the project owner's full read (S55; 1.4, 1.6, 1.8, 1.10).
14. **Dashboard checks for the project owner (2026-12-14):** for the VibeTogether app, the "Web API tier" shown on the overview (S6, S37), the refresh token lifetime (S7), and whether app scopes need configuring there. Also Policy §VII.1.2: the developer account email must be actively monitored (4.2). Tracked as definition §14 item 19.
15. ~~**A playlist over 100 tracks (open, not decided; 2026-12-15).**~~ **Closed 2026-12-17** (ADR 0005 §8.1 item 10): `playlist-read-private` is requested from everyone, and longer playlists are read page by page with `GET /playlists/{id}/items`; no cap on Extend. `GET /playlists/{id}` returns at most 100 items in its `items` page (probe test (a), 1.9). The rest is behind the `next` link, which likely points to `GET /playlists/{id}/items`, and that endpoint needs `playlist-read-private` (S26, S55). So the "retry an append whose response was lost" read (requirements §11) covers up to 100 tracks without the scope. Whether longer session playlists need it is a later decision.
16. ~~**`public: false` not applied (2026-12-15, 1.9).**~~ **Closed 2026-12-15.** Confirmed by tests (d) and (e): ignored on create and via `PUT /playlists/{id}`; the create response says `false` while `GET` says `true`. `DELETE /me/library` (`200`) takes the playlist off the public profile only after some minutes. Test (f): `collaborative: true` doesn't keep it private either, and a combined collaborative/public change returns `403` (S22). **Decided (D23 revised 2026-12-15):** the session playlist is public and on the host's profile during the session; we still send `public: false` on create; at session end, save on → `PUT` with `public: true`, then `GET` to confirm; save off → `DELETE /me/library`.
17. **Open (2026-12-17, ADR 0005 questions 10 and 11):** (a) does `DELETE /playlists/{id}/items` by URI remove every copy of a URI that appears more than once, and what happens to the playing track if it is one of them? Not stated in the docs (1.6). **Not blocking** since question 10 was answered with "never delete a URI that has another copy" (2026-12-17). ~~(b) Is a description we set on our own new playlist returned?~~ **Answered 2026-12-17 by probe test (h): yes** (create response, `GET /playlists/{id}`, `GET /me/playlists`, and again 5 minutes later; 1.9).
18. ~~**Spotify Jam and the play queue (open, 2026-12-17; ADR 0005 question 12).**~~ **Closed 2026-12-17** (ADR 0005 §8.1 item 16): a Jam is an accepted cost; the queue isn't read; the host gets a hint to turn off "Let others change what's playing". Spotify's support page "Start or join a Jam" (<https://support.spotify.com/us/article/jam/>, read 2026-12-17; not yet in Sources): Premium hosts a Jam; Free users join in person; guests add songs to the queue and, unless the host turns off "Let others change what's playing", play, pause, skip and rearrange the play queue. The page describes the play queue, not a playlist. Per a Spotify staff post on the developer forum (the owner's source, not a docs page), there is no Jam API. `GET /me/player/queue` (`user-read-playback-state`) returns `currently_playing` and `queue`, with no field marking hand-queued items and no stated maximum; the API can add to the queue but not remove or reorder. To answer with probe test (h): where a guest's or the host's queued song goes, whether the queue read can tell it apart from the playlist's continuation, how many items come back, and what `GET /me/player` shows while it plays. **Probe test (h) ran 2026-12-17 (1.9):** queued songs never enter the playlist; playback follows the queue, and a guest's reorder survives our edits; a queued song played under a different URI (likely relinking); up to 9 queue items seen. Still open: the decision (ADR 0005 question 12).

---

## 6. Inputs for later stages (recorded 2026-12-14)

Facts from the 2026-12-14 re-check that later stages must use. They are **not decisions**. Requirement changes that follow from them are proposed to the project owner separately and go into `docs/requirements.md` (§11 for stage 3 ADR inputs) only once decided.

### 6.1 Stage 3 ADRs

| Topic | Input | Source |
|-------|-------|--------|
| Error handling | Handle every documented error per the OpenAPI responses; branch only on structured fields (HTTP status, `reason`, the token endpoint's `error`), never on `message` or `error_description`. | S42, S47, S48, S55 |
| 403 causes | A 403 has at least six documented causes and no structured field separates them (1.10). The allowlist is checked on every call. Any rule that reads a 403 as "not on the allowlist" must allow for the owner's Premium lapsing (every user gets 403) and for a missing scope. | S40, S42, S45, S48 |
| Retries | Quota 429: no automatic retry. Rate-limit 429: `Retry-After`, 3–5 attempts at most. 5xx and network: only requests that are harmless to repeat; Add Items to Playlist is named as one not to retry. | S38, S48 |
| Refresh tokens | Rotation invalidates the old refresh token; `invalid_grant` also covers "already replaced", so two parallel refreshes for one user can produce a false `invalid_grant`. Spotify's browser guide serialises refreshes. `invalid_client` is a configuration error: keep tokens. Token endpoint 429/5xx/network: keep tokens. 401 on an API call: renew and retry once, then reauthorize. | S7, S10, S11, S47 |
| Disconnect vs refresh | The server guide discards a refresh result that arrives after sign-out ("A sign-out while this request was pending wins"). | S29 |
| OAuth callback | Store `state`, compare it, reject a mismatch before exchanging the code, and delete the stored value either way; PKCE doesn't replace this. `invalid_grant` also means the code was already exchanged, so a repeated callback must not disconnect anyone. The token response's `scope` field lists the granted scopes. `show_dialog=true` forces the consent screen (for example to switch accounts). Callback errors: `access_denied`, `invalid_scope`, `server_error`. | S7, S49 |
| Client secret | If leaked, rotate it in the Dashboard; links to the 24-hour incident rule in Terms Appendix A, Annex II (4.3). | S6, S7, S20 |
| Identity | Link a Spotify user to our account with `account_id` (immutable), not `id`. `account_id` comes only from `GET /me` (`PrivateUserObject`); a playlist's owner (`PublicUserObject`) carries only `id`, so a rule that compares playlist owners with users would need `id` too. | S34, S52, S55 |
| Scopes | Saving or removing a playlist in the library needs only `playlist-modify-public`; `GET /me` needs none (1.8). Proposed effect on the scope list: `docs/research/spotify-client-review.md` §3. | S26, S55 |
| Playlist concurrency (SR-CONC-01) | Remove and reorder accept `snapshot_id` and merge up to 20 changes old; Add Items always applies to the latest version; positions are read from the latest version, so remove by URI. | S22 |
| Player | `item` can be `null` (ad, unknown type, episode without `additional_types=episode`). Command order isn't guaranteed, and a read right after a command can still show the previous track: relevant to the rule "before retrying a start, `GET /me/player` first" (requirements §11). | S45 |
| Images | Playlist image URLs expire in less than a day: never store them, request fresh ones (album art: 5, item 11). | S33 |
| Consent screen | Shows our app name and description (relevant to the Appendix A ¶5 account-linking notice, 4.3). | S6 |
| Revocation | Deleting our tokens doesn't revoke them; users remove the app at https://www.spotify.com/account/apps/; no revoke endpoint found on these pages. | S40, S47 |
| Android SDK licences | ~~If the playback ADR picks App Remote, the app ships Jackson and Gson (Apache 2.0) and must show their licences.~~ **Resolved 2026-12-15 by [ADR 0001](adr/0001-playback-mechanism.md):** no Android SDK, so no Jackson or Gson licence notices. | S54 |

### 6.2 Stage 6 (implementation)

- Check the status and `Content-Type` before parsing JSON (204 and 304 have no body); support `ETag` / `If-None-Match` / 304 where useful; treat 202 as accepted but not done (S48).
- Follow the `next` URL for pagination (S48).
- Timestamps: `played_at` is ISO 8601 UTC; Get Playback State's `timestamp` is Unix milliseconds (S48).
- Refresh the access token about one minute before expiry (S10, S29).
- Playlist items: skip `null` items; local files have `is_local: true`, no ID, can't be added and are removed by position (S22).
- Use S42's "Review what your agent builds" checklist (authorization flow, redirect URIs, scopes, token management, rate limits and quota, allowlist and Premium, endpoints only from the Personal spec, playback Premium notice, error handling, Terms compliance) as a PR review checklist for Spotify code.

### 6.3 Stage 4 (UI/UX)

- Design: Spotify recommends **no play controls other than play/pause** (4.4). FR-NOW-01 has none; keep it that way.
- Accessibility guidance beyond NFR-A11Y-01 (4.5): reduce motion and at most three flashes per second; 3:1 contrast for essential icons; a disabled button says why and how to enable it (for example Extend and "Start without waiting"); least destructive option first; headings marked as headings; correct focus in dialogs.

### 6.4 Operations

- When adding a user in the Dashboard's User Management, the email must match their Spotify account exactly, or they get 403 (S40).
- The developer account email must be actively monitored (Policy §VII.1.2, 4.2).

### 6.5 AI-assisted development (definition §14 item 17)

- S42 publishes an official agent prompt (use the confirmed tier, default Personal; the OpenAPI spec is the source of truth, "Don't guess"; only endpoints in the spec; secrets in a `.env`, never in chat or client code; 429 and 403 handling; never "train or feed" an AI/ML model with Spotify content; attribute Spotify content) and the review checklist in 6.2. It points agents to llms.txt (S56) and the OpenAPI spec (S55).
- These are Documentation and Sample Materials, which Terms IV.4.1 allows in AI-assisted development tools (4.3). Other Spotify Content (API responses, listening data) is not.
- *2026-12-15:* the project's rules are in [`CLAUDE.md`](../CLAUDE.md) (definition §14 item 17, closed).
