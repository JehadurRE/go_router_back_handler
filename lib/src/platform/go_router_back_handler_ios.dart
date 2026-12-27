/// Dart-only iOS plugin entry point.
///
/// iOS has no system back button to intercept: edge-swipe and
/// AppBar back are handled in Dart (`BackGuard` for the swipe,
/// `GoRouterBackHandler.handleBack` for AppBar buttons), and the
/// handler never tries to exit the app on iOS. There is no
/// native code to register, so this is intentionally empty; it
/// exists so pub.dev and the Flutter tool see a real iOS
/// implementation instead of an unsupported platform.
class GoRouterBackHandlerIos {
  /// Registers the Dart-only iOS implementation. No-op by design.
  static void registerWith() {}
}
