/// What the handler decided to do with one back press.
///
/// Returned by `GoRouterBackHandler.handleBack` and emitted on
/// `GoRouterBackHandler.decisions`, so AppBar buttons, tests, and
/// analytics can observe exactly what happened.
enum BackDecision {
  /// A dialog, bottom sheet, drawer, or other popup was closed.
  modalClosed,

  /// The press was vetoed: a `BackGuard` (for example unsaved
  /// changes), or a `PopScope(canPop: false)` on the open dialog
  /// or on the pushed route that would have popped.
  guardVetoed,

  /// The router had a real stack, so the top route was popped.
  popped,

  /// At a shell branch root; switched to another branch (the
  /// home branch, or the previously visited branch) under the
  /// configured `ShellBackPolicy`.
  switchedShellBranch,

  /// No stack to pop; navigated to the configured parent route.
  navigatedToParent,

  /// No parent was known; navigated to the fallback route.
  navigatedToFallback,

  /// Root route: first press, "press back again" hint shown.
  exitPrompted,

  /// Root route: exit confirmation dialog shown (user may cancel).
  exitDialogShown,

  /// Root route: the app was asked to exit.
  exited,

  /// Root route with the ignore policy, or a re-entrant press that
  /// arrived while a previous decision was still running.
  ignored,

  /// Nothing handled the press. The native side falls back to the
  /// platform default instead of swallowing it.
  notHandled,
}

/// What happens when back is pressed on a root route with nothing
/// left to pop and no parent route.
///
/// On iOS and web the app cannot exit itself, so every policy
/// except [custom] and [ignore] resolves to
/// `BackDecision.ignored` there — `SystemNavigator.pop` is never
/// called. Use [custom] to run your own root-back behaviour on
/// those platforms. On desktop the exit policies apply as on
/// Android; closing the window itself is guarded separately by
/// `DesktopBackScope` while a `BackGuard` is dirty.
enum ExitPolicy {
  /// First press shows a hint, second press within
  /// `doubleTapDuration` shows a confirmation dialog.
  ///
  /// This is the pre-1.1 behaviour and stays the default.
  doubleBackThenConfirm,

  /// First press shows a hint, second press exits immediately.
  doubleBack,

  /// Every press shows the confirmation dialog.
  confirm,

  /// Exit immediately, no hint and no dialog.
  exitImmediately,

  /// Do nothing. Useful for kiosk-style apps.
  ignore,

  /// Delegate to `BackHandlerConfig.onRootBack`.
  custom,
}
