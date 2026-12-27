import 'dart:async';

// Kept on package:flutter/material.dart (deprecated since Flutter
// 3.47 in favour of package:material_ui) so the package still
// supports Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'models/back_decision.dart';
import 'models/back_handler_config.dart';
import 'widgets/back_guard.dart';
import 'widgets/default_exit_dialog.dart';

/// Handles Android back presses for a GoRouter app, including on
/// root routes where `PopScope` never fires.
///
/// Since 1.1 the Android plugin intercepts presses itself
/// (predictive-back callback on API 33+, with key-event
/// interception as the fallback when predictive back is off and
/// below API 33), so no `MainActivity` edit is needed. Initialize
/// once from your root widget:
///
/// ```dart
/// @override
/// void initState() {
///   super.initState();
///   GoRouterBackHandler.initialize(
///     navigatorKey: rootNavigatorKey,
///     routeHierarchy: {'/profile': '/home', '/user/:id': '/users'},
///   );
/// }
/// ```
///
/// Every press is decided in this order:
/// 1. Close an open dialog / bottom sheet / drawer / popup route.
/// 2. Ask the newest active `BackGuard` (unsaved-changes veto).
/// 3. Pop when the router has a real stack.
/// 4. Navigate to the configured parent route.
/// 5. Apply the root exit policy.
class GoRouterBackHandler {
  static const MethodChannel _platform =
      MethodChannel('com.gorouter.back_handler/back_button');

  static BackHandlerConfig? _config;
  static DateTime? _lastBackPressTime;
  static Timer? _backPressTimer;
  static bool _handling = false;
  static bool _exitDialogShowing = false;

  static final StreamController<BackDecision> _decisions =
      StreamController<BackDecision>.broadcast();

  /// Every decision the handler makes, for analytics and tests.
  static Stream<BackDecision> get decisions => _decisions.stream;

  /// Whether [initialize] has been called without [dispose].
  static bool get isInitialized => _config != null;

  /// Initializes the handler. Call from the root widget's
  /// `initState`, with the same [navigatorKey] given to `GoRouter`.
  ///
  /// Configuration lives only in Dart memory. If Android kills the
  /// process and restores the app, `main()` runs again and this
  /// call re-registers everything; no restore step is needed.
  ///
  /// [routeHierarchy] keys may be patterns: `'/user/:id/edit'` with
  /// parent `'/user/:id'` reuses the captured id. [rootRoutes] and
  /// [moduleHomes] accept patterns too. [namedRouteHierarchy] keys
  /// parents by route name for named/typed-route apps.
  ///
  /// With [nativeInterception] (the default) the plugin intercepts
  /// presses itself; delete any manual `onBackPressed` override
  /// left over from pre-1.1 integration, or run
  /// `dart run go_router_back_handler:install` to remove it.
  static void initialize({
    required GlobalKey<NavigatorState> navigatorKey,
    Map<String, String> routeHierarchy = const {},
    Map<String, String> namedRouteHierarchy = const {},
    List<String> rootRoutes = const ['/', '/login', '/home'],
    Map<String, String> moduleHomes = const {},
    ExitPolicy exitPolicy = ExitPolicy.doubleBackThenConfirm,
    FutureOr<void> Function(BuildContext context)? onRootBack,
    String exitMessage = 'Press back again to exit',
    String exitDialogTitle = 'Exit App?',
    String exitDialogMessage = 'Are you sure you want to exit the app?',
    String exitDialogCancelLabel = 'Cancel',
    String exitDialogExitLabel = 'Exit',
    Duration doubleTapDuration = const Duration(seconds: 2),
    bool debugMode = false,
    Future<bool?> Function(BuildContext context)? customExitDialog,
    void Function(BuildContext context, String message)? customToast,
    String defaultFallbackRoute = '/',
    bool nativeInterception = true,
  }) {
    _config = BackHandlerConfig(
      navigatorKey: navigatorKey,
      routeHierarchy: routeHierarchy,
      namedRouteHierarchy: namedRouteHierarchy,
      rootRoutes: rootRoutes,
      moduleHomes: moduleHomes,
      exitPolicy: exitPolicy,
      onRootBack: onRootBack,
      exitMessage: exitMessage,
      exitDialogTitle: exitDialogTitle,
      exitDialogMessage: exitDialogMessage,
      exitDialogCancelLabel: exitDialogCancelLabel,
      exitDialogExitLabel: exitDialogExitLabel,
      doubleTapDuration: doubleTapDuration,
      debugMode: debugMode,
      customExitDialog: customExitDialog,
      customToast: customToast,
      defaultFallbackRoute: defaultFallbackRoute,
      nativeInterception: nativeInterception,
    );
    _platform.setMethodCallHandler(_handleMethodCall);
    unawaited(_setNativeEnabled(nativeInterception));
    _log('initialized (rootRoutes: $rootRoutes, '
        'hierarchy: ${routeHierarchy.length} routes, '
        'nativeInterception: $nativeInterception)');
  }

  /// Runs one back decision, exactly as a hardware press would.
  ///
  /// Use it for AppBar back buttons so they behave identically to
  /// the system button, and in tests. Returns what was decided;
  /// [BackDecision.notHandled] means nothing consumed the press
  /// (not initialized, or no navigator context yet).
  static Future<BackDecision> handleBack() => _decide();

  /// Disposes the handler and restores the platform default back
  /// behaviour. Call from the root widget's `dispose`.
  static void dispose() {
    final wasDebug = _config?.debugMode == true;
    _backPressTimer?.cancel();
    _backPressTimer = null;
    _config = null;
    _lastBackPressTime = null;
    _handling = false;
    _exitDialogShowing = false;
    _platform.setMethodCallHandler(null);
    unawaited(_setNativeEnabled(false));
    if (wasDebug) debugPrint('GoRouterBackHandler disposed');
  }

  /// Current configuration, for testing.
  @visibleForTesting
  static BackHandlerConfig? get config => _config;

  static void _log(String message) {
    if (_config?.debugMode == true) {
      debugPrint('GoRouterBackHandler: $message');
    }
  }

  static Future<void> _setNativeEnabled(bool enabled) async {
    try {
      await _platform.invokeMethod<void>('setEnabled', enabled);
    } on MissingPluginException {
      // Non-Android platform or manual integration: nothing to arm.
    } on PlatformException catch (error) {
      _log('setEnabled($enabled) failed: $error');
    }
  }

  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method != 'onBackPressed') return null;
    if (_config == null) {
      // Not configured: reply notImplemented so the native side
      // falls back to the default instead of swallowing the press.
      throw MissingPluginException('GoRouterBackHandler is not '
          'initialized');
    }
    final decision = await _decide();
    // True = consumed. False tells native to run its fallback, so
    // a press is never silently swallowed.
    return decision != BackDecision.notHandled;
  }

  static Future<BackDecision> _decide() async {
    final config = _config;
    if (config == null) return BackDecision.notHandled;
    if (_handling) {
      _log('re-entrant press ignored');
      return _emit(BackDecision.ignored);
    }
    final context = config.navigatorKey.currentContext;
    if (context == null) {
      _log('navigator context is null; not handled');
      return _emit(BackDecision.notHandled);
    }
    _handling = true;
    try {
      final decision = await _decideInner(config, context);
      return _emit(decision);
    } catch (error, stackTrace) {
      // Never swallow: report, then let the native side fall back.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'go_router_back_handler',
          context: ErrorDescription('while handling a back press'),
        ),
      );
      return _emit(BackDecision.notHandled);
    } finally {
      _handling = false;
    }
  }

  static BackDecision _emit(BackDecision decision) {
    _log('decision: ${decision.name}');
    if (!_decisions.isClosed) _decisions.add(decision);
    return decision;
  }

  static Future<BackDecision> _decideInner(
    BackHandlerConfig config,
    BuildContext context,
  ) async {
    final navigator = config.navigatorKey.currentState;
    final router = GoRouter.of(context);
    final location = router.routerDelegate.currentConfiguration.uri.toString();
    final path = _cleanPath(location);
    _log('back pressed at $path');

    // 1. Modal / sheet / drawer / popup first, even on a root
    // route. Drawers and persistent bottom sheets are not popup
    // routes: they are local-history entries on the page route
    // (ModalRoute.willHandlePopInternally), so check both.
    // maybePop() (not pop()) so a PopScope(canPop: false) on a
    // dialog is respected instead of being forced closed.
    if (navigator != null) {
      final top = _topRoute(navigator);
      final handlesInternally =
          top is ModalRoute<dynamic> && top.willHandlePopInternally;
      if (top is PopupRoute<dynamic> || handlesInternally) {
        await navigator.maybePop();
        // A popup that is still on top after maybePop vetoed the
        // close (PopScope); a drawer/sheet keeps its page route
        // on top but did close, which is a modal close.
        if (!handlesInternally && identical(_topRoute(navigator), top)) {
          return BackDecision.guardVetoed;
        }
        return BackDecision.modalClosed;
      }
    }

    // 2. Per-screen guard (unsaved changes, wizard steps, ...).
    for (final guard in BackGuardRegistry.activeGuards) {
      bool consumed;
      try {
        consumed = await guard.handle();
      } catch (error, stackTrace) {
        // A throwing guard must not exit the app and lose data:
        // report it and veto this press.
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'go_router_back_handler',
            context: ErrorDescription('in a BackGuard onBack'),
          ),
        );
        return BackDecision.guardVetoed;
      }
      if (consumed) return BackDecision.guardVetoed;
    }

    // 3. A real stack beats the hierarchy: popping preserves
    // history, query params, extra, and shell branch stacks.
    if (router.canPop()) {
      router.pop();
      return BackDecision.popped;
    }

    // 4. Configured parent (exact, pattern, named, module home,
    // then the segment heuristic).
    final parent = _parentRoute(config, router, path);
    if (parent != null && _cleanPath(parent) != path) {
      router.go(parent);
      return BackDecision.navigatedToParent;
    }

    // 5. Root policy, or fallback for unknown non-root routes.
    if (!context.mounted) return BackDecision.notHandled;
    if (_isRootRoute(config, path)) {
      return _applyExitPolicy(config, context);
    }
    if (_cleanPath(config.defaultFallbackRoute) != path) {
      router.go(config.defaultFallbackRoute);
      return BackDecision.navigatedToFallback;
    }
    return _applyExitPolicy(config, context);
  }

  static Route<dynamic>? _topRoute(NavigatorState navigator) {
    Route<dynamic>? top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    return top;
  }

  static Future<BackDecision> _applyExitPolicy(
    BackHandlerConfig config,
    BuildContext context,
  ) async {
    switch (config.exitPolicy) {
      case ExitPolicy.ignore:
        return BackDecision.ignored;
      case ExitPolicy.exitImmediately:
        await SystemNavigator.pop();
        return BackDecision.exited;
      case ExitPolicy.custom:
        final onRootBack = config.onRootBack;
        if (onRootBack == null) return BackDecision.notHandled;
        await onRootBack(context);
        return BackDecision.ignored;
      case ExitPolicy.confirm:
        return _confirmExit(config, context);
      case ExitPolicy.doubleBack:
      case ExitPolicy.doubleBackThenConfirm:
        final now = DateTime.now();
        final last = _lastBackPressTime;
        if (last == null || now.difference(last) > config.doubleTapDuration) {
          _lastBackPressTime = now;
          _backPressTimer?.cancel();
          _backPressTimer = Timer(config.doubleTapDuration, () {
            _lastBackPressTime = null;
          });
          _showToast(config, context, config.exitMessage);
          return BackDecision.exitPrompted;
        }
        _lastBackPressTime = null;
        _backPressTimer?.cancel();
        if (config.exitPolicy == ExitPolicy.doubleBack) {
          await SystemNavigator.pop();
          return BackDecision.exited;
        }
        return _confirmExit(config, context);
    }
  }

  static Future<BackDecision> _confirmExit(
    BackHandlerConfig config,
    BuildContext context,
  ) async {
    if (_exitDialogShowing) return BackDecision.ignored;
    if (!context.mounted) return BackDecision.notHandled;
    _exitDialogShowing = true;
    // Release the decision lock while the dialog is up so a back
    // press closes the dialog (modal step) instead of stacking.
    _handling = false;
    try {
      FocusScope.of(context).unfocus();
      // Start the dialog synchronously, then await it, so the
      // context is never used across an async gap.
      final dialogFuture = config.customExitDialog != null
          ? config.customExitDialog!(context)
          : showDialog<bool>(
              context: context,
              barrierColor: Colors.black.withValues(alpha: 0.5),
              builder: (dialogContext) => DefaultExitDialog(
                title: config.exitDialogTitle,
                message: config.exitDialogMessage,
                cancelLabel: config.exitDialogCancelLabel,
                exitLabel: config.exitDialogExitLabel,
              ),
            );
      final shouldExit = await dialogFuture;
      if (shouldExit == true) {
        await SystemNavigator.pop();
        return BackDecision.exited;
      }
      return BackDecision.exitDialogShown;
    } finally {
      _exitDialogShowing = false;
    }
  }

  static void _showToast(
    BackHandlerConfig config,
    BuildContext context,
    String message,
  ) {
    if (config.customToast != null) {
      config.customToast!(context, message);
      return;
    }
    try {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    message,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF4CAF50).withValues(
              alpha: 0.9,
            ),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.only(
              bottom: 120,
              left: 32,
              right: 32,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            duration: const Duration(seconds: 2),
            elevation: 0,
          ),
        );
    } catch (error) {
      _log('could not show toast: $error');
    }
  }

  static String _cleanPath(String location) =>
      location.split('?').first.split('#').first;

  static bool _isRootRoute(BackHandlerConfig config, String path) =>
      config.rootRoutes.any(
        (route) => _matchPattern(route, path) != null,
      );

  static String? _parentRoute(
    BackHandlerConfig config,
    GoRouter router,
    String path,
  ) {
    final fromHierarchy = _lookup(config.routeHierarchy, path);
    if (fromHierarchy != null) return fromHierarchy;

    final routeName =
        router.routerDelegate.currentConfiguration.last.route.name;
    if (routeName != null) {
      final named = config.namedRouteHierarchy[routeName];
      if (named != null) return named;
    }

    final fromModule = _lookup(config.moduleHomes, path);
    if (fromModule != null) return fromModule;

    // Segment heuristic: /user/123 -> /user when /user is known.
    final segments =
        path.split('/').where((segment) => segment.isNotEmpty).toList();
    if (segments.length > 1) {
      final potentialParent =
          '/${segments.sublist(0, segments.length - 1).join('/')}';
      if (_isKnownRoute(config, potentialParent)) {
        return potentialParent;
      }
      final moduleHome = '/${segments.first}';
      if (config.moduleHomes.containsKey(moduleHome)) {
        return moduleHome;
      }
    }
    return null;
  }

  static bool _isKnownRoute(BackHandlerConfig config, String path) =>
      _lookup(config.routeHierarchy, path) != null ||
      _lookup(config.moduleHomes, path) != null ||
      _isRootRoute(config, path) ||
      config.routeHierarchy.values.any(
        (parent) => _matchPattern(parent, path) != null,
      );

  /// Exact keys win; otherwise the first matching pattern, with
  /// captured `:param` values substituted into the parent.
  static String? _lookup(Map<String, String> map, String path) {
    final exact = map[path] ?? map['$path/'];
    if (exact != null) return exact;
    for (final entry in map.entries) {
      final captures = _matchPattern(entry.key, path);
      if (captures != null) {
        var parent = entry.value;
        captures.forEach((name, value) {
          parent = parent.replaceAll(':$name', value);
        });
        return parent;
      }
    }
    return null;
  }

  /// Matches [pattern] against [path] segment by segment.
  ///
  /// `:name` captures one segment, a trailing `*` matches the
  /// rest. Returns the captures, or null when there is no match.
  static Map<String, String>? _matchPattern(
    String pattern,
    String path,
  ) {
    final patternSegments =
        pattern.split('/').where((segment) => segment.isNotEmpty).toList();
    final pathSegments =
        path.split('/').where((segment) => segment.isNotEmpty).toList();
    final captures = <String, String>{};
    for (var i = 0; i < patternSegments.length; i++) {
      final expected = patternSegments[i];
      if (expected == '*') return captures;
      if (i >= pathSegments.length) return null;
      final actual = pathSegments[i];
      if (expected.startsWith(':')) {
        captures[expected.substring(1)] = actual;
      } else if (expected != actual) {
        return null;
      }
    }
    return patternSegments.length == pathSegments.length ? captures : null;
  }
}
