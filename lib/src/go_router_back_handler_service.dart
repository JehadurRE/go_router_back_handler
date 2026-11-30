import 'dart:async';
// Kept on package:flutter/material.dart (deprecated since Flutter 3.47 in
// favour of package:material_ui) so the package still supports Flutter
// versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'models/back_handler_config.dart';
import 'widgets/default_exit_dialog.dart';

/// Main service that handles back button via MethodChannel from native Android
///
/// This service intercepts back button presses at the native level and
/// intelligently handles navigation based on the current route.
class GoRouterBackHandler {
  static const _platform =
      MethodChannel('com.gorouter.back_handler/back_button');

  static BackHandlerConfig? _config;
  static DateTime? _lastBackPressTime;
  static Timer? _backPressTimer;

  /// Initialize the back button handler
  ///
  /// Must be called in initState() of your root widget.
  ///
  /// The configuration (including [routeHierarchy]) lives only in Dart memory;
  /// nothing is stored on the native side. If Android kills the process and
  /// the app is restored, a new Dart isolate starts, `main()` runs again and
  /// this call re-registers everything, so no extra restore step is needed.
  ///
  /// Example:
  /// ```dart
  /// @override
  /// void initState() {
  ///   super.initState();
  ///   GoRouterBackHandler.initialize(
  ///     navigatorKey: rootNavigatorKey,
  ///     routeHierarchy: {
  ///       '/profile': '/home',
  ///       '/settings': '/home',
  ///     },
  ///   );
  /// }
  /// ```
  static void initialize({
    required GlobalKey<NavigatorState> navigatorKey,
    Map<String, String> routeHierarchy = const {},
    List<String> rootRoutes = const ['/', '/login', '/home'],
    Map<String, String> moduleHomes = const {},
    String exitMessage = 'Press back again to exit',
    String exitDialogTitle = 'Exit App?',
    String exitDialogMessage = 'Are you sure you want to exit the app?',
    Duration doubleTapDuration = const Duration(seconds: 2),
    bool debugMode = false,
    Future<bool?> Function(BuildContext context)? customExitDialog,
    void Function(BuildContext context, String message)? customToast,
    String defaultFallbackRoute = '/',
  }) {
    _config = BackHandlerConfig(
      navigatorKey: navigatorKey,
      routeHierarchy: routeHierarchy,
      rootRoutes: rootRoutes,
      moduleHomes: moduleHomes,
      exitMessage: exitMessage,
      exitDialogTitle: exitDialogTitle,
      exitDialogMessage: exitDialogMessage,
      doubleTapDuration: doubleTapDuration,
      debugMode: debugMode,
      customExitDialog: customExitDialog,
      customToast: customToast,
      defaultFallbackRoute: defaultFallbackRoute,
    );

    _platform.setMethodCallHandler(_handleMethodCall);

    if (debugMode) {
      debugPrint('✅ GoRouterBackHandler initialized');
      debugPrint('   Root routes: $rootRoutes');
      debugPrint('   Route hierarchy: ${routeHierarchy.length} routes');
    }
  }

  /// Handle method calls from native platform
  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onBackPressed') {
      if (_config == null) {
        // Not configured (never initialized, or disposed). Reply
        // notImplemented so the native side falls back to the default
        // back behavior instead of the press being silently swallowed.
        throw MissingPluginException('GoRouterBackHandler is not initialized');
      }
      await _handleBackButton();
      return null; // Always return null to prevent default behavior
    }
    return null;
  }

  /// Clean path by removing query params and fragments
  static String _cleanPath(String location) {
    return location.split('?').first.split('#').first;
  }

  /// Check if route is a root route (should show exit confirmation)
  static bool _isRootRoute(String location) {
    if (_config == null) return false;
    final path = _cleanPath(location);
    return _config!.rootRoutes
        .any((route) => path == route || path == '$route/');
  }

  /// Get parent route for current location
  static String? _getParentRoute(String location) {
    if (_config == null) return null;

    final path = _cleanPath(location);

    // Check exact match in hierarchy
    if (_config!.routeHierarchy.containsKey(path)) {
      return _config!.routeHierarchy[path];
    }

    // Check module homes
    if (_config!.moduleHomes.containsKey(path)) {
      return _config!.moduleHomes[path];
    }

    // Intelligent parent detection for dynamic routes
    // e.g., /user/123 → /user
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();

    if (segments.length > 1) {
      // Try to find parent by removing last segment
      final potentialParent =
          '/${segments.sublist(0, segments.length - 1).join('/')}';

      // Check if potential parent is a known route
      if (_config!.moduleHomes.containsKey(potentialParent) ||
          _config!.routeHierarchy.containsKey(potentialParent) ||
          _config!.rootRoutes.contains(potentialParent)) {
        return potentialParent;
      }

      // For deep nested routes, try module home
      if (segments.isNotEmpty) {
        final moduleHome = '/${segments.first}';
        if (_config!.moduleHomes.containsKey(moduleHome)) {
          return moduleHome;
        }
      }
    }

    return null;
  }

  /// Show toast message
  static void _showToast(BuildContext context, String message) {
    if (_config == null) return;

    // Use custom toast if provided
    if (_config!.customToast != null) {
      _config!.customToast!(context, message);
      return;
    }

    // Default toast implementation
    try {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          backgroundColor: const Color(0xFF4CAF50).withValues(alpha: 0.9),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 120, left: 32, right: 32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          duration: const Duration(seconds: 2),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      );
    } catch (e) {
      if (_config!.debugMode) {
        debugPrint('⚠️  Could not show toast: $e');
      }
    }
  }

  /// Show exit confirmation dialog
  static Future<void> _showExitDialog(BuildContext context) async {
    if (_config == null) return;

    FocusScope.of(context).unfocus();

    // Use custom dialog if provided
    final shouldExit = _config!.customExitDialog != null
        ? await _config!.customExitDialog!(context)
        : await showDialog<bool>(
            context: context,
            barrierDismissible: true,
            barrierColor: Colors.black.withValues(alpha: 0.5),
            builder: (dialogContext) => DefaultExitDialog(
              title: _config!.exitDialogTitle,
              message: _config!.exitDialogMessage,
            ),
          );

    if (shouldExit == true) {
      SystemNavigator.pop();
    }
  }

  /// Handle back button press
  static Future<void> _handleBackButton() async {
    if (_config?.navigatorKey.currentContext == null) {
      if (_config?.debugMode == true) {
        debugPrint('❌ GoRouterBackHandler: Navigator key context is null');
      }
      return;
    }

    try {
      final context = _config!.navigatorKey.currentContext!;
      final router = GoRouter.of(context);
      final currentLocation =
          router.routerDelegate.currentConfiguration.uri.toString();
      final cleanPath = _cleanPath(currentLocation);

      if (_config!.debugMode) {
        debugPrint('🔙 BACK BUTTON PRESSED');
        debugPrint('   📍 Current: $cleanPath');
      }

      // STEP 1: Check if it's a root route → Show exit confirmation
      if (_isRootRoute(currentLocation)) {
        if (_config!.debugMode) {
          debugPrint('   🏠 Root route detected → Exit confirmation');
        }

        // Double-tap to exit pattern
        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > _config!.doubleTapDuration) {
          // First tap - show toast
          _lastBackPressTime = now;
          _showToast(context, _config!.exitMessage);

          if (_config!.debugMode) {
            debugPrint('   ⏱️  First tap - waiting for second tap');
          }

          _backPressTimer?.cancel();
          _backPressTimer = Timer(_config!.doubleTapDuration, () {
            _lastBackPressTime = null;
            if (_config!.debugMode) {
              debugPrint('   ⏱️  Timer expired - reset');
            }
          });

          return;
        } else {
          // Second tap within duration - show exit dialog
          _lastBackPressTime = null;
          _backPressTimer?.cancel();

          if (_config!.debugMode) {
            debugPrint('   ✅ Second tap - showing exit dialog');
          }

          await _showExitDialog(context);
          return;
        }
      }

      // STEP 2: Try to find parent route
      final parentRoute = _getParentRoute(currentLocation);

      if (parentRoute != null) {
        if (_config!.debugMode) {
          debugPrint('   ⬆️  Parent found: $parentRoute');
          debugPrint('   ➡️  Navigating to parent');
        }
        router.go(parentRoute);
        return;
      }

      // STEP 3: Try GoRouter's built-in pop
      if (router.canPop()) {
        if (_config!.debugMode) {
          debugPrint('   ⬅️  Using router.pop()');
        }
        router.pop();
        return;
      }

      // STEP 4: Fallback to default route
      if (_config!.debugMode) {
        debugPrint(
            '   ⚠️  No parent found, fallback to ${_config!.defaultFallbackRoute}');
      }
      router.go(_config!.defaultFallbackRoute);
    } catch (e, stackTrace) {
      if (_config?.debugMode == true) {
        debugPrint('❌ ERROR in back handler: $e');
        debugPrint('Stack trace: $stackTrace');
      }
    }
  }

  /// Dispose resources
  ///
  /// Call this in dispose() of your root widget.
  static void dispose() {
    final wasDebug = _config?.debugMode == true;

    _backPressTimer?.cancel();
    _backPressTimer = null;
    _config = null;
    _lastBackPressTime = null;

    // Unregister so back presses after dispose reach the native fallback
    // (notImplemented -> finish()) instead of a no-op handler.
    _platform.setMethodCallHandler(null);

    if (wasDebug) {
      debugPrint('🗑️  GoRouterBackHandler disposed');
    }
  }

  /// Get current configuration (for testing)
  @visibleForTesting
  static BackHandlerConfig? get config => _config;
}
