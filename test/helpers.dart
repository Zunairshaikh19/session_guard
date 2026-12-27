import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:session_guard/session_guard.dart';

/// Follows the test's fake time, with knobs for sleep and clock changes.
class FakeClock extends SessionClock {
  FakeClock(this.tester) : _origin = tester.binding.clock.now();

  final WidgetTester tester;
  final DateTime _origin;

  /// Added to the wall clock only, like a phone asleep or a changed clock.
  Duration wallShift = Duration.zero;

  /// Added to both sources, like time passing while no timer could fire.
  Duration bothShift = Duration.zero;

  @override
  DateTime wallTime() =>
      tester.binding.clock.now().add(wallShift).add(bothShift);

  @override
  Duration monotonicTime() =>
      tester.binding.clock.now().difference(_origin) + bothShift;
}

const testConfig = SessionConfig(
  idleTimeout: Duration(seconds: 60),
  warningDuration: Duration(seconds: 20),
);

const seconds10 = Duration(seconds: 10);

Future<void> background(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

Future<void> foreground(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}
