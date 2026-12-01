# VibeTogether: Project Definition

**Stage:** 1 of 5 (Project Definition)
**Status:** Draft for approval
**Date:** 2026-12-01
**Spotify reference:** [`docs/spotify-api-notes.md`](spotify-api-notes.md). Every Spotify-related statement here must agree with that file.

---

## 1. Summary

VibeTogether is an Android app (Flutter + Supabase) for a small group of friends who are together, for example on a road trip or at a party. A host opens a session, the others join from their own phones, and each participant connects their Spotify account. The backend builds a shared, weighted artist list from what the participants actually listen to. Participants vote on artists (filtered by language), and the system automatically builds a playlist from the participants' own tracks. The host approves it, and it is saved as a private playlist in the host's Spotify account.

## 2. Problem

When a group listens together, one person usually controls the music, and the others have no easy way to influence it. Generic "mood" playlists don't reflect the real taste of the people in the room.

## 3. Goals

1. **Portfolio piece** for software engineering job interviews: a meaningful, finished, well-documented project.
2. **Learning:** the author understands every technology and decision, not just the final code.
3. **A working product** for the author and up to 4 friends, inside Spotify's Development Mode limits.
4. **Zero cost** wherever possible.
5. **Privacy by design:** listening data is personal and is kept only as long as needed.

### Non-goals

- Publishing to the Play Store or serving the general public.
- iOS support.
- Applying for Spotify Extended Quota Mode (requires an organisation with 250k+ MAU; see notes §1.1).
- Live playback control in the MVP.
- Long-term taste profiles, listening statistics, or ML on Spotify data (Policy III.13, III.14).

## 4. Constraints

| Constraint | Consequence | Source |
|---|---|---|
| Spotify Development Mode: max 5 allowlisted users, owner must keep Premium | Only the author and up to 4 friends can use real Spotify mode. Recruiters need Demo Mode. | notes §1.1 |
| No recommendations, related artists, artist top tracks, audio features, popularity | All tracks come from participants' own top tracks and recently played. Weighting uses our own signals. | notes §1.3, §1.4 |
| `GET /me` no longer returns email or product | Spotify can't be the identity provider for an app account; Premium can't be checked in advance. | notes §1.4 |
| Developer Terms IV.3.1 / IV.3.2: no databases of Spotify Content, only temporary caching | Spotify data is session-scoped and deleted. No real Spotify data bundled in the demo. | Terms v10 |
| Policy I.1.2: easy disconnect, delete personal data on disconnect | Disconnect Spotify and Delete account are MVP features. | Policy |
| Terms V.12: privacy policy before signup | A privacy policy is shown before signup. | Terms v10 |
| Free tiers only (Supabase, GitHub) | Any paid service needs explicit approval. | Project rules |

## 5. Users

- **Host:** an allowlisted user who creates a session and approves the playlist. Needs a Spotify account (playlist is created in it).
- **Participant:** an allowlisted user who joins a session, connects Spotify and votes.
- **Demo visitor (recruiter):** uses Demo Mode without any Spotify account.

## 6. Core flow (MVP)

1. Sign in with an app account (method decided in architecture), see the privacy policy before signup.
2. Connect Spotify (server-side OAuth via an Edge Function). A notice states: "Session members will see which tracks came from you."
3. Host creates a session; participants join with a typed code or a QR code.
4. On joining, the backend fetches the participant's top tracks (short, medium and long term), top artists and recently played, once, for this session only.
5. The backend builds the shared artist list. Artists liked by several participants weigh more (formula decided in requirements).
6. Participants choose language(s) and vote on artists. Vote counts update live for everyone.
7. The system automatically builds a **preview playlist** in our database from the participants' tracks, weighted by overlap and votes.
8. Everyone sees the preview live. Each track has a "why this track" view: which participants it came from, vote weight, language.
9. The host can **regenerate** (re-runs the build with a new random seed, no Spotify calls) or **approve**.
10. On approval, the playlist is created once in the host's Spotify account: private, with the description "Created with VibeTogether · <date> · <N> participants".
11. The session ends when the host ends it or after 12 hours of inactivity.

## 7. Decisions made in this stage

| # | Topic | Decision | Main reason |
|---|---|---|---|
| D1 | Output | A **saved playlist** in the host's account. A live queue is a possible later stage. | Reliability under Spotify's limits; no active device needed. |
| D2 | Sign-in | **Separate app account + "Connect Spotify"** via an Edge Function (Authorization Code flow, secret server-side). | Tokens never on the client; Spotify no longer provides email; enables Demo Mode. |
| D3 | Influence | **Voting** in the MVP. **Veto** is a follow-up (modelled as a vote type). | Everyone has a real say; veto added cheaply later. |
| D4 | Build | The system builds the playlist **automatically** from votes and participants' tracks. The host only **approves or regenerates**. Regenerate makes no Spotify calls. | Saves quota; avoids junk playlists. |
| D5 | Track pool | Use all three top-tracks time ranges plus recently played, de-duplicated. | Bigger pool per participant (exact limits to verify, notes §5.6). |
| D6 | Recruiter access | **Demo Mode + demo video.** | Hands-on try plus proof of the real integration. |
| D7 | Distribution | **APK on GitHub Releases** for the MVP. The architecture keeps a **Flutter web build of Demo Mode** possible from day one (platform code behind interfaces, web-compatible packages). | Free; web demo gives one-click access from a CV later. |
| D8 | Demo data | Demo Mode runs **fully in the app**, using the same fake layer as the tests. No backend access. | Safe on a public link; free; enforces clean interfaces. |
| D9 | MVP scope | **Core loop + language corrections + QR join.** Session history later. | Matches the original idea without extra retention. |
| D10 | Language corrections | Stored globally as `artist_id → language` + auto/manual flag. **No user recorded, no date.** Auto-detection never overwrites a manual correction. | Not personal data; minimal (YAGNI). |
| D11 | Track sources | Shown in real sessions, with a consent notice at join/connect and a per-session **"Hide my sources"** toggle. Mixed: "Dana + 1 participant". Fully hidden: "from a participant". | Social fun with real consent. |
| D12 | Session end | Host ends it, **or** it ends after **12 hours of inactivity**. | Guaranteed cleanup. |
| D13 | Activity | Any participant write counts: create, join, Connect Spotify, vote, language correction, hide toggle, build, regenerate, approve. Tracked server-side (trigger) as `last_activity_at`. Having the app open does not count. | An active session is never cleaned up mid-use; data is not kept alive by an idle phone. |
| D14 | Session record | Kept after the session **only if a playlist was approved**: host user ID, date (no time), playlist ID, participant count. Host-only (RLS). Playlist name/cover fetched live. | Enables future history with minimal data. |
| D15 | Tokens | Kept until Disconnect, Spotify's 6-month expiry, or **30 days without joining a session**. Encrypted at rest, unreadable by clients, used only by Edge Functions. | Removes dormant tokens, the biggest standing risk. |
| D16 | Cleanup job | **One** scheduled job (`pg_cron`, e.g. hourly) with two independent, idempotent steps: expire sessions, delete dormant tokens. | One mechanism, testable SQL. |
| D17 | Account deletion | In-app **Delete account** in the MVP (Edge Function, service key server-side). | Complete, demonstrable data lifecycle. |
| D18 | Demo content | Real artist and track names typed by hand, generated covers (see §9). | Recruiters connect with known names; stays outside Spotify Content rules. |

## 8. Data retention

| Data | Kept until | Deleted by |
|---|---|---|
| Participant listening data (tracks, artists), shared artist list, weights, votes, preview, participant rows, hide flags, join code | Session end | Host action or cleanup job |
| Session record (D14) | Host disconnects Spotify or deletes account | Disconnect / Delete account |
| Spotify tokens | Disconnect, 6-month expiry, or 30 days without joining | Disconnect / Delete account / cleanup job |
| App account | User deletes it | Delete account |
| Language corrections (D10) | Indefinitely (not personal data) | n/a |
| Approved playlist | Lives in the host's Spotify account, not ours | The host, in Spotify |
| Logs | Never contain listening data | n/a |

**Delete account / Disconnect details:**
- If the user is hosting an active session when deleting their account, the session ends and participants are notified.
- If a participant (not the host) deletes their account or disconnects during an active session, they leave the session and their listening data is removed from it.
- After Delete account or Disconnect, the app explains how to remove VibeTogether from the user's Spotify connected apps, with a link to Spotify's account page if one is available (to verify; deleting our tokens does not revoke the app on Spotify's side).

## 9. Demo Mode

- A pool of **8–10 fake personas**, each with a distinct taste and a large set of artists and tracks.
- Each run picks **3–4 personas at random**. They vote randomly but according to their taste, so repeated runs give different but believable results.
- Simulated participants join and vote with **small random delays**, so it feels live.
- Randomness is **seeded**: a fixed seed in tests, a new seed per demo run.
- The final step shows the preview; no Spotify playlist is created.
- The "why this track" view works the same way as in real sessions.
- **Content:** real artist names and track titles, **typed by hand** from the author's knowledge or Wikipedia, never pulled from the Spotify API or copied from the Spotify app. No Spotify IDs, no audio, no lyrics. Clearly labelled as demo data, with no Spotify branding on demo screens and no implied artist endorsement. Hand-typed facts are not "Spotify Content" under the Developer Terms (reading of the text, not legal advice). The set includes Hebrew, Arabic and Latin-script artists so the language feature shows.
- **Covers:** polished generated covers (gradients and shapes derived from the artist name, drawn in-app). Cover Art Archive was rejected: image rights stay with rights holders, plus extra IDs, unclear CORS and no offline use.

## 10. Feature list

### MVP
- App account sign-up/sign-in, privacy policy before signup
- Connect / Disconnect Spotify (server-side OAuth, token refresh)
- Create session; join by code and QR
- Fetch participant data; build shared weighted artist list
- Language auto-detection per artist + manual correction
- Voting with live updates (Supabase Realtime)
- Automatic build, preview, regenerate, approve; private playlist with description
- "Why this track" with consent notice and "Hide my sources"
- Session end by host or 12-hour inactivity; cleanup job
- Delete account
- Demo Mode (in-app fakes)
- APK on GitHub Releases; demo video

### Later
- Veto
- Session history (built on the session record)
- Flutter web build of Demo Mode
- Live queue / playback on the host's device

## 11. Success criteria

- A real session with 3+ allowlisted friends produces an approved playlist in the host's Spotify account.
- A recruiter can install the APK and complete a full Demo Mode session without any account.
- No Spotify secret or service key in the app or repo; all tables have RLS.
- Listening data is gone after session end (verified by tests on the cleanup job).
- Each feature has tests; CI runs format, analyze and tests.

## 12. Deferred to later stages

| Topic | Stage |
|---|---|
| Artist weighting formula; how votes and overlap combine; minimum playlist length; thin-pool warning | 2. Requirements |
| Language detection method (rule-based, Unicode script) | 2–3 |
| Sign-in method (email, Google, ...) | 3. Architecture (ADR) |
| Authorization Code vs PKCE details; token encryption method | 3. Architecture (ADR) |
| Data model, RLS policies, Realtime channels | 3. Architecture |
| Screens and exact UI (incl. "why this track" button placement) | UI design (within stage 2–3) |
| Work breakdown | 4. Roadmap |

## 13. Open items to verify

1. Top-tracks and recently-played limits and time ranges (notes §5.6).
2. Custom-scheme redirect URI for Android (notes §5.1).
3. Playlist description length and `public` flag on `POST /me/playlists`.
4. Whether Spotify offers a token revoke endpoint, and the link to the connected-apps page.
5. `pg_cron` availability on the Supabase free tier.
6. Developer Terms IX.4 onward, Appendix A, and the Branding Guidelines (not read verbatim yet).
