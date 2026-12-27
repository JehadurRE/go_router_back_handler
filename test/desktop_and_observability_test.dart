import 'dart:async';
import 'dart:ui' show AppExitResponse, PointerDeviceKind;

// ignore: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kBackMouseButton;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:go_router_back_handler/go_router_back_handler.dart';

const _channel = 'com.gorouter.back_handler/back_button';
const _codec = StandardMethodCodec();

/// A two-route app wrapped in [DesktopBackScope]: back from
/// /profile goes to /home through the hierarchy.
Widget _desktopApp(
  GlobalKey<NavigatorState> key, {
  String initialLocation = '/profile',
  bool? scopeShortcuts,
  bool? scopeMouse,
  bool? scopeWindowClose,
  Widget? profileChild,
}) =>
    DesktopBackScope(
      desktopShortcuts: scopeShortcuts,
      mouseBackButton: scopeMouse,
      windowCloseGuard: scopeWindowClose,
      child: MaterialApp.router(
        routerConfig: GoRouter(
          navigatorKey: key,
          initialLocation: initialLocation,
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, __) => const Scaffold(body: Text('home')),
            ),
            GoRoute(
              path: '/profile',
              builder: (_, __) => Scaffold(
                body: profileChild ?? const Text('profile'),
              ),
            ),
          ],
        ),
      ),
    );

void _init(
  GlobalKey<NavigatorState> key, {
  void Function(BackEventInfo event)? onBackEvent,
  bool desktopShortcuts = true,
  bool mouseBackButton = true,
  bool windowCloseGuard = true,
}) {
  GoRouterBackHandler.initialize(
    navigatorKey: key,
    routeHierarchy: {'/profile': '/home'},
    rootRoutes: ['/home'],
    onBackEvent: onBackEvent,
    desktopShortcuts: desktopShortcuts,
    mouseBackButton: mouseBackButton,
    windowCloseGuard: windowCloseGuard,
  );
}

Future<void> _pressCombo(
  WidgetTester tester,
  LogicalKeyboardKey modifier,
  LogicalKeyboardKey key,
) async {
  await tester.sendKeyDownEvent(modifier);
  await tester.sendKeyDownEvent(key);
  await tester.sendKeyUpEvent(key);
  await tester.sendKeyUpEvent(modifier);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(GoRouterBackHandler.dispose);

  group('desktop keyboard shortcuts', () {
    testWidgets('Alt+Left on Windows and Linux goes back', (tester) async {
      for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
        debugDefaultTargetPlatformOverride = platform;
        final key = GlobalKey<NavigatorState>();
        final events = <BackEventInfo>[];
        _init(key, onBackEvent: events.add);
        await tester.pumpWidget(_desktopApp(key));
        await tester.pumpAndSettle();
        expect(find.text('profile'), findsOneWidget);

        await _pressCombo(
          tester,
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.arrowLeft,
        );
        expect(find.text('home'), findsOneWidget, reason: '$platform');
        expect(events, hasLength(1));
        expect(events.single.source, BackEventSource.desktopShortcut);
        expect(events.single.location, '/profile');
        expect(events.single.decision, BackDecision.navigatedToParent);

        await tester.pumpWidget(const SizedBox());
        GoRouterBackHandler.dispose();
      }
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Cmd+[ on macOS goes back; Alt+Left does not', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();

      // Alt+Left is word-jump territory on macOS, not back.
      await _pressCombo(
        tester,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.arrowLeft,
      );
      expect(find.text('profile'), findsOneWidget);
      expect(events, isEmpty);

      await _pressCombo(
        tester,
        LogicalKeyboardKey.metaLeft,
        LogicalKeyboardKey.bracketLeft,
      );
      expect(find.text('home'), findsOneWidget);
      expect(events.single.source, BackEventSource.desktopShortcut);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets(
        'Alt+Left does not navigate while a TextField is focused '
        '(Windows/Linux), and works again after unfocus', (tester) async {
      for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
        debugDefaultTargetPlatformOverride = platform;
        final key = GlobalKey<NavigatorState>();
        final events = <BackEventInfo>[];
        final focusNode = FocusNode();
        addTearDown(focusNode.dispose);
        _init(key, onBackEvent: events.add);
        await tester.pumpWidget(_desktopApp(
          key,
          profileChild: Column(
            children: [
              const Text('profile'),
              TextField(focusNode: focusNode),
            ],
          ),
        ));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(TextField));
        await tester.pump();
        expect(focusNode.hasPrimaryFocus, isTrue, reason: '$platform');
        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>(),
          isNotNull,
          reason: '$platform',
        );

        // Alt+Left is a caret shortcut while typing: no back
        // navigation and no back event.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('profile'), findsOneWidget, reason: '$platform');
        expect(find.text('home'), findsNothing, reason: '$platform');
        expect(events, isEmpty, reason: '$platform');

        // Once focus leaves the field, the shortcut is back.
        focusNode.unfocus();
        await tester.pump();
        await _pressCombo(
          tester,
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.arrowLeft,
        );
        expect(find.text('home'), findsOneWidget, reason: '$platform');
        expect(events, hasLength(1), reason: '$platform');
        expect(events.single.source, BackEventSource.desktopShortcut);

        await tester.pumpWidget(const SizedBox());
        GoRouterBackHandler.dispose();
      }
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets(
        'Cmd+[ does not navigate while a TextField is focused '
        '(macOS), and works again after unfocus', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(_desktopApp(
        key,
        profileChild: Column(
          children: [
            const Text('profile'),
            TextField(focusNode: focusNode),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(focusNode.hasPrimaryFocus, isTrue);
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>(),
        isNotNull,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.bracketLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.bracketLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('profile'), findsOneWidget);
      expect(find.text('home'), findsNothing);
      expect(events, isEmpty);

      focusNode.unfocus();
      await tester.pump();
      await _pressCombo(
        tester,
        LogicalKeyboardKey.metaLeft,
        LogicalKeyboardKey.bracketLeft,
      );
      expect(find.text('home'), findsOneWidget);
      expect(events, hasLength(1));
      expect(events.single.source, BackEventSource.desktopShortcut);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('plain and over-modified keys are not hijacked',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();

      // ArrowLeft alone, Alt+Right, and Ctrl+Alt+Left all pass
      // through untouched.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await _pressCombo(
        tester,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.arrowRight,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await _pressCombo(
        tester,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.arrowLeft,
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.text('profile'), findsOneWidget);
      expect(events, isEmpty);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('shortcuts are inert on Android and when disabled',
        (tester) async {
      // Android: the scope is a pass-through.
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var key = GlobalKey<NavigatorState>();
      _init(key);
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();
      await _pressCombo(
        tester,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.arrowLeft,
      );
      expect(find.text('profile'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      GoRouterBackHandler.dispose();

      // Disabled in initialize().
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      key = GlobalKey<NavigatorState>();
      _init(key, desktopShortcuts: false);
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();
      await _pressCombo(
        tester,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.arrowLeft,
      );
      expect(find.text('profile'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      GoRouterBackHandler.dispose();

      // Disabled on the scope itself, overriding initialize().
      key = GlobalKey<NavigatorState>();
      _init(key);
      await tester.pumpWidget(_desktopApp(key, scopeShortcuts: false));
      await tester.pumpAndSettle();
      await _pressCombo(
        tester,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.arrowLeft,
      );
      expect(find.text('profile'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Esc closes a dialog naturally, never as back', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(_desktopApp(key, initialLocation: '/home'));
      await tester.pumpAndSettle();
      unawaited(showDialog<void>(
        context: key.currentContext!,
        builder: (_) => const AlertDialog(content: Text('dialog body')),
      ));
      await tester.pumpAndSettle();
      expect(find.text('dialog body'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('dialog body'), findsNothing);
      expect(find.text('home'), findsOneWidget);
      // The scope did not treat Esc as a back press.
      expect(events, isEmpty);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('mouse back button', () {
    Future<void> mouseBack(WidgetTester tester) async {
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      await gesture.down(tester.getCenter(find.text('profile')));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    testWidgets('kBackMouseButton goes back on desktop', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();

      await mouseBack(tester);
      expect(find.text('home'), findsOneWidget);
      expect(events.single.source, BackEventSource.mouseBackButton);
      expect(events.single.decision, BackDecision.navigatedToParent);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('primary click and disabled mouse button do nothing',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      var key = GlobalKey<NavigatorState>();
      _init(key);
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();
      await tester.tap(find.text('profile'));
      await tester.pumpAndSettle();
      expect(find.text('profile'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      GoRouterBackHandler.dispose();

      key = GlobalKey<NavigatorState>();
      _init(key, mouseBackButton: false);
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();
      await mouseBack(tester);
      expect(find.text('profile'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('window-close guard', () {
    Widget guardedApp(
      GlobalKey<NavigatorState> key, {
      required bool dirty,
      FutureOr<bool> Function()? onBack,
      bool? scopeWindowClose,
    }) =>
        _desktopApp(
          key,
          scopeWindowClose: scopeWindowClose,
          profileChild: BackGuard(
            canPop: !dirty,
            onBack: onBack,
            child: const Text('profile'),
          ),
        );

    testWidgets('dirty guard without onBack cancels the close', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(guardedApp(key, dirty: true));
      await tester.pumpAndSettle();

      final response = await tester.binding.handleRequestAppExit();
      expect(response, AppExitResponse.cancel);
      expect(find.text('profile'), findsOneWidget);
      expect(events.single.source, BackEventSource.windowClose);
      expect(events.single.location, '/profile');
      expect(events.single.decision, BackDecision.guardVetoed);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('guard onBack decides: cancel keeps, confirm closes',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      var discardConfirmed = false;
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(guardedApp(
        key,
        dirty: true,
        // True = handled/vetoed (user cancelled the discard
        // prompt); false = user confirmed discarding.
        onBack: () async => !discardConfirmed,
      ));
      await tester.pumpAndSettle();

      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.cancel,
      );
      discardConfirmed = true;
      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.exit,
      );
      expect(
        events.map((event) => event.decision),
        [BackDecision.guardVetoed, BackDecision.exited],
      );
      expect(
        events.every((event) => event.source == BackEventSource.windowClose),
        isTrue,
      );
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('clean guard closes normally with no back event',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(guardedApp(key, dirty: false));
      await tester.pumpAndSettle();

      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.exit,
      );
      expect(events, isEmpty);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('windowCloseGuard: false lets a dirty app close',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final key = GlobalKey<NavigatorState>();
      _init(key, windowCloseGuard: false);
      await tester.pumpWidget(guardedApp(key, dirty: true));
      await tester.pumpAndSettle();

      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.exit,
      );
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('onBackEvent observability', () {
    testWidgets('handleBack and system press report source and location',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      final events = <BackEventInfo>[];
      _init(key, onBackEvent: events.add);
      await tester.pumpWidget(
        _desktopApp(key, initialLocation: '/profile?tab=2'),
      );
      await tester.pumpAndSettle();

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.navigatedToParent,
      );
      await tester.pumpAndSettle();
      expect(events, hasLength(1));
      expect(events.single.source, BackEventSource.handleBack);
      // Location is captured at press time, query included.
      expect(events.single.location, '/profile?tab=2');
      expect(events.single.decision, BackDecision.navigatedToParent);

      // The Android channel path reports systemBack.
      GoRouter.of(key.currentContext!).go('/profile');
      await tester.pumpAndSettle();
      ByteData? reply;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _channel,
        _codec.encodeMethodCall(const MethodCall('onBackPressed')),
        (data) => reply = data,
      );
      await tester.pumpAndSettle();
      expect(_codec.decodeEnvelope(reply!), isTrue);
      expect(events, hasLength(2));
      expect(events.last.source, BackEventSource.systemBack);
      expect(events.last.location, '/profile');
    });

    testWidgets('a throwing observer never changes the decision',
        (tester) async {
      final key = GlobalKey<NavigatorState>();
      final errors = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = previousOnError);
      _init(key, onBackEvent: (_) => throw StateError('analytics down'));
      await tester.pumpWidget(_desktopApp(key));
      await tester.pumpAndSettle();

      expect(
        await GoRouterBackHandler.handleBack(),
        BackDecision.navigatedToParent,
      );
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(errors, hasLength(1));
      expect(errors.single.exception, isA<StateError>());
    });

    test('BackEventInfo value semantics and copyWith clearing', () {
      const event = BackEventInfo(
        source: BackEventSource.desktopShortcut,
        location: '/profile',
        decision: BackDecision.popped,
      );
      expect(
        event,
        const BackEventInfo(
          source: BackEventSource.desktopShortcut,
          location: '/profile',
          decision: BackDecision.popped,
        ),
      );
      expect(event.toString(), contains('desktopShortcut'));

      final config = BackHandlerConfig(
        navigatorKey: GlobalKey<NavigatorState>(),
        onBackEvent: (_) {},
      );
      expect(config.desktopShortcuts, isTrue);
      expect(config.mouseBackButton, isTrue);
      expect(config.windowCloseGuard, isTrue);
      expect(config.copyWith().onBackEvent, isNotNull);
      expect(config.copyWith(onBackEvent: null).onBackEvent, isNull);
      expect(
        config.copyWith(desktopShortcuts: false).desktopShortcuts,
        isFalse,
      );
    });
  });
}
