/// A robust back button handler for GoRouter that works on all routes.
///
/// This package solves the PopScope limitation in GoRouter v13+ by using
/// native Android MethodChannel integration to intercept back button presses
/// at the platform level.
///
/// ## Features
/// - Works on ALL routes including root routes
/// - Smart route detection and parent finding
/// - Customizable exit confirmation dialog
/// - Sequential flow support (registration/wizard flows)
/// - Dynamic route handling (parameterized routes)
/// - Zero configuration with sensible defaults
///
/// ## Quick Start
/// ```dart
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
library go_router_back_handler;

export 'src/go_router_back_handler_service.dart';
export 'src/models/back_handler_config.dart';
export 'src/widgets/default_exit_dialog.dart';
