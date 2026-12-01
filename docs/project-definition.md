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
| Developer Terms IV.3.1.i: Spotify Content stored only as "strictly necessary", never indefinitely | Every table holding Spotify IDs or metadata has a justified, bounded retention rule (see §9). | notes §4.3 |
| Developer Terms Appendix A.5: delete Spotify Personal Data within 5 days of disconnect | Disconnect deletes immediately and synchronously; the cleanup job is only a safety net. | notes §4.3 |
| Branding Guidelines + Policy II.4: every screen showing Spotify metadata carries Spotify attribution (logo) and links back to Spotify; cover art is shown unmodified, with no overlays, text or controls on top | Shared artist list, voting and preview screens show the Spotify logo and link each item back to Spotify ("OPEN SPOTIFY" on the final playlist). The "why this track" button sits **next to** the cover art in the row, never on it. No Spotify Green as our primary colour. Demo screens use hand-typed data, so they carry no Spotify branding. | notes §4.2, §4.4 |
| Developer Terms IX.8.5: Spotify may suspend access after a 90-day period of unused permissions | The real integration can silently stop if the app sits idle. See the maintenance note below. | notes §4.3 |
| Free tiers only (Supabase, GitHub) | Any paid service needs explicit approval. | Project rules |

**Maintenance note (keeping the real app alive for interviews):** three things can break the real Spotify mode while nobody is looking: (1) the owner's Premium lapses, (2) Spotify suspends unused permissions after 90 days (IX.8.5), (3) refresh tokens expire 6 months after connecting. Plan: run one real session (or at least Connect Spotify and fetch data) **at least every 60 days**, and always a few days **before an interview**, checking that Premium is active. A short "pre-interview checklist" goes in the README during implementation. We deliberately do **not** automate fake API calls to keep access alive, because Policy II.2 forbids automated activity that manipulates the service.

## 5. Differentiation (Policy III.11: independent value)

Spotify already has two group features. Based on general product knowledge (to re-check against Spotify's current descriptions before the demo video):

| | Spotify Blend | Spotify Jam | VibeTogether |
|---|---|---|---|
| What it is | A persistent shared playlist from 2+ people's taste, refreshed by Spotify | A live shared listening session; people add songs to one queue | A one-off session for people **in the same place**, ending in one playlist |
| Who decides | Spotify's algorithm | Whoever adds songs (host can control) | **The group, explicitly:** language filter + votes on artists from the shared list |
| Transparency | Limited | You see who added a song | **"Why this track":** which participants it came from, vote weight, language (with consent and "Hide my sources") |
| Track source | Spotify's catalogue and recommendations | Anything anyone searches for | **Only the participants' own** top and recent tracks |
| Language | Not a control | Not a control | **First-class filter**, with per-artist detection and community correction (Hebrew, Arabic, Latin, ...) |
| Data lifetime | Persistent | Session | **Session-scoped**, deleted at session end |

**The pitch in one line:** Blend guesses for you, Jam is a free-for-all queue; VibeTogether is a fair, transparent group decision built only from what the people in the room actually listen to, with language as a first-class choice.

## 6. Users

- **Host:** an allowlisted user who creates a session and approves the playlist. Needs a Spotify account (playlist is created in it).
- **Participant:** an allowlisted user who joins a session, connects Spotify and votes.
- **Demo visitor (recruiter):** uses Demo Mode without any Spotify account.

## 7. Core flow (MVP)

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

## 8. Decisions made in this stage

| # | Topic | Decision | Main reason |
|---|---|---|---|
| D1 | Output | A **saved playlist** in the host's account. A live queue is a possible later stage. | Reliability under Spotify's limits; no active device needed. |
| D2 | Sign-in | **Separate app account + "Connect Spotify"** via an Edge Function (Authorization Code flow, secret server-side). | Tokens never on the client; Spotify no longer provides email; enables Demo Mode. |
| D3 | Influence | **Voting** in the MVP. **Veto** is a follow-up (modelled as a vote type). | Everyone has a real say; veto added cheaply later. |
| D4 | Build | The system builds the playlist **automatically** from votes and participants' tracks. The host only **approves or regenerates**. Regenerate makes no Spotify calls. | Saves quota; avoids junk playlists. |
| D5 | Track pool | Use all three top-tracks time ranges plus recently played, de-duplicated. | Bigger pool per participant (exact limits to verify, notes §5 item 5). |
| D6 | Recruiter access | **Demo Mode + demo video.** | Hands-on try plus proof of the real integration. |
| D7 | Distribution | **APK on GitHub Releases** for the MVP. The architecture keeps a **Flutter web build of Demo Mode** possible from day one (platform code behind interfaces, web-compatible packages). | Free; web demo gives one-click access from a CV later. |
| D8 | Demo data | Demo Mode runs **fully in the app**, using the same fake layer as the tests. No backend access. | Safe on a public link; free; enforces clean interfaces. |
| D9 | MVP scope | **Core loop + language corrections + QR join.** Session history later. | Matches the original idea without extra retention. |
| D10 | Language corrections | **Proposed, pending decision (review item 1):** auto-detection is computed live in each session and never stored. Only **manual corrections** are stored globally as `artist_id → language` + `last_used_on` (date), with no user recorded. A correction is deleted after **180 days** without appearing in any session. A stored correction always wins over auto-detection. | Terms IV.3.1.i: storing a user's fix is strictly necessary for the feature; bounded retention instead of indefinite. Not personal data. |
| D11 | Track sources | Shown in real sessions, with a consent notice at join/connect and a per-session **"Hide my sources"** toggle. Mixed: "Dana + 1 participant". Fully hidden: "from a participant". | Social fun with real consent. |
| D12 | Session end | Host ends it, **or** it ends after **12 hours of inactivity**. | Guaranteed cleanup. |
| D13 | Activity | Any participant write counts: create, join, Connect Spotify, vote, language correction, hide toggle, build, regenerate, approve. Tracked server-side (trigger) as `last_activity_at`. Having the app open does not count. | An active session is never cleaned up mid-use; data is not kept alive by an idle phone. |
| D14 | Session record | **Proposed, pending decision (review item 2):** no session record in the MVP. A future history feature reads the host's own playlists live (`GET /me/playlists`) and recognises VibeTogether playlists by their description marker "Created with VibeTogether". | Storing a playlist ID for an unbuilt feature is not "strictly necessary" (Terms IV.3.1.i); the description already carries date and participant count. |
| D15 | Tokens | Kept until Disconnect, Spotify's 6-month expiry, or **30 days without joining a session**. Encrypted at rest, unreadable by clients, used only by Edge Functions. | Removes dormant tokens, the biggest standing risk. |
| D16 | Cleanup job | **One** scheduled job (`pg_cron`, e.g. hourly) with independent, idempotent steps: expire sessions, delete dormant tokens, and (if D10 is approved as proposed) delete language corrections unused for 180 days. | One mechanism, testable SQL. |
| D17 | Account deletion | In-app **Delete account** in the MVP (Edge Function, service key server-side). | Complete, demonstrable data lifecycle. |
| D18 | Demo content | Real artist and track names typed by hand, generated covers (see §10). | Recruiters connect with known names; stays outside Spotify Content rules. |
| D19 | Participant leaves mid-session | **Proposed, pending decision (review item 8):** their tracks are removed from the preview at once and the gaps are refilled from the remaining pool (same seed, no full reshuffle); everyone sees "Dana left, 4 tracks replaced". If the pool becomes too thin, the thin-pool warning shows. An already-approved playlist in Spotify is not changed. | Deletion is honoured immediately with minimal disruption to the group. |

## 9. Data retention

| Data | Kept until | Deleted by |
|---|---|---|
| Participant listening data (tracks, artists), shared artist list, weights, votes, preview, participant rows, hide flags, join code | Session end | Host action or cleanup job |
| Spotify tokens | Disconnect, 6-month expiry, or 30 days without joining | Disconnect / Delete account / cleanup job |
| App account | User deletes it | Delete account |
| Manual language corrections (D10, proposed) | 180 days without appearing in a session | Cleanup job |
| Approved playlist | Lives in the host's Spotify account, not ours | The host, in Spotify |
| Logs | Never contain listening data | n/a |

**Delete account / Disconnect details:**
- If the user is hosting an active session when deleting their account, the session ends and participants are notified.
- If a participant (not the host) deletes their account or disconnects during an active session, they leave the session and their listening data is removed from it.
- After Delete account or Disconnect, the app explains how to remove VibeTogether from the user's Spotify connected apps, with a link to Spotify's account page if one is available (to verify; deleting our tokens does not revoke the app on Spotify's side).

## 10. Demo Mode

- A pool of **8–10 fake personas**, each with a distinct taste and a large set of artists and tracks.
- Each run picks **3–4 personas at random**. They vote randomly but according to their taste, so repeated runs give different but believable results.
- Simulated participants join and vote with **small random delays**, so it feels live.
- Randomness is **seeded**: a fixed seed in tests, a new seed per demo run.
- The final step shows the preview; no Spotify playlist is created.
- The "why this track" view works the same way as in real sessions.
- **Content:** real artist names and track titles, **typed by hand** from the author's knowledge or Wikipedia, never pulled from the Spotify API or copied from the Spotify app. No Spotify IDs, no audio, no lyrics. Clearly labelled as demo data, with no Spotify branding on demo screens and no implied artist endorsement. Hand-typed facts are not "Spotify Content" under the Developer Terms (reading of the text, not legal advice). The set includes Hebrew, Arabic and Latin-script artists so the language feature shows.
- **Covers:** polished generated covers (gradients and shapes derived from the artist name, drawn in-app). Cover Art Archive was rejected: image rights stay with rights holders, plus extra IDs, unclear CORS and no offline use.

## 11. Feature list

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
- Session history (reads the host's playlists live, see D14)
- Flutter web build of Demo Mode
- Live queue / playback on the host's device

## 12. Success criteria

- A real session with 3+ allowlisted friends produces an approved playlist in the host's Spotify account.
- A recruiter can install the APK and complete a full Demo Mode session without any account.
- No Spotify secret or service key in the app or repo; all tables have RLS.
- Listening data is gone after session end (verified by tests on the cleanup job).
- Each feature has tests; CI runs format, analyze and tests.

## 13. Deferred to later stages

| Topic | Stage |
|---|---|
| Artist weighting formula; how votes and overlap combine; minimum playlist length; thin-pool warning | 2. Requirements |
| Language detection method (rule-based, Unicode script) | 2–3 |
| Sign-in method (email, Google, ...) | 3. Architecture (ADR) |
| Authorization Code vs PKCE details; token encryption method | 3. Architecture (ADR) |
| Data model, RLS policies, Realtime channels | 3. Architecture |
| Screens and exact UI (incl. "why this track" button placement) | UI design (within stage 2–3) |
| Work breakdown | 4. Roadmap |

## 14. Open items to verify

1. Top-tracks and recently-played limits and time ranges (notes §5 item 5).
2. Custom-scheme redirect URI for Android (notes §5 item 1).
3. Playlist description length and `public` flag on `POST /me/playlists`.
4. Whether Spotify offers a token revoke endpoint, and the link to the connected-apps page.
5. `pg_cron` availability on the Supabase free tier.
6. Spotify Blend and Jam descriptions (for §5), against Spotify's current pages.
7. Whether `GET /me/playlists` returns each playlist's `description` (needed for D14's live history).

The Developer Terms (incl. IX.4 onward and Appendix A) and the Branding Guidelines are now read and verified in `docs/spotify-api-notes.md` §4.3 and §4.4; this document relies on them.
