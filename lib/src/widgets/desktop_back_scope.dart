import 'dart:async';
import 'dart:ui' show AppExitResponse, PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kBackMouseButton;
// Kept on package:flutter/material.dart (deprecated since Flutter
// 3.47 in favour of package:material_ui) so the package still
// supports Flutter versions before 3.47, matching the rest of
// the package.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../go_router_back_handler_service.dart';
import '../models/back_event.dart';

/// Desktop back input for macOS, Windows, and Linux.
///
/// Wrap the app (inside or around `MaterialApp.router` — it only
/// needs to be in the tree) and call
/// `GoRouterBackHandler.initialize` as usual:
///
/// ```dart
/// void main() {
///   runApp(const DesktopBackScope(child: MyApp()));
/// }
/// ```
///
/// While mounted, on desktop platforms only:
///
/// - **Keyboard:** Alt+Left on Windows/Linux and Cmd+[ on macOS
///   run the same back decision as the Android system button
///   (modal → `BackGuard` → pop → shell branch → parent → exit
///   policy), except while a text field has focus, where the
///   shortcut keeps its text-editing meaning. Each behaviour can
///   be turned off in `initialize(desktopShortcuts: false, ...)`
///   or per scope below; all default to on.
/// - **Mouse:** the mouse back button (`kBackMouseButton`) runs
///   the same decision.
/// - **Window close:** closing the window while any active
///   `BackGuard` is dirty (`canPop: false`) asks that guard
///   first — its `onBack` returning true cancels the close,
///   returning false (user confirmed discarding) lets it
///   proceed, and a dirty guard without `onBack` cancels the
///   close outright. With no dirty guard the window closes
///   normally.
///
/// Esc is deliberately not handled here: Flutter already closes
/// dialogs and sheets with Esc, and that keeps working exactly
/// as before — Esc is never treated as back.
///
/// On Android, iOS, and web this widget is a transparent
/// pass-through: Android presses arrive natively, iOS/web use
/// AppBar `handleBack()` (and the browser owns Alt+Left and the
/// mouse back button on web). One scope per app is the supported
/// shape.
class DesktopBackScope extends StatefulWidget {
  /// Creates a desktop back scope around [child].
  ///
  /// Each flag defaults to null, meaning "follow
  /// `GoRouterBackHandler.initialize`" (where all three default
  /// to true). Pass false here to disable one behaviour for
  /// this scope regardless of configuration.
  const DesktopBackScope({
    super.key,
    required this.child,
    this.desktopShortcuts,
    this.mouseBackButton,
    this.windowCloseGuard,
  });

  /// The app subtree.
  final Widget child;

  /// Alt+Left (Windows/Linux) / Cmd+[ (macOS) as back.
  /// Null follows `initialize(desktopShortcuts: ...)`.
  final bool? desktopShortcuts;

  /// Mouse back button as back.
  /// Null follows `initialize(mouseBackButton: ...)`.
  final bool? mouseBackButton;

  /// Guard window close while a `BackGuard` is dirty.
  /// Null follows `initialize(windowCloseGuard: ...)`.
  final bool? windowCloseGuard;

  @override
  State<DesktopBackScope> createState() => _DesktopBackScopeState();
}

class _DesktopBackScopeState extends State<DesktopBackScope>
    with WidgetsBindingObserver {
  /// Desktop platforms only, and never web: the browser already
  /// owns Alt+Left and the mouse back button there.
  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  bool get _shortcutsEnabled =>
      widget.desktopShortcuts ??
      GoRouterBackHandler.config?.desktopShortcuts ??
      true;

  bool get _mouseEnabled =>
      widget.mouseBackButton ??
      GoRouterBackHandler.config?.mouseBackButton ??
      true;

  bool get _windowCloseEnabled =>
      widget.windowCloseGuard ??
      GoRouterBackHandler.config?.windowCloseGuard ??
      true;

  @override
  void initState() {
    super.initState();
    // A global key handler, not a Focus/Shortcuts node: back
    // must work whatever has focus, and the scope must not steal
    // focus from the app's own fields.
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!_isDesktop || !_shortcutsEnabled) return false;
    // One press, one decision: ignore key-up and auto-repeat.
    if (event is! KeyDownEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    // Exact combinations only, so editing shortcuts that share a
    // modifier (Ctrl+Alt+Left, Cmd+Shift+[ for tab switching,
    // and so on) are never hijacked.
    final isBackShortcut = switch (defaultTargetPlatform) {
      TargetPlatform.macOS =>
        event.logicalKey == LogicalKeyboardKey.bracketLeft &&
            keyboard.isMetaPressed &&
            !keyboard.isAltPressed &&
            !keyboard.isControlPressed &&
            !keyboard.isShiftPressed,
      TargetPlatform.windows ||
      TargetPlatform.linux =>
        event.logicalKey == LogicalKeyboardKey.arrowLeft &&
            keyboard.isAltPressed &&
            !keyboard.isMetaPressed &&
            !keyboard.isControlPressed &&
            !keyboard.isShiftPressed,
      _ => false,
    };
    if (!isBackShortcut) return false;
    // While a text field has primary focus these combinations
    // are text-editing shortcuts (Alt+Left moves the caret), so
    // leave them to the field instead of navigating away
    // mid-typing. Returning false lets the event continue to
    // the focused EditableText.
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext != null &&
        (focusContext.widget is EditableText ||
            focusContext.findAncestorWidgetOfExactType<EditableText>() !=
                null)) {
      return false;
    }
    unawaited(
      GoRouterBackHandler.handleBack(
        source: BackEventSource.desktopShortcut,
      ),
    );
    return true;
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (!_isDesktop || !_mouseEnabled) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    if (event.buttons & kBackMouseButton == 0) return;
    unawaited(
      GoRouterBackHandler.handleBack(
        source: BackEventSource.mouseBackButton,
      ),
    );
  }

  @override
  Future<AppExitResponse> didRequestAppExit() {
    if (!_isDesktop || !_windowCloseEnabled) {
      return Future.value(AppExitResponse.exit);
    }
    return GoRouterBackHandler.handleWindowCloseRequest();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handlePointerDown,
        child: widget.child,
      );
}
