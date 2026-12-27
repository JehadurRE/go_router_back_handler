import 'dart:async';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:go_router_back_handler/go_router_back_handler.dart';
import 'package:go_router_back_handler/src/install/'
    'main_activity_patcher.dart';

const _channel = 'com.gorouter.back_handler/back_button';
const _codec = StandardMethodCodec();

/// Simulates the native plugin invoking the channel. The reply is
/// true when Dart consumed the press; null means notImplemented,
/// which makes native run its fallback.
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

Widget _page(String name, {Widget? child}) =>
    Scaffold(body: child ?? Text(name));

GoRouter _router(
  GlobalKey<NavigatorState> key,
  String initialLocation, {
  Map<String, Widget> extraPages = const {},
}) =>
    GoRouter(
      navigatorKey: key,
      initialLocation: initialLocation,
      routes: [
        GoRoute(path: '/home', builder: (_, __) => _page('home')),
        GoRoute(path: '/profile', builder: (_, __) => _page('profile')),
        GoRoute(path: '/settings', builder: (_, __) => _page('settings')),
        GoRoute(path: '/users', builder: (_, __) => _page('users')),
        GoRoute(
          path: '/user/:id',
          name: 'userDetails',
          builder: (_, state) => _page('user ${state.pathParameters['id']}'),
        ),
        GoRoute(
          path: '/user/:id/edit',
          builder: (_, state) => _page('edit ${state.pathParameters['id']}'),
        ),
        for (final entry in extraPages.entries)
          GoRoute(
            path: entry.key,
            builder: (_, __) => _page(entry.key, child: entry.value),
          ),
      ],
    );

Widget _app(
  GlobalKey<NavigatorState> key,
  String initialLocation, {
  Map<String, Widget> extraPages = const {},
}) =>
    MaterialApp.router(
      routerConfig: _router(key, initialLocation, extraPages: extraPages),
    );

void main() {
  tearDown(GoRouterBackHandler.dispose);

  testWidgets('before initialize, back press falls through to native',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_app(key, '/profile'));
    expect(await _nativeBackPress(tester), isNull);
    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.notHandled,
    );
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
    expect(_codec.decodeEnvelope(reply!), isTrue);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('dialog on a root route closes instead of exit prompt',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(_app(key, '/home'));
    final context = key.currentContext!;
    unawaitedDialog(context);
    await tester.pumpAndSettle();
    expect(find.text('dialog body'), findsOneWidget);

    final decision = await GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(decision, BackDecision.modalClosed);
    expect(find.text('dialog body'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('open drawer on a root route closes first', (tester) async {
    final key = GlobalKey<NavigatorState>();
    final scaffoldKey = GlobalKey<ScaffoldState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: GoRouter(
          navigatorKey: key,
          initialLocation: '/home',
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, __) => Scaffold(
                key: scaffoldKey,
                drawer: const Drawer(child: Text('drawer body')),
                body: const Text('home'),
              ),
            ),
          ],
        ),
      ),
    );
    scaffoldKey.currentState!.openDrawer();
    await tester.pumpAndSettle();
    expect(find.text('drawer body'), findsOneWidget);

    final decision = await GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(decision, BackDecision.modalClosed);
    expect(find.text('drawer body'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('persistent bottom sheet on a root route closes first',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    final scaffoldKey = GlobalKey<ScaffoldState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: GoRouter(
          navigatorKey: key,
          initialLocation: '/home',
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, __) => Scaffold(
                key: scaffoldKey,
                body: const Text('home'),
              ),
            ),
          ],
        ),
      ),
    );
    scaffoldKey.currentState!.showBottomSheet(
      (_) => const SizedBox(height: 120, child: Text('sheet body')),
    );
    await tester.pumpAndSettle();
    expect(find.text('sheet body'), findsOneWidget);

    final decision = await GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(decision, BackDecision.modalClosed);
    expect(find.text('sheet body'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('dialog with PopScope(canPop: false) is not forced closed',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(_app(key, '/home'));
    final context = key.currentContext!;
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(content: Text('guarded dialog')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('guarded dialog'), findsOneWidget);

    final decision = await GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(decision, BackDecision.guardVetoed);
    expect(find.text('guarded dialog'), findsOneWidget);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('exit dialog labels are localizable in dark theme',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: DefaultExitDialog(
            title: 'Exit App?',
            message: 'Are you sure?',
            cancelLabel: 'Stay',
            exitLabel: 'Leave',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stay'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('Exit'), findsNothing);
  });

  testWidgets('real stack pops before hierarchy go()', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/profile': '/settings'},
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(_app(key, '/home'));
    unawaited(GoRouter.of(key.currentContext!).push('/profile'));
    await tester.pumpAndSettle();
    expect(find.text('profile'), findsOneWidget);

    final decision = await GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(decision, BackDecision.popped);
    // Popped to /home; hierarchy would have gone to /settings.
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('pattern hierarchy substitutes captured params', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {
        '/user/:id/edit': '/user/:id',
        '/user/:id': '/users',
      },
      rootRoutes: ['/users'],
    );
    await tester.pumpWidget(_app(key, '/user/42/edit'));
    expect(find.text('edit 42'), findsOneWidget);

    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.navigatedToParent,
    );
    await tester.pumpAndSettle();
    expect(find.text('user 42'), findsOneWidget);

    await GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(find.text('users'), findsOneWidget);
  });

  testWidgets('named route hierarchy resolves by route name', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      namedRouteHierarchy: {'userDetails': '/users'},
      rootRoutes: ['/users'],
    );
    await tester.pumpWidget(_app(key, '/user/7'));
    await GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(find.text('users'), findsOneWidget);
  });

  testWidgets('BackGuard vetoes, then allows after state changes',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    var dirty = true;
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/form': '/home'},
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(
      _app(
        key,
        '/form',
        extraPages: {
          '/form': BackGuard(
            canPop: false,
            onBack: () => dirty,
            child: const Text('form'),
          ),
        },
      ),
    );
    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.guardVetoed,
    );
    await tester.pumpAndSettle();
    expect(find.text('form'), findsOneWidget);

    dirty = false;
    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.navigatedToParent,
    );
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('exit policies: ignore and custom', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      rootRoutes: ['/home'],
      exitPolicy: ExitPolicy.ignore,
    );
    await tester.pumpWidget(_app(key, '/home'));
    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.ignored,
    );

    var customCalls = 0;
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      rootRoutes: ['/home'],
      exitPolicy: ExitPolicy.custom,
      onRootBack: (_) => customCalls++,
    );
    await GoRouterBackHandler.handleBack();
    expect(customCalls, 1);
  });

  testWidgets('default policy: hint first, dialog second', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(_app(key, '/home'));

    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.exitPrompted,
    );
    await tester.pump();
    expect(find.text('Press back again to exit'), findsOneWidget);

    // Second press opens the confirmation dialog; cancelling it
    // reports exitDialogShown and stays in the app.
    final second = GoRouterBackHandler.handleBack();
    await tester.pumpAndSettle();
    expect(find.text('Exit App?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await second, BackDecision.exitDialogShown);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('decisions stream emits each decision', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/profile': '/home'},
      rootRoutes: ['/home'],
    );
    await tester.pumpWidget(_app(key, '/profile'));
    final seen = <BackDecision>[];
    final subscription = GoRouterBackHandler.decisions.listen(seen.add);
    addTearDown(subscription.cancel);

    await GoRouterBackHandler.handleBack();
    await tester.pump();
    expect(seen, [BackDecision.navigatedToParent]);
  });

  testWidgets('after dispose, back press is not swallowed', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/profile': '/home'},
    );
    await tester.pumpWidget(_app(key, '/profile'));
    GoRouterBackHandler.dispose();

    expect(await _nativeBackPress(tester), isNull);
    expect(find.text('profile'), findsOneWidget);
  });

  test('copyWith can clear nullable callbacks', () {
    final config = BackHandlerConfig(
      navigatorKey: GlobalKey<NavigatorState>(),
      customToast: (_, __) {},
    );
    expect(config.customToast, isNotNull);
    expect(config.copyWith().customToast, isNotNull);
    expect(config.copyWith(customToast: null).customToast, isNull);
  });

  group('install codemod patcher', () {
    const legacy = '''
package com.example.app

import io.flutter.embedding.android.FlutterActivity
import android.os.Bundle
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        val channel = MethodChannel(
            flutterEngine!!.dartExecutor.binaryMessenger,
            "com.gorouter.back_handler/back_button"
        )
        channel.invokeMethod("onBackPressed", null)
    }
}
''';

    test('removes legacy override and unused imports, idempotent', () {
      final result = patchMainActivity(legacy);
      expect(result.changed, isTrue);
      expect(result.source, isNot(contains('onBackPressed')));
      expect(result.source, isNot(contains('MethodChannel')));
      // Bundle is still used by onCreate, so its import stays.
      expect(result.source, contains('import android.os.Bundle'));
      expect(result.source, contains('class MainActivity'));
      final again = patchMainActivity(result.source);
      expect(again.changed, isFalse);
      expect(again.source, result.source);
    });

    test('leaves hand-written back handling alone', () {
      const custom = '''
class MainActivity : FlutterActivity() {
    override fun onBackPressed() {
        showMyOwnDialog()
    }
}
''';
      final result = patchMainActivity(custom);
      expect(result.changed, isFalse);
      expect(result.source, custom);
    });
  });
}

void unawaitedDialog(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (_) => const AlertDialog(content: Text('dialog body')),
  );
}
