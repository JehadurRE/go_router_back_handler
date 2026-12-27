/// Back-button handling for GoRouter that works on root routes,
/// where `PopScope` never fires.
///
/// Since 1.1 the Android plugin intercepts presses itself —
/// predictive-back callback on API 33+, key-event fallback when
/// predictive back is off and below API 33 — so there is no
/// `MainActivity` edit:
///
/// ```dart
/// final rootNavigatorKey = GlobalKey<NavigatorState>();
///
/// @override
/// void initState() {
///   super.initState();
///   GoRouterBackHandler.initialize(
///     navigatorKey: rootNavigatorKey,
///     routeHierarchy: {
///       '/profile': '/home',
///       '/user/:id': '/users',
///       '/user/:id/edit': '/user/:id',
///     },
///   );
/// }
/// ```
///
/// Each press is decided in order: close modal/sheet, ask the
/// newest active [BackGuard], pop a real stack, apply the
/// [ShellBackPolicy] at a shell branch root, go to the parent
/// route, then apply the root [ExitPolicy]. The outcome is
/// available from `GoRouterBackHandler.handleBack` and the
/// `GoRouterBackHandler.decisions` stream.
///
/// Android presses arrive natively. On iOS and web, call
/// `GoRouterBackHandler.handleBack` from AppBar back buttons —
/// the same decision runs, and the app is never exited there.
library;

export 'src/go_router_back_handler_service.dart';
export 'src/models/back_decision.dart';
export 'src/models/back_handler_config.dart';
export 'src/models/shell_back_policy.dart';
export 'src/widgets/back_guard.dart';
export 'src/widgets/default_exit_dialog.dart';
export 'src/widgets/shell_back_scope.dart';
