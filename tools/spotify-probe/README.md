# Spotify playback probe

A **behaviour probe**, not app code. It is a small interactive Dart script that checks how the real Spotify client behaves in cases the Web API docs don't describe. These cases are listed in `docs/project-definition.md` §14 (items 5, 11, 12, 13, 14, and item 2 and part of item 3 along the way):

- editing the playlist that is playing,
- appending tracks near its end,
- replacing the track that is playing,
- removing the playlist from the library while it plays,
- what `GET /me/player` returns after the playlist ends and after a long pause.

The results are **observations from one run**: one date, one Spotify app version, one Android version, one account. They are recorded in `docs/spotify-api-notes.md`, and the requirements and ADRs cite them from there, not from this folder.

## Safety

- **No secret in the main mode.** It logs in with Authorization Code with PKCE on a loopback redirect, which needs only the Client ID.
- **The client-credentials mode (test (b)) needs the client secret, locally only.** It asks for it with hidden input (recommended). Don't type it on a PowerShell command line: PSReadLine saves command lines in plain text in its history file, and `Remove-Item` doesn't remove that line. It also reads `$env:SPOTIFY_CLIENT_SECRET` or `client_secret.txt` in this folder (gitignored) if one is already set up. Never put it in code, the repo or a chat (`CLAUDE.md` rule 3). It is never printed or logged.
- **The access token lives only in memory.** It is never printed, logged or saved, and it is gone when the script exits.
- **No IDs or names in the results.** `results.txt` holds labels (`A1`–`A6` original tracks, `R1`–`R8` replacements, `E1`–`E2` extension; since test (h), `X1`, `X2`… for any other track, numbered in the order the probe first sees them), HTTP status codes and player fields. It never holds track names, Spotify IDs, device names or tokens. Track names appear on your screen only, with the `tracks` command.
- **Local output is gitignored.** That covers `results.txt`, `client_secret.txt` and `.dart_tool/`.
- **Every Spotify call is one you type.** A full run makes about 58 calls, counted by `calls`.

## One-time setup

**Spotify dashboard** ([developer.spotify.com/dashboard](https://developer.spotify.com/dashboard)): create a separate app and keep it for future probes. The production VibeTogether app gets none of these settings.

1. Name: `VibeTogether probe`. Description: `Behaviour probes against the Spotify API. Not the production app.`
2. Redirect URI: `http://127.0.0.1:8888/callback` exactly. Spotify rejects `localhost`.
3. APIs used: **Web API** only.
4. Settings > User Management: add your own Spotify account if it isn't listed.
5. Copy the **Client ID**. The main mode doesn't need the client secret; only test (b) below does.

**Phone:** a Premium account and the Spotify app, with Autoplay off (Settings > Playback), shuffle off and repeat off. Before the run, play any song for a few seconds and pause, so the phone is the active device.

## Run (PowerShell)

```powershell
cd tools\spotify-probe
dart pub get
$env:SPOTIFY_CLIENT_ID = "<your client id>"
dart run bin/probe.dart
```

The browser opens Spotify's consent page. After you approve it, the script asks for the Spotify app version and the Android version, then shows a `>` prompt. Type `help` for the commands. Write anything you see on the phone with `note <text>`.

When you're done, type `quit`. `results.txt` stays on your computer: report only the specific lines a test asks for (status codes, yes/no answers), never the whole file (definition §14 item 20, `CLAUDE.md` rule 1). The track names that `setup` and `tracks` show on screen are for you only; don't copy them anywhere.

## Commands

| Command | Spotify calls | What it does |
| --- | --- | --- |
| `setup` | 3 | Picks 16 of your top tracks (90 s or longer), creates a private playlist, adds A1–A6 |
| `start` | 1 (+1) | Plays the playlist from A1. If there's no active device, it looks up the phone once |
| `status` | 1 | `GET /me/player`, logged |
| `near-end [s]` | 2 | Seeks to `s` seconds (default 20) before the end of the playing track |
| `replace <labels>` | 2 | Removes these tracks and inserts the next R tracks in their place |
| `replace-current` | 3 | A status, then replaces the playing track |
| `append` | 1 | Adds the next E track at the end |
| `queue` | 1 | Test (h): `GET /me/player/queue`; logs the label of the playing item and of every queue item, and how many items came back |
| `playlist-order` | 1 | Test (h): `GET /playlists/{id}`; logs the playlist's real order as labels and whether it matches the probe's own order |
| `marker-test` | 3 + 1 per page | Test (h6): a new playlist "VibeTogether probe (test h)" with a random marker in its description, plus A1; then `GET /playlists/{id}` and `GET /me/playlists` (50 per page, at most 5 pages). Logs only "marker returned: yes/no" (and, for the list, whether the playlist was listed) |
| `marker-recheck` | 1 + 1 per page | Test (h6): the same two reads again, for example a few minutes later |
| `move <label> <after>` | 1 | Test (g1): one reorder call (`PUT /playlists/{id}/items` with `range_start` and `insert_before`) that moves the track to right after the other one |
| `plan-edit <labels>` | 1 + 1 per step | Test (g2): a status, then makes the part after the playing track exactly these labels without deleting first: inserts the new R tracks right after the playing track, deletes the tracks that left, reorders the rest (one call per move). After each step it asks what the phone shows as next and after how many seconds |
| `play-last` | 2 | Plays the last track and seeks to 30 s before its end |
| `play-from <label>` | 1 | Plays the playlist from that track |
| `unfollow` / `refollow` | 1 | `DELETE` / `PUT /me/library` with the playlist URI |
| `new-playlist` | 2 | A fresh private playlist with the current order |
| `read-playlist` | 1 | Test (a): `GET /playlists/{id}` on the test playlist; logs only whether items came back and how they are paged |
| `me` | 1 | Test (c): `GET /me`; logs only whether `account_id` and `id` are present |
| `public-test` | 5 | Test (d): a new playlist with `public: false` (plus A1), `GET`, `PUT /playlists/{id}` with `public: false`, `GET`; logs the status codes and the `public` value each time |
| `public-unfollow` | 4 | Test (e): a new playlist with `public: false` (plus A1), `DELETE /me/library` with its URI, `GET`; logs the status codes and the `public` value |
| `collab-test` | 3 | Test (f), part 1: a new playlist with `collaborative: true` and `public: false` (plus A1), `GET`; logs the status codes and the `public` and `collaborative` values |
| `collab-unset` | 2 (6 on `403`) | Test (f), part 2: one `PUT /playlists/{id}` on the test (f) playlist with `collaborative: false` and `public: true`, `GET`. If that `PUT` returns `403`: `PUT` with `collaborative: false`, `GET`, then `PUT` with `public: true`, `GET`. Same logging |
| `order`, `tracks`, `note`, `calls` | 0 | Local only |

## Run sheet

The full plan, with what each result changes, is the "Spotify playback behaviour test plan" doc. Run the tests in this order. The labels assume each step went as planned, so check with `order` if not.

1. **T0:** `setup`, then `start` (phone unlocked).
2. **T1a**, unlocked: while A1 plays, `replace A2 A3`, time how long until R1 shows as next, `near-end`, `status`.
3. **T1b**, locked: while R1 plays, `near-end`, lock the phone, `replace R2 A4`, listen at the transition, `status`. Run T1c (the same kind of edit on the two tracks after the playing one, with more than a minute left) only if T1b fails. T1c uses two more R tracks, so the R labels in later steps shift by two: check with `order`.
4. **T2a**, unlocked: `replace-current`, `status`, `near-end`, `status`. **T2b**, locked: the same steps.
5. **T3a**, unlocked: `play-last`, `append`, `status`. **T3b**, locked: `near-end`, `append`, `status`.
6. **T5a**, Autoplay off: `play-last`, let the playlist end, `status` at +30 s and at +3 min. **T5b**, Autoplay on: the same with one `status` at +30 s, then turn Autoplay off. **T5c:** `play-from A5`, pause on the phone, lock it, wait 11 min, `status`, `play-from A6`, `status`.
7. **T4a**, unlocked: `play-from A5`, `unfollow`, `near-end`, `status`.
8. **T4b**, locked: `refollow` (if it fails, `note` it and run `new-playlist`), `play-from R1`, lock the phone, `unfollow`, `near-end`, listen, `status`.

The probe app can stay in the dashboard. Nothing sensitive is left behind.

## Tests (a)–(c), 2026-12-15 (definition §14 item 20)

Results stay local. Report only the status codes and yes/no answers from `results.txt`.

**Scopes.** The default scopes don't include `playlist-read-private`, so test (a) needs no special setup. After login, `results.txt` lists the requested and the **granted** scopes (from the token response). To request a different set, set `$env:SPOTIFY_PROBE_SCOPES` (space-separated) before running. Each run logs in again, so a new set takes effect on the next run; Spotify may skip the consent page if you already approved those scopes.

**(a) and (c)**, in the main mode:

```powershell
$env:SPOTIFY_CLIENT_ID = "<your client id>"
dart run bin/probe.dart
```

Then `setup` (3 calls), `read-playlist`, `me`, `quit`. The answers for (a): the "playlist-read-private granted" line (must be `no`), the status of `GET /playlists/{id}`, whether `items` came back, and the paging line (`total`, `next`). For (c): the `account_id present` line. Remove the test playlist afterwards in Spotify if you like.

**(b)**, the client-credentials mode (no phone or login needed):

```powershell
$env:SPOTIFY_CLIENT_ID = "<your client id>"
dart run bin/probe.dart client-credentials
```

It asks for the client secret with hidden input: paste it from the Dashboard and press Enter. It makes two calls: the token request and one `GET /search` with a made-up query and `limit=1`. It logs both status codes only; the search response body is never read. The expected result is `200` (an empty result is fine).

## Tests (d) and (e), 2026-12-15: does `public: false` hold?

On 2026-12-15 a playlist created with `public: false` came out public (notes §1.9). These tests check it again. Both need `setup` first: each new playlist gets track A1, because an empty playlist might not show on a profile.

1. `setup`, then `public-test`. Report the `public` lines (after create, after `PUT`) and the status codes. Then look at the playlist "VibeTogether probe (test d)" in the Spotify app: public or private?
2. `public-unfollow`. Report the `public` lines and the `DELETE /me/library` status. Then check whether "VibeTogether probe (test e)" appears on your public Spotify profile.
3. Re-run test (a) on a truly private playlist. Keep the probe running (it still knows the playlist from step 1's `setup`). In the Spotify app, make "VibeTogether probe test" private by hand. Then `read-playlist`. Report the "playlist-read-private granted" line (must be `no`), the status of `GET /playlists/{id}`, the `public=` value (must be `false`, or the change didn't take and the result doesn't answer (a)), whether `items` came back, and the paging line.

`results.txt` gets labels, status codes and the `public` field only.

## Test (f), 2026-12-15: does a collaborative playlist stay off the profile?

Tests (d) and (e) showed that `public: false` is ignored (notes §1.9). Spotify's playlist concepts page says a collaborative playlist can't be public (notes §1.6, S22). Test (f) checks whether `collaborative: true` keeps a playlist private, and whether it can be made public again at session end. It needs `setup` first, for A1.

1. `collab-test`. Report the `POST /me/playlists` status and the `public` and `collaborative` lines (create response and `GET`). Then look at "VibeTogether probe (test f)" in the Spotify app: public or private? Does it appear on your public profile?
2. `collab-unset`. It sends one `PUT /playlists/{id}` with `collaborative: false` and `public: true`. The same page says changing a playlist between collaborative and public returns `403`, so if that `PUT` returns `403`, the probe at once tries two separate `PUT`s, first `collaborative: false`, then `public: true`, with a `GET` after each. Report every `PUT` status and every `public` and `collaborative` line. Then check the app and your profile again. One run answers whether session end needs one call or two.

`results.txt` gets labels, status codes and the `public` and `collaborative` fields only.

## Test (g), 2026-12-17: is a reorder on the playing playlist picked up in time?

ADR 0005 (PR 31) has a new way to edit the upcoming part during a recalculation: never delete before adding. Insert the new tracks right after the playing track, delete the tracks that left the plan, then reorder the rest with the reorder call. The project owner decided to use it **if** this test shows that a reorder on the playing playlist is picked up in time; otherwise the recalculation keeps delete-then-append. T1a and T1b already showed that inserts and deletes are picked up within about 1 s.

Phone **unlocked**, so you can watch the queue; the same run conditions as before (Autoplay off, shuffle and repeat off). Use a fresh run, so the labels below hold; check with `order` if anything went differently.

1. `setup`, then `start`. The order is `A1 A2 A3 A4 A5 A6`.
2. **(g1)** While A1 plays, with more than a minute left: `move A3 A1`. The order becomes `A1 A3 A2 A4 A5 A6`. Watch the phone's queue and write how many seconds it took until A3 showed as next: `note A3 next after N s`. Then `near-end`, wait for the track change, `status`. Expected: `item=A3`.
3. **(g2)** While A3 plays, with more than a minute left: `plan-edit R1 A5 A2 A6`. It runs three steps and asks after each one what the phone shows as next and after how many seconds (labels only):
   - insert R1 after A3: `A1 A3 R1 A2 A4 A5 A6`
   - delete A4: `A1 A3 R1 A2 A5 A6`
   - reorder A5 before A2: `A1 A3 R1 A5 A2 A6`
4. Check that the planned order plays: `near-end`, wait for the change, `status` (expected `item=R1`); again (expected `A5`); again (expected `A2`).

About 21 Spotify calls. Report from `results.txt`: the status code of every `PUT … (reorder …)`, `POST` and `DELETE` line, the `item=` label of each `status` line, and your `NOTE` lines (seconds until the queue changed). Nothing else.

## Test (h), 2026-12-17: Spotify Jam, the play queue, and the description marker

ADR 0005 question 12 (definition §14 item 22): songs added to the **play queue** (by Jam guests, or by the host with "Add to queue") play between playlist tracks without being in the playlist. Before deciding anything, this test checks where such songs go, what `GET /me/player/queue` shows, and what `GET /me/player` reports while one plays. Part 6 answers ADR 0005 question 11: does a marker in our own playlist's description come back?

**Scopes changed:** the default scopes now include `playlist-read-private`, because the app requests it since 2026-12-17 and `GET /me/playlists` (part 6) needs it. Spotify may show the consent page again on this run.

**You need:** the host phone (the probe's Premium account) and a **second Spotify account on a second phone**, which joins the Jam. Spotify's support page says Premium is needed to start a Jam and to join remotely; a Free account can join in person. Both phones unlocked; Autoplay, shuffle and repeat off on the host phone.

Logged: labels (`A1`…, `R1`…, `E1`…, and `X1`, `X2`… for songs the probe didn't pick), status codes, counts and yes/no answers. Pick any songs you like on the phones; their names never reach `results.txt`. When a song comes up, write what you did with `note` (for example `note guest added a song not in the playlist`), never the song's name.

1. `setup`, then `start` (A1 plays). On the host phone start a Jam from what's playing; join it with the second phone. In the Jam settings, leave "Let others change what's playing" **on**. `note` the settings. Then `queue` and `playlist-order` (the baseline: how many items the queue returns, and the playlist `A1 … A6`).
2. **Guest adds a new song** (one not in the playlist) to the queue from the second phone. Then `playlist-order` (did the playlist change?) and `queue` (is it there, as `X1`, and where?). Write where the phones show it: `note`.
3. **Guest adds a copy of a playlist track** (A5) to the queue. Then `playlist-order` and `queue`: can a queued A5 be told apart from A5 as the playlist's continuation (does A5 appear twice)?
4. **Guest rearranges the queue** (drag `X1` to another place, or move a playlist track). Then `playlist-order` (did the playlist change?) and `queue`.
5. **Host uses "Add to queue"** in the Spotify app on the host phone for another new song. Then `playlist-order` and `queue` (it should appear as the next `X` label).
6. **While a queued song plays:** `near-end` on the playing track until a queued song (`X…`) starts, then `status` (what `item` and `context` show) and `queue`. Then `near-end` and `status` once more, to see what follows it.
7. **Marker (ADR 0005 question 11):** `marker-test`. Then, a few minutes later, `marker-recheck`.

About 25–30 Spotify calls. Report from `results.txt`: every status code; the `queue:` lines (labels and `items=` count); the `playlist (Spotify):` lines (including "matches probe order"); the `status:` lines from step 6 (`item=` and `context=`); the three "marker returned" lines and the "listed" line; and your `NOTE` lines. Nothing else. Remove the two test playlists afterwards in Spotify if you like, and end the Jam.
