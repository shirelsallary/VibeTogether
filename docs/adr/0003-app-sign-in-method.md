# ADR 0003: App sign-in method

**Status:** Accepted (decided by the project owner on 2026-12-16, CLAUDE.md rule 9). §8 records the decision. §2–§5 are kept as they were proposed, so the reasoning stays visible.
**Date:** 2026-12-16
**Stage:** 3 (Architecture & data model), third ADR
**Inputs:** [`requirements.md`](../requirements.md) FR-ACC-01…07, SR-TOKEN-01…03, SR-DATA-02, NFR-SEC-01…03, NFR-PRIV-01, NFR-COST-01, NFR-PORT-01, NFR-SCALE-01, §11; [`project-definition.md`](../project-definition.md) D2, D11, D15, D17, D24, D25, §4 (`GET /me` has no email), §9 (retention), §13 table ("Sign-in method (email, Google, ...)": stage 3 ADR); [ADR 0001](0001-playback-mechanism.md), [ADR 0002](0002-shared-clock-function.md); [`research/spotify-client-review.md`](../research/spotify-client-review.md) §3 (scopes); [`spotify-api-notes.md`](../spotify-api-notes.md) §1.4, §1.5, §6.1; [`architecture-principles.md`](../architecture-principles.md) §3, §5, §8; the project rules (no secret in the client, Spotify tokens only in Edge Functions, RLS on every table, new dependencies need approval).

---

## 1. Context

### 1.1 What is already decided

- **D2 (final):** VibeTogether has its **own app account**, separate from the Spotify connection. "Connect Spotify" is a second step: Authorization Code flow, the code exchanged in an Edge Function, Spotify redirecting to an HTTPS Edge Function URL. Reason recorded in D2: Spotify tokens never reach the phone, and Spotify no longer returns the user's email (`GET /me`, notes §1.4), so Spotify can't be the identity behind an account.
- **FR-ACC-01:** sign up / sign in with an app account; the privacy policy is shown **before** signup. "Sign-in method decided in stage 3": this ADR.
- **D17 / FR-ACC-04:** in-app Delete account, run by an Edge Function with the service key.
- **D24:** "My playlists" stores the **app account IDs** of participants, so the app account must be **stable**: the same person must get the same account back after reinstalling the app or changing phones.
- **D11:** a participant who disconnects Spotify stays listed **by name** in "Voted for this artist". So the name shown in a session is app data, not Spotify data (Spotify Personal Data is deleted on disconnect, SR-DATA-02).
- **D25 / NFR-SCALE-01:** only the owner plus up to 5 people on Spotify's allowlist can use the Spotify side at all.
- **NFR-COST-01:** free tiers only. **Project rule:** a new dependency, a paid service and a database schema change each need the owner's approval.

### 1.2 What the sign-in method has to give us

1. A stable **user ID** (`auth.uid()` in Supabase) that every RLS policy (NFR-SEC-03), the Spotify token record (SR-TOKEN-02), the session tables and D24's participant lists hang off.
2. A **session on the phone** (Supabase access and refresh tokens) that the app sends to the database and to Edge Functions, which read the user from the verified JWT and never from the request body.
3. A way **back in** after reinstalling or changing phones (D24).
4. No secret in the app (NFR-SEC-01): only the project URL and the publishable key, which are public by design.
5. Free (NFR-COST-01) and small enough for a group of at most 6.

### 1.3 Facts checked for this ADR (2026-12-16)

All from Supabase's and the packages' own pages on 2026-12-16; nothing here is tested in this project yet.

| Fact | Source |
|---|---|
| Supabase's built-in email sender **only delivers to the email addresses of the project's team members** ("Email address not authorized" for anyone else), has a low hourly limit that "can change without notice", and is "not meant for production use". Any email-based sign-in (magic link, one-time code, email + password confirmation, password reset) needs a **custom SMTP** service for other people. | [Supabase: Send emails with custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp) |
| With custom SMTP, Supabase starts at 30 auth emails per hour (adjustable). | same page |
| Example SMTP service: Resend's test domain sends only to the account owner's own address; "to send emails to other recipients, please verify a domain". So at least this provider needs a **domain we own**, which usually costs money. Whether another free provider can send from a single verified address without a domain is **[not checked]**. | [Resend: 403 error on the resend.dev domain](https://resend.com/docs/knowledge-base/403-error-resend-dev-domain) |
| Email one-time codes (6 digits) and magic links share one implementation; the code is chosen by putting `{{ .Token }}` in the email template. A code can be requested once per 60 s by default and expires in at most one day. A magic link on a phone needs a deep link back into the app; a code does not. | [Supabase: Passwordless email logins](https://supabase.com/docs/guides/auth/auth-email-passwordless) |
| Native Google sign-in on Android: the app gets a Google **ID token** and calls `signInWithIdToken(provider: google, idToken, nonce)`. Setup: a Google Cloud **Web** client ID (used by the Android app) and an **Android** client ID with the app's SHA-1 fingerprint (one per signing key: debug and release). Nonce checking is on by default. | [Supabase: Login with Google](https://supabase.com/docs/guides/auth/social-login/auth-google) |
| `google_sign_in` 7.2.0 (latest on pub.dev, 2025-09-17): `initialize(serverClientId:, nonce:)`, then `authenticate()`. `supabase_flutter` 2.18.5 (2026-12-11) uses `gotrue` 2.27.3, whose `signInWithIdToken` takes `idToken` (required), `accessToken` (optional) and `nonce` (optional). | pub.dev package archives, read 2026-12-16 |
| `supabase_flutter` keeps the Supabase session in **SharedPreferences** by default (app-private storage, not encrypted). | `supabase_flutter` 2.18.5 source, `lib/src/local_storage.dart` |
| Supabase as an OAuth client of another provider: "Provider tokens are intentionally not stored in your project's database", Supabase "does not manage refreshing the provider token", and the tokens come back to the client that completed the flow. | [Supabase: Social sign-in](https://supabase.com/docs/guides/auth/social-sign-in) |
| Anonymous users "have no way of signing back in as the same user if they are signed out". | [Supabase: Users](https://supabase.com/docs/guides/auth/users) |
| Edge Functions verify the caller's JWT by default (`verify_jwt = true`); a function that a third party calls (such as Spotify's redirect) turns that off and checks its own input. | [Supabase: Securing Edge Functions](https://supabase.com/docs/guides/functions/auth) |

### 1.4 Ruled out before the options

- **Spotify as a Supabase Auth provider ("Sign in with Spotify").** Against D2 (final): Supabase hands the Spotify tokens to the phone and does not store or refresh them (§1.3), which breaks NFR-SEC-02 and SR-TOKEN-02; and Supabase's Spotify guide describes an email confirmation step, while Personal-tier apps get no email from Spotify (notes §1.4; [Supabase: Login with Spotify](https://supabase.com/docs/guides/auth/social-login/auth-spotify)).
- **Anonymous accounts only.** No way back in after a reinstall (§1.3), so D24's "My playlists" would be lost, and nothing identifies the person on a new phone.
- **Phone number with SMS code.** Needs a paid SMS provider (NFR-COST-01).

---

## 2. Options

### Option A: Google sign-in on the phone (native, ID token)

The app shows the privacy policy, then a "Continue with Google" button. Android's account picker returns a Google ID token for an account already on the phone; the app passes it with a nonce to Supabase (`signInWithIdToken`), which creates or finds the user.

**Pros**
- **No email to send, so no SMTP service, no domain and no cost.** Google Cloud's client IDs are free.
- **Best fit for Android:** practically every Android phone that runs the Spotify app from Google Play already has a Google account on it. One tap, no typing, no code to copy from another app.
- **Stable identity across reinstalls and phones** (D24): the same Google account always maps to the same Supabase user.
- **A name comes with it** (the Google profile name), which can prefill the display name (question 4).
- Good interview material: OpenID Connect ID tokens, nonces against replay, why the server and not the app verifies the token.

**Cons**
- **A new dependency** (`google_sign_in`, with its Android implementation), which needs the owner's approval.
- **Setup outside the repo:** a Google Cloud project, a Web and an Android client ID, the SHA-1 of every signing key (debug now, release later), and the client IDs in Supabase's Google provider settings. A wrong fingerprint fails silently on the device, which is a known first-time stumbling block.
- **Someone without a Google account on the phone can't sign in.** Rare on Android with Google Play, and acceptable for a known group of at most 6, but it is a limit.
- Google learns that the user signed in to VibeTogether, and the user's Google email lands in Supabase's `auth.users` (personal data for the privacy policy).
- Tests: the Google part can't run in unit tests; it sits behind an interface with a fake (§6).

### Option B: Email with a one-time code (passwordless)

The app shows the privacy policy, asks for an email address, Supabase emails a 6-digit code, the user types it in.

**Pros**
- **No new Flutter dependency:** `supabase_flutter` alone (`signInWithOtp`, `verifyOtp`).
- **No Google account needed**; any email works.
- No deep link needed (unlike a magic link), no password to store, reset or leak.
- Testable locally without sending real email (Supabase's local stack captures it in Mailpit).

**Cons**
- **Needs a custom SMTP service** for anyone who isn't a member of the Supabase team (§1.3): a new external service, and with at least one common provider **a domain we own**, which usually costs money (NFR-COST-01; both need approval). A free route without a domain is **[not checked]**.
- **Deliverability:** a new sender's codes can land in spam; that is an operational job (DKIM, SPF, DMARC on the domain) for a portfolio project.
- More steps for the user (switch to the mail app, copy the code, come back), every time the session is lost.
- Email is collected and stored in `auth.users`, same as A.

### Option C: Email and password

The classic form. Supabase stores the password hash.

**Pros**
- No new Flutter dependency; familiar to everyone.
- Signing in again needs no email once the account exists.

**Cons**
- **Still needs custom SMTP** (same as B), because a hosted project confirms email addresses by default and password reset is by email. Turning confirmation off lets anyone register an address they don't own (Supabase warns against it).
- Passwords: a strength policy, a reset flow and a sign-up form, more screens and more ways to get security wrong, for no benefit over B in a group of 6.
- The weakest learning story of the three: it's the flow everyone already knows.

---

## 3. Recommendation

**Option A, Google sign-in, behind an app-side interface so another method can be added later without changing callers.**

The deciding fact is §1.3's first row: every email-based method needs a custom SMTP service, and probably a paid domain, before a single friend can sign in. That turns the simplest-looking options into the most expensive ones for this project, against NFR-COST-01. Google sign-in costs nothing, fits the platform (Android with Google Play is a precondition for the Spotify app anyway), gives each person one stable account for D24, and needs no secret in the app. Its real costs are one new dependency (yours to approve) and a one-time Google Cloud setup.

If you'd rather avoid Google entirely, **B** is the better of the two email options, and the deciding question becomes whether you own, or want to buy, a domain.

---

## 4. What changes with each option

### 4.1 With option A (as recommended)

- `requirements.md` FR-ACC-01: "Sign-in method decided in stage 3" → Google sign-in, ADR 0003. The privacy policy content gains one line: the app receives the user's Google email address and name and stores them with the account (definition §9 already keeps the app account until Delete account).
- `project-definition.md` §13 table row "Sign-in method": resolved by ADR 0003.
- New dependency: `google_sign_in` (added only in the implementation stage, with its own approval in that PR, per the project rules).
- A one-time setup task for the roadmap: Google Cloud project and client IDs; SHA-1 of the debug key now and the release key before release; Supabase Google provider configured. The Web client ID is a public identifier, not a secret, and goes into `.env.example` only once code reads it (as decided for the Supabase names on 2026-12-15).

### 4.2 With option B

The same document changes with "email one-time code" instead, plus: choosing and approving an SMTP service (and possibly a domain), setting up DKIM/SPF/DMARC, changing the Supabase email template to send `{{ .Token }}`, and raising the email rate limit.

### 4.3 With option C

As B, plus the password policy, a reset-password flow and its screens.

---

## 5. Questions for the project owner

Each question first checks whether an existing decision already answers it.

1. **Which sign-in method:** A, B or C (§2)? No existing decision covers it (definition §13 sends it here). **Recommendation: A** (§3).

2. **Who may create an app account?** Not covered: D25 covers who can connect **Spotify**, not who can create an app account.
   - *Anyone with the method (recommended):* sign-up is open; the Spotify allowlist (D25) remains the real gate. Pro: one list to maintain (Spotify's), nothing extra to build. Con: a stranger who finds the app can create an app account (with A, their Google email and name are stored) and then hits the allowlist screen.
   - *Only people the owner lists:* sign-ups are turned off, or a Supabase "before user created" hook checks a list of allowed emails. Pro: no stranger's data is stored at all. Con: a second allowlist to keep in step with Spotify's by hand; more setup.
   - **Recommendation: open sign-up**, with question 3 limiting what a stranger leaves behind.

3. **What happens to the app account of someone who is not on the allowlist?** D25/FR-ACC-05 delete the **Spotify tokens** at once but say nothing about the app account; definition §9 keeps an app account until the user deletes it.
   - *Keep it, and show "Delete account" on the allowlist screen (recommended):* Pro: matches §9 and FR-ACC-05's "connect again once the owner has added them"; the person decides. Con: an account that may never be used stays stored.
   - *Delete it automatically after a period without a Spotify connection* (for example 30 days, like D15's dormant tokens): Pro: nothing stays forever. Con: one more cleanup step (SR-DATA-03) and a retention row in §9 to change.
   - **Recommendation: keep it, with Delete account offered on the screen.**

4. **Where the name shown in a session comes from.** D11 requires a name that survives a Spotify disconnect, so it is app data; no decision says how it is set.
   - *Prefilled from the sign-in method, editable once at first sign-in (recommended with A):* Pro: one tap for most people; friends see the name they choose. Con: one small screen.
   - *Always typed by the user:* Pro: same for every method; nothing taken from Google. Con: one more field to fill.
   - *Taken from Spotify's `display_name`:* Con: it is Spotify Personal Data and would have to disappear on disconnect, which D11 forbids for "Voted for this artist". Not recommended.
   - **Recommendation: prefilled from Google where available, editable at first sign-in and in the profile.** (With B or C: typed by the user.)

5. **Should the app record that the privacy policy was accepted?** FR-ACC-01 says it is **shown** before sign-up; nothing says it is recorded.
   - *Record the policy version and time with the account (recommended):* Pro: if the policy changes, the app knows who has to see the new one; evidence that it was shown. Con: two columns (a schema change, decided in the data model ADR).
   - *Only show it:* Pro: nothing stored. Con: no way to ask people again after a change.
   - **Recommendation: record version and time.** (The columns themselves belong to the data model ADR.)

**Points I derived myself, for your review (one line each):**

- The Supabase user ID (`auth.uid()`) is the only key for a person everywhere: RLS, the Spotify token record, session tables, D24's participant lists. The Google identity or email is never used as a key.
- Every Edge Function the app calls verifies the caller's Supabase JWT (the default) and takes the user from it, never from the request body. The one exception is Spotify's redirect target, which has JWT checking off and identifies the user through the stored `state` (details: Edge Functions ADR, requirements §11).
- "Connect Spotify" starts from an Edge Function call made **with** the user's Supabase session, which stores the `state` bound to that user ID; that is how the Spotify tokens are linked to the right app account.
- Signing out of the app signs out of Supabase (and, with A, clears the Google selection so another account can be picked) but does **not** disconnect Spotify: the tokens stay on the server, as D2 separates the two.
- The Supabase session stays in `supabase_flutter`'s default storage (SharedPreferences, app-private). It holds only the Supabase session, never Spotify tokens; encrypted storage would be a new dependency for little gain in an app-private file. Revisit if the threat model changes.
- With A, the nonce check stays **on** (Supabase's default): the app generates a random nonce, sends its hash to Google and the raw value to Supabase.
- Delete account (D17) deletes the Supabase auth user with the service key in an Edge Function, after the existing D17 steps; the Google-side "connected apps" entry is the user's to remove, like Spotify's (FR-ACC-06). Whether to show a Google link next to the Spotify one is a UI/UX stage point.
- The method sits behind an app-side `AuthGateway` interface (§6), so a second method (for example B later) is a new implementation, not a change to callers.

---

## 6. Interfaces and patterns assumed

Working names; `docs/design.md` brings them together (principles §8).

### 6.1 App (Flutter, Dart)

```
abstract interface class AuthGateway {
  Stream<AuthState> get authStateChanges;   // SignedOut | SignedIn(userId)
  Future<SignInResult> signIn();            // Success | Cancelled | Failure(code)
  Future<void> signOut();
}
```

- `GoogleSupabaseAuthGateway` (option A): wraps `google_sign_in` and `supabase_flutter`; the only file that imports them (Adapter). With B, `EmailOtpAuthGateway` would offer `requestCode(email)` and `verifyCode(email, code)`, so B needs a slightly different interface or a second one; the callers above the sign-in screen only use `authStateChanges` and `signOut`, which stay the same.
- `FakeAuthGateway` in test code (as decided on 2026-12-16 for fakes), honouring the same contract including `Cancelled` and `Failure`.
- Results are typed (a sealed result type), never exceptions for expected outcomes such as the user closing the account picker.

### 6.2 Server (Edge Functions, TypeScript)

- Every user-facing function gets the user ID from the verified JWT. A small shared helper (`requireUser(request) → userId`) is the only place that reads it.
- RLS policies compare rows with `auth.uid()`; the service key is used only where a function must act beyond one user's rows (Delete account, the cleanup job).

### 6.3 Patterns

- **Adapter** around the sign-in SDKs (principles §5).
- **DIP / Abstract Server:** screens and view models depend on `AuthGateway`, not on Google or Supabase (principles §3.3).
- **OCP:** a second method is a new implementation (principles §3.1).

---

## 7. Diagrams

### 7.1 First sign-in with option A

```mermaid
sequenceDiagram
    actor U as User
    participant App as VibeTogether app
    participant G as Google account picker (Android)
    participant SA as Supabase Auth
    participant DB as Database (RLS)

    App->>U: Privacy policy (FR-ACC-01)
    U->>App: Accept, then Continue with Google
    App->>App: Generate raw nonce and its SHA-256 hash
    App->>G: authenticate(serverClientId, hashed nonce)
    G->>U: Choose account
    U->>G: Picks an account
    G-->>App: Google ID token
    App->>SA: signInWithIdToken(google, idToken, raw nonce)
    SA->>SA: Verify token signature, audience and nonce
    SA-->>App: Supabase session (access + refresh token), user ID
    App->>DB: Create or read the profile row (display name, policy version)
    DB-->>App: Allowed by RLS (row belongs to auth.uid())
    App->>U: Display name screen (first sign-in only), then Connect Spotify
```

### 7.2 How the user ID reaches the Spotify connection

```mermaid
sequenceDiagram
    participant App as VibeTogether app
    participant EF as Edge Function connect-start
    participant DB as Database
    participant S as Spotify accounts
    participant CB as Edge Function spotify-callback

    App->>EF: POST with the Supabase JWT
    EF->>EF: Verify JWT and read user ID
    EF->>DB: Store state bound to user ID
    EF-->>App: Spotify authorize URL
    App->>S: Open the URL in the browser
    S->>CB: Redirect with code and state (no JWT)
    CB->>DB: Look up and delete state, find user ID
    CB->>S: Exchange code (client secret server-side)
    CB->>DB: Store tokens for that user ID (encrypted)
    CB-->>App: Back to the app (deep link details in the Edge Functions ADR)
```

---

## 8. Decision

Decided by the project owner on 2026-12-16.

1. **Option A: Google sign-in on the phone** (native, Google ID token passed to Supabase's `signInWithIdToken`), behind the app-side `AuthGateway` interface (§6). The `google_sign_in` dependency is approved in principle; it is added in the implementation stage. Reason (§3): every email method needs a custom SMTP service and probably a paid domain; Google sign-in is free, fits Android and gives each person one stable account (D24).
2. **README sign-in section with a troubleshooting note.** The main README explains how to sign in, followed right after by a prominent note in parentheses for when Google sign-in fails, covering:
   1. **What fails, in which step and which service:** for example, at "Continue with Google" the Google account picker closes or shows an error; or the picker succeeds but Supabase Auth rejects the sign-in.
   2. **Why it probably happened:** the SHA-1 of the signing key isn't registered in the Google Cloud Android client (for example a build on another computer has a different debug key, or a release APK whose release key wasn't registered); the package name doesn't match; the Web client ID is wrong or missing in Supabase's Google provider.
   3. **How to check and compare:** run `signingReport` and compare the SHA-1 and the package name with the Google Cloud Android client; compare the Web client ID in the app, in Supabase and in Google Cloud.

   The README text itself is written in the PR that implements sign-in, with the real package name, error messages and console paths.
3. **Open sign-up:** anyone can create an app account; Spotify's allowlist (D25) stays the real gate.
4. **A non-allowlisted user's app account is kept,** and the allowlist screen offers Delete account.
5. **Display name:** prefilled from Google, editable at first sign-in and in the profile. Not from Spotify (D11).
6. **The accepted privacy policy version and time are recorded with the account.** The columns are decided in the data model ADR.
7. **All eight derived points in §5 are approved as written,** with one addition to the nonce point: on the first real setup, verify that the nonce check works with the current `google_sign_in` version (Supabase's Flutter sample doesn't show a nonce). If it doesn't work, come back to the project owner **before** turning the check off.

**Applied in this PR (§4.1):** `requirements.md` FR-ACC-01 (method, and the privacy policy line about the Google email and name, plus the decisions in items 3 and 6); `project-definition.md` §13 (sign-in row resolved; the Google Cloud setup and the README note recorded as roadmap inputs on the "Work breakdown" row).

## 9. Consequences

*For option A, as decided.*

- **Positive:** no email infrastructure and no cost; one-tap sign-in; one stable account per person for D24; no secret in the app; the sign-in SDK is isolated behind one interface.
- **Negative:** a new dependency and a Google Cloud setup with fingerprints per signing key; people without a Google account on the phone can't sign in; Google email and name stored as personal data.
- **Follow-ups:** the data model ADR (profile row: display name, accepted policy version and time; RLS on it); the Edge Functions ADR (JWT helper, the Spotify `state` bound to the user ID, the deep link back to the app); the roadmap (Google Cloud and Supabase provider setup task, release-key fingerprint before release, the nonce check verified on that first setup, and the README sign-in section with its troubleshooting note in the sign-in PR, §8 items 2 and 7); the UI/UX stage (privacy policy screen, sign-in screen, display-name screen).

## 10. Principles applied

- **DIP / Abstract Server:** the app depends on `AuthGateway`; Google and Supabase sit behind it (principles §3.3).
- **Adapter:** one class wraps the external sign-in SDKs (§5).
- **ISP:** callers that only need "who is signed in" use the state stream and `signOut`, not the sign-in steps (§3.4).
- **OCP:** adding a sign-in method later is a new implementation (§3.1).

## 11. Deliberate trade-offs

- **One method only (YAGNI over choice):** A alone, not A plus email, because the group is at most 6 Android users and every email method costs an SMTP service. The interface keeps the door open.
- **A third party in the sign-in path:** Google sees the sign-in event and can block or change its SDK; accepted in exchange for no email infrastructure.
- **Default session storage over encrypted storage:** the phone holds only the Supabase session, so no extra dependency for it now (derived point in §5).
