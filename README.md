# VibeTogether

VibeTogether is an Android app for a small group of friends who are together, for example on a road trip or at a party. Each person connects their own Spotify account, the group picks languages and votes on artists, and the app builds a playlist from the tracks they actually listen to. It plays live on the host's phone, and the part that hasn't played yet is rebuilt when someone finishes voting or changes their votes.

> **Current state:** in the architecture stage. The design is documented in detail, and there is **no app code yet**. This page describes the planned MVP.

**Contents:** [Status](#status) · [Why](#why) · [How it works](#how-it-works) · [Features](#features) · [Tech stack](#tech-stack) · [How this project is built](#how-this-project-is-built) · [What's next](#whats-next) · [Can I try it?](#can-i-try-it) · [Documentation](#documentation)

## Status

| Stage | State | Output |
|---|---|---|
| 1. Project definition | Done | [project-definition.md](docs/project-definition.md) |
| 2. Requirements | Done | [requirements.md](docs/requirements.md) |
| 3. Architecture | **In progress** | [architecture-principles.md](docs/architecture-principles.md), [ADRs](docs/adr/), [design.md](docs/design.md) (proposed) |
| 4. UI/UX | Next | |
| 5. Roadmap | Not started | |
| 6. Implementation | Not started | |

**Architecture decision records (ADRs)**

| ADR | Decision in one line | Status |
|---|---|---|
| [0001 Playback mechanism](docs/adr/0001-playback-mechanism.md) | The server controls playback through the Spotify Web API, so it works while the host's phone is locked. | Accepted |
| [0002 Shared clock function](docs/adr/0002-shared-clock-function.md) | "Which track is playing now" is written in both Dart and TypeScript, and both are tested against the same file of examples. | Accepted |
| [0003 App sign-in](docs/adr/0003-app-sign-in-method.md) | Google sign-in through Supabase Auth, separate from the Spotify connection. | Accepted |
| [0004 Spotify connection](docs/adr/0004-server-side-spotify-connection.md) | Spotify tokens are encrypted and stay on the server, with one refresh at a time per user. | Accepted |
| [0005 Session concurrency](docs/adr/0005-session-concurrency.md) | Changes to a session go through a job queue, one at a time, so they can't overwrite each other. | Accepted |
| [0006 Data model and RLS](docs/adr/0006-data-model-and-rls.md) | The app only reads, limited by row-level security (RLS). Every write goes through an Edge Function. | Accepted |
| [0007 Realtime](docs/adr/0007-realtime.md) | The server sends phones a small "something changed" signal, never the data itself. The app then reads the data from the database. | Accepted |
| [0008 Code structure and dependency injection](docs/adr/0008-code-structure-and-di.md) | The app is a pure Dart core package plus a Flutter app wired with Riverpod. The server has one Edge Function per area, with the logic in shared modules. | Accepted |
| [0009 Tests and CI](docs/adr/0009-tests-and-ci.md) | Database rules are tested on a real local Supabase in CI, nothing merges with a failing check, and only tested code is deployed. | Accepted |

## Why

**The problem:** when a group listens together, one person usually controls the music and the others have no easy way to influence it. Generic "mood" playlists don't reflect the taste of the people in the room.

**What is different here:**

- **The group decides.** People choose languages and vote on artists.
- **Only the group's own music.** Tracks come from the participants' top and recently played tracks.
- **Language is a real choice.** The playlist follows the group's language choices proportionally.
- **It is transparent.** "Track sources" shows who voted for the artist and whose music a track comes from. People are told this when they join.
- **Listening data is temporary.** It is deleted when the session ends.

## How it works

1. The host creates a session and sets how long the playlist should be.
2. Friends join with a code or a QR code.
3. The server builds a shared artist list from everyone's top and recent tracks.
4. Each person selects languages, votes for artists and taps "Done voting".
5. The host reviews the playlist, rebuilds it if needed, and starts playing.
6. When someone taps "Done voting" during playback, for the first time or after changing their choices, the part that hasn't played yet is rebuilt. Joining alone doesn't trigger a rebuild, and played tracks never change.
7. At the end, the playlist is saved for everyone or removed, as the host chose.

The full flow is in [definition §7](docs/project-definition.md#7-core-flow-mvp).

## Features

**Planned for the MVP**

- **Accounts:** app sign-in, connect and disconnect Spotify, delete account
- **Sessions:** join by code or QR, live updates, 12-hour inactivity limit
- **Voting:** shared artist list, languages detected by script (Hebrew, Arabic, Latin and others), unlimited artist votes
- **Playlist:** automatic build, host approval with "Rebuild", recalculation during playback, "Track sources"
- **Host controls:** live playback, "Now playing", extend the session, transfer the host role
- **Afterwards:** "My playlists" and "Save to my Spotify"

**Later:** a veto, a Demo Mode that needs no Spotify account, manual language correction, and screenshots in this README.

The complete list is in [definition §11](docs/project-definition.md#11-feature-list).

## Tech stack

- **App:** Flutter (Android)
- **Backend:** Supabase (Postgres, Auth, Edge Functions in TypeScript, Realtime)
- **Music:** Spotify Web API

The server side is stateless; all session state lives in Postgres.

## How this project is built

- **In stages.** Definition, requirements, architecture, UI/UX, roadmap, implementation. No app code is written before stages 1–5 are approved.
- **Decisions are written down.** Every major technical decision is an [ADR](docs/adr/) with the options, the trade-offs and the reason for the choice.
- **Spotify's behaviour is tested, not assumed.** A small [probe tool](tools/spotify-probe/README.md) checks the real API before a decision depends on it. For example, it showed that Spotify ignores the request to create a private playlist, and the design changed because of it ([D23](docs/project-definition.md#8-decisions-made-in-this-stage)).
- **AI-assisted, human-decided.** I work with Claude on research, documents and code. I am the product owner: I review everything and make every decision. The rules are in [CLAUDE.md](CLAUDE.md).

## What's next

1. **Finish stage 3:** decide the open points in [docs/design.md](docs/design.md), which brings the ADRs together.
2. **Stage 4, UI/UX:** screens, user flows and wording.
3. **Stage 5, roadmap:** split the work into small tasks.
4. **Stage 6, implementation:** build the MVP and record the demo video.

## Can I try it?

Not by downloading it. The app uses Spotify's Personal tier, which allows only the owner and up to 5 people on an allowlist ([definition §4](docs/project-definition.md#4-constraints)). Instead, the MVP will include a demo video of a full real session, from creating it to saving the playlist.

## Documentation

- [Project definition](docs/project-definition.md): what the project is, its scope and its decisions
- [Requirements](docs/requirements.md): what the app must do
- [Architecture decision records](docs/adr/): how it will work, and why
- [Architecture principles](docs/architecture-principles.md): the design principles and how they are checked
- [Design](docs/design.md): modules, interfaces, patterns and coding conventions (proposed)
- [Spotify API notes](docs/spotify-api-notes.md): what the API allows, with sources and probe results

---

VibeTogether is not affiliated with or endorsed by Spotify.
