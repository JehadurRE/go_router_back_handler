import 'dart:async';

import 'package:flutter/widgets.dart';

import 'back_decision.dart';
import 'back_event.dart';
import 'shell_back_policy.dart';

/// Sentinel distinguishing "argument omitted" from "set to null"
/// in [BackHandlerConfig.copyWith], so nullable callbacks can
/// actually be cleared.
const Object _unset = Object();

/// Configuration for `GoRouterBackHandler`.
class BackHandlerConfig {
  /// Creates a configuration. Only [navigatorKey] is required.
  const BackHandlerConfig({
    required this.navigatorKey,
    this.routeHierarchy = const {},
    this.namedRouteHierarchy = const {},
    this.rootRoutes = const ['/', '/login', '/home'],
    this.moduleHomes = const {},
    this.exitPolicy = ExitPolicy.doubleBackThenConfirm,
    this.onRootBack,
    this.exitMessage = 'Press back again to exit',
    this.exitDialogTitle = 'Exit App?',
    this.exitDialogMessage = 'Are you sure you want to exit the app?',
    this.exitDialogCancelLabel = 'Cancel',
    this.exitDialogExitLabel = 'Exit',
    this.doubleTapDuration = const Duration(seconds: 2),
    this.debugMode = false,
    this.customExitDialog,
    this.customToast,
    this.defaultFallbackRoute = '/',
    this.nativeInterception = true,
    this.shellBackPolicy = const ShellBackPolicy.none(),
    this.onBackEvent,
    this.desktopShortcuts = true,
    this.mouseBackButton = true,
    this.windowCloseGuard = true,
  });

  /// Navigator key for accessing the GoRouter context. Pass the same
  /// key you give `GoRouter(navigatorKey: ...)`.
  final GlobalKey<NavigatorState> navigatorKey;

  /// Map of child routes to their parent routes.
  ///
  /// Keys may be exact paths (`'/profile'`) or patterns with
  /// `:param` segments (`'/user/:id/edit'`). Captured parameters can
  /// be reused in the parent: `{'/user/:id/edit': '/user/:id'}`.
  /// A trailing `*` segment matches the rest of the path.
  final Map<String, String> routeHierarchy;

  /// Parent locations keyed by route *name* instead of path, for
  /// apps that navigate with named/typed routes.
  ///
  /// Example: `{'userDetails': '/users'}`.
  final Map<String, String> namedRouteHierarchy;

  /// Routes that apply the [exitPolicy] when nothing can pop and no
  /// parent is known. Patterns (`'/tab/:id'`) are supported.
  final List<String> rootRoutes;

  /// Module home routes that navigate to a parent module.
  ///
  /// Example: `{'/list': '/home'}`. Patterns are supported, same as
  /// [routeHierarchy].
  final Map<String, String> moduleHomes;

  /// What to do on a root route. Defaults to the pre-1.1 behaviour:
  /// hint on first press, confirmation dialog on the second.
  final ExitPolicy exitPolicy;

  /// Called on a root route when [exitPolicy] is
  /// [ExitPolicy.custom]. Return after handling the press however
  /// the app wants (show its own UI, sign out, exit, ...).
  final FutureOr<void> Function(BuildContext context)? onRootBack;

  /// Message shown on the first back press on root routes.
  final String exitMessage;

  /// Title for the exit confirmation dialog.
  final String exitDialogTitle;

  /// Message for the exit confirmation dialog.
  final String exitDialogMessage;

  /// Cancel button label for the exit confirmation dialog.
  /// Override to localize.
  final String exitDialogCancelLabel;

  /// Exit button label for the exit confirmation dialog.
  /// Override to localize.
  final String exitDialogExitLabel;

  /// Window in which a second press counts as a double-back.
  final Duration doubleTapDuration;

  /// Enable debug logging.
  final bool debugMode;

  /// Custom exit dialog builder. Return true to exit.
  final Future<bool?> Function(BuildContext context)? customExitDialog;

  /// Custom toast builder for the "press back again" hint.
  final void Function(BuildContext context, String message)? customToast;

  /// Route to navigate to when no parent is found and the current
  /// route is not a root route.
  final String defaultFallbackRoute;

  /// Whether the Android plugin intercepts back presses itself
  /// (predictive-back callback on API 33+, key-event fallback
  /// when predictive back is off and below API 33), so no
  /// `MainActivity` edit is needed.
  ///
  /// Set to false only if the app forwards presses manually from
  /// `MainActivity.onBackPressed` (the pre-1.1 integration).
  final bool nativeInterception;

  /// What back does at the root of a `StatefulShellRoute` branch.
  ///
  /// Defaults to [ShellBackPolicy.none] (pre-1.2 behaviour). Set
  /// [ShellBackPolicy.backToHomeBranch] or
  /// [ShellBackPolicy.history] and wrap the shell in a
  /// `ShellBackScope` to switch branches instead of falling
  /// through to the hierarchy/fallback/exit policy.
  final ShellBackPolicy shellBackPolicy;

  /// Observer called after every decided back press with the
  /// press source, the location it arrived at, and the
  /// [BackDecision] — for analytics or a debug overlay.
  ///
  /// Fires for system presses, `handleBack()` calls, desktop
  /// shortcuts, the mouse back button, and window closes a
  /// dirty `BackGuard` decided. An observer that throws is
  /// reported through `FlutterError` and never changes the
  /// decision.
  final void Function(BackEventInfo event)? onBackEvent;

  /// Whether `DesktopBackScope` treats Alt+Left (Windows/Linux)
  /// and Cmd+[ (macOS) as back presses.
  ///
  /// Defaults to true; the scope itself is the opt-in on
  /// desktop, so this only needs setting to false to keep the
  /// scope for its other behaviours. A `DesktopBackScope`
  /// constructor argument overrides this per scope.
  final bool desktopShortcuts;

  /// Whether `DesktopBackScope` treats the mouse back button
  /// (`kBackMouseButton`) as a back press. Defaults to true;
  /// see [desktopShortcuts] for how the scope opts in.
  final bool mouseBackButton;

  /// Whether `DesktopBackScope` guards desktop window close:
  /// while any active `BackGuard` is dirty (`canPop: false`),
  /// closing the window asks that guard first and is cancelled
  /// when the guard vetoes. Defaults to true; see
  /// [desktopShortcuts] for how the scope opts in.
  final bool windowCloseGuard;

  /// Creates a copy with modified fields.
  ///
  /// Nullable callbacks ([onRootBack], [customExitDialog],
  /// [customToast], [onBackEvent]) can be cleared by passing
  /// null explicitly.
  BackHandlerConfig copyWith({
    GlobalKey<NavigatorState>? navigatorKey,
    Map<String, String>? routeHierarchy,
    Map<String, String>? namedRouteHierarchy,
    List<String>? rootRoutes,
    Map<String, String>? moduleHomes,
    ExitPolicy? exitPolicy,
    Object? onRootBack = _unset,
    String? exitMessage,
    String? exitDialogTitle,
    String? exitDialogMessage,
    String? exitDialogCancelLabel,
    String? exitDialogExitLabel,
    Duration? doubleTapDuration,
    bool? debugMode,
    Object? customExitDialog = _unset,
    Object? customToast = _unset,
    String? defaultFallbackRoute,
    bool? nativeInterception,
    ShellBackPolicy? shellBackPolicy,
    Object? onBackEvent = _unset,
    bool? desktopShortcuts,
    bool? mouseBackButton,
    bool? windowCloseGuard,
  }) =>
      BackHandlerConfig(
        navigatorKey: navigatorKey ?? this.navigatorKey,
        routeHierarchy: routeHierarchy ?? this.routeHierarchy,
        namedRouteHierarchy: namedRouteHierarchy ?? this.namedRouteHierarchy,
        rootRoutes: rootRoutes ?? this.rootRoutes,
        moduleHomes: moduleHomes ?? this.moduleHomes,
        exitPolicy: exitPolicy ?? this.exitPolicy,
        onRootBack: identical(onRootBack, _unset)
            ? this.onRootBack
            : onRootBack as FutureOr<void> Function(BuildContext)?,
        exitMessage: exitMessage ?? this.exitMessage,
        exitDialogTitle: exitDialogTitle ?? this.exitDialogTitle,
        exitDialogMessage: exitDialogMessage ?? this.exitDialogMessage,
        exitDialogCancelLabel:
            exitDialogCancelLabel ?? this.exitDialogCancelLabel,
        exitDialogExitLabel: exitDialogExitLabel ?? this.exitDialogExitLabel,
        doubleTapDuration: doubleTapDuration ?? this.doubleTapDuration,
        debugMode: debugMode ?? this.debugMode,
        customExitDialog: identical(customExitDialog, _unset)
            ? this.customExitDialog
            : customExitDialog as Future<bool?> Function(BuildContext)?,
        customToast: identical(customToast, _unset)
            ? this.customToast
            : customToast as void Function(BuildContext, String)?,
        defaultFallbackRoute: defaultFallbackRoute ?? this.defaultFallbackRoute,
        nativeInterception: nativeInterception ?? this.nativeInterception,
        shellBackPolicy: shellBackPolicy ?? this.shellBackPolicy,
        onBackEvent: identical(onBackEvent, _unset)
            ? this.onBackEvent
            : onBackEvent as void Function(BackEventInfo)?,
        desktopShortcuts: desktopShortcuts ?? this.desktopShortcuts,
        mouseBackButton: mouseBackButton ?? this.mouseBackButton,
        windowCloseGuard: windowCloseGuard ?? this.windowCloseGuard,
      );
}
