import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:session_guard/session_guard.dart';

import 'helpers.dart';

void main() {
  late FakeClock clock;

  SessionController create(
    WidgetTester tester, {
    SessionConfig config = testConfig,
    VoidCallback? onWarning,
    VoidCallback? onExtend,
    ValueChanged<SessionEndReason>? onLock,
    ValueChanged<SessionEndReason>? onSignOut,
  }) {
    clock = FakeClock(tester);
    final session = SessionController(
      config: config,
      clock: clock,
      onWarning: onWarning,
      onExtend: onExtend,
      onLock: onLock,
      onSignOut: onSignOut,
    );
    addTearDown(session.dispose);
    return session;
  }

  group('idle', () {
    testWidgets('does nothing until start', (tester) async {
      final session = create(tester);
      await tester.pump(const Duration(hours: 1));
      expect(session.status, SessionStatus.signedOut);
    });

    testWidgets('warns, counts down, then locks', (tester) async {
      final log = <String>[];
      final session = create(
        tester,
        onWarning: () => log.add('warning'),
        onLock: (reason) => log.add('lock ${reason.name}'),
      )..start();

      await tester.pump(const Duration(seconds: 39));
      expect(session.status, SessionStatus.active);
      await tester.pump(const Duration(seconds: 1));
      expect(session.status, SessionStatus.warning);
      expect(session.timeLeft.value, const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 5));
      expect(session.timeLeft.value, const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 15));
      expect(session.status, SessionStatus.locked);
      expect(session.endReason, SessionEndReason.idle);
      expect(log, ['warning', 'lock idle']);
    });

    testWidgets('countdown shows every second once', (tester) async {
      final session = create(tester)..start();
      final ticks = <int>[];
      session.timeLeft.addListener(
        () => ticks.add(session.timeLeft.value.inSeconds),
      );
      await tester.pump(const Duration(seconds: 60));
      expect(ticks, List.generate(20, (i) => 20 - i));
    });

    testWidgets('activity restarts the timer', (tester) async {
      final session = create(tester)..start();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 30));
        session.recordActivity();
      }
      expect(session.status, SessionStatus.active);
      await tester.pump(const Duration(seconds: 40));
      expect(session.status, SessionStatus.warning);
    });

    testWidgets('activity does not dismiss the warning by default', (
      tester,
    ) async {
      final session = create(tester)..start();
      await tester.pump(const Duration(seconds: 45));
      session.recordActivity();
      expect(session.status, SessionStatus.warning);
      await tester.pump(const Duration(seconds: 15));
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('anyActivityExtends lets it', (tester) async {
      final session = create(
        tester,
        config: const SessionConfig(
          idleTimeout: Duration(seconds: 60),
          warningDuration: Duration(seconds: 20),
          anyActivityExtends: true,
        ),
      )..start();
      await tester.pump(const Duration(seconds: 45));
      session.recordActivity();
      expect(session.status, SessionStatus.active);
    });

    testWidgets('extend gives a full timeout', (tester) async {
      var extended = 0;
      final session = create(tester, onExtend: () => extended++)..start();
      await tester.pump(const Duration(seconds: 50));
      session.extend();
      expect(session.status, SessionStatus.active);
      expect(extended, 1);
      await tester.pump(const Duration(seconds: 39));
      expect(session.status, SessionStatus.active);
      await tester.pump(const Duration(seconds: 1));
      expect(session.status, SessionStatus.warning);
    });

    testWidgets('zero warning locks directly', (tester) async {
      var warned = false;
      final session = create(
        tester,
        config: const SessionConfig(
          idleTimeout: seconds10,
          warningDuration: Duration.zero,
        ),
        onWarning: () => warned = true,
      )..start();
      await tester.pump(seconds10);
      expect(session.status, SessionStatus.locked);
      expect(warned, isFalse);
    });

    testWidgets('a touch that beats a late timer cannot revive the session', (
      tester,
    ) async {
      final session = create(tester)..start();
      clock.bothShift = const Duration(minutes: 10);
      session.recordActivity();
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('extend after the deadline locks instead', (tester) async {
      final session = create(tester)..start();
      await tester.pump(const Duration(seconds: 45));
      clock.bothShift = const Duration(minutes: 10);
      session.extend();
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('rejects a warning as long as the timeout', (tester) async {
      expect(
        () => create(
          tester,
          config: const SessionConfig(
            idleTimeout: seconds10,
            warningDuration: seconds10,
          ),
        ),
        throwsArgumentError,
      );
    });

    testWidgets('a new config applies to the running session', (tester) async {
      final session = create(tester)..start();
      await tester.pump(const Duration(seconds: 30));
      session.config = const SessionConfig(
        idleTimeout: Duration(seconds: 30),
        warningDuration: seconds10,
      );
      expect(session.status, SessionStatus.locked);
    });
  });

  group('background', () {
    const config = SessionConfig(
      idleTimeout: Duration(minutes: 5),
      warningDuration: Duration(minutes: 1),
      backgroundTimeout: Duration(seconds: 30),
    );

    testWidgets('locks after the timeout when timers were asleep', (
      tester,
    ) async {
      final session = create(tester, config: config)..start();
      await background(tester);
      clock.wallShift = const Duration(seconds: 31);
      await foreground(tester);
      expect(session.status, SessionStatus.locked);
      expect(session.endReason, SessionEndReason.background);
    });

    testWidgets('is locked by the first state on the way back', (tester) async {
      final session = create(tester, config: config)..start();
      await background(tester);
      clock.wallShift = const Duration(seconds: 31);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(session.status, SessionStatus.locked);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('a short trip away is fine and does not add up', (
      tester,
    ) async {
      final session = create(tester, config: config)..start();
      for (var i = 0; i < 3; i++) {
        await background(tester);
        await tester.pump(const Duration(seconds: 20));
        await foreground(tester);
        session.recordActivity();
      }
      await tester.pump(const Duration(seconds: 60));
      expect(session.status, SessionStatus.active);
    });

    testWidgets('zero locks at once', (tester) async {
      final session = create(
        tester,
        config: const SessionConfig(backgroundTimeout: Duration.zero),
      )..start();
      await background(tester);
      expect(session.status, SessionStatus.locked);
      await foreground(tester);
    });

    testWidgets('a system dialog is not the background', (tester) async {
      final session = create(
        tester,
        config: const SessionConfig(backgroundTimeout: Duration.zero),
      )..start();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(session.status, SessionStatus.active);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(session.status, SessionStatus.active);
    });

    testWidgets('without a background timeout, away time counts as idle', (
      tester,
    ) async {
      final session = create(tester)..start();
      await background(tester);
      clock.wallShift = const Duration(seconds: 61);
      await foreground(tester);
      expect(session.endReason, SessionEndReason.idle);
    });
  });

  group('clock', () {
    testWidgets('setting the clock back does not buy time', (tester) async {
      final session = create(tester)..start();
      await tester.pump(const Duration(seconds: 30));
      clock.wallShift = const Duration(hours: -3);
      await tester.pump(const Duration(seconds: 30));
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('nor does setting it back before a sleep', (tester) async {
      final session = create(tester)..start();
      clock.wallShift = const Duration(hours: -3);
      await background(tester);
      clock.wallShift += const Duration(seconds: 61);
      await foreground(tester);
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('frequent activity does not speed time up', (tester) async {
      final session = create(tester)..start();
      for (var i = 0; i < 2000; i++) {
        await tester.pump(const Duration(milliseconds: 5));
        session.recordActivity();
      }
      await tester.pump(const Duration(seconds: 39));
      expect(session.status, SessionStatus.active);
      await tester.pump(const Duration(seconds: 1));
      expect(session.status, SessionStatus.warning);
    });
  });

  group('maxDuration', () {
    const config = SessionConfig(
      idleTimeout: Duration(seconds: 60),
      warningDuration: Duration(seconds: 20),
      maxDuration: Duration(seconds: 90),
    );

    testWidgets('locks even an active user', (tester) async {
      final session = create(tester, config: config)..start();
      for (var i = 0; i < 9; i++) {
        session.recordActivity();
        await tester.pump(seconds10);
      }
      expect(session.status, SessionStatus.locked);
      expect(session.endReason, SessionEndReason.maxDuration);
    });

    testWidgets('starts again after unlocking', (tester) async {
      final session = create(tester, config: config)..start();
      await tester.pump(const Duration(seconds: 60));
      await session.tryUnlock(() => true);
      await tester.pump(const Duration(seconds: 35));
      expect(session.status, SessionStatus.active);
    });
  });

  group('hold', () {
    testWidgets('pauses every timeout, then gives a full one', (tester) async {
      final session = create(
        tester,
        config: const SessionConfig(
          idleTimeout: Duration(seconds: 60),
          warningDuration: Duration(seconds: 20),
          backgroundTimeout: seconds10,
        ),
      )..start();
      final hold = session.hold();
      await background(tester);
      await tester.pump(const Duration(seconds: 100));
      expect(session.status, SessionStatus.active);
      await foreground(tester);
      hold
        ..release()
        ..release();
      expect(session.isHeld, isFalse);
      await tester.pump(const Duration(seconds: 39));
      expect(session.status, SessionStatus.active);
      await tester.pump(const Duration(seconds: 21));
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('ends at its limit', (tester) async {
      final session = create(tester)..start();
      final hold = session.hold(limit: const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 30));
      expect(hold.isActive, isFalse);
      await tester.pump(const Duration(seconds: 60));
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('time asleep past the limit still counts', (tester) async {
      final session = create(tester)..start();
      final hold = session.hold(limit: const Duration(seconds: 30));
      clock.wallShift = const Duration(minutes: 10);
      hold.release();
      expect(session.status, SessionStatus.locked);
    });

    testWidgets('defers maxDuration', (tester) async {
      final session = create(
        tester,
        config: const SessionConfig(
          idleTimeout: Duration(seconds: 60),
          warningDuration: Duration(seconds: 20),
          maxDuration: Duration(seconds: 30),
        ),
      )..start();
      final hold = session.hold();
      await tester.pump(const Duration(seconds: 50));
      expect(session.status, SessionStatus.active);
      hold.release();
      expect(session.endReason, SessionEndReason.maxDuration);
    });

    testWidgets('waits for every hold', (tester) async {
      final session = create(tester)..start();
      final first = session.hold();
      final second = session.hold();
      first.release();
      await tester.pump(const Duration(seconds: 90));
      expect(session.status, SessionStatus.active);
      second.release();
    });

    testWidgets('closes the warning', (tester) async {
      final session = create(tester)..start();
      await tester.pump(const Duration(seconds: 45));
      final hold = session.hold();
      expect(session.status, SessionStatus.active);
      hold.release();
    });

    testWidgets('cannot be taken while locked', (tester) async {
      final session = create(tester)
        ..start()
        ..lock();
      expect(session.hold().isActive, isFalse);
      expect(session.isHeld, isFalse);
    });

    testWidgets('holdWhile releases after an error', (tester) async {
      final session = create(tester)..start();
      await expectLater(
        session.holdWhile<void>(() async => throw StateError('declined')),
        throwsStateError,
      );
      expect(session.isHeld, isFalse);
    });
  });

  group('tryUnlock', () {
    testWidgets('unlocks and resets attempts', (tester) async {
      final session = create(tester)
        ..start()
        ..lock();
      expect(await session.tryUnlock(() => false), UnlockResult.rejected);
      expect(session.attemptsLeft, 4);
      expect(await session.tryUnlock(() => true), UnlockResult.unlocked);
      expect(session.status, SessionStatus.active);
      expect(session.endReason, isNull);
      expect(session.attemptsLeft, 5);
    });

    testWidgets('signs out after the last attempt', (tester) async {
      final reasons = <SessionEndReason>[];
      final session = create(tester, onSignOut: reasons.add)
        ..start()
        ..lock();
      for (var i = 0; i < 4; i++) {
        expect(await session.tryUnlock(() => false), UnlockResult.rejected);
      }
      expect(await session.tryUnlock(() => false), UnlockResult.signedOut);
      expect(session.status, SessionStatus.signedOut);
      expect(reasons, [SessionEndReason.tooManyAttempts]);
    });

    testWidgets('an exception does not use an attempt', (tester) async {
      final session = create(tester)
        ..start()
        ..lock();
      await expectLater(
        session.tryUnlock(() => throw TimeoutException('offline')),
        throwsA(isA<TimeoutException>()),
      );
      expect(session.attemptsLeft, 5);
      expect(await session.tryUnlock(() => true), UnlockResult.unlocked);
    });

    testWidgets('ignores a second check while one is running', (tester) async {
      final session = create(tester)
        ..start()
        ..lock();
      final check = Completer<bool>();
      final first = session.tryUnlock(() => check.future);
      expect(await session.tryUnlock(() => true), UnlockResult.ignored);
      check.complete(true);
      expect(await first, UnlockResult.unlocked);
    });

    testWidgets('a late success cannot undo a sign-out', (tester) async {
      final session = create(tester)
        ..start()
        ..lock();
      final check = Completer<bool>();
      final result = session.tryUnlock(() => check.future);
      session.signOut();
      check.complete(true);
      expect(await result, UnlockResult.ignored);
      expect(session.status, SessionStatus.signedOut);
    });
  });

  testWidgets('a failing onLock callback still locks', (tester) async {
    final session = create(tester, onLock: (_) => throw StateError('oops'))
      ..start();
    var notified = false;
    session.addListener(() => notified = true);
    expect(session.lock, throwsStateError);
    expect(session.status, SessionStatus.locked);
    expect(notified, isTrue);
  });
}
