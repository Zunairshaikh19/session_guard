import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:session_guard/session_guard.dart';

import 'helpers.dart';

void main() {
  late SessionController session;
  late TextEditingController text;
  late GlobalKey<NavigatorState> navigator;

  PageRoute<void> page(Widget child) => PageRouteBuilder<void>(
    pageBuilder: (_, _, _) => child,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  );

  Widget field(TextEditingController controller, {bool autofocus = false}) =>
      EditableText(
        controller: controller,
        focusNode: FocusNode(),
        autofocus: autofocus,
        style: const TextStyle(fontSize: 14),
        cursorColor: const Color(0xFF000000),
        backgroundCursorColor: const Color(0xFF000000),
      );

  Future<void> pumpApp(
    WidgetTester tester, {
    SessionLockBuilder? lockBuilder,
    SessionConfig config = testConfig,
    double textScale = 1,
  }) async {
    // Created before the app widget, as the documentation asks.
    session = SessionController(config: config, clock: FakeClock(tester));
    addTearDown(session.dispose);
    text = TextEditingController();
    addTearDown(text.dispose);
    navigator = GlobalKey<NavigatorState>();
    final appField = field(text);

    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        navigatorKey: navigator,
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: SessionGuard(
            controller: session,
            lockBuilder:
                lockBuilder ??
                (context, session) => const Center(child: Text('Lock screen')),
            child: child!,
          ),
        ),
        home: Column(children: [const Text('Balance'), appField]),
      ),
    );
    session.start();
    await tester.pump();
  }

  testWidgets('shows the warning, and staying keeps the session', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.pump(const Duration(seconds: 41));
    expect(find.text('Are you still there?'), findsOneWidget);
    expect(find.text('19'), findsOneWidget);

    await tester.tap(find.text('Stay signed in'));
    await tester.pump();
    expect(find.text('Are you still there?'), findsNothing);
    expect(session.status, SessionStatus.active);
  });

  testWidgets('sign out from the warning', (tester) async {
    await pumpApp(tester);
    await tester.pump(const Duration(seconds: 41));
    await tester.tap(find.text('Sign out'));
    await tester.pump();
    expect(session.status, SessionStatus.signedOut);
    expect(find.text('Balance'), findsOneWidget);
  });

  testWidgets(
    'tapping outside the dialog neither extends nor reaches the app',
    (tester) async {
      await pumpApp(tester);
      await tester.pump(const Duration(seconds: 41));
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      expect(session.status, SessionStatus.warning);
      await tester.pump(const Duration(seconds: 20));
      expect(session.status, SessionStatus.locked);
    },
  );

  testWidgets('Enter stays signed in without a mouse', (tester) async {
    await pumpApp(tester);
    await tester.pump(const Duration(seconds: 41));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(session.status, SessionStatus.active);
  });

  testWidgets('locking hides the app but keeps its pages and text', (
    tester,
  ) async {
    await pumpApp(tester);
    navigator.currentState!.push(page(field(text, autofocus: true)));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byType(EditableText).last, 'Rent 500');
    session.lock();
    await tester.pump();

    expect(find.text('Lock screen'), findsOneWidget);
    expect(find.text('Rent 500'), findsNothing);
    expect(find.text('Rent 500', skipOffstage: false), findsWidgets);
    expect(tester.testTextInput.isVisible, isFalse);

    await session.tryUnlock(() => true);
    await tester.pump();
    await tester.pump();
    expect(find.text('Lock screen'), findsNothing);
    expect(find.text('Rent 500'), findsOneWidget);
    expect(navigator.currentState!.canPop(), isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('unlocking puts the text cursor back where it was', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.showKeyboard(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'Rent 500');
    text.selection = const TextSelection.collapsed(offset: 4);
    session.lock();
    await tester.pump();
    // What the web does when a field regains focus.
    text.selection = const TextSelection(baseOffset: 0, extentOffset: 8);
    await session.tryUnlock(() => true);
    await tester.pumpAndSettle();
    expect(text.selection, const TextSelection.collapsed(offset: 4));
  });

  testWidgets('covers routes opened on top of everything', (tester) async {
    await pumpApp(tester);
    navigator.currentState!.push(
      RawDialogRoute<void>(pageBuilder: (_, _, _) => const Text('Card PIN')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Card PIN'), findsOneWidget);
    session.lock();
    await tester.pump();
    expect(find.text('Card PIN'), findsNothing);
  });

  testWidgets('screen readers cannot reach the app while covered', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    expect(find.semantics.byLabel('Balance'), findsOne);
    await tester.pump(const Duration(seconds: 41));
    expect(find.semantics.byLabel('Balance'), findsNothing);
    expect(find.semantics.byLabel('Stay signed in'), findsOne);
    handle.dispose();
  });

  testWidgets('the countdown is announced at set points only', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    final heard = <String>{};
    await tester.pump(const Duration(seconds: 40));
    for (var i = 0; i < 19; i++) {
      final node = find.semantics.byLabel(RegExp('lock the app')).evaluate();
      heard.add(node.single.label);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(heard, hasLength(2));
    expect(heard.first, contains('20 seconds'));
    expect(heard.last, contains('10 seconds'));
    handle.dispose();
  });

  group('lock screen', () {
    testWidgets('can hold a text field and open its own dialogs', (
      tester,
    ) async {
      final pin = TextEditingController();
      addTearDown(pin.dispose);
      final pinField = field(pin, autofocus: true);
      late BuildContext lockContext;
      await pumpApp(
        tester,
        lockBuilder: (context, _) {
          lockContext = context;
          return pinField;
        },
      );
      session.lock();
      await tester.pump();
      await tester.pump();
      tester.testTextInput.enterText('1234');
      expect(pin.text, '1234');

      Navigator.of(
        lockContext,
        rootNavigator: true,
      ).push(page(const Text('Forgot PIN')));
      await tester.pumpAndSettle();
      expect(find.text('Forgot PIN'), findsOneWidget);

      // Back closes that page first.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Forgot PIN'), findsNothing);
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('finds the controller from context', (tester) async {
      SessionController? found;
      await pumpApp(
        tester,
        lockBuilder: (context, _) => Builder(
          builder: (context) {
            found = SessionGuard.of(context);
            return const SizedBox();
          },
        ),
      );
      session.lock();
      await tester.pump();
      expect(found, session);
    });
  });

  group('back', () {
    testWidgets('does not pop pages behind the lock', (tester) async {
      await pumpApp(tester);
      navigator.currentState!.push(page(const Text('Transfer')));
      await tester.pumpAndSettle();
      session.lock();
      await tester.pump();

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      await session.tryUnlock(() => true);
      await tester.pump();
      expect(find.text('Transfer'), findsOneWidget);

      // And works normally again afterwards.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Transfer'), findsNothing);
    });

    testWidgets('disables the predictive gesture of the covered page', (
      tester,
    ) async {
      await pumpApp(tester);
      final route = page(const Text('Transfer'));
      navigator.currentState!.push(route);
      await tester.pumpAndSettle();
      expect(route.popGestureEnabled, isTrue);
      session.lock();
      await tester.pump();
      expect(route.popGestureEnabled, isFalse);
      await session.tryUnlock(() => true);
      await tester.pump();
      expect(route.popGestureEnabled, isTrue);
    });

    testWidgets('keeps the system informed about the app navigator', (
      tester,
    ) async {
      final reported = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            reported.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpApp(tester);
      navigator.currentState!.push(page(const Text('Transfer')));
      await tester.pumpAndSettle();
      session.lock();
      await tester.pumpAndSettle();
      await session.tryUnlock(() => true);
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
      expect(reported.last, isTrue);
    });

    testWidgets('on the warning means stay', (tester) async {
      await pumpApp(tester);
      await tester.pump(const Duration(seconds: 41));
      expect(await tester.binding.handlePopRoute(), isTrue);
      expect(session.status, SessionStatus.active);
    });
  });

  group('activity', () {
    Future<void> expectCounts(
      WidgetTester tester,
      Future<void> Function() act,
    ) async {
      await tester.pump(const Duration(seconds: 35));
      await act();
      await tester.pump(const Duration(seconds: 35));
      expect(session.status, SessionStatus.active);
    }

    testWidgets('touch', (tester) async {
      await pumpApp(tester);
      await expectCounts(tester, () => tester.tapAt(const Offset(200, 400)));
    });

    testWidgets('hardware keys', (tester) async {
      await pumpApp(tester);
      await expectCounts(
        tester,
        () => tester.sendKeyEvent(LogicalKeyboardKey.keyA),
      );
    });

    testWidgets('typing on the on-screen keyboard', (tester) async {
      await pumpApp(tester);
      await tester.showKeyboard(find.byType(EditableText));
      await tester.pump();
      await expectCounts(
        tester,
        () async => tester.testTextInput.enterText('a'),
      );
    });

    testWidgets('screen reader actions', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await expectCounts(tester, () async {
        tester.binding.platformDispatcher.onSemanticsActionEvent!(
          SemanticsActionEvent(
            type: SemanticsAction.scrollUp,
            viewId: tester.view.viewId,
            nodeId: 0,
          ),
        );
      });
      handle.dispose();
    });
  });

  testWidgets('the warning fits a small screen with large text', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 480)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, textScale: 2.5);
    await tester.pump(const Duration(seconds: 41));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    expect(session.status, SessionStatus.signedOut);
  });

  testWidgets('swapping the controller follows the new one', (tester) async {
    Widget build(SessionController controller) => Directionality(
      textDirection: TextDirection.ltr,
      child: SessionGuard(
        controller: controller,
        lockBuilder: (_, _) => const Text('Lock screen'),
        child: const Text('Balance'),
      ),
    );
    final first = SessionController(clock: FakeClock(tester))..start();
    final second = SessionController(clock: FakeClock(tester))
      ..start()
      ..lock();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await tester.pumpWidget(build(first));
    expect(find.text('Lock screen'), findsNothing);
    await tester.pumpWidget(build(second));
    expect(find.text('Lock screen'), findsOneWidget);
  });
}
