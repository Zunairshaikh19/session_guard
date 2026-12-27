import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:session_guard/session_guard.dart';
import 'package:session_guard_example/main.dart';

void main() {
  Future<void> enterPin(WidgetTester tester, String pin) async {
    for (final digit in pin.split('')) {
      await tester.tap(find.text(digit).last);
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  Future<SessionController> signIn(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = SessionController(config: demoConfig);
    addTearDown(session.dispose);
    await tester.pumpWidget(BankApp(session: session));
    await enterPin(tester, demoPin);
    expect(find.text('PKR 342,910'), findsOneWidget);
    return session;
  }

  testWidgets('a half-filled transfer survives a lock', (tester) async {
    await signIn(tester);
    await tester.tap(find.text('Send money'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Ali Raza');

    await tester.pump(const Duration(seconds: 16));
    expect(find.text('Are you still there?'), findsOneWidget);
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(find.text('Welcome back, Sana'), findsOneWidget);
    expect(find.text('Ali Raza'), findsNothing);

    await enterPin(tester, demoPin);
    expect(find.text('Ali Raza'), findsOneWidget);
  });

  testWidgets('three wrong PINs return to sign-in', (tester) async {
    final session = await signIn(tester);
    await tester.tap(find.text('Send money'));
    await tester.pumpAndSettle();
    session.lock();
    await tester.pumpAndSettle();
    await enterPin(tester, '0000');
    expect(find.text('Wrong PIN. Attempts left: 2'), findsOneWidget);
    await enterPin(tester, '0000');
    await enterPin(tester, '0000');
    expect(
      find.text('Too many wrong PINs. Please sign in again.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });
}
