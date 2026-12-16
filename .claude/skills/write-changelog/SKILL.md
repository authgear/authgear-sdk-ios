---
name: write-changelog
description: Decide whether a change needs a CHANGELOG.md entry, and write it in this repo's format; stamp the Unreleased section when cutting a release. Use for every change an app developer could notice (public API, behavior, platform or install requirements, new dependencies), when asked to update the changelog or record a breaking change, and when preparing a release.
---

# Write Changelog

`CHANGELOG.md` is written by hand, one entry at a time, **in the same commit as the change it describes**, not in bulk before a release. Its reader is an app developer deciding whether to upgrade the `Authgear` Swift package and what to do when they do.

## When to add an entry

Add one when an app using the SDK can notice the change:

- a public API added, changed, deprecated or removed (anything `public` in `Sources/`)
- a behavior change: what a method returns or fails with, when the session is cleared, what the web view shows, which queue a handler is called on
- a bug fix an app could have observed
- a change to how the SDK is installed or what it needs: the minimum iOS version, Swift tools version, SPM vs prebuilt framework, a new entitlement or associated domain
- a security fix

Do **not** add one for internal refactors, tests, CI, fastlane, the Ruby `Gemfile.lock`, docs typos, or changes only to the example app. Effort spent is not a reason for an entry: if no app can observe it, it does not belong here.

If a later change in the same release cycle changes something already under `## Unreleased`, **edit that bullet** so it describes the net effect. Do not append a second bullet that corrects the first.

## What to write

Write for someone reading the file once, quickly, right before upgrading.

- Say what changed for the app, and what the app must do about it, if anything. Name the public API (`authenticate()`, `WKWebViewUIImplementation.bridgeAllowedOrigins`). If nothing is needed, say so only when a reader would reasonably expect work ("No change is needed in the app beyond the existing `webcredentials:` associated domain").
- State only what changed. Do not list things that stayed the same.
- Leave out how the work was done or verified, internal type names, and commit or PR history. No Linear refs: readers cannot open them.
- A removal or raised requirement: say what to use instead, and which last version still works for apps that cannot move ("Apps that still support iOS 11 to 14 can keep using `3.1.0`").
- A security-relevant option: say what it lets in and how to use it safely ("list only origins you control").
- A new API made of many methods, such as a new feature with its own entry point: one bullet that names the feature, then a nested list of its public methods and types, one per line, as `Type.method()`. Do not describe each one; the API reference does. Say only what an app must know before it can use them, such as a server version it needs.
- A new dependency an app inherits: list it by name and version, without saying what the SDK uses it for.
- One bullet per line: never hard-wrap. Keep each bullet to a few sentences.

### What counts as breaking

A change is breaking when an app that builds and works today can fail to build, or behave differently, after upgrading without changing its own code. [CONTRIBUTING.md](../../../CONTRIBUTING.md) asks for these to be called out "including ones the compiler won't catch":

- a public type, method, parameter or property removed or renamed, or its signature changed
- a new requirement on a public protocol without a default in a `public extension`
- a changed default, stricter validation, a different error for the same failure, or a handler now called on a different queue
- a removed install method (such as CocoaPods) or a removed distribution format (such as a prebuilt framework)

**A new enum case is not breaking.** It goes under `### Added`, although a `switch` that lists every value needs a new branch to compile: no existing code behaves differently, and the fix is one line. It is breaking only if existing code then behaves differently, such as the SDK returning the new value where it returned another known one. A value that arrived as `unknown` may arrive as the new case; that is not breaking.

**Raised minimum versions** (iOS deployment target, Swift tools version, Xcode) can go under `### Changed` in a minor release when raising them is common practice, as when the current Xcode no longer builds for the old iOS version. Give the new and old value, and the last SDK version that still supports the old one. Use `### Breaking` only when the raise is unusual for the ecosystem.

Put each breaking change under `### Breaking`, and not also under another category (a removed install method is not `Removed`). Say what to do about it. A `### Breaking` entry means the next release is a major version. Prefer deprecating first, and record that under `### Deprecated`.

### Changes shared with the sibling SDKs

When the same feature lands in authgear-sdk-android, authgear-sdk-flutter or authgear-sdk-js, reuse the wording of the entry already written there where it fits, adjusted to this SDK's API names.

## Format

[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), as the file's header says:

```markdown
## Unreleased

### Breaking

- `AuthgearDelegate.authgearSessionStateDidChange(_:reason:)` now takes an additional `error: Error?` parameter. Implementations must add it.

### Added

- `makePreAuthenticatedURL()` accepts an optional `resource`.
```

- `## Unreleased` (no brackets, no link, no date) holds unreleased changes and sits directly under the header paragraphs. If it is missing (right after a release), add it back above the latest version.
- A released version is `## [X.Y.Z](https://github.com/authgear/authgear-sdk-ios/compare/PREVIOUS...X.Y.Z) (YYYY-MM-DD)`, where `PREVIOUS` is the tag of the release below it, e.g. `## [3.1.0](https://github.com/authgear/authgear-sdk-ios/compare/3.0.0...3.1.0) (2026-11-11)`.
- Categories, in this order, only when they have entries: `### Breaking`, `### Added`, `### Changed`, `### Deprecated`, `### Removed`, `### Fixed`, `### Security`. No empty headings, and no other names (not `Breaking changes`).
- Each bullet is `- ` followed by the whole entry on one line. Do not hard-wrap any line in the file.
- Leave the file's header notes and released entries as they are.

## Cutting a release

Only when asked to prepare a release. Follow [CONTRIBUTING.md](../../../CONTRIBUTING.md); in this workspace the upstream remote is `authgear` and `origin` is your fork, so read its `origin` as `authgear` where it pulls or tags.

1. Pick the version from `## Unreleased`: any `### Breaking` entry → major; otherwise `Added` or `Deprecated` → minor; only `Fixed`/`Security` → patch.
2. Rename `## Unreleased` to `## [X.Y.Z](https://github.com/authgear/authgear-sdk-ios/compare/PREVIOUS...X.Y.Z) (YYYY-MM-DD)` with today's date and the previous release's tag (`git tag --sort=-creatordate` on `authgear`). Do not add an empty `## Unreleased` in the same commit; the next change adds it.
3. Commit as `Release X.Y.Z` on `release/X.Y.Z` and open the PR against `authgear/authgear-sdk-ios:main`.
4. After merge, an annotated tag (bare semver, no `v`) on `main` makes the version available to SPM. There is no version file. Do not tag or push tags unless asked.
