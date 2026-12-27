import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'session_controller.dart';

/// Text shown by [SessionWarning]. Pass translated copies for other languages.
@immutable
class SessionWarningStrings {
  /// Creates the text, in English unless replaced.
  const SessionWarningStrings({
    this.title = 'Are you still there?',
    this.message = _defaultMessage,
    this.stay = 'Stay signed in',
    this.signOut = 'Sign out',
  });

  /// Heading of the dialog.
  final String title;

  /// Explains what happens next, given the seconds left.
  final String Function(int seconds) message;

  /// Label of the button that keeps the session open.
  final String stay;

  /// Label of the button that ends the session.
  final String signOut;

  static String _defaultMessage(int seconds) =>
      'To keep your account safe, we will lock the app in '
      '$seconds ${seconds == 1 ? 'second' : 'seconds'}.';
}

/// Colours and shape of [SessionWarning].
@immutable
class SessionWarningStyle {
  /// Creates a style. Start from [light] or [dark] and change what you need.
  const SessionWarningStyle({
    required this.accent,
    required this.onAccent,
    required this.surface,
    required this.text,
    required this.mutedText,
    required this.track,
    this.barrier = const Color(0x99000000),
    this.fontFamily,
    this.radius = 24,
  });

  /// Button and countdown ring.
  final Color accent;

  /// Text on top of [accent].
  final Color onAccent;

  /// Dialog background.
  final Color surface;

  /// Title and countdown number.
  final Color text;

  /// Message and secondary button.
  final Color mutedText;

  /// The used-up part of the countdown ring.
  final Color track;

  /// Shade over the app behind the dialog.
  final Color barrier;

  /// Font of the dialog. Null uses the app's default text style.
  final String? fontFamily;

  /// Corner radius of the dialog.
  final double radius;

  /// Default style on light backgrounds.
  static const SessionWarningStyle light = SessionWarningStyle(
    accent: Color(0xFF1D4ED8),
    onAccent: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    text: Color(0xFF0F172A),
    mutedText: Color(0xFF475569),
    track: Color(0xFFE2E8F0),
  );

  /// Default style on dark backgrounds.
  static const SessionWarningStyle dark = SessionWarningStyle(
    accent: Color(0xFF93B4FF),
    onAccent: Color(0xFF0B1220),
    surface: Color(0xFF172033),
    text: Color(0xFFF1F5F9),
    mutedText: Color(0xFFB6C2D4),
    track: Color(0xFF2B3750),
  );

  /// Returns a copy with some values replaced.
  SessionWarningStyle copyWith({
    Color? accent,
    Color? onAccent,
    Color? surface,
    Color? text,
    Color? mutedText,
    Color? track,
    Color? barrier,
    String? fontFamily,
    double? radius,
  }) => SessionWarningStyle(
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    surface: surface ?? this.surface,
    text: text ?? this.text,
    mutedText: mutedText ?? this.mutedText,
    track: track ?? this.track,
    barrier: barrier ?? this.barrier,
    fontFamily: fontFamily ?? this.fontFamily,
    radius: radius ?? this.radius,
  );
}

/// The built-in "are you still there?" dialog with a countdown.
///
/// It is drawn with plain widgets, so it works in Material, Cupertino and
/// custom apps alike.
class SessionWarning extends StatelessWidget {
  /// Creates the dialog.
  const SessionWarning({
    super.key,
    required this.controller,
    this.style,
    this.strings = const SessionWarningStrings(),
  });

  /// The session being counted down.
  final SessionController controller;

  /// Colours, or null to follow the system's light or dark setting.
  final SessionWarningStyle? style;

  /// Text of the dialog.
  final SessionWarningStrings strings;

  @override
  Widget build(BuildContext context) {
    final style =
        this.style ??
        (MediaQuery.platformBrightnessOf(context) == Brightness.dark
            ? SessionWarningStyle.dark
            : SessionWarningStyle.light);
    final base = TextStyle(
      fontFamily: style.fontFamily,
      color: style.text,
      decoration: TextDecoration.none,
      fontWeight: FontWeight.w400,
      fontSize: 15,
      height: 1.45,
    );

    return ColoredBox(
      color: style.barrier,
      child: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: strings.title,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: style.surface,
                  borderRadius: BorderRadius.circular(style.radius),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 40,
                      offset: Offset(0, 16),
                    ),
                  ],
                ),
                child: DefaultTextStyle.merge(
                  style: base,
                  textAlign: TextAlign.center,
                  // Large text or landscape can outgrow the screen.
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _Countdown(
                          timeLeft: controller.timeLeft,
                          total: controller.config.warningDuration,
                          strings: strings,
                          style: style,
                        ),
                        const SizedBox(height: 24),
                        _Button(
                          label: strings.stay,
                          onPressed: controller.extend,
                          autofocus: true,
                          background: style.accent,
                          foreground: style.onAccent,
                          focusRing: style.text,
                        ),
                        const SizedBox(height: 4),
                        _Button(
                          label: strings.signOut,
                          onPressed: controller.signOut,
                          foreground: style.mutedText,
                          focusRing: style.text,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({
    required this.timeLeft,
    required this.total,
    required this.strings,
    required this.style,
  });

  final ValueListenable<Duration> timeLeft;
  final Duration total;
  final SessionWarningStrings strings;
  final SessionWarningStyle style;

  /// Screen readers hear the time when the dialog opens and at these points. An
  /// update every second would talk over itself.
  static const List<int> _announceAt = <int>[10, 30];

  int _announced(int seconds, int totalSeconds) {
    for (final mark in _announceAt) {
      if (seconds <= mark && mark < totalSeconds) return mark;
    }
    return totalSeconds;
  }

  static int _ceilSeconds(Duration value) =>
      (value.inMicroseconds / Duration.microsecondsPerSecond).ceil();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: timeLeft,
      builder: (context, left, _) {
        final seconds = _ceilSeconds(left);
        final fraction = total == Duration.zero
            ? 0.0
            : (left.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0);
        return Column(
          children: <Widget>[
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: 96,
                child: CustomPaint(
                  painter: _RingPainter(
                    fraction: fraction,
                    color: style.accent,
                    track: style.track,
                  ),
                  child: Center(
                    child: Text(
                      '$seconds',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 32,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        fontFeatures: <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              strings.title,
              style: const TextStyle(
                fontSize: 20,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              label: strings.message(_announced(seconds, _ceilSeconds(total))),
              excludeSemantics: true,
              child: Text(
                strings.message(seconds),
                style: TextStyle(color: style.mutedText),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 7.0;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, paint..color = track);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      fraction != oldDelegate.fraction ||
      color != oldDelegate.color ||
      track != oldDelegate.track;
}

class _Button extends StatefulWidget {
  const _Button({
    required this.label,
    required this.onPressed,
    required this.foreground,
    required this.focusRing,
    this.background,
    this.autofocus = false,
  });

  final String label;
  final VoidCallback onPressed;
  final Color foreground;
  final Color focusRing;
  final Color? background;
  final bool autofocus;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _highlighted = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (value) => setState(() => _highlighted = value),
      // Work even in apps that replace the default shortcuts.
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: Opacity(
            opacity: _pressed ? 0.75 : 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: widget.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _highlighted
                      ? widget.focusRing
                      : const Color(0x00000000),
                  width: 2,
                ),
              ),
              child: Text(
                widget.label,
                style: TextStyle(
                  color: widget.foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
