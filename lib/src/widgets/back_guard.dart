import 'dart:async';

// Kept on package:flutter/material.dart (deprecated since Flutter
// 3.47 in favour of package:material_ui) so the package still
// supports Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../web/before_unload.dart';

/// One registered guard, kept in registration order.
class BackGuardRegistration {
  /// Creates a registration. Internal to the package.
  BackGuardRegistration(this.state);

  /// The guard's state, used to check currency and invoke it.
  final BackGuardState state;
}

/// Registry consulted by `GoRouterBackHandler` before popping.
///
/// Internal: apps use the [BackGuard] widget, not this class.
class BackGuardRegistry {
  BackGuardRegistry._();

  static final List<BackGuardRegistration> _guards = [];

  /// Registers [state]; returns the registration to remove later.
  static BackGuardRegistration register(BackGuardState state) {
    final registration = BackGuardRegistration(state);
    _guards.add(registration);
    return registration;
  }

  /// Removes a previous [register] result.
  static void unregister(BackGuardRegistration registration) {
    _guards.remove(registration);
  }

  /// Guards that are enabled and on the current route, newest first.
  static List<BackGuardState> get activeGuards => _guards.reversed
      .map((registration) => registration.state)
      .where((state) => state.isActive)
      .toList();

  /// Active guards holding unsaved state (`canPop: false`),
  /// newest first. Consulted by the desktop window-close guard
  /// in `DesktopBackScope`, mirroring the web `beforeunload`
  /// arming condition.
  static List<BackGuardState> get dirtyGuards =>
      activeGuards.where((state) => state.isDirty).toList();
}

/// Vetoes or intercepts back presses for one screen.
///
/// Wrap the screen (or the part of it that owns unsaved state):
///
/// ```dart
/// BackGuard(
///   canPop: !formIsDirty,
///   onBack: () async {
///     final discard = await showDiscardDialog(context);
///     if (discard) GoRouter.of(context).pop();
///     return true; // handled here, stop default handling
///   },
///   child: Form(...),
/// )
/// ```
///
/// Decision order in the handler is: modal/sheet first, then the
/// newest active [BackGuard], then router pop, then shell branch
/// policy, then parent route, then the root exit policy. A guard
/// on a route that is not current (covered by another route, or
/// in an offstage shell branch) is ignored.
///
/// On iOS this is also the edge-swipe story: wrap the screen in a
/// [BackGuard] (or a `PopScope`) and the swipe is vetoed while
/// [canPop] is false; for `go()`-navigated routes with no stack,
/// wire the AppBar back button to
/// `GoRouterBackHandler.handleBack()`.
///
/// On web, while [canPop] is false (the form is dirty) the guard
/// also arms the browser `beforeunload` confirmation, so closing
/// or reloading the tab warns first. See [webBeforeUnload].
///
/// On desktop, while [canPop] is false the guard also protects
/// window close when the app is wrapped in `DesktopBackScope`:
/// closing the window runs [onBack] (return true to cancel the
/// close, false to let it proceed — for example after the user
/// confirms discarding changes), and a dirty guard without
/// [onBack] cancels the close outright.
class BackGuard extends StatefulWidget {
  /// Creates a guard around [child].
  const BackGuard({
    super.key,
    required this.child,
    this.canPop = true,
    this.onBack,
    this.enabled = true,
    this.webBeforeUnload = true,
  });

  /// The guarded subtree.
  final Widget child;

  /// When false and [onBack] is null, back presses are vetoed
  /// silently (like `PopScope(canPop: false)`).
  final bool canPop;

  /// Called when back is pressed and this guard is active.
  ///
  /// Return true if the press was handled or vetoed here (default
  /// handling stops), false to let the handler continue with its
  /// normal decision (pop, parent, exit policy). When [canPop] is
  /// false this is still called, so it can ask the user first.
  final FutureOr<bool> Function()? onBack;

  /// Disabled guards are ignored entirely.
  final bool enabled;

  /// On web, warn before the tab is closed or reloaded while
  /// this guard is dirty ([canPop] is false).
  ///
  /// Defaults to true, so a dirty form is protected with no extra
  /// wiring; the browser shows its own confirmation text (custom
  /// messages are ignored by modern browsers, and the prompt only
  /// appears after the user has interacted with the page). The
  /// listener is detached as soon as the guard is clean, disabled,
  /// in an offstage shell branch, or disposed — it never leaks.
  /// Set to false to opt out. No-op on non-web platforms.
  final bool webBeforeUnload;

  @override
  State<BackGuard> createState() => BackGuardState();
}

/// State for [BackGuard]. Public only so the registry can type it.
class BackGuardState extends State<BackGuard> {
  late final BackGuardRegistration _registration;
  Object? _beforeUnloadHandle;
  bool _beforeUnloadArmed = false;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    _registration = BackGuardRegistry.register(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Offstage shell branches run with TickerMode disabled; a
    // guard there must neither veto back nor hold the browser
    // beforeunload prompt for a tab the user is not looking at.
    // TickerMode.of is deprecated on newer Flutter in favour of
    // valuesOf, which older supported versions do not have.
    // ignore: deprecated_member_use
    _tickerEnabled = TickerMode.of(context);
    _syncBeforeUnload();
  }

  @override
  void didUpdateWidget(BackGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncBeforeUnload();
  }

  @override
  void dispose() {
    _disarmBeforeUnload();
    BackGuardRegistry.unregister(_registration);
    super.dispose();
  }

  void _syncBeforeUnload() {
    final wanted = mounted &&
        widget.enabled &&
        widget.webBeforeUnload &&
        !widget.canPop &&
        _tickerEnabled;
    if (wanted && !_beforeUnloadArmed) {
      _beforeUnloadHandle = addBeforeUnloadListener();
      _beforeUnloadArmed = true;
    } else if (!wanted && _beforeUnloadArmed) {
      _disarmBeforeUnload();
    }
  }

  void _disarmBeforeUnload() {
    if (!_beforeUnloadArmed) return;
    removeBeforeUnloadListener(_beforeUnloadHandle);
    _beforeUnloadHandle = null;
    _beforeUnloadArmed = false;
  }

  /// Whether the web `beforeunload` guard is currently armed.
  /// Exposed for tests; on non-web platforms the listener itself
  /// is a no-op but the arming state still tracks dirtiness.
  @visibleForTesting
  bool get debugWebBeforeUnloadArmed => _beforeUnloadArmed;

  /// Whether this guard holds unsaved state (`canPop: false`).
  bool get isDirty => !widget.canPop;

  /// Whether this guard should be consulted right now.
  bool get isActive {
    if (!mounted || !widget.enabled || !_tickerEnabled) return false;
    if (widget.canPop && widget.onBack == null) return false;
    final route = ModalRoute.of(context);
    return route == null || route.isCurrent;
  }

  /// Runs the guard. Returns true when the press is consumed.
  Future<bool> handle() async {
    final onBack = widget.onBack;
    if (onBack == null) return !widget.canPop;
    return onBack();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
