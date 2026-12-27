import 'dart:async';

// Kept on package:flutter/material.dart (deprecated since Flutter
// 3.47 in favour of package:material_ui) so the package still
// supports Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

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
/// newest active [BackGuard], then router pop, then parent route,
/// then the root exit policy. A guard on a route that is not
/// current (covered by another route) is ignored.
class BackGuard extends StatefulWidget {
  /// Creates a guard around [child].
  const BackGuard({
    super.key,
    required this.child,
    this.canPop = true,
    this.onBack,
    this.enabled = true,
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

  @override
  State<BackGuard> createState() => BackGuardState();
}

/// State for [BackGuard]. Public only so the registry can type it.
class BackGuardState extends State<BackGuard> {
  late final BackGuardRegistration _registration;

  @override
  void initState() {
    super.initState();
    _registration = BackGuardRegistry.register(this);
  }

  @override
  void dispose() {
    BackGuardRegistry.unregister(_registration);
    super.dispose();
  }

  /// Whether this guard should be consulted right now.
  bool get isActive {
    if (!mounted || !widget.enabled) return false;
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
