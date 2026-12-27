import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import 'session_clock.dart';
import 'session_config.dart';

/// What happened to a [SessionController.tryUnlock] call.
enum UnlockResult {
  /// The check passed and the session is active again.
  unlocked,

  /// The check failed and the user can try again.
  rejected,

  /// The check failed for the last allowed time, so the user was signed out.
  signedOut,

  /// Another check was running, or the session was no longer locked.
  ignored,
}

/// Pauses every timeout until it is released.
///
/// Get one from [SessionController.hold].
class SessionHold {
  SessionHold._(this._controller, this._endsAt);

  final SessionController _controller;
  final Duration _endsAt;

  /// Whether the timeouts are still paused by this hold.
  bool get isActive => _controller._holds.contains(this);

  /// Ends the hold. The user gets a full [SessionConfig.idleTimeout] again.
  ///
  /// Calling it twice is harmless.
  void release() => _controller._release(this);
}

/// Tracks whether a signed-in user is still there.
///
/// Create it before the app widget, such as in `main`. It then hears the
/// Android back button before the app's own navigator does, and can stop it
/// from closing pages behind the lock screen.
class SessionController extends ChangeNotifier with WidgetsBindingObserver {
  /// Creates a controller. Timing begins at [start].
  SessionController({
    SessionConfig config = const SessionConfig(),
    this.onWarning,
    this.onExtend,
    this.onLock,
    this.onSignOut,
    SessionClock? clock,
  }) : _config = config,
       _timeline = SessionTimeline(clock ?? SessionClock()),
       _timeLeft = ValueNotifier<Duration>(config.idleTimeout) {
    _check(config);
    WidgetsFlutterBinding.ensureInitialized().addObserver(this);
  }

  /// Called when the countdown appears.
  final VoidCallback? onWarning;

  /// Called when the user chooses to stay signed in. A good place to refresh
  /// the server session.
  final VoidCallback? onExtend;

  /// Called when the session locks. A good place to drop access tokens.
  final ValueChanged<SessionEndReason>? onLock;

  /// Called when the session ends, before the lock layer is removed.
  final ValueChanged<SessionEndReason>? onSignOut;

  final SessionTimeline _timeline;
  final ValueNotifier<Duration> _timeLeft;
  final Set<SessionHold> _holds = <SessionHold>{};

  SessionConfig _config;
  SessionStatus _status = SessionStatus.signedOut;
  SessionEndReason? _endReason;
  Duration _startedAt = Duration.zero;
  Duration _lastActivityAt = Duration.zero;
  Duration? _backgroundedAt;
  Timer? _timer;
  int _failedAttempts = 0;
  bool _verifying = false;
  bool _disposed = false;

  /// Handles back presses while the app is covered. Set by the guard widget.
  @internal
  VoidCallback? onBackWhileCovered;

  /// Where the session currently stands.
  SessionStatus get status => _status;

  /// Why the session last locked or ended, or null while it is running.
  SessionEndReason? get endReason => _endReason;

  /// Time until the session locks from inactivity.
  ///
  /// It ticks once a second during the warning and is not updated otherwise.
  /// It is separate from the controller so a countdown does not rebuild
  /// everything that listens for [status].
  ValueListenable<Duration> get timeLeft => _timeLeft;

  /// Attempts left on the lock screen, or null when there is no limit.
  int? get attemptsLeft {
    final limit = _config.maxUnlockAttempts;
    return limit == null ? null : limit - _failedAttempts;
  }

  /// Whether a [hold] is pausing the timeouts.
  bool get isHeld => _holds.isNotEmpty;

  /// The timeouts in use. Changing them applies to the running session.
  SessionConfig get config => _config;
  set config(SessionConfig value) {
    _check(value);
    _config = value;
    _evaluate();
  }

  static void _check(SessionConfig config) {
    if (config.warningDuration >= config.idleTimeout) {
      throw ArgumentError.value(
        config.warningDuration,
        'warningDuration',
        'is part of idleTimeout, so it must be shorter',
      );
    }
  }

  bool get _isRunning =>
      _status == SessionStatus.active || _status == SessionStatus.warning;

  bool get _isCovered =>
      _status == SessionStatus.warning || _status == SessionStatus.locked;

  /// Starts a new session. Call it after the user signs in.
  void start() {
    final now = _timeline.now();
    _holds.clear();
    _failedAttempts = 0;
    _startedAt = now;
    _lastActivityAt = now;
    if (_backgroundedAt != null) _backgroundedAt = now;
    _endReason = null;
    _setStatus(SessionStatus.active);
    _evaluate();
  }

  /// Notes that the user did something.
  ///
  /// The guard widget calls this for touches, keys, typing and screen reader
  /// actions. Call it yourself for activity Flutter cannot see, such as taps
  /// inside a web view.
  void recordActivity() {
    // Timers can fire late, so check that this touch did not arrive after the
    // session should already have locked.
    if (_isRunning && _isOverdue) _evaluate();
    if (_status == SessionStatus.active) {
      _lastActivityAt = _timeline.now();
    } else if (_status == SessionStatus.warning && _config.anyActivityExtends) {
      extend();
    }
  }

  /// Keeps the user signed in and closes the warning.
  void extend() {
    if (!_isRunning) return;
    _evaluate();
    if (!_isRunning) return;
    _lastActivityAt = _timeline.now();
    if (_status == SessionStatus.warning) {
      _setStatus(SessionStatus.active, before: onExtend);
    }
    _evaluate();
  }

  /// Locks the session now.
  void lock() {
    if (_isRunning) _lock(SessionEndReason.manual);
  }

  /// Ends the session and removes the lock layer.
  void signOut() => _signOut(SessionEndReason.manual);

  /// Runs [verify] and unlocks the session when it returns true.
  ///
  /// A false result uses up one of [SessionConfig.maxUnlockAttempts]. An
  /// exception does not, because a network failure says nothing about the
  /// user. It is passed on to the caller.
  Future<UnlockResult> tryUnlock(FutureOr<bool> Function() verify) async {
    if (_status != SessionStatus.locked || _verifying) {
      return UnlockResult.ignored;
    }
    _verifying = true;
    final bool passed;
    try {
      passed = await verify();
    } finally {
      _verifying = false;
    }
    if (_disposed || _status != SessionStatus.locked) {
      return UnlockResult.ignored;
    }
    if (passed) {
      start();
      return UnlockResult.unlocked;
    }
    _failedAttempts++;
    if ((attemptsLeft ?? 1) <= 0) {
      _signOut(SessionEndReason.tooManyAttempts);
      return UnlockResult.signedOut;
    }
    notifyListeners();
    return UnlockResult.rejected;
  }

  /// Pauses every timeout until the returned hold is released.
  ///
  /// Use it when locking would do harm, such as while a payment is being sent.
  /// The hold ends by itself after [limit], so a forgotten one cannot leave the
  /// session open forever. Returns an inactive hold when no session is running.
  SessionHold hold({Duration limit = const Duration(minutes: 2)}) {
    if (_isRunning) _evaluate();
    final now = _timeline.now();
    final hold = SessionHold._(this, now + limit);
    if (!_isRunning) return hold;
    _holds.add(hold);
    _lastActivityAt = now;
    if (_status == SessionStatus.warning) _setStatus(SessionStatus.active);
    _evaluate();
    return hold;
  }

  /// Runs [action] with the timeouts paused, for at most [limit].
  Future<T> holdWhile<T>(
    Future<T> Function() action, {
    Duration limit = const Duration(minutes: 2),
  }) async {
    final current = hold(limit: limit);
    try {
      return await action();
    } finally {
      current.release();
    }
  }

  void _release(SessionHold hold) {
    // A hold that ran out while timers were suspended must end at its limit,
    // not at the moment the app gets round to releasing it.
    _expireHolds();
    if (_holds.contains(hold)) _endHold(hold, _timeline.now());
    _evaluate();
  }

  void _endHold(SessionHold hold, Duration at) {
    _holds.remove(hold);
    if (at > _lastActivityAt) _lastActivityAt = at;
    final backgroundedAt = _backgroundedAt;
    if (backgroundedAt != null && at > backgroundedAt) _backgroundedAt = at;
  }

  void _expireHolds() {
    final now = _timeline.now();
    for (final hold in _holds.toList()) {
      if (now >= hold._endsAt) _endHold(hold, hold._endsAt);
    }
  }

  bool get _isOverdue {
    if (_holds.isNotEmpty) return false;
    final now = _timeline.now();
    final maxDuration = _config.maxDuration;
    return now - _lastActivityAt >=
            _config.idleTimeout - _config.warningDuration ||
        (maxDuration != null && now - _startedAt >= maxDuration);
  }

  /// Works out the status from the recorded times and schedules the next check.
  ///
  /// Everything is derived from timestamps, never from how many timers fired,
  /// because timers stop while a phone is asleep.
  void _evaluate() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || !_isRunning) return;

    _expireHolds();
    final now = _timeline.now();
    if (_holds.isNotEmpty) {
      _schedule(
        _holds
            .map((hold) => hold._endsAt - now)
            .reduce((a, b) => a < b ? a : b),
      );
      return;
    }

    final waits = <Duration>[];

    final maxDuration = _config.maxDuration;
    if (maxDuration != null) {
      final left = maxDuration - (now - _startedAt);
      if (left <= Duration.zero) return _lock(SessionEndReason.maxDuration);
      waits.add(left);
    }

    final backgroundTimeout = _config.backgroundTimeout;
    final backgroundedAt = _backgroundedAt;
    if (backgroundTimeout != null && backgroundedAt != null) {
      final left = backgroundTimeout - (now - backgroundedAt);
      if (left <= Duration.zero) return _lock(SessionEndReason.background);
      waits.add(left);
    }

    final left = _config.idleTimeout - (now - _lastActivityAt);
    if (left <= Duration.zero) return _lock(SessionEndReason.idle);
    if (left <= _config.warningDuration) {
      _timeLeft.value = left;
      // Wake on whole seconds so the countdown never skips a number.
      final untilNextSecond = left.inMicroseconds % 1000000;
      waits.add(
        Duration(
          microseconds: untilNextSecond == 0 ? 1000000 : untilNextSecond,
        ),
      );
    } else {
      waits.add(left - _config.warningDuration);
    }
    _schedule(waits.reduce((a, b) => a < b ? a : b));

    if (left <= _config.warningDuration) {
      if (_status == SessionStatus.active) {
        _setStatus(SessionStatus.warning, before: onWarning);
      }
    } else if (_status == SessionStatus.warning) {
      _setStatus(SessionStatus.active);
    }
  }

  void _schedule(Duration wait) => _timer = Timer(wait, _evaluate);

  void _lock(SessionEndReason reason) {
    _timer?.cancel();
    _holds.clear();
    _endReason = reason;
    _setStatus(SessionStatus.locked, before: () => onLock?.call(reason));
  }

  void _signOut(SessionEndReason reason) {
    if (_status == SessionStatus.signedOut) return;
    _timer?.cancel();
    _holds.clear();
    _endReason = reason;
    _setStatus(SessionStatus.signedOut, before: () => onSignOut?.call(reason));
  }

  void _setStatus(SessionStatus status, {VoidCallback? before}) {
    if (_status == status) return;
    _status = status;
    try {
      before?.call();
    } finally {
      // The callback may have disposed the controller. A failing callback must
      // not stop the lock layer from appearing.
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _backgroundedAt ??= _timeline.now();
        _evaluate();
      case AppLifecycleState.inactive:
      case AppLifecycleState.resumed:
        // On the way back, `inactive` comes first and can already draw a
        // frame, so the check cannot wait for `resumed`.
        if (_backgroundedAt == null) return;
        _evaluate();
        _backgroundedAt = null;
        _evaluate();
    }
  }

  @override
  Future<bool> didPopRoute() async {
    if (!_isCovered) return false;
    onBackWhileCovered?.call();
    return true;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) => _isCovered;

  @override
  void handleCommitBackGesture() {
    if (_isCovered) onBackWhileCovered?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _holds.clear();
    WidgetsBinding.instance.removeObserver(this);
    _timeLeft.dispose();
    super.dispose();
  }
}
