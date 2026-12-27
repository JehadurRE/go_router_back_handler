/// Dart-only macOS plugin entry point.
///
/// Desktop back input is handled in Dart: `DesktopBackScope`
/// turns Cmd+[ and the mouse back button into the same decision
/// an Android system press gets, and guards window close while
/// a `BackGuard` is dirty. There is no native code to register,
/// so this is intentionally empty; it exists so pub.dev and the
/// Flutter tool see a real macOS implementation instead of an
/// unsupported platform.
class GoRouterBackHandlerMacos {
  /// Registers the Dart-only macOS implementation. No-op by design.
  static void registerWith() {}
}
