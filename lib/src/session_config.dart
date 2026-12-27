import 'package:flutter/foundation.dart';
import 'session_controller.dart';

/// Where a session currently stands.
enum SessionStatus {
  /// Nobody is signed in, so nothing is being timed.
  signedOut,

  /// Signed in and in use.
  active,

  /// Signed in but idle, with the countdown showing.
  warning,

  /// Covered by the lock screen until the user signs in again.
  locked,
}

/// Why a session was locked or ended.
enum SessionEndReason {
  /// No activity for [SessionConfig.idleTimeout].
  idle,

  /// In the background for [SessionConfig.backgroundTimeout].
  background,

  /// Signed in for longer than [SessionConfig.maxDuration].
  maxDuration,

  /// Too many failed attempts on the lock screen.
  tooManyAttempts,

  /// The app or the user asked for it.
  manual,
}

/// Timeouts and limits for a session.
@immutable
class SessionConfig {
  /// Creates a configuration. The defaults lock after five idle minutes, with a
  /// warning during the last one.
  const SessionConfig({
    this.idleTimeout = const Duration(minutes: 5),
    this.warningDuration = const Duration(minutes: 1),
    this.backgroundTimeout,
    this.maxDuration,
    this.maxUnlockAttempts = 5,
    this.anyActivityExtends = false,
  }) : assert(maxUnlockAttempts == null || maxUnlockAttempts > 0);

  /// How long the user can be idle before the session locks.
  final Duration idleTimeout;

  /// How long before the lock the warning appears.
  ///
  /// This is the last part of [idleTimeout], not extra time after it. Use
  /// [Duration.zero] to lock without a warning.
  final Duration warningDuration;

  /// How long the app can stay in the background before the session locks.
  ///
  /// [Duration.zero] locks as soon as the app leaves the screen. When null,
  /// time in the background only counts towards [idleTimeout].
  final Duration? backgroundTimeout;

  /// The longest a session can last, however active the user is.
  final Duration? maxDuration;

  /// Failed [SessionController.tryUnlock] calls allowed before the user is
  /// signed out. Null means no limit.
  final int? maxUnlockAttempts;

  /// Whether a tap anywhere dismisses the warning.
  ///
  /// Off by default, so a phone knocked in a pocket does not stay signed in.
  final bool anyActivityExtends;
}
