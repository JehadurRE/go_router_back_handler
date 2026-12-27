/// What back does at the root of a `StatefulShellRoute` branch.
///
/// Configure it in `GoRouterBackHandler.initialize` and wrap the
/// shell in a `ShellBackScope` so the handler can switch branches
/// through `StatefulNavigationShell.goBranch`, preserving each
/// branch's stack:
///
/// ```dart
/// GoRouterBackHandler.initialize(
///   navigatorKey: rootNavigatorKey,
///   shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
/// );
///
/// // In StatefulShellRoute.indexedStack's builder:
/// builder: (context, state, navigationShell) => ShellBackScope(
///   navigationShell: navigationShell,
///   child: Scaffold(body: navigationShell, /* tabs */),
/// ),
/// ```
///
/// The decision order is unchanged: modal, `BackGuard`, then a
/// real stack pops — including the active branch's nested stack.
/// Only when the active branch is at its root does this policy
/// run, ahead of the route hierarchy. When the policy has
/// nowhere to switch to, it falls through to the `ExitPolicy`:
/// at the home branch root under
/// [ShellBackPolicy.backToHomeBranch], or once the visit
/// history is exhausted under [ShellBackPolicy.history] (which
/// walks reverse visit order first, even from the home branch —
/// see its docs for the exact contract).
///
/// Without a `ShellBackScope` the handler can still infer the
/// active branch from the current route match, but switching then
/// goes to the target branch's initial location instead of
/// restoring its preserved stack, and [ShellBackPolicy.history]
/// has no visit history to walk (it falls back to the home
/// branch). The scope is the supported integration.
///
/// The handler never installs `onExit` on branch roots; branch
/// roots keep go_router's default behaviour.
class ShellBackPolicy {
  /// No shell handling (the pre-1.2 behaviour): at a branch root
  /// the route hierarchy, fallback route, and exit policy decide,
  /// exactly as for any other route.
  const ShellBackPolicy.none()
      : kind = ShellBackPolicyKind.none,
        homeBranchIndex = 0;

  /// At the root of a non-home branch, switch to the branch at
  /// [homeBranchIndex]. At the home branch root, apply the
  /// `ExitPolicy`.
  const ShellBackPolicy.backToHomeBranch({this.homeBranchIndex = 0})
      : assert(homeBranchIndex >= 0),
        kind = ShellBackPolicyKind.backToHomeBranch;

  /// At a branch root, switch to the previously visited branch,
  /// walking tab visits in reverse order (visits 0 → 1 → 2 go
  /// back 2 → 1 → 0).
  ///
  /// The exact contract: reverse visit order comes first,
  /// wherever you are — including at the home branch root. If
  /// the user visited 0 → 1 and then tapped back to tab 0, a
  /// back press at the home root switches to branch 1 (the
  /// previously visited tab), the next press returns to 0, and
  /// only once the visit history is exhausted does the
  /// `ExitPolicy` run. This is deliberately unlike
  /// [ShellBackPolicy.backToHomeBranch], where the home root
  /// always applies the `ExitPolicy` immediately; pick
  /// `history()` for browser-style back, `backToHomeBranch()`
  /// for "back always lands home, then exits".
  ///
  /// When no earlier visit is known — for example a deep link
  /// straight into a non-home branch — switch to
  /// [homeBranchIndex]; if already there with no history, apply
  /// the `ExitPolicy`.
  ///
  /// Visit history is tracked by `ShellBackScope`; without it
  /// this behaves like [ShellBackPolicy.backToHomeBranch].
  const ShellBackPolicy.history({this.homeBranchIndex = 0})
      : assert(homeBranchIndex >= 0),
        kind = ShellBackPolicyKind.history;

  /// Which behaviour this policy selects.
  final ShellBackPolicyKind kind;

  /// Index of the home branch, for
  /// [ShellBackPolicy.backToHomeBranch] and as the fallback for
  /// [ShellBackPolicy.history].
  final int homeBranchIndex;

  /// Whether shell handling is enabled at all.
  bool get isEnabled => kind != ShellBackPolicyKind.none;

  @override
  bool operator ==(Object other) =>
      other is ShellBackPolicy &&
      other.kind == kind &&
      other.homeBranchIndex == homeBranchIndex;

  @override
  int get hashCode => Object.hash(kind, homeBranchIndex);

  @override
  String toString() => switch (kind) {
        ShellBackPolicyKind.none => 'ShellBackPolicy.none()',
        ShellBackPolicyKind.backToHomeBranch =>
          'ShellBackPolicy.backToHomeBranch('
              'homeBranchIndex: $homeBranchIndex)',
        ShellBackPolicyKind.history => 'ShellBackPolicy.history('
            'homeBranchIndex: $homeBranchIndex)',
      };
}

/// The behaviour selected by a [ShellBackPolicy].
enum ShellBackPolicyKind {
  /// No shell handling; pre-1.2 behaviour.
  none,

  /// Switch to the home branch from any other branch root.
  backToHomeBranch,

  /// Walk previously visited branches in reverse visit order.
  history,
}
