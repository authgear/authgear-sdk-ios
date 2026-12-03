---
name: review-pr
description: Produce a structured code review report for the current branch's PR (purpose, API interface changes, code quality, bugs, behavior changes, security, performance), with a mandatory second verification pass. Use when the user asks "what does this PR do", "review this branch/PR", or asks to confirm/double-check review findings and look for more issues.
argument-hint: "[remote/branch to compare against, defaults to authgear/main]"
---

Produce a code review report for the commits on the current branch that are not yet on the upstream `main` branch. This skill has three phases: scoping, an initial report, and a mandatory verification pass that re-derives every finding with an objective check (not re-reading the same code and nodding along).

## Phase 1: Scope the PR correctly

Do NOT assume the local `main` branch is up to date — it is often stale. Establish the true upstream base first:

1. Run `git remote -v` and identify the upstream remote (the one pointing at `authgear/authgear-sdk-ios`, conventionally named `authgear`; `origin` is usually the user's fork). Ask the user if it is ambiguous or absent. If an argument was given, use it as `<upstream-remote>/<branch>` instead.
2. `git fetch <upstream-remote> main --quiet`
3. `git merge-base HEAD <upstream-remote>/main` — this is the true base, regardless of what local `main` points at.
4. `git log --oneline <base>..HEAD` to enumerate exactly the commits in scope. Sanity-check the list against `git log --oneline -5` — if the top commits are not what the user expects, stop and re-check the remote/branch before going on.
5. `git diff --stat <base>..HEAD`, then `git show --stat <commit>` for each commit from step 4, to get the true per-commit file list. Upstream PRs land as merge commits, so a branch based on an old `main` can show upstream churn in a two-dot diff against `<upstream-remote>/main`; do not let it inflate the scope.

## Phase 2: Write the report

Structure the report under the seven headings below. Base every claim on an actual diff read (`git show <commit>`, `git diff <base>..HEAD -- <path>`), not on commit message text alone — commit messages describe intent, not necessarily what the code does.

### Give every finding an ID and a name

Every finding under **Code quality**, **Bugs**, **Behavior changes**, **Security** and **Performance** gets an ID, a severity, and a short name.

Format: `**<ID> (<severity>) — <short name>**`, then the body.

| Heading | ID prefix | Example |
|---|---|---|
| Code quality issues | `Q` | `**Q3 (low) — Comment contradicts the code**` |
| Bugs | `B` | `**B1 (high) — Completion handler called on the worker queue**` |
| Behavior changes | `BC` | `**BC2 (medium) — Cancel now reported as a generic error**` |
| Security issues | `S` | `**S1 (high) — Bridge answers messages from subframes**` |
| Performance issues | `P` | `**P1 (medium) — OIDC configuration fetched on every call**` |

Severity is `high` / `medium` / `low`. Number within each heading, most severe first. The name is a noun phrase naming the defect, not the fix — it is what the user will type back ("fix Q3", "BC2 is intended"), so keep it short and distinct.

### Classifying a finding: bug vs. behavior change vs. code quality

Decide by **what the change does to the app developer or the end user**, not by how the code looks.

- **Bug** — the code produces a wrong result that nobody chose: a handler never called or called twice, a session state left stale, an error wrapped into the wrong `AuthgearError` case, two code paths disagreeing about the same value. **Anything observable by the app or end user and unintended is a bug, never code quality.**
- **Behavior change** — the diff deliberately changes what apps or users get: a new default, a different error for the same input, a parameter now sent to the server, a UI implementation that now does something else. The author may answer "accepted as intended"; state the consequence and let them decide. Report it even when clearly intentional — this heading is where the upgrade impact for apps gets surfaced.
- **Code quality** — no observable effect at all: readability, dead code, duplication, a misleading comment, an inconsistent-but-equivalent idiom.

When a finding could be two of these, file it under the more user-facing one (Bug > Behavior change > Code quality) and say in one clause why.

1. **Major purpose** — 3-6 sentences on what the commits accomplish and why, grouped by theme if they span several concerns.

2. **API interface changes** — enumerate concretely, and mark each additive (safe) or breaking:
   - Public Swift API: every `public` declaration the diff adds, removes or changes in `Sources/` (`git diff <base>..HEAD -U0 -- Sources | grep -n '^[-+].*\bpublic\b'`). Breaking: a removed/renamed symbol, a changed signature or argument label, a parameter without a default value added to an existing method, a narrowed type or optionality.
   - Public protocols (`TokenStorage`, `UIImplementation`, `AuthgearDelegate`): a new requirement without a default in a `public extension` breaks every app that conforms.
   - Public enums (`AuthgearError`, `SessionState`, `SessionStateChangeReason`, `PromptOption`, …): a new case breaks apps that switch exhaustively. A changed `rawValue` breaks apps that persist or compare it.
   - Silent breaks the compiler won't catch: a changed default, stricter validation, a different error case for the same failure, a changed thread a handler is called on. Each needs a `### Breaking` note in `CHANGELOG.md` and a MAJOR version (CONTRIBUTING.md).
   - Platform floor: a change to `platforms:` in `Package.swift`, `IPHONEOS_DEPLOYMENT_TARGET` in `Authgear.xcodeproj`, or `swift-tools-version` stops apps on older versions from upgrading. Per `write-changelog` it can be a `### Changed` entry when the raise is common practice, and is `### Breaking` otherwise; a removed install method or distribution format is always `### Breaking`.
   - Wire format to the server: new or changed query parameters (`OIDCAuthenticationRequest.toQueryItems` in `Sources/APIClient.swift`, `x_*` parameters), token request fields, bridge message types/statuses (`AGWKWebViewBridgeMessages`). These must match the server's spec (`docs/specs/` in authgear-server, e.g. `docs/specs/internal/webview-bridge.md`); a name that differs from the spec is a Bug.
   - `CHANGELOG.md`, checked against the `write-changelog` skill: a change an app can notice with no entry under `## Unreleased` in the same diff, a breaking change outside `### Breaking`, a hard-wrapped entry, or an entry that misdescribes the change or pads it (what did not change, how it was done) is a finding here. An entry that claims something the code doesn't do is a Bug. CI, dependency-audit and example-only changes do not need one.
   - Sibling SDKs: if the diff changes a cross-SDK feature (authentication parameters, `resource`/`scopes`, app2app, DPoP, the WebView bridge), say whether authgear-sdk-android, authgear-sdk-js (including its Capacitor / React Native `AGWKWebViewBridge`) and authgear-sdk-flutter need the same change. Report it as a follow-up, not a defect.
   - Docs follow-up: public API changes show in the jazzy reference (`make docs`) and may need https://docs.authgear.com/get-started/ios updated.

3. **Code quality issues** — look for:
   - Formatting: `./tools/bin/swiftformat --lint .` (run `make vendor` first). CI runs `make format`, which uses `--strict` and fails on any change.
   - New source or test files not added to `Authgear.xcodeproj` (targets `Authgear-iOS` / `Authgear-iOS Tests`): SPM picks them up, but `make test` and `make xcframework` do not. `git diff <base>..HEAD --stat -- Authgear.xcodeproj` must change when a file is added under `Sources/` or `Tests/`.
   - Literals restating an existing constant or enum: a grant type, response type or token type typed as a string where `GrantType`, `ResponseType`, `RequestedTokenType`, `SubjectTokenType` (`Sources/APIClient.swift`) or `Authgear.CodeChallengeMethod` exists. Check with `git grep -n '"<value>"' -- Sources`. File it under Bugs if the copy already disagrees with the original.
   - Logic testable without UIKit/WebKit written inline in a view controller or `WKScriptMessageHandler` instead of a pure internal function with a test, as `AGWKWebViewBridgeMessages` does.
   - Dead or unreachable code, and comments that no longer describe the code (e.g. the spec path cited at the top of a file).
   - Regressions in refactors: a check that existed on one path before the change and is missing on a new path the diff adds (compare the old and new branches of each `if`/`switch`).
   - Example app not updated for a new public option, or still using a removed one.

   Before filing anything here, ask what an app or user would see. If you can name a symptom, it is a Bug or Behavior change.

4. **Bugs** — trace actual runtime behavior. Prioritize:
   - **Completion handler contract**: every public method's handler is called exactly once, on the main queue, on every path including early `return`s and `catch`. Compare with `withMainQueueHandler` and the `DispatchQueue.main.async` pattern in `Sources/Authgear.swift`. A path that returns without calling the handler hangs the app; one that calls it from `workerQueue` breaks UI code in the handler.
   - **Threading and shared state**: `Authgear` state (`accessToken`, `refreshToken`, `idToken`, `sessionState`) is written on the main queue in `persistSession`/`cleanupSession`. A write from `workerQueue` races with readers. Token refresh is serialized by `accessTokenRefreshLock` / `accessTokenRefreshQueue`; a new refresh path that bypasses them can refresh twice and invalidate a rotated refresh token.
   - **Session state transitions**: `setSessionState` and `AuthgearDelegate.authgearSessionStateDidChange` fire with the right `SessionStateChangeReason`, and keychain contents match in-memory state after both success and failure (e.g. tokens cleared on `invalid_grant` / `invalid_dpop_proof`).
   - **Error mapping**: new errors pass through `wrapError`; user cancellation still maps to `AuthgearError.cancel` (both `ASWebAuthenticationSessionError.canceledLogin` and the WebView's `AGWKWebViewControllerErrorCodeCanceledLogin`).
   - **Swallowed errors**: every `try?`, empty `catch`, and `_ =` on a throwing or status-returning call the diff adds. Each must fail (call the handler with `.failure`), carry on deliberately with a comment (best-effort cleanup only — the SDK has no logger), or match one expected case (`errSecItemNotFound` in `KeychainStorageDriver.del`). An ignored `OSStatus` from `SecItem*` or `SecRandomCopyBytes` is a finding.
   - **Retain cycles and lifecycle**: closures stored on `self` or passed to long-lived objects (URLSession tasks, `WKUserContentController` script message handlers, which are retained strongly) capture `self` weakly where the existing code does; a view controller is dismissed and its pending callbacks (`invalidateBridge`, `decisionHandler`, bridge `replyHandler`) are completed or cancelled exactly once.
   - **Availability**: an API newer than iOS 15 used without `if #available` / `@available`. `make spm-build` targets iOS 15.0 and catches this; say so if you have not run it.
   - **Redirect / URL handling**: parsing in `finishAuthentication` and `AGWKWebViewController`'s `decidePolicyFor` — query vs fragment, percent-encoding, comparison of the redirect URI after stripping query and fragment.

   For each bug, state the concrete failure scenario (inputs/state → wrong output).

5. **Behavior changes** — what the diff changes about what apps or users get, where the change looks deliberate. Include the heading even for pure refactors; say explicitly that behavior is unchanged. Look for:
   - Changed defaults of public parameters or options (`isSSOEnabled`, `preAuthenticatedURLEnabled`, `prefersEphemeralWebBrowserSession`, `isInspectable`, …).
   - Parameters newly sent to or removed from server requests, and changed scopes.
   - Different `AuthgearError` cases, or a different `SessionStateChangeReason`, for the same situation.
   - UI changes: a sheet now shown or no longer shown, a WebView navigation now opened in Safari, a prompt that no longer appears.
   - Keychain changes: a different key, account or attribute means existing sessions or biometric keys are no longer found after upgrading, so users are signed out.

   For each, state before → after in app/user terms and the upgrade consequence, then stop. A finding here is a question, not a defect claim.

6. **Security issues** — for an OAuth/OIDC client SDK, check:
   - **PKCE / state**: the code verifier stays random from `SecRandomCopyBytes` with the status checked, `code_challenge_method` stays `S256`, the verifier is never sent in the authorization URL, and the code is exchanged only with the verifier from the same request.
   - **Redirect handling**: only a callback matching the configured redirect URI is accepted (`AGWKWebViewController`, `ASWebAuthenticationSessionUIImplementation`); an `error` in the callback is surfaced, not ignored.
   - **WebView bridge**: `AGWKWebViewBridge` answers only main-frame messages from allowed origins (`frameInfo.isMainFrame`, `isAllowedOrigin`), `bridgeAllowedOrigins` stays limited to `https` or `http://localhost` (`isBridgeAllowedOrigin`), and `credentials.get` checks `rpId` against the page's host (`isRpIDAllowed`). A new message type must be gated the same way. Any new `WKUserScript` / script message handler: which frames and content world it is exposed to.
   - **Token storage**: tokens, device secrets and key IDs only in the keychain via `Storage.swift`, never `UserDefaults`, files or the pasteboard. Biometric keys keep their `SecAccessControl` flags (`Biometric.swift`); DPoP and app2app private keys stay in the Secure Enclave (`kSecAttrTokenIDSecureEnclave` in `dpop/DefaultDPoPProvider.swift`, `app2app/App2App.swift`).
   - **Secrets and PII**: no token, code, device secret, ID token claim or user info in `print`, `NSLog`, `os_log`, error messages, `errorDescription`, or URLs other than the protocol requires. This includes the example app.
   - **JWT / ID token**: claims read from an ID token (`JWT.decode`) are not used for a security decision on the device unless the token is verified; check what `canReauthenticate`-style reads are used for.
   - **App2app**: requests are signed and verified as before (`Sources/app2app/`), and incoming URLs are validated before use.
   - **Dependencies**: a new SPM dependency in `Package.swift` (there are none today) or a Gem change: who maintains it, and does `make ruby-audit` pass. A new ignore in `.bundler-audit.yml` needs a reason and an exit condition, like the existing one.
   - Call out explicitly when a check found nothing ("no change to the bridge's origin checks").

7. **Performance issues** — check for:
   - Blocking work on the main queue: synchronous network calls (`sync*` methods in `APIClient.swift`), keychain access or JWT/crypto work moved off `workerQueue`.
   - Repeated network round-trips: fetching the OIDC configuration per call instead of using the value `DefaultAuthAPIClient` caches (`oidcConfiguration`, read by `syncFetchOIDCConfiguration`).
   - Unnecessary token refreshes: a path that refreshes even when `shouldRefreshAccessToken` would say no.
   - Leaks that grow with use: a `WKWebView`, view controller or `URLSession` retained after the flow ends.

## Phase 3: Verification pass (mandatory, do not skip)

Re-derive every reported bug, security issue, and objective quality issue with an independent check — do not just re-read the code and confirm your own reasoning:

- **CI parity (mandatory)**: run the commands CI runs (`.github/workflows/ci.yaml`, job `gh-pages`) for what the diff touches, and quote the real result of each:
  - Any Swift change: `make vendor && ./tools/bin/swiftformat --lint .` (CI: `make format`), `make spm-build`, `make test`, `make xcframework`, `make docs`.
  - `Gemfile` / `Gemfile.lock` / `.bundler-audit.yml`: `make ruby-audit`.
  - `example/`, or public API the example uses: `xcodebuild -workspace example/ios_example.xcworkspace -scheme iOS-Example -destination 'generic/platform=iOS Simulator' -derivedDataPath build/example-sim CODE_SIGNING_ALLOWED=NO build` (and `-scheme iOS-Example-App2 -configuration Debug-App2` if app2 files changed). This stands in for CI's `make build-app` / `make build-app2`, which need signing secrets and cannot run locally; say so in the report.
  - CI selects Xcode 26.0. If the local Xcode differs, or a command cannot run (no simulator for `make test`, no network for `make ruby-audit`), say so in the report instead of claiming it passed.
  - If a command fails because of the diff, fix it and re-run before reporting the PR as clean. Quote the final passing output.
- **Public API claims**: list the added/removed `public` lines with the grep from heading 2, and for a "breaking" claim show the old declaration (`git show <base>:<path>`) beside the new one.
- **Handler/threading claims**: cite every path through the function (file:line of each `handler(` call and each `return`), and the queue it runs on.
- **Swallowed-error claims**: cite the call, its error or status type, and what the caller sees on failure.
- **Bridge / origin / redirect claims**: run or add a unit test against the pure function (`AGWKWebViewBridgeMessages.isAllowedOrigin`, `isBridgeAllowedOrigin`, `isRpIDAllowed`, `action(for:)`) with the input that shows the problem, and quote the result. Delete a throwaway test afterwards.
- **Wire-format claims**: quote the server spec or server code (authgear-server) beside the SDK line.
- **Parity claims**: grep the sibling SDK in the workspace (`../authgear-sdk-android`, `../authgear-sdk-js`, `../authgear-sdk-flutter`) and cite what it does; do not assume.
- **Every `file:line` citation**: re-derive each one against the file on disk after drafting, and quote the line's text beside the number (`grep -n '<exact text>' <file>`). If the text is gone, the finding is stale.
- **Behavior-change claims**: show before and after (`git show <base>:<path>` vs the working file), don't assert the delta.
- **Classification check**: re-read each finding against the classification rule. Look for an observable wrong result filed under Code quality, and a deliberate redesign filed under Bugs.
- **Scope check**: re-check `git diff --stat` against `git show --stat` per commit, so that no claim is about upstream changes rather than this PR.

While verifying, also read any file the PR touched that you have not fully read yet — bugs hide in the files that got the least attention.

## Output format

- The seven Phase 2 headings, each finding with its `<ID> (<severity>) — <name>` label and a `file:line` reference. Include Behavior changes, Security and Performance even when empty, saying none were found.
- Quote the cited line's text next to the first `file:line` of each finding.
- The CI-parity results: each command, pass/fail, and which ones could not run locally and why.
- For a follow-up verification request: original claim → verification method → outcome (confirmed / refined / retracted), keeping each original ID. Number new findings after the existing ones.
- Close with what blocks merge and what does not, by ID.
- Keep prose tight — this is a report to act on, not an essay.
