import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

/// Web plugin entry point.
///
/// The browser owns the back button on web, so there is no press
/// to intercept natively: in-app back is `handleBack()` (AppBar
/// buttons), unsaved-changes protection is `BackGuard` plus its
/// `beforeunload` listener, and the handler never tries to exit
/// on web. This registration only answers the Dart side's
/// `setEnabled` arming call so it completes cleanly instead of
/// raising `MissingPluginException` in the console.
class GoRouterBackHandlerWeb {
  /// Registers the web implementation with the plugin registrar.
  static void registerWith(Registrar registrar) {
    final channel = MethodChannel(
      'com.gorouter.back_handler/back_button',
      const StandardMethodCodec(),
      registrar,
    );
    channel.setMethodCallHandler((call) async {
      // setEnabled (and anything else) is a no-op on web: the
      // decision logic lives in Dart and needs no arming here.
      return null;
    });
  }
}
