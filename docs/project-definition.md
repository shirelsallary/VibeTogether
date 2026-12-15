# VibeTogether: Project Definition

**Stage:** 1 of 5 (Project Definition)
**Status:** Approved (merged 2026-12-07)
**Date:** 2026-12-01
**Revised:** 2026-12-02 (stage 2): "why this track" and "Hide my sources" replaced by **Track sources** (D11, D13, D19); disconnecting Spotify mid-session leaves the session (D19); "Start without waiting" rule finalised (D20, §7 step 7); 2026-12-07: pools count from joining, shares in track count (D20); join/vote window closes when playback time runs out (§7 step 4, §11); script-bucket detection, manual correction moved to Later (D10, D13, D16, §9, §11); no artist images (§7 step 5, §11); save toggle changeable until session end (D23); no automatic host transfer, "Take over as host" instead (D22, §11); 2026-12-06/07: Extend during playback (extends the duration), End leaves the music playing, clock-time elapsed playback (D12, D13, D22, §7, §11, §14); lone host leaving ends the session (D12); Premium note on "Take over as host" (D21); the upcoming part is rebuilt on transfer, total duration never shrinks, immediate takeover after a known token failure (D22); 2026-12-12: Spotify terminology (Personal and Business tiers, formerly Development Mode and Extended Quota) and Developer Terms, last updated 2026-12-08, effective for existing developers 2027-01-07 / Developer Policy (effective 2027-01-07) section references and wording updated (§3, §4, D24, D25, §14); no decision changed.
**Revised 2026-12-14:** §14 items 2, 3, 5, 11–14 updated with the playback probe results (notes §1.9); user limit confirmed as owner + 5, sessions of up to 6 participants (§3 goal 3, §4, §14 item 15, requirements NFR-SCALE-01); 2-step verification on the Spotify developer account turned on (§14 item 18).
**Revised 2026-12-15:** decisions after the Spotify Personal docs re-check (notes 1.10, 6.1; requirements SR-SPOT-01…03, SR-TOKEN-01, SR-TOKEN-03, FR-ACC-05…07): D25 note (a 403 alone no longer means "not on the allowlist"); §14 item 6 (scope list), item 7 resolved, item 17 closed (CLAUDE.md), new item 19 (Dashboard checks; item 20, the probe tests, came with PR 15); D24 wording clarified (app account IDs of participants); §13: `docs/design.md` as the last step of stage 3 (with diagrams in Mermaid).
**Spotify reference:** [`docs/spotify-api-notes.md`](spotify-api-notes.md). Every Spotify-related statement here must agree with that file.

---

## 1. Summary

VibeTogether is an Android app (Flutter + Supabase) for a small group of friends who are together, for example on a road trip or at a party. A host opens a session, the others join from their own phones, and each participant connects their Spotify account. The backend builds a shared artist list from what the participants actually listen to. Participants select languages and vote on artists, and the system automatically builds a playlist of the session's chosen length from the participants' own tracks. The playlist is created in the host's Spotify account and **plays live** on the host's side. When someone joins or changes their votes, the part that hasn't played yet is rebuilt. At the end, the host can keep the playlist, and every participant finds it in their "My playlists" tab.

## 2. Problem

When a group listens together, one person usually controls the music, and the others have no easy way to influence it. Generic "mood" playlists don't reflect the real taste of the people in the room.

## 3. Goals

1. **Portfolio piece** for software engineering job interviews: a meaningful, finished, well-documented project.
2. **Learning:** the author understands every technology and decision, not just the final code.
3. **A working product** for the author and up to 5 friends, inside the limits of Spotify's Personal tier (formerly Development Mode). *(Revised 2026-12-14: was 4, before the owner + 5 limit was confirmed.)*
4. **Zero cost** wherever possible.
5. **Privacy by design:** listening data is personal and is kept only as long as needed.

### Non-goals

- Publishing to the Play Store or serving the general public.
- iOS support.
- Applying for Spotify's Business tier (formerly Extended Quota Mode; requires a registered business, Know Your Business (KYB) verification and approval of the integration; see notes §1.1).
- Long-term taste profiles, listening statistics, or ML on Spotify data (Policy III.13, III.14).

## 4. Constraints

| Constraint | Consequence | Source |
|---|---|---|
| Spotify Personal tier (formerly Development Mode): the owner plus up to 5 allowlisted users (the owner doesn't count toward the limit; confirmed in the Dashboard 2026-12-14, §14 item 15); owner must keep Premium | Only the author and up to 5 friends can use real Spotify mode; sessions have up to 6 participants (requirements NFR-SCALE-01). Recruiters need Demo Mode. | notes §1.1 |
| No recommendations, related artists, artist top tracks, audio features, popularity | Tracks come only from participants' own top tracks and recently played. Weighting uses our own signals. | notes §1.3, §1.4 |
| `GET /me` no longer returns email or product | Spotify can't be the identity provider for an app account; Premium can't be checked in advance (see D21). | notes §1.4 |
| Streaming is for Premium subscribers (Policy IV.1); no playlist ownership transfer; no API to add collaborators; only the owner can change a playlist's details (`PUT /playlists/{id}`) | Only the host needs Premium (D21). On a host change, a new playlist is created in the new host's account (D22). | notes §1.6, §1.7, §2.2, §4.1 |
| Developer Terms IV.3.1.1: Spotify Content stored only temporarily, "to the extent it is essential for the immediate operation, performance, or delivery" of the app (or as required by law), never indefinitely, and kept current; IV.3.2: only temporary caching | Every table holding Spotify IDs or metadata has a justified, bounded retention rule (see §9). No real Spotify data bundled in the demo. | notes §4.3 |
| Policy I.1.2, Terms V.8, Appendix A.5: easy disconnect; delete Spotify Personal Data within 5 days of disconnect | Disconnect Spotify and Delete account are MVP features. Disconnect deletes immediately and synchronously; the cleanup job is only a safety net. | notes §4.1, §4.3 |
| Terms V.12: privacy policy before signup | A privacy policy is shown before signup. | notes §4.3 |
| Branding Guidelines + Policy II.4: every screen showing Spotify metadata carries Spotify attribution (logo) and links back to Spotify; cover art is shown unmodified, with no overlays, text or controls on top | Shared artist list, voting, playlist and "My playlists" screens show the Spotify logo and link each item back to Spotify. The "Track sources" button sits **next to** the cover art in the row, never on it. No Spotify Green as our primary colour. Demo screens use hand-typed data, so they carry no Spotify branding. | notes §4.2, §4.4 |
| Developer Terms IX.8.5: Spotify may suspend access after a 90-day period of unused permissions | The real integration can silently stop if the app sits idle. See the maintenance note below. | notes §4.3 |
| Free tiers only (Supabase, GitHub) | Any paid service needs explicit approval. | Project rules |

**Maintenance note (keeping the real app alive for interviews):** three things can break the real Spotify mode while nobody is looking: (1) the owner's Premium lapses, (2) Spotify suspends unused permissions after 90 days (IX.8.5), (3) refresh tokens expire 6 months after connecting. Plan: run one real session **at least every 60 days**, and always a few days **before an interview**, checking that Premium is active. A short "pre-interview checklist" goes in the README during implementation. We deliberately do **not** automate fake API calls to keep access alive, because Policy II.2 forbids automated activity that manipulates the service.

## 5. Differentiation (Policy III.11: independent value)

Spotify already has two group features. Based on general product knowledge (to re-check against Spotify's current descriptions before the demo video):

| | Spotify Blend | Spotify Jam | VibeTogether |
|---|---|---|---|
| What it is | A persistent shared playlist from 2+ people's taste, refreshed by Spotify | A live shared listening session; people add songs to one queue | A live session for people **in the same place**, playing a playlist the group shapes together |
| Who decides | Spotify's algorithm | Whoever adds songs (host can control) | **The group, explicitly:** language selection + votes on artists from the shared list; the upcoming part adapts when people join or change votes |
| Transparency | Limited | You see who added a song | **"Track sources":** who voted for the artist and whose music the track comes from (with a consent notice at join) |
| Track source | Spotify's catalogue and recommendations | Anything anyone searches for | **Only the participants' own** top and recent tracks |
| Language | Not a control | Not a control | **First-class**, proportional to the group's choices, detected by script (Hebrew, Arabic, Latin, ...) |
| Data lifetime | Persistent | Session | **Session-scoped** listening data, deleted at session end |

**The pitch in one line:** Blend guesses for you, Jam is a free-for-all queue; VibeTogether is a fair, transparent group decision built only from what the people in the room actually listen to, with language as a first-class choice.

## 6. Users

- **Host:** an allowlisted user who creates the session, sets its duration and save option, and plays the music. **Needs Spotify Premium.** The role can be transferred (D22).
- **Participant:** an allowlisted user who joins a session, connects Spotify, selects languages and votes. A free Spotify account is enough.
- **Demo visitor (recruiter):** uses Demo Mode without any Spotify account.

## 7. Core flow (MVP)

1. Sign in with an app account (method decided in architecture); the privacy policy is shown before signup.
2. Connect Spotify (Authorization Code flow, server-side via an Edge Function).
3. **Create session** (note next to the button: "Hosting requires Spotify Premium"). The host sets the **playlist duration** (default 60 minutes, 15 to 180 in 5-minute steps; it can later only be **extended**, never shortened) and the **"Save the playlist to my library"** toggle, with a playlist name if it's on.
4. Participants join with a typed code or a QR code, before playback starts or while the session has playback time left by the clock *(revised 2026-12-07)*. Once the time runs out, joining, language selection and voting are closed until the host extends. A user can be in only one active session. On joining, a notice states: "Session members will see which artists you voted for and which tracks come from your music."
5. On joining, the backend fetches the participant's top tracks (short, medium and long term) and recently played, for this session only. *(Revised 2026-12-07: top artists are not fetched.)*
6. Each participant sees the languages in **their own** track pool, selects at least one of them (unless their pool has none), votes for any number of artists (one vote per artist), and taps **"Done voting"**.
7. **First build** when all participants are done, or earlier if the host taps **"Start without waiting"**, available once the host has tapped "Done voting" themselves (D20).
8. **Approval:** the host sees the built playlist and can tap **"Rebuild"** (no Spotify calls) as often as they like, then taps **"Start playing"**.
9. **Playback starts:** the playlist is created **private** in the host's Spotify account and plays on the host's side.
10. Everyone sees the playlist live. Each track has a **"Track sources"** button listing participant names in two groups: "Voted for this artist" and "Has this track in their music" (D11).
11. **Recalculation:** when a new participant finishes voting, or a participant changes votes or language selections and taps "Done voting" again, the **remaining** part of the playlist is rebuilt to fill the remaining time. Played tracks never change. There is no manual rebuild during playback.
12. **Extend** is available to the host throughout playback (revised 2026-12-06, D12): the host picks 5 to 60 minutes in 5-minute steps, and tracks for that time are appended at the end at once, built from the current pool and votes. When playback finishes, a screen still offers **"End session"** or **"Extend"**. The host can also end the session at any time (the music keeps playing in Spotify); otherwise the 12-hour inactivity rule applies.
13. **At session end:** if the save toggle is on, the playlist gets its name, becomes public, gets the description "Created with VibeTogether · <date> · <N> participants", and appears in every participant's **"My playlists"** tab; each participant can tap **"Save to my Spotify"**. If the toggle is off, the playlist is removed from the host's library.

## 8. Decisions made in this stage

| # | Topic | Decision | Main reason |
|---|---|---|---|
| D1 | Output | **Live playback** of a playlist created in the host's Spotify account, in the MVP. The playback mechanism (Android SDK App Remote on the host's phone vs. Web API Player endpoints from the server) is decided in an architecture ADR. | The group hears the result live, which is the core experience. |
| D2 | Sign-in | **Separate app account + "Connect Spotify".** **Final:** Authorization Code flow with server-side token exchange; Spotify redirects to an HTTPS Edge Function URL (secret stays server-side). If App Remote is chosen for playback, the host's phone also authorizes App Remote; that doesn't change D2. | Tokens never on the client; Spotify no longer provides email; enables Demo Mode; avoids the custom-scheme redirect question. |
| D3 | Influence | **Voting** in the MVP. **Veto** is a follow-up (modelled as a vote type). | Everyone has a real say; veto added cheaply later. |
| D4 | Build and approval | The system builds the playlist **automatically** from languages, votes and participants' tracks (details in §7 and D20). After the first build the host sees it, can tap **"Rebuild"** (new random seed, no Spotify calls), and taps **"Start playing"**. During playback there is **no manual rebuild**: the remaining part changes only when a participant taps "Done voting" (first time, or again after changing votes or language selections), on a host transfer, or by an extension (joining alone is not a trigger; revised 2026-12-07). | No single person controls the music; the host gets one check before anything reaches Spotify. |
| D5 | Track pool | **Only** the participants' own top tracks (all three time ranges) and recently played, de-duplicated. **No** artist albums or search. | Matches the idea; bigger pool per participant (exact limits to verify, notes §5 item 5). |
| D6 | Recruiter access | **Demo Mode + demo video.** | Hands-on try plus proof of the real integration. |
| D7 | Distribution | **APK on GitHub Releases** for the MVP. The architecture keeps a **Flutter web build of Demo Mode** possible from day one (platform code behind interfaces, web-compatible packages). | Free; web demo gives one-click access from a CV later. |
| D8 | Demo data | Demo Mode runs **fully in the app**, using the same fake layer as the tests. No backend access. | Safe on a public link; free; enforces clean interfaces. |
| D9 | MVP scope | See §11. | |
| D10 | Languages | *(Revised 2026-12-07: manual correction moved out of the MVP, to Later.)* A track's language is **detected automatically**, computed live in each session and **never stored**: a Unicode-script bucket (Hebrew, Arabic, Cyrillic, Latin, Other) from the track title, falling back to the artist name. Nothing about languages is stored. Accepted trade-offs: languages sharing a script stay together (English and Spanish; Arabic and Moroccan Arabic), and a wrongly detected track can't be fixed (e.g. a Hebrew song with an English title counts as Latin). *Later:* manual corrections at artist and track level (any language, including varieties, no language listed twice; track > artist > auto-detection; stored per Spotify ID with `last_used_on`, no user, deleted after 180 days unused). The architecture determines a track's language in one place so corrections can be added without changing the algorithm. | Smaller MVP; no stored data for languages; rule-based only (Policy §III.14). |
| D11 | Track sources | *(Revised 2026-12-02; replaces "why this track" and "Hide my sources".)* Each track has a small **"Track sources"** button that opens participant names in two groups: **"Voted for this artist"** and **"Has this track in their music"** (in their session pool: top tracks or recently played). **Nothing else** is shown: no ranks, numbers, weights, language or explanation text. A track added to fill the duration simply shows only the second group. **No hide toggle;** a consent notice at join: "Session members will see which artists you voted for and which tracks come from your music." A participant who **leaves** stays listed by name with "(left)" in both groups. A participant who **disconnects Spotify** is removed from "Has this track in their music" (Spotify Personal Data, deleted per the Terms) and stays in "Voted for this artist" with "(left)" (votes are our app's data). A participant who **deletes their account** shows as "a former participant" in "Voted for this artist" and is removed from the other group. Demo Mode uses the same button with persona names. UI wording ("in their music" vs. "library") is decided in UI design; the session pool is not the user's Spotify "library". | A group of friends; simple, honest transparency with consent, and deletion obligations still met. |
| D12 | Session end | The host can end the session at any time. When playback finishes, a screen offers **"End session"** or **"Extend"**; on "Extend" the host chooses how long, and the additional part is built from the current pool and votes. The duration can only be extended, never shortened. *(Revised 2026-12-06:)* **Extend** is host-only and available throughout playback whenever the host's token works (playing, playback blocked, finished); it appends tracks at the end immediately without touching the upcoming part; 5 to 60 minutes per extension in 5-minute steps, repeatable, no undo; the picker offers only lengths the remaining eligible pool can fill. *(2026-12-07:)* An extension **increases the session duration** by the minutes chosen (or actually added), so a later recalculation can't remove it. On confirm, one `GET /me/player` call decides whether to only append or to also start playback from the first new track (if playback has ended, which shows as no player state, or has left our playlist; revised 2026-12-14 after the playback probe). The playback clock stops at the end of the playlist. When an Extend starts playback, the clock jumps to the start of the extension and all earlier tracks count as played; when it only appends after the clock had stopped, the clock resumes from the end of the old playlist at that moment (accepted trade-off: it may run a few minutes ahead of the music). **Ending** never touches the player: the music keeps playing in Spotify. Ending mid-session with the save toggle on saves the whole playlist as it is, including unplayed tracks. If the host doesn't choose, it ends after **12 hours of inactivity**. *(Added 2026-12-02:)* A host who is **alone** (participants shown as "(left)" don't count) and leaves, disconnects Spotify or deletes their account ends the session through this flow, after a confirmation ("You're the only one here. Leaving ends the session."): the save/remove toggle is applied first, then tokens are deleted. A lone host's definitive token failure also ends the session, but their playlist stays as it is (D22). | Guaranteed cleanup. |
| D13 | Activity | Any participant write counts: create, join, Connect Spotify, language selection, vote, "Done voting", host transfer, extend, start playing. *(Revised 2026-12-06: track changes on the host's side were removed, since the server can't see them. Safe because the duration is at most 180 minutes and every extension or other write resets the 12 hours.)* Tracked server-side as `last_activity_at`. Having the app open does not count. | An active or playing session is never cleaned up mid-use; data is not kept alive by an idle phone. |
| D14 | Saved playlists | Replaced by the playlist lifecycle (D23) and the "My playlists" tab (D24). | |
| D15 | Tokens | Kept until Disconnect, Spotify's 6-month expiry, or **30 days without participating in a session (creating or joining)**. Encrypted at rest, unreadable by clients, used only by Edge Functions. | Removes dormant tokens, the biggest standing risk. |
| D16 | Cleanup job | **One** scheduled job (`pg_cron`, e.g. hourly) with two independent, idempotent steps: (1) expire inactive sessions, (2) delete dormant tokens. *(Revised 2026-12-07: the language-corrections step left with corrections, D10.)* | One mechanism, testable SQL. |
| D17 | Account deletion | In-app **Delete account** in the MVP (Edge Function, service key server-side). If the user is hosting, the host transfer mechanism applies (D22). | Complete, demonstrable data lifecycle. |
| D18 | Demo content | Real artist and track names typed by hand, generated covers (see §10). | Recruiters connect with known names; stays outside Spotify Content rules. |
| D19 | Participant leaves mid-session | **Leaving** (without disconnecting Spotify or deleting the account) changes nothing in the MVP: their tracks stay in the playlist, and their votes, language selections and track pool stay in the session until it ends (then deleted with all session data), so they keep counting in recalculations triggered by others. No extra work or Spotify calls for a leave. In "Track sources" a leaver stays listed with "(left)" (D11). **Disconnecting Spotify mid-session takes the participant out of the session;** they can rejoin after reconnecting, and their data is fetched again. If the host disconnects, host transfer applies (D22). If they **disconnect Spotify or delete their account**, their tracks stay in the playlist, their listening data is deleted as the Terms require, and "Track sources" shows them as D11 describes. | A stable playlist and no extra logic for a leave; deletion obligations still met on disconnect. |
| D20 | Voting, languages, recalculation | **Votes:** unlimited, one vote per artist per participant; artists ranked by vote count. **Zero-vote artists** are excluded unless needed to fill the duration. **Artist list:** only artists with at least one track in the session pool. **Languages:** each participant sees the languages in their own pool and selects at least one (unless their pool has none; revised 2026-12-07); a language nobody selected is filtered out; each selected language's share of the playlist is proportional to how many participants selected it (Dana: Hebrew only, Avi: English only → half and half). *(2026-12-07:)* Shares, between languages and between artists, are counted in **number of tracks** (people notice songs, not minutes; accepted trade-off: long tracks take more time than their share); duration, Extend and elapsed playback stay in minutes. A track's language is its auto-detected script bucket (D10). **First build** after all participants tap "Done voting", or when the host taps "Start without waiting". *(Rule finalised in stage 2, 2026-12-02; details in `requirements.md` §3.6.)* The host can tap it any time **after tapping "Done voting" themselves**, no matter how many others are done. Everyone sees a done counter (a number only, e.g. "2 of 5 done"). Accepted trade-off: the host may start before others vote; late voters are included through the review banner and recalculation. **Recalculation** when a new participant finishes voting, or a participant changes votes or language selections and taps "Done voting" again: compute remaining time (duration minus elapsed playback) and rebuild only the remaining part, including the current votes and every fetched pool, to fill that time. *(Revised 2026-12-07:)* A participant's **pool counts from joining** (once fetched), before they tap "Done voting"; only their votes and language selections wait for "Done voting". Joining is not a trigger: the pool enters the next build or recalculation. Accepted trade-off: their tracks can appear before they vote, but only through artists that done participants voted for, or as fallback. **One active session per user.** | Fair, explicit group control that adapts to who is in the room. |
| D21 | Premium | **Only the host** needs Premium. A note next to "Create session" and, since 2026-12-02, next to "Take over as host" (D22): "Hosting requires Spotify Premium". Premium is detected at the **first playback command**; on a Premium-required error, a screen offers to **transfer the host role**. If no Premium host is available, the session continues (voting, playlist) with playback paused and the message "Playback needs a host with Spotify Premium". | `product` is gone from `GET /me`; participants only contribute tracks and vote. |
| D22 | Host transfer | A **"Transfer host"** button is available to the host at any time. A host who leaves or disconnects chooses a successor first. *(Revised 2026-12-02: no automatic transfer.)* Every other participant always has a **"Take over as host"** button: it sends the host an in-app request ("Dana wants to take over as host. Keep / Hand over") that everyone sees with a 60-second countdown. "Hand over" or no answer within 60 seconds transfers the role; "Keep" declines it, and the same participant must wait 2 minutes before asking again. One request at a time. Accepted trade-off: a host whose phone is locked can't answer, so the role may move while playback is fine; the people in the room decide whether to tap. Leaving, disconnecting or deleting the account while hosting requires choosing a successor first. If the host's token refresh fails definitively, it is handled like a host disconnect; with the token gone, their save/remove toggle can't be applied, so their playlist stays in their account as it is. **The playlist follows the host:** a new playlist is created in the new host's account; it keeps **every played track** as history and its **upcoming part is rebuilt from current votes** (revised 2026-12-02, so votes made while updates were paused are not lost). **Total duration never shrinks:** the upcoming part fills the remaining time (duration minus elapsed playback) under the duration rule (target is a minimum). Playback continues from the next track on the new host's side. If the server already knows the host's token failed, "Take over as host" transfers **immediately** (no request); what has been played is **estimated** from clock time since the last playback start the server issued, with no manual correction (accepted trade-off: if the old host had paused, unheard tracks count as played). *(2026-12-06:)* This clock estimate is the general rule for elapsed playback, not only after a token failure. While a host's token is gone and nobody has taken over, everyone sees "Playlist updates are paused until someone takes over as host." The old host's playlist is handled by the old host's toggle (saved with its name, or removed from their library), **before** their tokens are deleted if they are disconnecting. The new host is asked whether to save at session end; the default is the original host's choice. | The API has no ownership transfer and no way to add collaborators (notes §1.6), so the new host needs a playlist they own. |
| D23 | Playlist lifecycle | At session creation the host sets the **duration** (default 60 min, extend-only) and the **save toggle** (+ name); *(2026-12-07)* the host can change the toggle and name at any time until session end. At **playback start** the playlist is created **private** in the host's account. During the session, changes only replace tracks that **haven't played yet**; an extension appends tracks. At **session end**: toggle on → named, made **public**, description "Created with VibeTogether · <date> · <N> participants", and only its link is stored; toggle off → removed from the host's library (`DELETE /me/library` with the playlist URI, which for the owner means unfollowing it; to test, §14). The playlist is created with `public: false` (the API defaults to public). | A half-built playlist never appears on the host's public profile; played history is stable. |
| D24 | "My playlists" tab | Each user sees links to all **saved** playlists from sessions they **participated in** (as host or not). Each entry shows only the **playlist name, date and participant count**, never who participated. **Stored:** the playlist link + the app account IDs of participants *(wording clarified 2026-12-15)* (used only to decide who sees the entry). **One entry per session:** after a host transfer, the tab shows only the session's **latest saved** playlist (it has the full history); if the last host chose not to save, the previous host's saved playlist is shown. **Exactly one link is stored per session.** If that playlist's owner later disconnects Spotify or deletes their account, the session's entry disappears for everyone (no fallback to an earlier host's playlist). The description's participant count is everyone who took part in the session up to that point. A user's entries are deleted when that user disconnects Spotify or deletes their account. A playlist's link is deleted **for everyone** when its owner disconnects Spotify or deletes their account. A **"Save to my Spotify"** button at session end lets each participant add the playlist to their own library (endpoint to verify, §14). | An MVP feature, so storing the link is strictly necessary to operate it (Terms IV.3.1.1). "Save to my Spotify" keeps the playlist even if the link later disappears. |
| D25 | Non-allowlisted user | When Spotify returns 403 on the first data fetch after login, the app shows a clear **"not on the allowlist"** screen (the app runs in Spotify's Personal tier, formerly Development Mode, and only invited accounts can connect), **disconnects Spotify** (tokens deleted at once) and offers **Demo Mode**. *(2026-12-15: a 403 counts as "not on the allowlist" only after the Client Credentials check and the safety net in requirements SR-SPOT-01; an app-wide 403, for example after the owner's Premium lapses, disconnects nobody (SR-SPOT-02). The screen tells the user to connect again once the owner adds them.)* | Honest and helpful; nothing kept for someone who can't use the app; a recruiter who signs up anyway lands in the demo. |

## 9. Data retention

| Data | Kept until | Deleted by |
|---|---|---|
| Participant listening data (tracks, artists), shared artist list, language selections, votes, participant rows, join code | Session end | Host action or cleanup job |
| A participant's listening data, if they disconnect Spotify or delete their account mid-session | Immediately | Disconnect / Delete account |
| Spotify tokens | Disconnect, 6-month expiry, or 30 days without participating in a session | Disconnect / Delete account / cleanup job |
| Saved playlist links (D24) | The playlist's owner disconnects Spotify or deletes their account | Disconnect / Delete account (owner) |
| Participant lists of saved playlists (D24) | A user's entry: that user disconnects or deletes their account. The whole list: the owner does. | Disconnect / Delete account |
| App account | User deletes it | Delete account |
| The playlist itself | Lives in the host's Spotify account (saved) or is removed from their library at session end (not saved) | The app at session end / the host, in Spotify |
| Logs | Never contain listening data | n/a |

After Delete account or Disconnect, the app explains how to remove VibeTogether from the user's Spotify connected apps, with a link to Spotify's account page if one is available (to verify; deleting our tokens does not revoke the app on Spotify's side).

## 10. Demo Mode

- A pool of **8–10 fake personas**, each with a distinct taste and a large set of artists and tracks.
- Each run picks **3–4 personas at random**. They vote randomly but according to their taste, so repeated runs give different but believable results.
- Simulated participants join and vote with **small random delays**, so it feels live.
- Randomness is **seeded**: a fixed seed in tests, a new seed per demo run.
- No Spotify playlist is created.
- The visitor gets a ready-made pool, like a persona, so they have languages of their own to select. The demo covers the full session flow except the features that need a real Spotify account or a second real person (host transfer, Premium, save toggle, "My playlists", disconnect) (2026-12-07).
- **Simulated playback** in accelerated time (about 10 seconds per track): "now playing", a progress bar, and a persona joining mid-way to show the recalculation.
- The "Track sources" button works the same way as in real sessions, with persona names.
- **Content:** real artist names and track titles, **typed by hand** from the author's knowledge or Wikipedia, never pulled from the Spotify API or copied from the Spotify app. No Spotify IDs, no audio, no lyrics. Clearly labelled as demo data, with no Spotify branding on demo screens and no implied artist endorsement. Hand-typed facts are not "Spotify Content" under the Developer Terms (reading of the text, not legal advice). The set includes Hebrew, Arabic and Latin-script artists so the language feature shows.
- **Covers:** polished generated covers (gradients and shapes derived from the artist name, drawn in-app), standing in for album cover art while listening; the voting list shows names only, as in real sessions. Cover Art Archive was rejected: image rights stay with rights holders, plus extra IDs, unclear CORS and no offline use.

## 11. Feature list

### MVP
- App account sign-up/sign-in, privacy policy before signup
- Connect / Disconnect Spotify (Authorization Code flow via Edge Function, token refresh)
- Create session with duration and save toggle; join by code and QR while playback time is left (closed after the time runs out, until an Extend); one active session per user
- Fetch participant data; shared artist list
- Language auto-detection by script
- Language selection and unlimited voting with "Done voting" and live updates (Supabase Realtime)
- Automatic first build ("Start without waiting" for the host)
- **Live playback** on the host's side
- **Recalculation** of the remaining playlist when a participant taps "Done voting" (new, or after changing votes or languages)
- "Track sources" with a consent notice at join
- Premium detection at first playback, and **host transfer** ("Transfer host", required on leave, and "Take over as host" requests)
- Approval step with "Rebuild" before "Start playing"
- Session end: by host (music keeps playing in Spotify), 12-hour inactivity; cleanup job
- **Extend** at any time during playback (host), plus End/Extend when playback finishes
- "Now playing" on the host's screen (cover art, track, artist, link back, Spotify attribution)
- Shared artist list with artist names only (no images)
- Playlist lifecycle: private during the session, saved (named, public, described) or removed at the end
- **"My playlists"** tab and **"Save to my Spotify"**
- Delete account
- "Not on the allowlist" screen with automatic disconnect and a Demo Mode offer
- Demo Mode (in-app fakes)
- APK on GitHub Releases; demo video

### Later
- Veto
- Flutter web build of Demo Mode
- Manual language correction (artist and track level)
- More stage 2 future ideas are listed in `requirements.md` §10

## 12. Success criteria

- A real session with 3+ allowlisted friends works end to end with **live playback**, including a **host transfer**, and ends with a saved playlist in "My playlists".
- A recruiter can install the APK and complete a full Demo Mode session without any account.
- No Spotify secret or service key in the app or repo; all tables have RLS.
- Listening data is gone after session end and on disconnect (verified by tests on the cleanup job and the disconnect flow).
- Each feature has tests; CI runs format, analyze and tests.

## 13. Deferred to later stages

| Topic | Stage |
|---|---|
| ~~Artist weighting formula; how votes and overlap combine; how close a rebuild must get to the remaining time; thin-pool warning~~ (resolved in stage 2, `requirements.md` §4) | 2. Requirements |
| ~~"Start without waiting" majority threshold~~, ~~host-disappearance timeout~~ and ~~extension choices~~ (resolved in stage 2, see D20, D22 and D12) | 2. Requirements |
| Where "My playlists" gets name, date and count (stored vs. read live from the playlist) | 3. Architecture (data model) |
| ~~Language detection method~~ (resolved in stage 2: script buckets, D10) | 2. Requirements |
| **Playback mechanism:** Android SDK App Remote on the host's phone vs. Web API Player endpoints from the server | 3. Architecture (ADR) |
| Sign-in method (email, Google, ...) | 3. Architecture (ADR) |
| Spotify OAuth technical details: `state` handling, linking the Spotify account to the app user, the deep link back to the app, token encryption. (The choice of Authorization Code over PKCE is final, D2.) | 3. Architecture (ADR) |
| Data model, RLS policies, Realtime channels | 3. Architecture |
| **Design document** `docs/design.md` *(added 2026-12-15)*: modules, interfaces, abstract classes, which design patterns are used and where (a catalogue proposed "in our words / where / why", each pattern decided by the project owner), coding conventions (naming, folder structure, error handling, test style), and diagrams in Mermaid (system diagram, session state diagram, UML class diagrams for the boundaries and the core). Written **after** the stage 3 ADRs, bringing together the interfaces and patterns each ADR assumes and settling conflicts. A living document: a structural change during implementation updates it in the same PR. See `architecture-principles.md` §5 and §8. | 3. Architecture (last step) |
| Screens and exact UI (incl. "Track sources" button placement and wording) | UI design (within stage 2–3) |
| Work breakdown | 4. Roadmap |

## 14. Open items to verify

1. ~~Top-tracks and recently-played limits and time ranges~~ Resolved: max 50, three time ranges (notes §1.4, §5 item 5).
2. ~~**Test with our app:** `DELETE /me/library` with a playlist URI removes the host's playlist~~ **Observed 2026-12-14:** `200` in Development Mode (now the Personal tier) on the host's own private playlist, and playback continues (notes §1.9 T4). (D23, notes §1.6)
3. **Test with our app:** `PUT /me/library` with a playlist URI, for "Save to my Spotify". **Partly observed 2026-12-14:** `200` when the owner re-saves their own private playlist (notes §1.9 T4b). Still open: a participant saving another user's public playlist. (D24, notes §1.6)
4. Playlist description length. (`public: false` on create and later changes via `PUT /playlists/{id}` are confirmed, notes §1.6.)
5. ~~**Test early:** what the Spotify client does when the playlist that is playing is edited.~~ **Observed 2026-12-14:** `DELETE` + `POST` with a position on `/playlists/{id}/items` is picked up within about 1 s, locked or unlocked, without interrupting the playing track; an edit about 11 s before the actual track change (19 s before the nominal end) still applied; track changes come about 8 s before the nominal end (notes §1.9 T1). (D23, notes §1.6, §1.7)
6. All required scopes must be requested at the first Spotify connection (list in notes §1.6). *(2026-12-15: proposed list in `docs/research/spotify-client-review.md` §3: 4 always-on scopes, plus 2 for Web API playback; `playlist-read-private` is added only if probe test (a) in item 20 fails.)*
7. ~~Whether Spotify offers a token revoke endpoint, and the link to the connected-apps page.~~ **Resolved 2026-12-15:** the link is https://www.spotify.com/account/apps/ (notes 1.5; confirmed by the project owner on 2026-12-15 to open the list of connected apps; requirements FR-ACC-06). No revoke endpoint was found on the pages read (notes 1.5); that is not proof that none exists.
8. `pg_cron` availability on the Supabase free tier.
9. Spotify Blend and Jam descriptions (for §5), against Spotify's current pages.
10. **Test with our app:** the error a non-Premium user gets on a playback command. The Web API Player endpoints require Premium but no page names the error; the App Remote pages don't mention Premium. (D21, notes §1.7)
11. ~~**Test with our app:** playback continues into tracks appended near the end of the playing playlist (Extend).~~ **Observed 2026-12-14:** it does, locked and unlocked, with the append about 7 s before the actual change (notes §1.9 T3). (D12)
12. ~~**Test with our app:** what happens when the currently playing track is replaced in the playlist.~~ **Observed 2026-12-14:** it keeps playing to its end, then the track inserted at its position plays next, locked and unlocked (notes §1.9 T2). (D20, requirements SR-RECALC-03)
13. ~~**Test with our app:** what happens when the playlist is removed from the host's library while it is playing.~~ **Observed 2026-12-14:** nothing audible; playback continues into the next tracks, locked and unlocked (notes §1.9 T4). (D23)
14. ~~**Test with our app:** what `GET /me/player` returns after the playlist ends (Autoplay on / off) and after a pause of more than 10 minutes.~~ **Observed 2026-12-14** (notes §1.9 T5): (a) Autoplay on: a track outside the playlist, while `context` still names our playlist; (b) Autoplay off: `204` (no state), the phone becomes inactive and a start needs its `device_id`; no jump back to track 1, so the "looks finished" rule never fired; (c) after 11 minutes paused and locked: `204`, and even the `device_id` was "not found" until the Spotify app was opened. Requirements updated 2026-12-14: "looks finished" removed (SR-PLAY-03, FR-EXT-02), device step added (SR-PLAY-07). (D12, requirements SR-PLAY-03, FR-EXT-01)
15. ~~**Confirm in the Dashboard** (User Management counter) that the Personal tier allows the owner **plus 5** other users, then decide whether sessions may have **6** participants.~~ Confirmed 2026-12-14 in the Dashboard: the probe app's User Management tab shows "0/5 added, 5 slots left" with the owner not listed, and the owner still logged in and ran the probe; the banner says "You can add a maximum of 5 users" without mentioning the owner. So the owner does not count: **owner + 5**. **Decided 2026-12-14:** NFR-SCALE-01 raised to 6 participants (owner + 5). (notes §1.1)
16. **Requirement gap: end user agreement.** Developer Terms V.11 require an enforceable end user agreement that users must accept, with five minimum terms (notes §4.3). The MVP has only a privacy policy (requirements FR-ACC-01). Applies to existing developers from **2027-01-07**. To decide: how the agreement is shown and accepted.
17. ~~**Decide the AI-tool workflow rules** under Developer Terms IV.4.~~ **Closed 2026-12-15:** the rules are in [`CLAUDE.md`](../CLAUDE.md), in force from 2026-12-15 (not only from 2027-01-07). CLAUDE.md is also our record of which AI tools are used and how, for Terms IV.4.3 (notes §4.3).
18. ~~**Action for the project owner:** turn on multi-factor authentication on the Spotify developer account (Developer Terms Appendix A, Annex II). Applies from **2027-01-07**.~~ **Done 2026-12-14:** the project owner turned on 2-step verification at accounts.spotify.com on their regular Spotify account. Spotify's help page "Setting up 2-step verification for Spotify for Artists" still says it "is only available to Spotify for Artists users right now", so that page is out of date. (notes §4.3)
19. **Action for the project owner (Dashboard checks, 2026-12-15):** for the VibeTogether app, note the "Web API tier" on the app overview, the refresh token lifetime, and whether app scopes need configuring there (notes §5 item 14). Also Developer Policy §VII.1.2: the developer account must be registered with an actively monitored email address (notes §4.2).
20. **Probe tests (2026-12-15)**, in `tools/spotify-probe` (README, "Tests (a)–(c)"). Results stay local; only status codes and yes/no answers are reported. Each serves a decision of 2026-12-15 (thread numbering D2–D4, not this document's D-numbers): (a) with a token **without** `playlist-read-private`, `GET /playlists/{id}` on the owner's own private playlist: do items come back, and are they paged? Serves the scope decision (4 always-on scopes, or add `playlist-read-private`; research note §3, notes §1.8). (b) A Client Credentials token, `GET /search` with a made-up query and `limit=1`: expect `200`. Serves the app-wide 403 check (notes §1.10). (c) `account_id` present in `GET /me`. Serves the decision to store `account_id` only (notes §1.4).

The Developer Terms, last updated 2026-12-08, effective for existing developers 2027-01-07 (re-checked 2026-12-12; incl. IX.4 onward and Appendix A as read on 2026-12-01), the Developer Policy (effective 2027-01-07) and the Branding Guidelines are read and verified in `docs/spotify-api-notes.md` §4.3 and §4.4; this document relies on them.
