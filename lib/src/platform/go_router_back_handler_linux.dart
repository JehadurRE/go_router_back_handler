/// Dart-only Linux plugin entry point.
///
/// Desktop back input is handled in Dart: `DesktopBackScope`
/// turns Alt+Left and the mouse back button into the same
/// decision an Android system press gets, and guards window
/// close while a `BackGuard` is dirty. There is no native code
/// to register, so this is intentionally empty; it exists so
/// pub.dev and the Flutter tool see a real Linux implementation
/// instead of an unsupported platform.
class GoRouterBackHandlerLinux {
  /// Registers the Dart-only Linux implementation. No-op by design.
  static void registerWith() {}
}
