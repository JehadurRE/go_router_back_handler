import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:go_router_back_handler/go_router_back_handler.dart';

Widget _branchRoot(String name) => Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$name root'),
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => unawaited(context.push('/$name/detail')),
                child: Text('open $name detail'),
              ),
            ),
          ],
        ),
      ),
    );

GoRouter _shellRouter(
  GlobalKey<NavigatorState> key, {
  String initialLocation = '/a',
  bool withScope = true,
  bool guardBranchB = false,
}) {
  StatefulShellBranch branch(String name) => StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/$name',
            builder: (_, __) => guardBranchB && name == 'b'
                ? const BackGuard(
                    canPop: false,
                    child: Scaffold(body: Text('b root')),
                  )
                : _branchRoot(name),
            routes: [
              GoRoute(
                path: 'detail',
                builder: (_, __) => Scaffold(body: Text('$name detail')),
              ),
            ],
          ),
        ],
      );
  return GoRouter(
    navigatorKey: key,
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        branches: [branch('a'), branch('b'), branch('c')],
        builder: (context, state, navigationShell) {
          final scaffold = Scaffold(
            body: navigationShell,
            bottomNavigationBar: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: navigationShell.goBranch,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home),
                  label: 'Tab A',
                ),
                NavigationDestination(
                  icon: Icon(Icons.work),
                  label: 'Tab B',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person),
                  label: 'Tab C',
                ),
              ],
            ),
          );
          return withScope
              ? ShellBackScope(
                  navigationShell: navigationShell,
                  child: scaffold,
                )
              : scaffold;
        },
      ),
    ],
  );
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(GoRouterBackHandler.dispose);

  group('ShellBackPolicy.backToHomeBranch', () {
    testWidgets('branch root switches home, home root exits-policy',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: _shellRouter(key, initialLocation: '/b'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('b root'), findsOneWidget);

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('a root'), findsOneWidget);

      // Home branch root falls through to the exit policy.
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.exitPrompted,
      );
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('branch stack pops before switching, stack preserved',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
      );
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: _shellRouter(key)),
      );
      await tester.pumpAndSettle();
      await _tapTab(tester, 'Tab B');
      await tester.tap(find.text('open b detail'));
      await tester.pumpAndSettle();
      expect(find.text('b detail'), findsOneWidget);

      // Nested stack pops first; no branch switch yet.
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.popped,
      );
      await tester.pumpAndSettle();
      expect(find.text('b root'), findsOneWidget);

      // Re-open the detail, leave via tab, and confirm the branch
      // stack is preserved when we return.
      await tester.tap(find.text('open b detail'));
      await tester.pumpAndSettle();
      await _tapTab(tester, 'Tab A');
      await _tapTab(tester, 'Tab B');
      expect(find.text('b detail'), findsOneWidget);
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.popped,
      );
      await tester.pumpAndSettle();
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('a root'), findsOneWidget);
    });

    testWidgets('works without ShellBackScope via location fallback',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig:
              _shellRouter(key, initialLocation: '/c', withScope: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('a root'), findsOneWidget);
    });

    testWidgets('dialog inside a branch closes before switching',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: _shellRouter(key, initialLocation: '/b'),
        ),
      );
      await tester.pumpAndSettle();
      final branchContext = tester.element(find.text('b root'));
      unawaited(showDialog<void>(
        context: branchContext,
        useRootNavigator: false,
        builder: (_) => const AlertDialog(content: Text('branch dialog')),
      ));
      await tester.pumpAndSettle();
      expect(find.text('branch dialog'), findsOneWidget);

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.modalClosed,
      );
      await tester.pumpAndSettle();
      expect(find.text('branch dialog'), findsNothing);
      expect(find.text('b root'), findsOneWidget);
    });

    testWidgets('offstage branch guard does not veto', (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: _shellRouter(key, guardBranchB: true),
        ),
      );
      await tester.pumpAndSettle();
      await _tapTab(tester, 'Tab B');
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.guardVetoed,
      );
      await tester.pumpAndSettle();
      expect(find.text('b root'), findsOneWidget);

      await _tapTab(tester, 'Tab A');
      // The dirty guard is now in an offstage branch: home root
      // exit policy applies instead of a veto.
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.exitPrompted,
      );
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('ShellBackPolicy.history', () {
    testWidgets('walks tab visits in reverse order', (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.history(),
      );
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: _shellRouter(key)),
      );
      await tester.pumpAndSettle();
      await _tapTab(tester, 'Tab B');
      await _tapTab(tester, 'Tab C');
      expect(find.text('c root'), findsOneWidget);

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('b root'), findsOneWidget);

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('a root'), findsOneWidget);

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.exitPrompted,
      );
      await tester.pump(const Duration(seconds: 3));
    });

    // The documented history() contract: reverse visit order
    // comes first, even at the home branch root. Visiting
    // 0 -> 1 and tapping back to tab 0 does not arm the exit
    // policy; back switches to the previously visited tab, and
    // only once the visit history is exhausted does the
    // ExitPolicy run. (backToHomeBranch exits-policy at the
    // home root immediately instead.)
    testWidgets('at home root, walks history before exit policy',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.history(),
      );
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: _shellRouter(key)),
      );
      await tester.pumpAndSettle();
      await _tapTab(tester, 'Tab B');
      await _tapTab(tester, 'Tab A');
      expect(find.text('a root'), findsOneWidget);

      // Home root, but history is not exhausted: switch to the
      // previously visited branch instead of prompting to exit.
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('b root'), findsOneWidget);

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('a root'), findsOneWidget);

      // History exhausted: now the exit policy runs.
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.exitPrompted,
      );
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('dispose clears shell registration and visit history',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.history(),
      );
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: _shellRouter(key)),
      );
      await tester.pumpAndSettle();
      await _tapTab(tester, 'Tab B');
      await _tapTab(tester, 'Tab C');
      expect(find.text('c root'), findsOneWidget);

      // Dispose must reset the shell registry: after
      // re-initializing (without the scope rebuilding), there
      // is no registered shell or visit history left to walk,
      // so history() falls back to the home branch instead of
      // switching to the stale previously visited tab (B).
      GoRouterBackHandler.dispose();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.history(),
      );
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('a root'), findsOneWidget);
    });

    testWidgets('deep link into a branch falls back home', (tester) async {
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        shellBackPolicy: const ShellBackPolicy.history(),
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: _shellRouter(key, initialLocation: '/c'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.switchedShellBranch,
      );
      await tester.pumpAndSettle();
      expect(find.text('a root'), findsOneWidget);
    });
  });

  testWidgets('ShellBackPolicy.none keeps hierarchy behaviour', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      routeHierarchy: {'/b': '/a'},
      rootRoutes: ['/a'],
    );
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: _shellRouter(key, initialLocation: '/b'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.navigatedToParent,
    );
    await tester.pumpAndSettle();
    expect(find.text('a root'), findsOneWidget);
  });

  testWidgets('plain ShellRoute nested stack pops', (tester) async {
    final key = GlobalKey<NavigatorState>();
    GoRouterBackHandler.initialize(
      navigatorKey: key,
      shellBackPolicy: const ShellBackPolicy.backToHomeBranch(),
      rootRoutes: ['/shell/home'],
    );
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: GoRouter(
          navigatorKey: key,
          initialLocation: '/shell/home',
          routes: [
            ShellRoute(
              builder: (_, __, child) => Scaffold(body: child),
              routes: [
                GoRoute(
                  path: '/shell/home',
                  builder: (context, __) => Scaffold(
                    body: ElevatedButton(
                      onPressed: () => unawaited(context.push('/shell/detail')),
                      child: const Text('shell home'),
                    ),
                  ),
                ),
                GoRoute(
                  path: '/shell/detail',
                  builder: (_, __) =>
                      const Scaffold(body: Text('shell detail')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('shell home'));
    await tester.pumpAndSettle();
    expect(find.text('shell detail'), findsOneWidget);
    expect(
      await GoRouterBackHandler.handleBack(),
      BackDecision.popped,
    );
    await tester.pumpAndSettle();
    expect(find.text('shell home'), findsOneWidget);
  });

  group('PopScope findings', () {
    testWidgets('drawer closes despite PopScope(canPop: false)',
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
                builder: (_, __) => PopScope(
                  canPop: false,
                  child: Scaffold(
                    key: scaffoldKey,
                    drawer: const Drawer(child: Text('drawer body')),
                    body: const Text('home'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      scaffoldKey.currentState!.openDrawer();
      await tester.pumpAndSettle();
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.modalClosed,
      );
      await tester.pumpAndSettle();
      expect(scaffoldKey.currentState!.isDrawerOpen, isFalse);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('persistent sheet closes despite PopScope(canPop: false)',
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
                builder: (_, __) => PopScope(
                  canPop: false,
                  child: Scaffold(
                    key: scaffoldKey,
                    body: const Text('home'),
                  ),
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
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.modalClosed,
      );
      await tester.pumpAndSettle();
      expect(find.text('sheet body'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('pushed PopScope(canPop: false) route vetoes pop',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      final popInvoked = <bool>[];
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
                builder: (_, __) => const Scaffold(body: Text('home')),
              ),
              GoRoute(
                path: '/form',
                builder: (_, __) => PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, _) => popInvoked.add(didPop),
                  child: const Scaffold(body: Text('form')),
                ),
              ),
            ],
          ),
        ),
      );
      unawaited(GoRouter.of(key.currentContext!).push('/form'));
      await tester.pumpAndSettle();
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.guardVetoed,
      );
      await tester.pumpAndSettle();
      expect(find.text('form'), findsOneWidget);
      expect(popInvoked, [false]);
    });
  });

  group('iOS / web exit behaviour', () {
    testWidgets('iOS never exits and never prompts', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final key = GlobalKey<NavigatorState>();
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        rootRoutes: ['/home'],
        exitPolicy: ExitPolicy.exitImmediately,
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: GoRouter(
            navigatorKey: key,
            initialLocation: '/home',
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, __) => const Scaffold(body: Text('home')),
              ),
            ],
          ),
        ),
      );
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.ignored,
      );

      GoRouterBackHandler.initialize(
        navigatorKey: key,
        rootRoutes: ['/home'],
        exitPolicy: ExitPolicy.confirm,
      );
      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.ignored,
      );
      await tester.pumpAndSettle();
      expect(find.text('Exit App?'), findsNothing);
      expect(find.text('home'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('iOS custom root policy still runs', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final key = GlobalKey<NavigatorState>();
      var calls = 0;
      GoRouterBackHandler.initialize(
        navigatorKey: key,
        rootRoutes: ['/home'],
        exitPolicy: ExitPolicy.custom,
        onRootBack: (_) => calls++,
      );
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: GoRouter(
            navigatorKey: key,
            initialLocation: '/home',
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, __) => const Scaffold(body: Text('home')),
              ),
            ],
          ),
        ),
      );
      await GoRouterBackHandler.handleBack();
      expect(calls, 1);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('BackGuard webBeforeUnload', () {
    testWidgets('arms while dirty, disarms when clean or opted out',
        (tester) async {
      final guardKey = GlobalKey<BackGuardState>();
      Widget app({required bool dirty, bool webBeforeUnload = true}) =>
          MaterialApp(
            home: BackGuard(
              key: guardKey,
              canPop: !dirty,
              webBeforeUnload: webBeforeUnload,
              child: const Scaffold(body: Text('form')),
            ),
          );

      await tester.pumpWidget(app(dirty: true));
      expect(guardKey.currentState!.debugWebBeforeUnloadArmed, isTrue);

      await tester.pumpWidget(app(dirty: false));
      expect(guardKey.currentState!.debugWebBeforeUnloadArmed, isFalse);

      await tester.pumpWidget(app(dirty: true, webBeforeUnload: false));
      expect(guardKey.currentState!.debugWebBeforeUnloadArmed, isFalse);

      await tester.pumpWidget(app(dirty: true));
      expect(guardKey.currentState!.debugWebBeforeUnloadArmed, isTrue);
      // Disposal detaches without error (no leaked listener).
      await tester.pumpWidget(const SizedBox());
      expect(guardKey.currentState, isNull);
    });
  });

  test('ShellBackPolicy value semantics and copyWith', () {
    expect(
      const ShellBackPolicy.backToHomeBranch(homeBranchIndex: 2),
      const ShellBackPolicy.backToHomeBranch(homeBranchIndex: 2),
    );
    expect(
      const ShellBackPolicy.history(),
      isNot(const ShellBackPolicy.none()),
    );
    final config = BackHandlerConfig(
      navigatorKey: GlobalKey<NavigatorState>(),
    );
    expect(config.shellBackPolicy, const ShellBackPolicy.none());
    expect(
      config
          .copyWith(shellBackPolicy: const ShellBackPolicy.history())
          .shellBackPolicy,
      const ShellBackPolicy.history(),
    );
  });
}
