# go_router_back_handler

[![pub package](https://img.shields.io/pub/v/go_router_back_handler.svg)](https://pub.dev/packages/go_router_back_handler)
[![CI](https://github.com/JehadurRE/go_router_back_handler/actions/workflows/ci.yml/badge.svg)](https://github.com/JehadurRE/go_router_back_handler/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

**Back handling for GoRouter on all six Flutter platforms — Android, iOS, web, macOS, Windows, and Linux — root routes included.**

Since GoRouter 13, `PopScope` does not fire on root routes
([flutter#140869](https://github.com/flutter/flutter/issues/140869)), so the
system back button exits the app from screens where you wanted a parent
route, a guard, or an exit confirmation. On Android this package
intercepts the press in the plugin itself; on desktop
`DesktopBackScope` turns Alt+Left / Cmd+[ and the mouse back button
into the same decision; on iOS and web the same decision core runs
from `handleBack()` and guards. Either way it decides what back means
for your route tree — including shell branches.

![Back-press decision order](doc/assets/decision-flow.png)

## Why this one

- **No `MainActivity` edit.** On API 33+ the plugin registers a
  predictive-back `OnBackInvokedCallback` (at overlay priority, ahead of
  FlutterActivity's own callback) and also intercepts the back key as a
  fallback for when predictive back is off — the default on Android
  13–15 and for `targetSdk <= 35`, where the system ignores the
  callback. Below API 33 the key interception is the hook. Predictive
  back keeps working on Android 16 / targetSdk 36, where the deprecated
  `onBackPressed()` override stops being dispatched.
- **Correct decision order.** Dialogs, sheets, and drawers close first, then
  per-screen guards, then a real stack pops, then the parent route, then
  your exit policy. A dialog on a root route no longer triggers the exit
  prompt, and a real stack is never destroyed by a hierarchy `go()`.
- **GoRouter-native parents.** Exact paths, `:param` patterns with
  substitution (`/user/:id/edit` → `/user/:id`), named-route parents, and
  module homes — for deep links and `go()` navigation with no stack.
- **Never swallows a press.** If nothing handles it, the native side runs
  the platform default. Errors are reported, not hidden.
- **Shell-aware.** `ShellBackPolicy` handles `StatefulShellRoute` tabs:
  branch stack pops first, then back at a branch root returns to the home
  tab (or walks tab history in reverse), then the exit policy at the home
  tab root. Branch stacks are preserved via `goBranch`; no `onExit` is
  installed on branch roots.
- **All six platforms.** Android presses are intercepted natively.
  Desktop (macOS/Windows/Linux) gets Alt+Left / Cmd+[ , the mouse back
  button, and a window-close guard for dirty forms via
  `DesktopBackScope`. iOS and web run the same decision from AppBar
  `handleBack()` and `BackGuard` (edge swipe, browser `beforeunload`),
  and the app is never exited there. WASM-safe: `package:web` behind
  conditional imports, no `dart:html`.
- **Observable.** `handleBack()` returns a `BackDecision`, a
  `decisions` stream emits every outcome, and an `onBackEvent`
  observer reports each press's source, location, and decision for
  analytics and debug overlays.

### Platform matrix

| Platform | Back input | Root-route behaviour |
| --- | --- | --- |
| Android | System button/gesture, intercepted by the plugin (predictive back included) | Exit policy (hint/dialog/exit) |
| iOS | Edge swipe on pushed routes (`PopScope`/`BackGuard` veto); AppBar back via `handleBack()` for `go()` routes | Never exits; exit policies resolve to `ignored`, `ExitPolicy.custom` still runs |
| Web | Browser back is the browser's (go_router history); AppBar back via `handleBack()`; dirty `BackGuard` arms `beforeunload` | Never exits; same as iOS |
| macOS | Cmd+[ and mouse back button via `DesktopBackScope`; AppBar back via `handleBack()`; dirty `BackGuard` guards window close | Exit policy |
| Windows | Alt+Left and mouse back button via `DesktopBackScope`; AppBar back via `handleBack()`; dirty `BackGuard` guards window close | Exit policy |
| Linux | Alt+Left and mouse back button via `DesktopBackScope`; AppBar back via `handleBack()`; dirty `BackGuard` guards window close | Exit policy |

Esc closes dialogs and sheets through Flutter itself on desktop, as
usual — it is never treated as back.

## Install

```yaml
dependencies:
  go_router_back_handler: ^1.3.0
```

Requires Flutter ≥ 3.27, Dart ≥ 3.4, go_router ≥ 13 < 19.

### Upgrading from 1.0.x

Delete the manual `onBackPressed()` override from `MainActivity.kt` — or
let the codemod do it (idempotent, `--check` for CI):

```sh
dart run go_router_back_handler:install
```

Your `initialize(...)` call keeps working unchanged. Default exit
behaviour is identical to 1.0.x.

### Upgrading from 1.2.x

1.3.0 is additive: desktop support (`DesktopBackScope`), the
`onBackEvent` observer, and the `desktopShortcuts` /
`mouseBackButton` / `windowCloseGuard` flags (all default on; the
scope widget is the desktop opt-in). `ShellBackPolicy.history()`
behaviour is unchanged but now documented exactly: it walks reverse
tab-visit order first — including from the home branch root back to
the previously visited tab — and runs the exit policy only once the
visit history is exhausted. One internal cleanup: `ShellRegistry`
(was never documented) is no longer exported from the barrel, and
`dispose()` now actually resets it, so a re-`initialize()` cannot
walk stale tab history.

### Upgrading from 1.1.x

1.2.0 is additive: `shellBackPolicy` defaults to
`ShellBackPolicy.none()` (pre-1.2 behaviour) and
`BackGuard.webBeforeUnload` defaults to on-while-dirty. One new
`BackDecision.switchedShellBranch` value exists, so exhaustive
`switch`es over `BackDecision` need a case for it. Two PopScope
fixes change outcomes to the correct ones: a drawer/sheet on a
`PopScope(canPop: false)` page now actually closes, and a pushed
`PopScope(canPop: false)` route now vetoes instead of popping.

## Quick start

```dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:go_router_back_handler/go_router_back_handler.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    GoRouterBackHandler.initialize(
      navigatorKey: rootNavigatorKey,
      routeHierarchy: {
        '/profile': '/home',
        '/settings': '/home',
        '/user/:id': '/users',
        '/user/:id/edit': '/user/:id',
        '/register/step2': '/register/step1',
        '/register/step3': '/register/step2',
      },
      rootRoutes: ['/', '/login', '/home'],
    );
  }

  @override
  void dispose() {
    GoRouterBackHandler.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      routerConfig: GoRouter(
        navigatorKey: rootNavigatorKey,
        routes: [/* ... */],
      ),
    );
  }
}
```

That's it. No native code, no manifest flags. (For the predictive-back
*animation*, your app still needs
`android:enableOnBackInvokedCallback="true"` in the manifest, as with any
Flutter app; interception works either way.)

## How a press is decided

| Step | Condition | Result |
| --- | --- | --- |
| 1 | Dialog / sheet / drawer / popup open | Close it (`modalClosed`) |
| 2 | Active `BackGuard` vetoes | Stay (`guardVetoed`) |
| 3 | Router/branch can pop | Pop (`popped`); `PopScope(canPop: false)` vetoes (`guardVetoed`) |
| 4 | Shell branch root + `ShellBackPolicy` | Switch branch (`switchedShellBranch`), or exit policy at the home root |
| 5 | Parent route known | `go(parent)` (`navigatedToParent`) |
| 6 | Root route | Exit policy (below) |
| — | Unknown non-root route | `go(defaultFallbackRoute)` |

Drawers and persistent bottom sheets close even when the page is wrapped
in `PopScope(canPop: false)` — the overlay closes, the guard stays armed
for the next press. A `PopScope(canPop: false)` on a *pushed* route
vetoes the pop. On a root/`go()` route `PopScope` still cannot fire
(that is the GoRouter limitation this package exists for); use
`BackGuard` there.

### Parent routes

```dart
routeHierarchy: {
  '/profile': '/home',            // exact
  '/user/:id': '/users',          // pattern
  '/user/:id/edit': '/user/:id',  // captured param reused
  '/docs/*': '/docs',             // trailing wildcard
},
namedRouteHierarchy: {
  'userDetails': '/users',        // by route name (typed routes too)
},
moduleHomes: {
  '/list': '/home',               // module entry -> parent module
},
```

If no parent matches, a segment heuristic applies: `/user/123` goes to
`/user` when `/user` is a known route.

### Shell tabs: `StatefulShellRoute` / `ShellRoute`

```dart
GoRouterBackHandler.initialize(
  navigatorKey: rootNavigatorKey,
  shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
  // or: const ShellBackPolicy.history() — back walks tab visits
  // in reverse (0 -> 1 -> 2 goes back 2 -> 1 -> 0)
);

StatefulShellRoute.indexedStack(
  branches: [/* ... */],
  builder: (context, state, navigationShell) => ShellBackScope(
    navigationShell: navigationShell,
    child: Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: navigationShell.goBranch,
        destinations: [/* ... */],
      ),
    ),
  ),
)
```

Back inside a branch pops the branch stack first. At a non-home branch
root it switches to the home branch (`homeBranchIndex`, default 0) — or
the previously visited branch under `history()` — preserving every
branch's stack through `goBranch`. At the home branch root the exit
policy applies under `backToHomeBranch()`. Under `history()` the
contract is browser-style: reverse visit order comes first, even at
the home root — visit 0 → 1, tap back to tab 0, and back switches to
branch 1; only once the visit history is exhausted does the exit
policy run. Guards and dialogs in offstage branches are never
consulted, and no `onExit` is installed on branch roots.

`ShellBackScope` is the supported integration. Without it the handler
infers the active branch from the route match and switches by location
(the target branch lands on its initial location instead of restoring
its stack, and `history()` falls back to the home branch). Plain
`ShellRoute` nested stacks pop at step 3 as usual; there are no
branches to switch.

### iOS and web

There is no system back button to intercept on iOS or web, so wire the
same decision in explicitly:

```dart
AppBar(
  leading: IconButton(
    icon: const Icon(Icons.arrow_back),
    // Parent route / guard / shell branch / exit policy —
    // identical to the Android system button, including on
    // go()-navigated routes with no stack to pop.
    onPressed: GoRouterBackHandler.handleBack,
  ),
)
```

- **iOS edge swipe** works on pushed routes through Flutter itself;
  wrap the screen in `BackGuard` (or `PopScope`) with `canPop: false`
  while dirty and the swipe is vetoed. For `go()` routes with no stack,
  the AppBar button above is the back affordance.
- **Web browser back** belongs to the browser and go_router's history;
  this package does not fight it. AppBar back runs the decision, and a
  dirty `BackGuard` additionally arms the browser `beforeunload`
  confirmation so closing/reloading the tab warns first
  (`webBeforeUnload: false` opts out). Browsers show their own prompt
  text, and only after the user has interacted with the page.
- **Never exits:** on iOS and web `SystemNavigator.pop` is never called
  and exit policies resolve to `BackDecision.ignored` (no hint, no
  dialog). `ExitPolicy.custom` still runs if you want your own
  root-back behaviour there.

### Desktop: macOS, Windows, Linux

Wrap the app in `DesktopBackScope` (a pass-through on Android, iOS,
and web, so it is safe in shared code) and keep the same
`initialize(...)` call:

```dart
void main() {
  runApp(const DesktopBackScope(child: MyApp()));
}
```

While mounted, on desktop only:

- **Alt+Left** (Windows/Linux) and **Cmd+[** (macOS) run the full back
  decision — modal, guard, pop, shell branch, parent, exit policy —
  exactly like the Android system button. Exact combinations only, so
  Ctrl+Alt+Left, Cmd+Shift+[ (tab switching), and friends are never
  hijacked; key auto-repeat does not multi-fire.
- The **mouse back button** (`kBackMouseButton`) does the same.
- **Window close** is guarded while any active `BackGuard` is dirty
  (`canPop: false`): the guard's `onBack` decides (return `true` to
  cancel the close, `false` after the user confirms discarding to let
  it proceed), and a dirty guard without `onBack` cancels the close.
  With no dirty guard the window closes normally.
- **Esc** keeps closing dialogs and sheets through Flutter itself; it
  is never treated as back.

Each behaviour defaults to on and can be turned off in
`initialize(desktopShortcuts: false, mouseBackButton: false,
windowCloseGuard: false)` or per scope
(`DesktopBackScope(desktopShortcuts: false, ...)`). On web the scope
does nothing — the browser already owns Alt+Left and the mouse back
button there.

### Guards: unsaved changes, wizard steps

```dart
BackGuard(
  canPop: !formIsDirty,
  onBack: () async {
    if (!formIsDirty) return false; // continue normal handling
    final discard = await showDiscardDialog(context);
    if (discard) context.go('/user/$id');
    return true; // handled here
  },
  child: Form(...),
)
```

Guards on covered routes and in offstage shell branches are ignored;
the newest active guard wins. A guard that throws vetoes the press and
reports the error — it never exits the app and loses data. On web, a
dirty guard (`canPop: false`) also arms `beforeunload` by default; see
`webBeforeUnload`. On desktop the same dirty guard protects window
close through `DesktopBackScope` (above).

### Exit policy

```dart
GoRouterBackHandler.initialize(
  navigatorKey: rootNavigatorKey,
  exitPolicy: ExitPolicy.doubleBack, // hint, then exit
);
```

| Policy | Behaviour on a root route |
| --- | --- |
| `doubleBackThenConfirm` *(default)* | Hint, then confirmation dialog |
| `doubleBack` | Hint, then exit |
| `confirm` | Confirmation dialog every press |
| `exitImmediately` | Exit, no UI |
| `ignore` | Do nothing (kiosk mode) |
| `custom` | Your `onRootBack` callback decides |

Dialog title/message/button labels (`exitDialogCancelLabel` /
`exitDialogExitLabel`, for localization), hint text, double-tap window, and custom
dialog/toast builders are all configurable in `initialize(...)`.

### AppBar buttons and tests

```dart
leading: IconButton(
  icon: const Icon(Icons.arrow_back),
  onPressed: GoRouterBackHandler.handleBack,
),
```

```dart
final decision = await GoRouterBackHandler.handleBack();
expect(decision, BackDecision.navigatedToParent);

GoRouterBackHandler.decisions.listen(analytics.logBackDecision);
```

For analytics or a debug overlay, `onBackEvent` reports every decided
press with where it came from and where it happened:

```dart
GoRouterBackHandler.initialize(
  navigatorKey: rootNavigatorKey,
  onBackEvent: (event) => analytics.log(
    'back_${event.source.name}', // systemBack, handleBack,
    // desktopShortcut, mouseBackButton, or windowClose
    {'location': event.location, 'decision': event.decision.name},
  ),
);
```

`location` is the router URI at press time (before any navigation).
An observer that throws is reported through `FlutterError` and never
changes the decision.

## Process death

Configuration lives only in Dart memory. If Android kills and restores the
process, `main()` runs again and `initialize(...)` re-registers
everything, including native interception. No restore step is needed.

## Manual integration (opt-out)

If your app must forward presses itself, pass
`nativeInterception: false` and invoke the
`com.gorouter.back_handler/back_button` channel's `onBackPressed` method
from `MainActivity`. Dart replies `true` when it consumed the press;
`false`, an error, or `notImplemented` means run your fallback.

## Example

The [example app](example/lib/main.dart) covers auth/wizard flows, pattern
hierarchy with `go()` navigation, a guarded edit form, AppBar back wired
to `handleBack()`, a `StatefulShellRoute` tabs demo (home/search/
guarded-form branches), `DesktopBackScope`, and `onBackEvent` logging.
It builds for Android and web (`flutter build web --wasm`).

**Try it without building:** every
[GitHub Release](https://github.com/JehadurRE/go_router_back_handler/releases)
ships a downloadable, installable example APK
(`go_router_back_handler-example-<version>.apk`, debug-signed demo
build) and a web demo bundle
(`go_router_back_handler-example-web-<version>.zip` — unzip and serve
the folder with any static file server), plus `SHA256SUMS.txt`
checksums. The latest release is at
[releases/latest](https://github.com/JehadurRE/go_router_back_handler/releases/latest).

## Roadmap

- **2.0** — parent hierarchy auto-derived from the `GoRoute` tree,
  deep-link parent synthesis.

## Contributing

Issues and PRs welcome. Run `flutter analyze lib test bin` and
`flutter test` before sending.

## License

MIT — see [LICENSE](LICENSE).
