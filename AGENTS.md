# AGENTS.md

This repository is the Authgear SDK for iOS (Swift, distributed through Swift Package Manager). Use the repo docs and skills below as the source of truth for agentic work.

## Repository layout

```
authgear-sdk-ios/
├── Sources/                          # The SDK: SPM target `Authgear` (Package.swift `path: "Sources"`)
│   ├── Authgear.swift                # `Authgear` container: public API, session state, token refresh
│   ├── APIClient.swift               # HTTP calls to the Authgear server, OIDC request/response types
│   ├── AuthgearError.swift           # Public error types and `wrapError`
│   ├── AuthgearExperimental.swift    # Experimental API (`AuthgearExperimental`)
│   ├── Storage.swift                 # `TokenStorage` and keychain storage
│   ├── Biometric.swift               # Biometric key access control
│   ├── UIImplementation.swift        # `UIImplementation` protocol
│   ├── ASWebAuthenticationSessionUIImplementation.swift  # Default UI (system browser sheet)
│   ├── WKWebViewUIImplementation.swift, AGWKWebViewController.swift  # WebView UI
│   ├── AGWKWebViewBridge.swift       # `authgearBridge` for AuthUI in the WebView (passkeys)
│   ├── app2app/                      # App-to-app authentication
│   └── dpop/                         # DPoP key provider
├── Tests/AuthgearTests/              # XCTest unit tests (AuthgearTests.swift)
├── Authgear.xcodeproj                # Xcode project of the SDK (scheme `Authgear-iOS`), used by tests and xcframework
├── Authgear.xcworkspace              # SDK project + example project
├── example/                          # Example app
│   ├── ios_example/                  # App sources (SwiftUI), Info.plist / Info-App2.plist, entitlements
│   ├── ios_example.xcodeproj         # Schemes `iOS-Example`, `iOS-Example-App2` (app2app testing)
│   ├── ios_example.xcworkspace
│   └── WechatOpenSDK/                # Local Swift package wrapping the WeChat SDK for the example
├── fastlane/Fastfile                 # Lanes: sdk_test, sdk_xcframework, example_build_app(2), example_upload_app(2)
├── tools/Makefile                    # Pinned swiftformat, downloaded into tools/bin
├── .github/workflows/ci.yaml         # CI
├── Makefile, Gemfile, .tool-versions, flake.nix, .swiftformat, .bundler-audit.yml
└── CHANGELOG.md, CONTRIBUTING.md, README.md
```

**Key mappings:**

| What you want to change | Where to look |
|---|---|
| Public API (authenticate, settings, session, tokens) | `Sources/Authgear.swift` |
| Requests to the server, query parameters, token response | `Sources/APIClient.swift` |
| Errors surfaced to apps | `Sources/AuthgearError.swift` |
| Login UI (browser sheet / WebView) | `Sources/ASWebAuthenticationSessionUIImplementation.swift`, `Sources/WKWebViewUIImplementation.swift`, `Sources/AGWKWebViewController.swift` |
| AuthUI ↔ app bridge (passkeys in WebView) | `Sources/AGWKWebViewBridge.swift` (pure logic in `AGWKWebViewBridgeMessages`) |
| Token / key storage, keychain | `Sources/Storage.swift`, `Sources/dpop/`, `Sources/Biometric.swift` |
| App2app | `Sources/app2app/` |
| Example app | `example/ios_example/ContentView.swift`, `App.swift`, `AppDelegate.swift` |
| Build / test / release automation | `Makefile`, `fastlane/Fastfile`, `.github/workflows/ci.yaml` |

## Documentation map

| Doc | Contents |
|---|---|
| [README.md](README.md) | What the SDK is; links to the API reference (https://authgear.github.io/authgear-sdk-ios/) and https://docs.authgear.com/get-started/ios |
| [CONTRIBUTING.md](CONTRIBUTING.md) | How to release a version; how to update vulnerable Gems |
| [CHANGELOG.md](CHANGELOG.md) | Keep a Changelog, from `3.0.0`; `## Unreleased` holds unreleased changes — **written with the `write-changelog` skill** |

## Common commands

Toolchain: Xcode (CI selects `Xcode_26.0`), Ruby from `.tool-versions` (`bundle install` installs fastlane and jazzy into `vendor/bundle`), swiftformat pinned in `tools/Makefile`. `flake.nix` provides a Nix shell with Ruby and swiftformat, but its swiftformat (0.57.2) is older than the one CI uses (0.63.0 via `make vendor`); use `make vendor`.

| Command | What it does |
|---|---|
| `bundle install` | Install Gems (fastlane, jazzy, bundler-audit). |
| `make vendor` | Download the pinned swiftformat into `tools/bin`. |
| `make format` | `swiftformat --strict .`: formats files in place and fails if anything was unformatted. Check-only: `./tools/bin/swiftformat --lint .` |
| `make spm-build` | Build the package for iOS the way SPM consumers do (`swift build --triple arm64-apple-ios15.0 ...`). |
| `make test` | `fastlane sdk_test`: run `Tests/AuthgearTests` on a simulator (scheme `Authgear-iOS`). |
| `make xcframework` | `fastlane sdk_xcframework`: build `build/Release/Authgear.xcframework` with `BUILD_LIBRARY_FOR_DISTRIBUTION=YES`. |
| `make docs` | Generate the API reference into `docs/` with jazzy (git-ignored). |
| `make ruby-audit` | `bundler-audit check --update`; ignores live in `.bundler-audit.yml`. |
| `make build-app` / `make build-app2` | Signed release build of the example app (needs certificates; CI only). |

Example app on a simulator, without signing: open `example/ios_example.xcworkspace` in Xcode, or
`xcodebuild -workspace example/ios_example.xcworkspace -scheme iOS-Example -destination 'generic/platform=iOS Simulator' -derivedDataPath build/example-sim CODE_SIGNING_ALLOWED=NO build`.

## Automated checks

CI (`.github/workflows/ci.yaml`, job `gh-pages`, runs on every branch push and PR) runs, in order:

```
make ruby-audit
make vendor
make format
make spm-build      # after selecting Xcode 26.0
make xcframework
make test
make docs
```

A change is done only when all of these pass locally. Jobs `ios` and `ios-app2` build the example app variants and upload them to TestFlight; they run only on pushes to `authgear/authgear-sdk-ios` and need signing secrets, so they cannot run locally or from a fork.

## Working rules

- Preserve user changes. Do not revert unrelated edits.
- Keep changes small and targeted.
- Prefer existing local patterns over inventing new ones.
- Keep comments short. Explain *why*, not *what*, and match the comment density of the surrounding file. Rationale longer than the code belongs in the commit message or PR description.
- Reuse skills for repeatable workflows.
- If you change code, run the narrowest check first (`./tools/bin/swiftformat --lint .`, `make spm-build`, `make test`), then the full CI list.
- Never silently drop an error. Pick one of three on purpose:
  - **Fail:** pass it to the caller, as public methods do with `handler(.failure(wrapError(error: error)))`.
  - **Carry on:** only for best-effort cleanup, with a comment saying why (`try? self.disableBiometric()` under `// In case the biometric was removed remotely.` in `Sources/Authgear.swift`). The SDK has no logger, so nobody will see the error; do not use this for anything the caller relies on.
  - **Tolerate an expected error:** match that one case and let every other one through, as `KeychainStorageDriver.del` treats only `errSecItemNotFound` as success (`Sources/Storage.swift`). A bare `try?` or `catch {}` on a call whose failure matters is none of these.
- Never hard-code a string literal that is already defined as a constant or enum. Use `GrantType.authorizationCode.rawValue`, not `"authorization_code"` (`Sources/APIClient.swift`); `Authgear.CodeChallengeMethod`, not `"S256"`.
- Keep logic that needs no UIKit/WebKit in pure, internal functions so it can be unit tested, as `AGWKWebViewBridgeMessages` is for the bridge, and add tests for it in `Tests/AuthgearTests/AuthgearTests.swift` (`@testable import Authgear`).

### SDK rules

- **The public API is a contract.** Anything declared `public` in `Sources/` is API; everything else is internal. Additive changes (a new method, a new parameter with a default value, a new type) are minor. These are breaking and need a MAJOR version (see CONTRIBUTING.md):
  - removing or renaming a public symbol, or changing a public signature or parameter label;
  - adding a requirement to a public protocol (`TokenStorage`, `UIImplementation`, `AuthgearDelegate`) without a default implementation in a `public extension` — `AuthgearDelegate` gives defaults for exactly this reason;
  - adding a case to a public enum (`AuthgearError`, `SessionState`, `SessionStateChangeReason`, …), which breaks apps that switch over it exhaustively;
  - behaviour an app may rely on: a changed default, stricter validation, a different error for the same input.
  Prefer `@available(*, deprecated, message: ...)` over removal (see `Authgear.swift`).
- **Supported platforms.** iOS 15.0 minimum (`Package.swift` `platforms: [.iOS(.v15)]`, `IPHONEOS_DEPLOYMENT_TARGET = 15.0`), `swift-tools-version:5.5`. Newer APIs need `if #available` / `@available`, as the bridge does for iOS 16.0 and `isInspectable` for 16.4. Raising the minimum goes under `### Changed` in CHANGELOG when it is common practice (current Xcode no longer builds for the old version); removing an install method such as CocoaPods is `### Breaking` (see `write-changelog`).
- **Threading.** Public methods take completion handlers (no `async`); work runs on the container's `workerQueue`, and handlers and `AuthgearDelegate` callbacks are called on the main queue (`DispatchQueue.main.async`, `withMainQueueHandler`). Keep that: never call a handler from the worker queue, and touch UIKit/WebKit only on the main queue.
- **Secrets.** Never log or put tokens, refresh tokens, ID tokens, device secrets, authorization codes or private keys into error messages. Tokens and keys go to the keychain (`Storage.swift`, `dpop/`), never `UserDefaults`. Changing keychain keys or query attributes moves where existing sessions are stored, which signs users out on upgrade.
- **New source files** go in `Sources/` (picked up by SPM) **and** in `Authgear.xcodeproj` target `Authgear-iOS`, which `make test` and `make xcframework` build. Same for new test files and target `Authgear-iOS Tests`.
- **Example app.** Keep `example/` compiling when the public API changes, and expose new features in it (as `resource`/`scopes` and `bridgeAllowedOrigins` were).
- **Parity with sibling SDKs.** Features land across the Authgear SDKs under the same ticket: `resource`/`scopes` and the WebView bridge exist in authgear-sdk-android (`WebViewBridge.kt`) and authgear-sdk-js (Capacitor/React Native carry their own `AGWKWebViewBridge`). When changing a cross-SDK feature or wire format (query parameters, bridge messages), match the server's spec (the bridge: `docs/specs/internal/webview-bridge.md` and `docs/specs/passkey-webview.md` in authgear-server) and say in the PR whether the other SDKs need the same change.
- **CHANGELOG.** A change an app can notice adds an entry under `## Unreleased` in `CHANGELOG.md` (`Added`/`Changed`/`Deprecated`/`Removed`/`Fixed`/`Security`, breaking changes under `### Breaking`), in the same commit as the change. Use the `write-changelog` skill for when an entry is needed, what counts as breaking, and how to word it. History does this for features and removals (`dd1f924`, `1ee65c2`, `ca92781`); CI, dependency-audit and example-only commits do not.

## Skills

- `audit-deps` — audit SPM and RubyGems dependencies for vulnerabilities and upgrade them (user-invoked: `disable-model-invocation`).
- `write-changelog` — **use for every change an app can notice**, and when cutting a release (when an entry is needed, what counts as breaking, wording, format, stamping `## Unreleased`).
- `review-pr` — **mandatory before marking any code change complete** (see Verification below), also usable on demand for "review this PR/branch".

## Git workflow

### Branching

- Work on a feature branch off `authgear/main` and open a PR against `main`.
- Release branches are `release/<version>` (CONTRIBUTING.md).

### Commit message style

Subjects are **imperative, present-tense, no trailing period**, plain sentences describing the change, mostly without prefixes:

- `Check the rpId of credentials.get against the page's host`
- `Remove CocoaPods support`
- `Fix example app bridging header for WechatOpenSDK 2.0.9 framework imports`
- `Release 3.1.0`

Older history also has `ci: ...`, `example: ...`, `deps: ...`, `chore: ...` and `feat: ...` prefixes; prefer the plain form. In the body, explain why, and add `ref DEV-XXXX` when the work has a Linear ticket.

### Pull requests

- Remotes in this workspace: `authgear` is upstream (`authgear/authgear-sdk-ios`), `origin` is your fork. Push to `origin` and open the PR from `<you>:<branch>` against `authgear/authgear-sdk-ios:main`. (CONTRIBUTING.md's commands assume `origin` is upstream.)
- PRs are **merged with a merge commit**, not squashed: the individual commits stay in history, and the merge commit's subject is the PR title plus ` #N` (`Let the app allow more origins to use the WebView bridge #235`). So keep every commit atomic and self-describing, and keep the PR title in the same style.

## Release

Versions are git tags (bare semver, `3.1.0`, no `v`); SPM resolves from them, and there is no version file. The process (CHANGELOG stamped per `write-changelog`, `Release <version>` PR, annotated tag on `main`) is in [CONTRIBUTING.md](CONTRIBUTING.md). Pushing a tag does not run CI.

## Verification

- Formatting: `./tools/bin/swiftformat --lint .` (or `make format`, which rewrites files).
- SDK changes: `make spm-build` and `make test`; `make xcframework` and `make docs` when public API, `@available` or project settings change.
- Public API changes: the example app still builds (`xcodebuild ... -scheme iOS-Example ... CODE_SIGNING_ALLOWED=NO build`, see Common commands), and `CHANGELOG.md` has an `## Unreleased` entry written per `write-changelog`.
- Gemfile changes: `make ruby-audit`.
- **Before marking any code change complete, run the `review-pr` skill on the diff and resolve every Bugs/Security/Performance/Code quality finding it reports** (or say why a finding is a false positive). `review-pr` also runs the CI-equivalent commands above for what the diff touches — a change isn't complete until those pass, not just until the code "looks right."
