import 'package:clock/clock.dart';
import 'package:meta/meta.dart';

/// Supplies the two time sources the session timers rely on.
///
/// Neither source is enough alone. The wall clock can be set back by the user,
/// and a stopwatch stops while a phone is in deep sleep.
///
/// The wall clock comes from `package:clock`, so `tester.pump` moves it in
/// widget tests and you rarely need to override this.
class SessionClock {
  /// Creates a clock backed by the system.
  SessionClock() : _stopwatch = Stopwatch()..start();

  final Stopwatch _stopwatch;

  /// The current wall-clock time.
  DateTime wallTime() => clock.now();

  /// Time counted by a source the user cannot change.
  Duration monotonicTime() => _stopwatch.elapsed;
}

/// A single timeline that never runs backwards, built from a [SessionClock].
@internal
class SessionTimeline {
  /// Starts the timeline at zero.
  SessionTimeline(this._clock)
    : _wallAnchor = _clock.wallTime(),
      _monotonicAnchor = _clock.monotonicTime();

  static const Duration _tolerance = Duration(seconds: 1);

  final SessionClock _clock;
  DateTime _wallAnchor;
  Duration _monotonicAnchor;
  Duration _base = Duration.zero;
  Duration _last = Duration.zero;

  /// Time since the timeline started, taking whichever source moved further.
  Duration now() {
    final wall = _clock.wallTime();
    final monotonic = _clock.monotonicTime();
    final wallDelta = wall.difference(_wallAnchor);
    final monotonicDelta = monotonic - _monotonicAnchor;
    final current =
        _base + (wallDelta > monotonicDelta ? wallDelta : monotonicDelta);
    if (current > _last) _last = current;

    // Once the sources disagree, the one that fell behind would hide any later
    // sleep or clock change, so measure both from here again.
    if ((wallDelta - monotonicDelta).abs() > _tolerance) {
      _base = _last;
      _wallAnchor = wall;
      _monotonicAnchor = monotonic;
    }
    return _last;
  }
}
