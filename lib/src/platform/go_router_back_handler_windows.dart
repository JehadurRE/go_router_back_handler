/// Dart-only Windows plugin entry point.
///
/// Desktop back input is handled in Dart: `DesktopBackScope`
/// turns Alt+Left and the mouse back button into the same
/// decision an Android system press gets, and guards window
/// close while a `BackGuard` is dirty. There is no native code
/// to register, so this is intentionally empty; it exists so
/// pub.dev and the Flutter tool see a real Windows implementation
/// instead of an unsupported platform.
class GoRouterBackHandlerWindows {
  /// Registers the Dart-only Windows implementation. No-op by design.
  static void registerWith() {}
}
