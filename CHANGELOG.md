# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/).

Entries below start from the `3.0.0` release; see the git tags for the history of earlier releases.

## Unreleased

### Added

- `authgear.authflow` runs Authentication Flows in the app's own UI, without a browser. `login()`, `signup()`, `signupLogin()`, `reauth()`, `promote()` and `accountRecovery()` start a flow, `AuthflowState.input(_:)` passes the input of each step and returns the next state, and `finishLogin(_:)`, `finishSignup(_:)`, `finishSignupLogin(_:)`, `finishReauth(_:)` and `finishPromote(_:)` sign the user in with the finished state. `accountRecoveryWithLink(_:)` continues a password reset from the link the user received. When a step sends a login link, the state is an `AuthflowLoginLinkState`, whose `waitForApproval()` returns the next state once the link is approved, on this or another device; `inspectLoginLink(_:)` and `approveLoginLink(_:)` approve a link in the app. `AuthflowState.serialize()` and `authflow.restore(_:)` continue a flow after the app is relaunched; the saved string holds the flow's PKCE verifier, so keep it on the device. Each method is `async`, with a completion-handler overload. The client must be a first-party client, and the server must support Pushed Authorization Requests (`/oauth2/par`).

### Changed

- The minimum Swift tools version is now 5.7 (was 5.5), so building the SDK needs Xcode 14 or later. Apps that still build with Xcode 13 can keep using `4.0.0`.

### Fixed

- `WKWebViewUIImplementation` starts the web view below the navigation bar, so the page no longer scrolls behind the Back and Close buttons. The area behind the transparent bar uses `navigationBarBackgroundColor`, or the system background colour when it isn't set, so it follows dark mode.
- A `+` or `;` in a value sent in the authorization URL, such as `xState`, reached the server changed: `+` became a space, and a parameter with `;` was dropped. These values are now sent as given.
- A `+`, `&` or `;` in a value sent in the body of a token, logout or WeChat login request, such as a `redirectURI` or `resource`, reached the server changed: `+` became a space, `&` split the value, and a parameter with `;` was dropped. These values are now sent as given.
- `refreshAccessTokenIfNeeded()` called its handler on a background queue when no refresh was needed. It now calls it on the main queue, as it does after a refresh and as other methods do.

## [4.0.0](https://github.com/authgear/authgear-sdk-ios/compare/3.1.0...4.0.0) (2026-12-03)

### Breaking

- CocoaPods support is removed, because CocoaPods is reaching end of life. `Authgear.podspec` is removed, so installing with `pod 'Authgear', :git => ...` works only up to `3.1.0`. Install the SDK with Swift Package Manager from `https://github.com/authgear/authgear-sdk-ios.git` instead.
- The minimum supported iOS version is now 15.0 (was 11.0 for Swift Package Manager and 12.0 for the prebuilt framework). Recent Xcode versions no longer build for iOS versions below 15.0. Apps that still support iOS 11 to 14 can keep using `3.1.0`.

### Added

- On iOS 16+, `WKWebViewUIImplementation` provides `authgearBridge` to the pages of the endpoint. When the login page loads, AuthUI uses it to ask the app for a passkey that is already on this device, so the passkey sheet appears without a tap. No change is needed in the app beyond the existing `webcredentials:` associated domain. As in a browser, `credentials.get` accepts only an `rpId` that is the page's host or a parent domain of it.
- `WKWebViewUIImplementation.bridgeAllowedOrigins`: URLs whose origins may use the bridge besides the endpoint's, such as a Custom UI's URL. A URL is ignored unless its scheme is `https`, or it is `http` with the host `localhost`. A listed page can show the passkey sheet in the app, so list only origins you control.

### Changed

- The example app now uses Swift Package Manager instead of CocoaPods. CocoaPods is no longer needed to build or test this repository.

## [3.1.0](https://github.com/authgear/authgear-sdk-ios/compare/3.0.0...3.1.0) (2026-11-11)

### Added

- `authenticate()` accepts an optional `resource` (RFC 8707 resource indicator). Access tokens of the resulting session, including refreshed ones, have `aud` set to that resource URI.
- `authenticate()` accepts optional `scopes` to request the scopes of the API resource given in `resource`. They are merged with the scopes required by the SDK, so the scopes required by the SDK are always requested.
- `configure()` accepts optional `resource` and `scopes`. They are the defaults for every method that takes them, used only when the call does not give its own. A `resource` or `scopes` given to a method replaces the default. The scopes required by the SDK are always requested.
- `authenticateAnonymously()`, `promoteAnonymousUser()` and `authenticateBiometric()` accept optional `resource` and `scopes`.
- `App2AppAuthenticateOptions` and `App2AppAuthenticateRequest` accept an optional `resource`. The app that approves the request passes it on unchanged.
- `makePreAuthenticatedURL()` accepts an optional `resource`.

## [3.0.0](https://github.com/authgear/authgear-sdk-ios/compare/2.0.0...3.0.0) (2026-09-03)

### Breaking

- `AuthgearDelegate.authgearSessionStateDidChange(_:reason:)` now takes an additional `error: Error?` parameter: `authgearSessionStateDidChange(_:reason:error:)`. This has a default no-op implementation, so an app implementing the old signature will **compile without any error or warning but silently stop receiving the callback**. Update any `AuthgearDelegate` conformer to the new signature.

### Added

- `authenticators` and `recoveryCodeEnabled` fields on user info.

### Changed

- A token refresh that fails with `invalid_dpop_proof` now clears the session, matching existing behavior for `invalid_grant`.
- Logs now record whether a session-clear error was `invalid_grant` or `invalid_dpop_proof`.

### Deprecated

- `SettingsPage.identity` is deprecated in favor of `Settings` and `changeEmail`/`changePhone`.
