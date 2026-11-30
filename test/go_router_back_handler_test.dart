// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:go_router_back_handler/go_router_back_handler.dart';

const _channel = 'com.gorouter.back_handler/back_button';
const _codec = StandardMethodCodec();

/// Simulates MainActivity.onBackPressed() invoking the channel.
/// Returns the raw reply: null means "no handler / notImplemented",
/// which makes the native side call finish().
Future<ByteData?> _nativeBackPress(WidgetTester tester) async {
  ByteData? reply;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _channel,
    _codec.encodeMethodCall(const MethodCall('onBackPressed')),
    (data) => reply = data,
  );
  await tester.pumpAndSettle();
  return reply;
}

Widget _app(GlobalKey<NavigatorState> key, String initialLocation) {
  Widget page(String name) => Scaffold(body: Text(name));
  return MaterialApp.router(
    routerConfig: GoRouter(
      navigatorKey: key,
      initialLocation: initialLocation,
      routes: [
        GoRoute(path: '/home', builder: (_, __) => page('home')),
        GoRoute(path: '/profile', builder: (_, __) => page('profile')),
        GoRoute(path: '/settings', builder: (_, __) => page('settings')),
      ],
    ),
  );
}

void main() {
  tearDown(GoRouterBackHandler.dispose);

  testWidgets('before initialize, back press falls through to native',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_app(key, '/profile'));
    expect(await _nativeBackPress(tester), isNull);
  });

  testWidgets('routeHierarchy drives back navigation', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/profile': '/home'},
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(_app(key, '/profile'));
    expect(find.text('profile'), findsOneWidget);

    final reply = await _nativeBackPress(tester);
    expect(reply, isNotNull);
    expect(_codec.decodeEnvelope(reply!), isNull);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets(
      'fresh start (as after process death) only needs the normal initialize',
      (tester) async {
    // Simulate the old process: initialize, then everything goes away.
    GoRouterBackHandler.initialize(
      navigatorKey: GlobalKey<NavigatorState>(),
      routeHierarchy: {'/settings': '/home'},
    );
    GoRouterBackHandler.dispose();
    expect(GoRouterBackHandler.config, isNull);

    // New process: main() runs again, app restored deep in the stack
    // (e.g. go_router restoration put us back on /settings).
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/settings': '/home'},
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(_app(key, '/settings'));
    expect(find.text('settings'), findsOneWidget);

    await _nativeBackPress(tester);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('after dispose, back press is not swallowed', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/profile': '/home'},
    );
    await tester.pumpWidget(_app(key, '/profile'));
    GoRouterBackHandler.dispose();

    // null reply => native notImplemented => default back (finish()).
    expect(await _nativeBackPress(tester), isNull);
    expect(find.text('profile'), findsOneWidget);
  });
}
