# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.3.0] - 2026-12-27

### Added
- Desktop support: the package now declares all six Flutter
  platforms (Android, iOS, web, macOS, Windows, Linux). macOS,
  Windows, and Linux are Dart-only plugin declarations (no native
  code), mirroring iOS.
- `DesktopBackScope` widget: on macOS/Windows/Linux, Alt+Left
  (Windows/Linux) and Cmd+[ (macOS) and the mouse back button
  (`kBackMouseButton`) run the same back decision as the Android
  system button, and closing the window is guarded while any
  active `BackGuard` is dirty (`canPop: false`) via
  `didRequestAppExit` — the guard's `onBack` decides, a dirty
  guard without `onBack` cancels the close. Esc keeps closing
  dialogs through Flutter itself and is never treated as back.
  The scope is a pass-through on Android/iOS/web. Each behaviour
  defaults to on and can be disabled via
  `initialize(desktopShortcuts: ..., mouseBackButton: ...,
  windowCloseGuard: ...)` / `BackHandlerConfig`, or per scope.
- Observability: optional `onBackEvent` observer
  (`initialize(onBackEvent: ...)` / `BackHandlerConfig`) emitting
  a `BackEventInfo` (source — `systemBack`, `handleBack`,
  `desktopShortcut`, `mouseBackButton`, `windowClose` — location
  at press time, and the `BackDecision`) after every decided
  press, alongside the existing `decisions` stream. A throwing
  observer is reported and never changes the decision.
  `handleBack()` gained an optional `source` parameter for
  custom inputs.
- Example app wraps in `DesktopBackScope` and logs `onBackEvent`;
  README documents the full six-platform matrix and links the
  downloadable example APK and web demo bundle on GitHub
  Releases.

### Changed
- `ShellBackPolicy.history()` contract documented exactly (the
  behaviour is unchanged): it walks reverse tab-visit order
  first — including from the home branch root back to the
  previously visited tab — and runs the `ExitPolicy` only once
  the visit history is exhausted. `backToHomeBranch()` remains
  the policy whose home root applies the exit policy
  immediately. A dedicated widget test pins the contract.

### Fixed
- `ShellRegistry` (internal, never documented) is no longer
  exported from the public barrel; only `ShellBackScope` is.
- `GoRouterBackHandler.dispose()` now actually calls
  `ShellRegistry.reset()`, so re-initializing cannot switch
  branches through a stale shell or walk stale tab-visit
  history. A still-mounted `ShellBackScope` re-registers on its
  next rebuild.

## [1.2.0] - 2026-12-27

### Added
- Shell branch policies for `StatefulShellRoute`:
  `ShellBackPolicy.backToHomeBranch({homeBranchIndex})`,
  `ShellBackPolicy.history()` (reverse tab-visit order), and
  `ShellBackPolicy.none()` (the default, pre-1.2 behaviour), configured
  via `initialize(shellBackPolicy: ...)` / `BackHandlerConfig`.
  Wrap the shell in the new `ShellBackScope` widget so branches switch
  through `goBranch` with their stacks preserved; without it the active
  branch is inferred from the route match and switching falls back to
  the branch's initial location. Back inside a branch still pops the
  branch stack first, the home branch root falls through to the exit
  policy, offstage-branch guards/dialogs are never consulted, and no
  `onExit` is installed on branch roots. New
  `BackDecision.switchedShellBranch` (exhaustive switches over
  `BackDecision` need a case for it). Plain `ShellRoute` nested
  navigators now own their modals and pop stack in the decision too.
- iOS support (`platform:ios`): Dart-only plugin declaration, no native
  code. AppBar back via `handleBack()` runs the full decision on
  `go()`-navigated routes; edge swipe on pushed routes is vetoed by
  `BackGuard`/`PopScope` while dirty. The handler never calls
  `SystemNavigator.pop` on iOS and exit policies resolve to
  `BackDecision.ignored` there (`ExitPolicy.custom` still runs).
- Web support (`platform:web`, WASM-ready): web plugin declaration,
  `package:web` behind `dart.library.js_interop` conditional imports
  (never `dart:html`). `BackGuard.webBeforeUnload` (default true) arms
  the browser `beforeunload` confirmation while the guard is dirty and
  detaches it when clean, disabled, offstage, or disposed. The handler
  never exits on web. Example app gains `example/web/` and CI builds it
  with `flutter build web --wasm`.
- Example: `StatefulShellRoute` tabs demo (home/search/guarded-form
  branches) alongside the existing flows.

### Fixed
- Drawer or persistent bottom sheet on a page wrapped in
  `PopScope(canPop: false)` now actually closes (local-history entry
  consumed directly) instead of staying open while reporting
  `modalClosed`. The page guard stays armed for the next press.
- Pushed route wrapped in `PopScope(canPop: false)` now vetoes the
  pop (`guardVetoed`, `onPopInvokedWithResult(false)` fires) instead
  of being force-popped by `GoRouter.pop()`; pops go through
  `Navigator.maybePop()` on the correct (branch or root) navigator
  and are verified before reporting `popped`.

## [1.1.0] - 2026-12-27

### Added
- Zero-config Android interception: the plugin is now ActivityAware and
  registers a predictive-back `OnBackInvokedCallback` on API 33+ at
  overlay priority (ahead of FlutterActivity's own callback), with
  key-event interception as the fallback when predictive back is off
  (Android 13–15 / `targetSdk <= 35`) and below API 33; a dedup guard
  keeps one press from being decided twice. No `MainActivity` edit is
  needed, and back keeps
  working on Android 16 / targetSdk 36 where `onBackPressed()` is no longer
  dispatched. Dart arms/disarms it from `initialize`/`dispose`, so apps that
  never initialize keep the platform default.
- `dart run go_router_back_handler:install` codemod that removes the legacy
  manual override from `MainActivity.kt` (idempotent, `--check` for CI).
- `BackGuard` widget: per-screen async veto (unsaved changes, wizard steps),
  consulted after modals and before popping.
- Pattern hierarchy keys with parameter substitution
  (`/user/:id/edit` -> `/user/:id`), trailing `*` wildcards, pattern root
  routes, and `namedRouteHierarchy` for named/typed routes.
- `ExitPolicy` enum (`doubleBackThenConfirm` default = 1.0 behaviour,
  `doubleBack`, `confirm`, `exitImmediately`, `ignore`, `custom`).
- Public `GoRouterBackHandler.handleBack()` returning a `BackDecision`,
  plus a `decisions` stream and `isInitialized`.
- CI workflow (format, analyze, tests on Flutter 3.27 + stable, example
  analyze, codemod check, and an example debug-APK build so the Kotlin
  plugin compiles on every PR), pub.dev topics and screenshot.
- Complete, buildable `example/android/` scaffold (manifest, Gradle
  files, wrapper; `local.properties` no longer committed).
- `DefaultExitDialog` is theme-aware (`ColorScheme`, dark mode included)
  with localizable `cancelLabel` / `exitLabel`, also exposed as
  `exitDialogCancelLabel` / `exitDialogExitLabel` in `initialize(...)`.

### Fixed
- Decision order: modal/sheet/drawer -> guard -> pop -> parent -> root
  policy. Drawers and persistent bottom sheets (local-history entries)
  now close first, and modals close via `maybePop()` so a
  `PopScope(canPop: false)` dialog is respected (`guardVetoed`).
  A dialog on a root route now closes instead of showing the exit prompt,
  and hierarchy `go()` no longer destroys a real stack (history, query,
  `extra`, shell branches).
- Presses are never swallowed: unhandled decisions and handler errors fall
  back to the platform default; guard errors veto and are reported.
- Re-entrant presses during an async decision are ignored instead of
  stacking exit dialogs; back during the exit dialog closes it.
- `BackHandlerConfig.copyWith` can clear nullable callbacks.
- Android Gradle modernized (AGP 8.7.3, Kotlin 2.0.21, compileSdk 35,
  Java 17, no legacy stdlib dependency).

### Changed
- Minimum Flutter raised to 3.27 (the code already used `withValues`) and
  Dart to 3.4. `initialize(...)` is otherwise source-compatible with 1.0.x.
- Honest docs: removed "battle-tested" / "full test coverage" claims.

## [1.0.3] - 2026-11-30

### Changed
- Expanded go_router dependency range from `>=13.0.0 <18.0.0` to `>=13.0.0 <19.0.0` (supports go_router 18.x)
- Example app now accepts go_router 13.x through 18.x

### Fixed
- `dispose()` now unregisters the MethodChannel handler, so a back press after dispose falls back to the native default instead of being silently swallowed
- `dispose()` debug log now actually prints when `debugMode` was on
- Back presses that arrive while the handler is not configured reply `notImplemented`, so `MainActivity` falls back to `finish()`

### Added
- Widget tests for back navigation via the channel, re-initialization after a fresh start (process death), and dispose behavior
- README section on process death / app restore

### Maintenance
- Resolved static analysis infos reported by pub.dev on Flutter 3.47+ (`back_handler_config.dart` now imports `widgets.dart`; the remaining `material.dart` imports are kept, with an ignore, so Flutter versions before 3.47 stay supported)

## [1.0.2] - 2024-04-12

### Fixed
- Replaced deprecated `withOpacity()` with `withValues(alpha:)` for Flutter 3.27+
- Fixes pub.dev analysis warnings
- Improves pub points score to 160/160

## [1.0.1] - 2024-04-12

### Changed
- **Compatibility Update**: Expanded go_router dependency range from `^13.0.0` to `>=13.0.0 <18.0.0`
- Now supports go_router versions 13.x through 17.x
- No breaking changes - fully backward compatible with 1.0.0

## [1.0.0] - 2024-04-12

### Added
- Initial release of go_router_back_handler
- Native Android MethodChannel integration for back button handling
- Smart route detection and parent finding
- Customizable exit confirmation dialog with modern design
- Sequential flow support for registration/wizard flows
- Dynamic route handling for parameterized routes
- Configurable double-tap to exit pattern
- Debug mode with detailed logging
- Custom toast and dialog support
- Comprehensive documentation and examples
- Full test coverage

### Features
- Works on ALL routes including root routes (solves PopScope limitation)
- Zero configuration with sensible defaults
- Highly customizable via BackHandlerConfig
- Production-ready and battle-tested
- Type-safe API with full Dart type safety

### Documentation
- Comprehensive README with quick start guide
- API documentation with examples
- Troubleshooting guide
- Contributing guidelines
- MIT License

## Roadmap

### Planned
- Desktop mouse-back / keyboard shortcuts
- Parent hierarchy auto-derived from the GoRoute tree (2.0)
