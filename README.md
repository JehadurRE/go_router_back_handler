# go_router_back_handler

[![pub package](https://img.shields.io/pub/v/go_router_back_handler.svg)](https://pub.dev/packages/go_router_back_handler)
[![CI](https://github.com/JehadurRE/go_router_back_handler/actions/workflows/ci.yml/badge.svg)](https://github.com/JehadurRE/go_router_back_handler/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

**Zero-config Android back handling for GoRouter — root routes included.**

Since GoRouter 13, `PopScope` does not fire on root routes
([flutter#140869](https://github.com/flutter/flutter/issues/140869)), so the
system back button exits the app from screens where you wanted a parent
route, a guard, or an exit confirmation. This package intercepts the press
in the plugin itself and decides what it means for your route tree.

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
- **Observable.** `handleBack()` returns a `BackDecision`, and a
  `decisions` stream emits every outcome for analytics and tests.

Android only for now; iOS/web/desktop inputs are on the roadmap. The Dart
decision logic is platform-independent, so behaviour will match when they
land.

## Install

```yaml
dependencies:
  go_router_back_handler: ^1.1.0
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
| 3 | Router can pop | Pop (`popped`) |
| 4 | Parent route known | `go(parent)` (`navigatedToParent`) |
| 5 | Root route | Exit policy (below) |
| — | Unknown non-root route | `go(defaultFallbackRoute)` |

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

Guards on covered routes are ignored; the newest active guard wins. A
guard that throws vetoes the press and reports the error — it never exits
the app and loses data.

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
hierarchy with `go()` navigation, a guarded edit form, and an AppBar back
button wired to `handleBack()`.

## Roadmap

- **1.2** — iOS edge-swipe, web browser back, desktop shortcuts through
  the same decision core; all-platform example and live demo.
- **2.0** — parent hierarchy auto-derived from the `GoRoute` tree,
  StatefulShellRoute branch handling, deep-link parent synthesis.

## Contributing

Issues and PRs welcome. Run `flutter analyze lib test bin` and
`flutter test` before sending.

## License

MIT — see [LICENSE](LICENSE).
