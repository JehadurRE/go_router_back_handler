import 'package:flutter/material.dart';

/// Configuration for GoRouterBackHandler
class BackHandlerConfig {
  /// Navigator key for accessing GoRouter context
  final GlobalKey<NavigatorState> navigatorKey;

  /// Map of child routes to their parent routes
  /// Example: {'/profile': '/home', '/settings': '/home'}
  final Map<String, String> routeHierarchy;

  /// Routes that should show exit confirmation (no parent to navigate to)
  /// Example: ['/', '/login', '/home']
  final List<String> rootRoutes;

  /// Module home routes that navigate to a parent module
  /// Example: {'/profile': '/dashboard', '/settings': '/dashboard'}
  final Map<String, String> moduleHomes;

  /// Message shown on first back press on root routes
  final String exitMessage;

  /// Title for exit confirmation dialog
  final String exitDialogTitle;

  /// Message for exit confirmation dialog
  final String exitDialogMessage;

  /// Duration to wait for second back press
  final Duration doubleTapDuration;

  /// Enable debug logging
  final bool debugMode;

  /// Custom exit dialog builder
  /// Return true to exit, false to cancel
  final Future<bool?> Function(BuildContext context)? customExitDialog;

  /// Custom toast widget builder
  final void Function(BuildContext context, String message)? customToast;

  /// Default route to navigate to when no parent found
  final String defaultFallbackRoute;

  const BackHandlerConfig({
    required this.navigatorKey,
    this.routeHierarchy = const {},
    this.rootRoutes = const ['/', '/login', '/home'],
    this.moduleHomes = const {},
    this.exitMessage = 'Press back again to exit',
    this.exitDialogTitle = 'Exit App?',
    this.exitDialogMessage = 'Are you sure you want to exit the app?',
    this.doubleTapDuration = const Duration(seconds: 2),
    this.debugMode = false,
    this.customExitDialog,
    this.customToast,
    this.defaultFallbackRoute = '/',
  });

  /// Create a copy with modified fields
  BackHandlerConfig copyWith({
    GlobalKey<NavigatorState>? navigatorKey,
    Map<String, String>? routeHierarchy,
    List<String>? rootRoutes,
    Map<String, String>? moduleHomes,
    String? exitMessage,
    String? exitDialogTitle,
    String? exitDialogMessage,
    Duration? doubleTapDuration,
    bool? debugMode,
    Future<bool?> Function(BuildContext context)? customExitDialog,
    void Function(BuildContext context, String message)? customToast,
    String? defaultFallbackRoute,
  }) {
    return BackHandlerConfig(
      navigatorKey: navigatorKey ?? this.navigatorKey,
      routeHierarchy: routeHierarchy ?? this.routeHierarchy,
      rootRoutes: rootRoutes ?? this.rootRoutes,
      moduleHomes: moduleHomes ?? this.moduleHomes,
      exitMessage: exitMessage ?? this.exitMessage,
      exitDialogTitle: exitDialogTitle ?? this.exitDialogTitle,
      exitDialogMessage: exitDialogMessage ?? this.exitDialogMessage,
      doubleTapDuration: doubleTapDuration ?? this.doubleTapDuration,
      debugMode: debugMode ?? this.debugMode,
      customExitDialog: customExitDialog ?? this.customExitDialog,
      customToast: customToast ?? this.customToast,
      defaultFallbackRoute: defaultFallbackRoute ?? this.defaultFallbackRoute,
    );
  }
}
