import 'dart:async';
import 'dart:ui' show AppExitResponse;

// Kept on package:flutter/material.dart (deprecated since Flutter
// 3.47 in favour of package:material_ui) so the package still
// supports Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'models/back_decision.dart';
import 'models/back_event.dart';
import 'models/back_handler_config.dart';
import 'models/shell_back_policy.dart';
import 'widgets/back_guard.dart';
import 'widgets/default_exit_dialog.dart';
import 'widgets/shell_back_scope.dart';

/// Handles back presses for a GoRouter app, including on root
/// routes where `PopScope` never fires.
///
/// Android presses are intercepted natively (below). On iOS and
/// web there is no system back button to intercept: wire AppBar
/// back buttons to [handleBack] so `go()`-navigated routes get
/// the same decision (parent route, guard, shell branch), use
/// `BackGuard`/`PopScope` for the iOS edge swipe on pushed
/// routes, and rely on `BackGuard.webBeforeUnload` for the
/// browser tab-close warning. The handler never exits the app
/// on iOS or web.
///
/// On desktop (macOS, Windows, Linux) wrap the app in
/// `DesktopBackScope`: Alt+Left (Windows/Linux), Cmd+[ (macOS),
/// and the mouse back button run the same decision, and closing
/// the window is guarded while a `BackGuard` is dirty. Esc
/// keeps closing dialogs through Flutter itself and is never
/// treated as back.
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
/// 3. Pop when the router has a real stack (the active shell
///    branch's stack included), respecting
///    `PopScope(canPop: false)`.
/// 4. At a shell branch root, apply the `ShellBackPolicy`.
/// 5. Navigate to the configured parent route.
/// 6. Apply the root exit policy.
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
  /// [shellBackPolicy] decides what back does at the root of a
  /// `StatefulShellRoute` branch; wrap the shell in a
  /// `ShellBackScope` so branches switch through `goBranch` with
  /// their stacks preserved. The default,
  /// `ShellBackPolicy.none()`, keeps pre-1.2 behaviour.
  ///
  /// With [nativeInterception] (the default) the plugin intercepts
  /// presses itself; delete any manual `onBackPressed` override
  /// left over from pre-1.1 integration, or run
  /// `dart run go_router_back_handler:install` to remove it.
  ///
  /// [onBackEvent] observes every decided press (source,
  /// location, decision) for analytics or a debug overlay.
  /// [desktopShortcuts], [mouseBackButton], and
  /// [windowCloseGuard] configure `DesktopBackScope` on
  /// macOS/Windows/Linux; all default to true, and the scope
  /// widget is the opt-in.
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
    ShellBackPolicy shellBackPolicy = const ShellBackPolicy.none(),
    void Function(BackEventInfo event)? onBackEvent,
    bool desktopShortcuts = true,
    bool mouseBackButton = true,
    bool windowCloseGuard = true,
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
      shellBackPolicy: shellBackPolicy,
      onBackEvent: onBackEvent,
      desktopShortcuts: desktopShortcuts,
      mouseBackButton: mouseBackButton,
      windowCloseGuard: windowCloseGuard,
    );
    _platform.setMethodCallHandler(_handleMethodCall);
    unawaited(_setNativeEnabled(nativeInterception));
    _log('initialized (rootRoutes: $rootRoutes, '
        'hierarchy: ${routeHierarchy.length} routes, '
        'nativeInterception: $nativeInterception, '
        'shellBackPolicy: $shellBackPolicy)');
  }

  /// Runs one back decision, exactly as a hardware press would.
  ///
  /// Use it for AppBar back buttons so they behave identically to
  /// the system button, and in tests. Returns what was decided;
  /// [BackDecision.notHandled] means nothing consumed the press
  /// (not initialized, or no navigator context yet).
  ///
  /// [source] labels the press in the `onBackEvent` observer;
  /// custom inputs (a gamepad button, a voice command) can pass
  /// their own, and `DesktopBackScope` passes
  /// [BackEventSource.desktopShortcut] /
  /// [BackEventSource.mouseBackButton] for its inputs.
  static Future<BackDecision> handleBack({
    BackEventSource source = BackEventSource.handleBack,
  }) =>
      _decide(source);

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
    // Drop the registered shell and its tab-visit history too:
    // a later initialize() must not switch branches through a
    // shell registered before dispose, or walk stale history.
    // A still-mounted ShellBackScope re-registers on its next
    // rebuild.
    ShellRegistry.reset();
    _platform.setMethodCallHandler(null);
    unawaited(_setNativeEnabled(false));
    if (wasDebug) debugPrint('GoRouterBackHandler disposed');
  }

  /// Current configuration, or null before [initialize] /
  /// after [dispose]. `DesktopBackScope` reads its defaults
  /// from here; apps can use it to inspect the active setup.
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
    final decision = await _decide(BackEventSource.systemBack);
    // True = consumed. False tells native to run its fallback, so
    // a press is never silently swallowed.
    return decision != BackDecision.notHandled;
  }

  static Future<BackDecision> _decide(BackEventSource source) async {
    final config = _config;
    if (config == null) return BackDecision.notHandled;
    // Location at press time, before any navigation, for the
    // onBackEvent observer.
    final location = _currentLocation(config);
    if (_handling) {
      _log('re-entrant press ignored');
      return _emit(BackDecision.ignored, source: source, location: location);
    }
    final context = config.navigatorKey.currentContext;
    if (context == null) {
      _log('navigator context is null; not handled');
      return _emit(
        BackDecision.notHandled,
        source: source,
        location: location,
      );
    }
    _handling = true;
    try {
      final decision = await _decideInner(config, context);
      return _emit(decision, source: source, location: location);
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
      return _emit(
        BackDecision.notHandled,
        source: source,
        location: location,
      );
    } finally {
      _handling = false;
    }
  }

  /// The router URI right now, or null when no navigator/router
  /// is available yet. Never throws: observability must not
  /// break the decision it observes.
  static String? _currentLocation(BackHandlerConfig config) {
    try {
      final context = config.navigatorKey.currentContext;
      if (context == null) return null;
      return GoRouter.of(context)
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();
    } catch (_) {
      return null;
    }
  }

  static BackDecision _emit(
    BackDecision decision, {
    required BackEventSource source,
    required String? location,
  }) {
    _log('decision: ${decision.name}');
    if (!_decisions.isClosed) _decisions.add(decision);
    final observer = _config?.onBackEvent;
    if (observer != null) {
      try {
        observer(
          BackEventInfo(
            source: source,
            location: location,
            decision: decision,
          ),
        );
      } catch (error, stackTrace) {
        // A throwing observer (analytics, overlay) must not
        // change or swallow the decision it observed.
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'go_router_back_handler',
            context: ErrorDescription('in the onBackEvent observer'),
          ),
        );
      }
    }
    return decision;
  }

  /// Decides a desktop window-close request. Internal: called
  /// by `DesktopBackScope` from `didRequestAppExit`.
  ///
  /// While any active `BackGuard` is dirty (`canPop: false`),
  /// the newest dirty guard decides, exactly as for a back
  /// press: its `onBack` returning true (or a dirty guard with
  /// no `onBack`) cancels the close; `onBack` returning false
  /// — the user confirmed discarding — lets the window close.
  /// With no dirty guard the close proceeds untouched and no
  /// back event is emitted.
  static Future<AppExitResponse> handleWindowCloseRequest() async {
    final config = _config;
    if (config == null) return AppExitResponse.exit;
    if (_handling || _exitDialogShowing) {
      // A decision (or the exit dialog) is already on screen;
      // do not close the window out from under it.
      return AppExitResponse.cancel;
    }
    final dirtyGuards = BackGuardRegistry.dirtyGuards;
    if (dirtyGuards.isEmpty) return AppExitResponse.exit;
    final location = _currentLocation(config);
    _handling = true;
    try {
      for (final guard in dirtyGuards) {
        bool consumed;
        try {
          consumed = await guard.handle();
        } catch (error, stackTrace) {
          // Same rule as a back press: a throwing guard vetoes
          // and is reported; it never loses the user's data.
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'go_router_back_handler',
              context: ErrorDescription(
                'in a BackGuard onBack during window close',
              ),
            ),
          );
          consumed = true;
        }
        if (consumed) {
          _emit(
            BackDecision.guardVetoed,
            source: BackEventSource.windowClose,
            location: location,
          );
          return AppExitResponse.cancel;
        }
      }
      _emit(
        BackDecision.exited,
        source: BackEventSource.windowClose,
        location: location,
      );
      return AppExitResponse.exit;
    } finally {
      _handling = false;
    }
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

    // The exposed shell (if any) and its active branch navigator.
    // A shell covered by a route pushed on the root navigator is
    // not exposed: its branch modal/stack must not be touched.
    final shell = _exposedShell(router);
    final branchNavigator = shell?.branchNavigator;

    // 1. Modal / sheet / drawer / popup first, even on a root
    // route. Root navigator first (a dialog above the shell, the
    // shell scaffold's own drawer), then the active branch
    // navigator (dialogs/drawers shown from inside the branch).
    // Offstage branches are never consulted.
    for (final candidate in [navigator, branchNavigator]) {
      if (candidate == null) continue;
      final modal = await _closeModalIfOpen(candidate);
      if (modal != null) return modal;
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

    // 3. A real stack beats the hierarchy and the shell policy:
    // popping preserves history, query params, extra, and shell
    // branch stacks. With a shell policy active and the shell
    // exposed, only the branch stack pops here — at the branch
    // root the policy decides, even if a route sits below the
    // shell on the root navigator. Otherwise mirror
    // GoRouter.pop(): the deepest navigator that can pop wins.
    final policy = config.shellBackPolicy;
    final NavigatorState? popNavigator;
    if (policy.isEnabled && shell != null) {
      popNavigator =
          (branchNavigator?.canPop() ?? false) ? branchNavigator : null;
    } else {
      popNavigator = [branchNavigator, navigator]
          .whereType<NavigatorState>()
          .where((candidate) => candidate.canPop())
          .firstOrNull;
    }
    if (popNavigator != null) {
      return _popRespectingPopScope(popNavigator);
    }

    if (!context.mounted) return BackDecision.notHandled;

    // 4. Shell branch root: switch branch, or fall through to
    // the exit policy when the policy has nowhere to switch
    // (home root under backToHomeBranch; visit history
    // exhausted under history).
    if (policy.isEnabled && shell != null && shell.isStateful) {
      final shellDecision =
          await _applyShellPolicy(config, context, router, shell);
      if (shellDecision != null) return shellDecision;
    }

    // 5. Configured parent (exact, pattern, named, module home,
    // then the segment heuristic).
    final parent = _parentRoute(config, router, path);
    if (parent != null && _cleanPath(parent) != path) {
      router.go(parent);
      return BackDecision.navigatedToParent;
    }

    // 6. Root policy, or fallback for unknown non-root routes.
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

  /// Closes an open modal on [navigator], or returns null when
  /// the top route is a plain page with nothing to close.
  ///
  /// Popup routes close through `maybePop()` so a
  /// `PopScope(canPop: false)` dialog is respected
  /// (`guardVetoed`, never forced). Drawers and persistent
  /// bottom sheets are local-history entries on the page route:
  /// `maybePop()` consults the page's `PopScope` before that
  /// local history, so a guarded page would keep its drawer open
  /// while reporting a close. `pop()` on a route that
  /// `willHandlePopInternally` consumes exactly one
  /// local-history entry and does not pop the page, so the
  /// overlay closes and the guard stays armed for the next press.
  static Future<BackDecision?> _closeModalIfOpen(
    NavigatorState navigator,
  ) async {
    final top = _topRoute(navigator);
    if (top == null) return null;
    if (top is PopupRoute<dynamic>) {
      await navigator.maybePop();
      // Still on top after maybePop: the close was vetoed.
      return identical(_topRoute(navigator), top)
          ? BackDecision.guardVetoed
          : BackDecision.modalClosed;
    }
    if (top is ModalRoute<dynamic> && top.willHandlePopInternally) {
      navigator.pop();
      // The page route stays on top; one local-history entry
      // (drawer/sheet/panel) was consumed. If the top route
      // changed anyway, something did close — either way this
      // press closed a modal, and only then is modalClosed true.
      return BackDecision.modalClosed;
    }
    return null;
  }

  /// Pops [navigator]'s top route through `maybePop()` so a
  /// pushed route wrapped in `PopScope(canPop: false)` vetoes
  /// the press (`guardVetoed`) instead of being force-popped the
  /// way `GoRouter.pop()` would. The veto is detected by the top
  /// route surviving the attempt, so it is never reported as a
  /// pop that did not happen.
  static Future<BackDecision> _popRespectingPopScope(
    NavigatorState navigator,
  ) async {
    final top = _topRoute(navigator);
    await navigator.maybePop();
    return identical(_topRoute(navigator), top)
        ? BackDecision.guardVetoed
        : BackDecision.popped;
  }

  /// The shell on the current last-match path, or null when the
  /// current location is not inside an exposed shell (no shell,
  /// or a route pushed above it on the root navigator).
  static _ShellInfo? _exposedShell(GoRouter router) {
    var level = router.routerDelegate.currentConfiguration.matches;
    ShellRouteMatch? shellMatch;
    while (level.isNotEmpty) {
      final last = level.last;
      if (last is! ShellRouteMatch) break;
      shellMatch = last;
      level = last.matches;
    }
    if (shellMatch == null) return null;
    final route = shellMatch.route;
    if (route is StatefulShellRoute) {
      final branchIndex = route.branches.indexWhere(
        (branch) => branch.navigatorKey == shellMatch!.navigatorKey,
      );
      return _ShellInfo(
        branchNavigator: shellMatch.navigatorKey.currentState,
        statefulRoute: route,
        branchIndex: branchIndex,
      );
    }
    // Plain ShellRoute: no branches to switch, but its nested
    // navigator still owns modals and the pop stack.
    return _ShellInfo(
      branchNavigator: shellMatch.navigatorKey.currentState,
    );
  }

  /// Applies the shell policy at a branch root. Returns null to
  /// fall through to the hierarchy when the policy cannot act
  /// (unknown branch, invalid home index, no switch target).
  static Future<BackDecision?> _applyShellPolicy(
    BackHandlerConfig config,
    BuildContext context,
    GoRouter router,
    _ShellInfo shell,
  ) async {
    final policy = config.shellBackPolicy;
    final route = shell.statefulRoute!;
    final current = shell.branchIndex;
    if (current < 0 || current >= route.branches.length) return null;
    final home = policy.homeBranchIndex;
    if (home < 0 || home >= route.branches.length) {
      _log('shellBackPolicy homeBranchIndex $home is out of range '
          'for ${route.branches.length} branches; ignoring policy');
      return null;
    }

    final registered = ShellRegistry.shell;
    final hasRegisteredShell =
        registered != null && identical(registered.route, route);
    final target = switch (policy.kind) {
      ShellBackPolicyKind.history => hasRegisteredShell
          ? (ShellRegistry.previousBranch(current) ?? home)
          : home,
      ShellBackPolicyKind.backToHomeBranch => home,
      ShellBackPolicyKind.none => current,
    };

    if (target == current) {
      // Nowhere to switch to: the home branch root under
      // backToHomeBranch, or visit history exhausted under
      // history (which walks reverse visit order first, even
      // from the home branch). The exit policy decides, ahead
      // of hierarchy/fallback.
      if (!context.mounted) return BackDecision.notHandled;
      return _applyExitPolicy(config, context);
    }
    if (target < 0 || target >= route.branches.length) return null;

    ShellRegistry.prepareBackSwitch(target);
    if (hasRegisteredShell) {
      // goBranch restores the target branch's preserved stack.
      registered.goBranch(target);
    } else {
      // No ShellBackScope: switch by location. This lands on the
      // branch's initial location instead of restoring its stack;
      // documented, and still better than exiting from a tab.
      final branch = route.branches[target];
      final defaultRoute = branch.defaultRoute;
      final location = branch.initialLocation ??
          (defaultRoute == null
              ? null
              : router.configuration.locationForRoute(defaultRoute));
      if (location == null) return null;
      router.go(location);
    }
    _log('switched shell branch $current -> $target');
    return BackDecision.switchedShellBranch;
  }

  /// Whether this platform lets the app exit itself. iOS and web
  /// never do: `SystemNavigator.pop` is not called there.
  static bool get _canExitApp =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.iOS;

  static Future<BackDecision> _applyExitPolicy(
    BackHandlerConfig config,
    BuildContext context,
  ) async {
    switch (config.exitPolicy) {
      case ExitPolicy.ignore:
        return BackDecision.ignored;
      case ExitPolicy.custom:
        final onRootBack = config.onRootBack;
        if (onRootBack == null) return BackDecision.notHandled;
        await onRootBack(context);
        return BackDecision.ignored;
      case ExitPolicy.exitImmediately:
      case ExitPolicy.confirm:
      case ExitPolicy.doubleBack:
      case ExitPolicy.doubleBackThenConfirm:
        // iOS and web cannot exit the app; never prompt for an
        // exit that cannot happen, and never call
        // SystemNavigator.pop there.
        if (!_canExitApp) return BackDecision.ignored;
        return _applyExitablePolicy(config, context);
    }
  }

  static Future<BackDecision> _applyExitablePolicy(
    BackHandlerConfig config,
    BuildContext context,
  ) async {
    switch (config.exitPolicy) {
      case ExitPolicy.ignore:
      case ExitPolicy.custom:
        return BackDecision.ignored;
      case ExitPolicy.exitImmediately:
        await SystemNavigator.pop();
        return BackDecision.exited;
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

/// The exposed shell's active branch, resolved from the current
/// route match. Internal to the handler.
class _ShellInfo {
  const _ShellInfo({
    required this.branchNavigator,
    this.statefulRoute,
    this.branchIndex = -1,
  });

  /// Navigator of the active branch (or of a plain ShellRoute).
  final NavigatorState? branchNavigator;

  /// The StatefulShellRoute, when this is one.
  final StatefulShellRoute? statefulRoute;

  /// Active branch index, or -1 for a plain ShellRoute.
  final int branchIndex;

  bool get isStateful => statefulRoute != null;
}
