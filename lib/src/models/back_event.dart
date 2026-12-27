import 'back_decision.dart';

/// Where a back press came from.
///
/// Reported in [BackEventInfo] so analytics and debug overlays
/// can tell a hardware press from an AppBar tap, a desktop
/// shortcut, or a guarded window close.
enum BackEventSource {
  /// The Android system back button/gesture, intercepted by the
  /// plugin and forwarded over the platform channel.
  systemBack,

  /// A programmatic `GoRouterBackHandler.handleBack()` call —
  /// typically an AppBar back button on iOS, web, or desktop.
  handleBack,

  /// A desktop keyboard shortcut handled by `DesktopBackScope`:
  /// Alt+Left on Windows/Linux, Cmd+[ on macOS.
  desktopShortcut,

  /// The mouse back button (`kBackMouseButton`), handled by
  /// `DesktopBackScope`.
  mouseBackButton,

  /// A desktop window-close request that a dirty `BackGuard`
  /// was consulted about (see `DesktopBackScope`). Emitted only
  /// when a guard actually decided the outcome; an unguarded
  /// close is not a back event.
  windowClose,
}

/// One decided back press, for observability.
///
/// Emitted to the `onBackEvent` callback configured in
/// `GoRouterBackHandler.initialize` (or `BackHandlerConfig`)
/// after every decision, alongside the existing `decisions`
/// stream. Use it for analytics or a debug overlay:
///
/// ```dart
/// GoRouterBackHandler.initialize(
///   navigatorKey: rootNavigatorKey,
///   onBackEvent: (event) => analytics.log(
///     'back_${event.source.name}',
///     {'location': event.location, 'decision': event.decision.name},
///   ),
/// );
/// ```
///
/// No event is emitted before `initialize` (there is no observer
/// to call yet), and an observer that throws is reported through
/// `FlutterError` without changing the decision.
class BackEventInfo {
  /// Creates an event record.
  const BackEventInfo({
    required this.source,
    required this.location,
    required this.decision,
  });

  /// Where the press came from.
  final BackEventSource source;

  /// The router location (URI, query included) at the moment
  /// the press arrived, before the decision navigated anywhere.
  ///
  /// Null when no location was known, for example a press that
  /// arrived before the navigator was mounted.
  final String? location;

  /// What the handler decided to do with the press.
  final BackDecision decision;

  @override
  bool operator ==(Object other) =>
      other is BackEventInfo &&
      other.source == source &&
      other.location == location &&
      other.decision == decision;

  @override
  int get hashCode => Object.hash(source, location, decision);

  @override
  String toString() => 'BackEventInfo(source: ${source.name}, '
      'location: $location, decision: ${decision.name})';
}
