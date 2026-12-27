import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Registers a `StatefulNavigationShell` with
/// `GoRouterBackHandler` so its `ShellBackPolicy` can switch
/// branches through `goBranch` (preserving each branch's stack)
/// and track tab-visit history for `ShellBackPolicy.history`.
///
/// Wrap the shell scaffold in the `StatefulShellRoute` builder:
///
/// ```dart
/// StatefulShellRoute.indexedStack(
///   branches: [/* ... */],
///   builder: (context, state, navigationShell) => ShellBackScope(
///     navigationShell: navigationShell,
///     child: Scaffold(
///       body: navigationShell,
///       bottomNavigationBar: NavigationBar(
///         selectedIndex: navigationShell.currentIndex,
///         onDestinationSelected: navigationShell.goBranch,
///         destinations: [/* ... */],
///       ),
///     ),
///   ),
/// )
/// ```
///
/// One scope per app is the supported shape (the most recently
/// built scope wins). Offstage branches are never consulted:
/// guards and modals are read from the active branch navigator
/// only.
class ShellBackScope extends StatefulWidget {
  /// Creates a scope registering [navigationShell].
  const ShellBackScope({
    super.key,
    required this.navigationShell,
    required this.child,
  });

  /// The shell handed to the `StatefulShellRoute` builder.
  final StatefulNavigationShell navigationShell;

  /// The shell UI (usually a `Scaffold` around the shell).
  final Widget child;

  @override
  State<ShellBackScope> createState() => _ShellBackScopeState();
}

class _ShellBackScopeState extends State<ShellBackScope> {
  @override
  void initState() {
    super.initState();
    ShellRegistry.register(this, widget.navigationShell);
  }

  @override
  void didUpdateWidget(ShellBackScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    ShellRegistry.register(this, widget.navigationShell);
  }

  @override
  void dispose() {
    ShellRegistry.unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The currently registered shell plus its tab-visit history.
///
/// Internal: apps use [ShellBackScope], not this class.
class ShellRegistry {
  ShellRegistry._();

  static Object? _owner;
  static StatefulNavigationShell? _shell;
  static final List<int> _visitHistory = [];
  static int? _suppressNextVisitFor;

  /// The latest shell handed to a [ShellBackScope], if any.
  static StatefulNavigationShell? get shell => _shell;

  /// Branch indices in visit order, oldest first, no consecutive
  /// duplicates. The last entry is the current branch when the
  /// history is in sync.
  static List<int> get visitHistory => List.unmodifiable(_visitHistory);

  /// Records [shell] as current and notes the branch visit.
  static void register(Object owner, StatefulNavigationShell shell) {
    _owner = owner;
    _shell = shell;
    final index = shell.currentIndex;
    if (_suppressNextVisitFor == index) {
      // This rebuild is the handler's own back-switch landing;
      // the history was already trimmed when the switch was made.
      _suppressNextVisitFor = null;
      if (_visitHistory.isEmpty || _visitHistory.last != index) {
        _visitHistory.add(index);
      }
      return;
    }
    if (_visitHistory.isEmpty || _visitHistory.last != index) {
      _visitHistory.add(index);
      // Bound the history; tab walks never need more.
      if (_visitHistory.length > 50) {
        _visitHistory.removeRange(0, _visitHistory.length - 50);
      }
    }
  }

  /// Drops the registration when its scope leaves the tree.
  static void unregister(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _shell = null;
    _visitHistory.clear();
    _suppressNextVisitFor = null;
  }

  /// Clears all state. Called from `GoRouterBackHandler.dispose`.
  static void reset() {
    _owner = null;
    _shell = null;
    _visitHistory.clear();
    _suppressNextVisitFor = null;
  }

  /// The branch a history-policy back press should switch to
  /// from [currentIndex], or null when no earlier visit is known.
  static int? previousBranch(int currentIndex) {
    for (var i = _visitHistory.length - 1; i >= 0; i--) {
      if (_visitHistory[i] != currentIndex) return _visitHistory[i];
    }
    return null;
  }

  /// Trims the visit history for a handler-initiated switch to
  /// [targetIndex] so the landing rebuild is not recorded as a
  /// fresh visit (which would corrupt the reverse walk).
  static void prepareBackSwitch(int targetIndex) {
    final at = _visitHistory.lastIndexOf(targetIndex);
    if (at >= 0) {
      _visitHistory.removeRange(at + 1, _visitHistory.length);
    } else {
      _visitHistory
        ..clear()
        ..add(targetIndex);
    }
    _suppressNextVisitFor = targetIndex;
  }
}
