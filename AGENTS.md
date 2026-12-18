# AGENTS.md

This repository is the Authgear SDK for iOS (Swift, distributed through Swift Package Manager). Use the repo docs and skills below as the source of truth for agentic work.

## Repository structure

- `Sources/`: the SDK (the `Authgear` Swift package target).
- `Tests/`: unit tests.
- `Authgear.xcodeproj`, `Authgear.xcworkspace`: the Xcode project used by the tests and the xcframework build, and a workspace with the example app.
- `example/`: the example app.
- `fastlane/`, `tools/`, `.github/`: build, test and release automation, pinned tools, and CI.

## Where to look

- [README.md](README.md): what the SDK is, and links to the API reference and the developer docs.
- [CONTRIBUTING.md](CONTRIBUTING.md): how to release, and how to update vulnerable Gems.
- [CHANGELOG.md](CHANGELOG.md): written with the `write-changelog` skill.
- `Makefile`: every build, test and release command. Use its targets rather than calling `xcodebuild`, `swift` or `fastlane` directly.
- `.github/workflows/ci.yaml`: what CI runs. It is the source of truth for the checks a change must pass.
- `Package.swift` and `Authgear.xcodeproj`: supported platforms and Swift version.

## Commands

- `bundle install` installs the Gems (fastlane, jazzy, bundler-audit); `make vendor` downloads the pinned swiftformat into `tools/bin`. Use that swiftformat, not one from Homebrew or Nix, whose version can differ from CI's.
- `make test` runs the unit tests on the first available simulator. `make test ONLY=<TestClass>` or `ONLY=<TestClass>/<testMethod>` runs a subset.
- `./tools/bin/swiftformat --lint .` checks formatting; `make format` rewrites files and fails if anything changed, as CI does.
- The example app builds without signing: `xcodebuild -workspace example/ios_example.xcworkspace -scheme iOS-Example -destination 'generic/platform=iOS Simulator' -derivedDataPath build/example-sim CODE_SIGNING_ALLOWED=NO build`.
- CI jobs that sign and upload the example app need secrets; they cannot run locally or from a fork.

## Working rules

- Preserve user changes. Do not revert unrelated edits.
- Keep changes small and targeted.
- Prefer existing local patterns over inventing new ones.
- Keep comments short. Explain *why*, not *what*, and match the comment density of the surrounding file. Rationale longer than the code belongs in the commit message or PR description.
- Reuse skills for repeatable workflows.
- Run `make test` after every change to `Sources/` or `Tests/`, starting with `make test ONLY=<the test class you touched>`. A change is done only when every check in `ci.yaml` that the change affects passes locally.
- Never silently drop an error. Pick one of three on purpose:
  - **Fail:** pass it to the caller with `handler(.failure(wrapError(error: error)))`.
  - **Carry on:** only for best-effort cleanup, with a comment saying why. The SDK has no logger, so nobody will see the error; do not use this for anything the caller relies on.
  - **Tolerate an expected error:** match that one case and let every other one through, as treating only `errSecItemNotFound` as success when deleting a keychain item. A bare `try?` or `catch {}` on a call whose failure matters is none of these.
- A mistake the developer must fix in their code, such as passing a value a method cannot accept, fails with `AuthgearError.runtimeError`, whose message says what is wrong and how to fix it. Add an error type or case only for a condition the app can catch at runtime and handle.
- Never hard-code a string literal that is already defined as a constant or enum (grant types, response types, token types, the code challenge method).
- Keep logic that needs no UIKit/WebKit in pure, internal functions so it can be unit tested (`@testable import Authgear`).

### Unit tests for integration code

Integration code is whatever builds or reads what crosses a boundary: the authorization URL, token and other request bodies sent to the server, responses and redirect URLs read back, bridge messages exchanged with AuthUI, and URLs exchanged with other apps (app2app). A mistake there compiles, passes review and only shows when the server or the other side disagrees, so it gets a unit test.

- **When you add or change an option, a parameter or a message, add or update a test that pins the exact wire format.** Set the option and assert the whole query or body the other side receives (`XCTAssertEqual` on the dictionary), not just that the new parameter is present, so an extra or dropped parameter fails too.
- **Read it the way the other side reads it.** Decode with the server's rules (in a query, `+` is a space, as in Go's `url.ParseQuery`), and use values with `+`, `&`, `=`, `%`, spaces and non-ASCII where a value comes from the app or the user.
- **Test what a public call sends over HTTP.** Build `Authgear` with `makeTestAuthgear` (`Tests/AuthgearTests/TestAuthgear.swift`), script the server's responses on the stub server it returns, drive the public API, and assert the URL, method, query and body of each request, and what is decoded from the response. It fakes only the transport and what the test bundle cannot provide (a keychain, for the DPoP key); keep everything between the public call and the transport real. If a test needs another fake or option, add it to that helper rather than copying fakes into the test file. A test of a pure builder function can cover its edge cases, but does not replace this test.
- **Take the expected values from the spec.** Copy parameter names and values from the server spec (`docs/specs/` in authgear-server) into the test rather than from the SDK constant under test, so a typo in the SDK fails the test.
- **A known bug stays visible.** If a test exposes a bug you are not fixing in the same change, keep the assertion under `XCTExpectFailure("<what is wrong>")` with a comment, and mention it in the PR. When the bug is fixed, the expected failure fails and must be removed.

### SDK rules

- **The public API is a contract.** Anything declared `public` in `Sources/` is API; everything else is internal. Additive changes (a new method, a new parameter with a default value, a new type, a new enum case) are minor. These are breaking and need a MAJOR version (see CONTRIBUTING.md):
  - removing or renaming a public symbol, or changing a public signature or parameter label;
  - adding a requirement to a public protocol without a default implementation in a `public extension`;
  - behaviour an app may rely on: a changed default, stricter validation, a different error for the same input, a handler called on a different queue, an existing enum case replaced by a new one for the same situation.
  A new enum case is additive although a `switch` that lists every case needs a new branch to compile, because no existing code behaves differently. An enum decoded from the server has an `unknown` case that keeps the raw value, which may arrive as a new case after an upgrade; its doc comment says so.
  Prefer `@available(*, deprecated, message: ...)` over removal.
- **Supported platforms.** The minimum iOS version in `Package.swift` and `IPHONEOS_DEPLOYMENT_TARGET` in `Authgear.xcodeproj` must agree. APIs newer than the minimum need `if #available` / `@available`. Raising the minimum goes under `### Changed` in CHANGELOG when it is common practice (current Xcode no longer builds for the old version); removing an install method is `### Breaking` (see `write-changelog`).
- **Threading.** Public methods take completion handlers. Work runs on the container's worker queue; handlers and `AuthgearDelegate` callbacks are called on the main queue, on every path. A new public method may be `async throws`; it then also gets an overload with the same parameters plus `handler`, which calls the async version and calls `handler` on the main queue. Existing completion-handler methods stay as they are. Touch UIKit/WebKit only on the main queue.
- **Secrets.** Never log or put tokens, refresh tokens, ID tokens, device secrets, authorization codes or private keys into error messages. Tokens and keys go to the keychain, never `UserDefaults`. Changing keychain keys or query attributes moves where existing sessions are stored, which signs users out on upgrade.
- **New files** go in `Sources/` or `Tests/` (picked up by SPM) **and** in the matching target of `Authgear.xcodeproj`, which `make test` and `make xcframework` build. A file missing from the project compiles with SPM but its tests never run.
- **Example app.** Keep `example/` compiling when the public API changes, and expose new features in it.
- **The example app does not throw SDK errors.** It is an app, not the SDK. Where its own code must signal a failure or a user cancel (for example around a platform API such as `ASAuthorizationController`), it uses its own error type, and its error display recognises that type. It still catches and shows `AuthgearError`.
- **Parity with sibling SDKs.** Features land across the Authgear SDKs (Android, JS, Flutter) under the same ticket. When changing a cross-SDK feature or wire format (query parameters, bridge messages), match the server's spec (`docs/specs/` in authgear-server) and say in the PR whether the other SDKs need the same change.
- **The spec decides the public names and behaviour.** A feature that has a spec (`docs/specs/` in authgear-server) takes its method and type names, signatures, defaults, errors and behaviour from it. The only adaptation made without asking is the casing of a name and the language's own form of a call (async throws, or a completion handler). Any other difference, such as a renamed method, a method on a different type, a changed default or a different error, needs the user's decision first, and the PR says so. Use the name the sibling SDKs use for the same thing.
- **CHANGELOG.** A change an app can notice adds an entry under `## Unreleased` in `CHANGELOG.md`, in the same commit as the change. Use the `write-changelog` skill for when an entry is needed, what counts as breaking, and how to word it. A new API made of many methods is one entry with a nested list of its public methods, and a new dependency is listed by name and version only. CI, dependency-audit and example-only changes do not need one.

## Skills

- `audit-deps` — audit SPM and RubyGems dependencies for vulnerabilities and upgrade them (user-invoked: `disable-model-invocation`).
- `write-changelog` — **use for every change an app can notice**, and when cutting a release.
- `review-pr` — **mandatory before marking any code change complete** (see Verification below), also usable on demand for "review this PR/branch".

## Git workflow

- Work on a feature branch off `authgear/main` and open a PR against `main`. Release branches are `release/<version>` (CONTRIBUTING.md).
- Commit subjects are **imperative, present-tense, no trailing period**, plain sentences without prefixes such as `ci:` or `feat:`: `Check the rpId of credentials.get against the page's host`, `Release 3.1.0`. In the body, explain why, and add `ref DEV-XXXX` when the work has a Linear ticket.
- Remotes in this workspace: `authgear` is upstream, `origin` is your fork. Push to `origin` and open the PR against `authgear/authgear-sdk-ios:main`. (CONTRIBUTING.md's commands assume `origin` is upstream.)
- PRs are **merged with a merge commit**, not squashed, and the merge commit's subject is the PR title plus ` #N`. So keep every commit atomic and self-describing, and write the PR title in the same style as a commit subject.

## Release

Versions are git tags in bare semver (`3.1.0`, no `v`); SPM resolves from them, and there is no version file. Follow [CONTRIBUTING.md](CONTRIBUTING.md) and `write-changelog`.

## Verification

- Formatting: `./tools/bin/swiftformat --lint .`.
- SDK changes: `make spm-build` and `make test`; also `make xcframework` and `make docs` when public API, `@available` or project settings change.
- Integration code changes: a test in the same diff that fails without the change.
- Public API changes: the example app still builds (see Commands), and `CHANGELOG.md` has an `## Unreleased` entry written per `write-changelog`.
- Gemfile changes: `make ruby-audit`.
- **Before marking any code change complete, run the `review-pr` skill on the diff and resolve every Bugs/Security/Performance/Code quality finding it reports** (or say why a finding is a false positive). A change isn't complete until the checks pass, not just until the code "looks right."
