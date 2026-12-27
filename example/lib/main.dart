import 'package:material_ui/material_ui.dart';
import 'package:session_guard/session_guard.dart';

import 'home_screen.dart';
import 'pin_screen.dart';
import 'theme.dart';

/// Short timings, so the whole flow can be seen in half a minute.
const demoConfig = SessionConfig(
  idleTimeout: Duration(seconds: 30),
  warningDuration: Duration(seconds: 15),
  backgroundTimeout: Duration(seconds: 10),
  maxDuration: Duration(minutes: 30),
  maxUnlockAttempts: 3,
);

const demoPin = '1234';

/// Stands in for a call to the bank's server.
Future<bool> checkPin(String pin) async {
  await Future<void>.delayed(const Duration(milliseconds: 400));
  return pin == demoPin;
}

void main() {
  // Created before runApp, so it hears the Android back button first.
  final session = SessionController(config: demoConfig);
  runApp(BankApp(session: session));
}

class BankApp extends StatefulWidget {
  const BankApp({super.key, required this.session});

  final SessionController session;

  @override
  State<BankApp> createState() => _BankAppState();
}

class _BankAppState extends State<BankApp> {
  final _navigator = GlobalKey<NavigatorState>();

  SessionController get _session => widget.session;
  late bool _signedIn = _session.status != SessionStatus.signedOut;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChange);
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChange);
    super.dispose();
  }

  void _onSessionChange() {
    final signedIn = _session.status != SessionStatus.signedOut;
    if (signedIn == _signedIn) return;
    // Drop every page of the old session before the sign-in page shows.
    if (!signedIn) _navigator.currentState?.popUntil((route) => route.isFirst);
    setState(() => _signedIn = signedIn);
  }

  String get _signInMessage => switch (_session.endReason) {
    SessionEndReason.tooManyAttempts =>
      'Too many wrong PINs. Please sign in again.',
    SessionEndReason.manual => 'You have signed out.',
    _ => 'Enter your PIN to sign in',
  };

  static String _lockMessage(SessionEndReason? reason) => switch (reason) {
    SessionEndReason.background => 'Locked while you were away',
    SessionEndReason.maxDuration => 'Please confirm it is still you',
    SessionEndReason.manual => 'You locked the app',
    _ => 'Locked because you were inactive',
  };

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Juniper Bank',
      debugShowCheckedModeBanner: false,
      theme: bankTheme,
      navigatorKey: _navigator,
      builder: (context, child) => SessionGuard(
        controller: _session,
        warningStyle: SessionWarningStyle.light.copyWith(
          accent: BankColors.green,
          text: BankColors.ink,
          mutedText: BankColors.muted,
          track: BankColors.line,
          fontFamily: 'Inter',
        ),
        lockBuilder: (context, session) => PinScreen(
          title: 'Welcome back, Sana',
          message: _lockMessage(session.endReason),
          onSubmit: (pin) async {
            final result = await session.tryUnlock(() => checkPin(pin));
            return switch (result) {
              UnlockResult.rejected =>
                'Wrong PIN. Attempts left: ${session.attemptsLeft}',
              _ => null,
            };
          },
          onSignOut: session.signOut,
        ),
        child: child!,
      ),
      home: _signedIn
          ? HomeScreen(session: _session)
          : PinScreen(
              title: 'Juniper Bank',
              message: _signInMessage,
              onSubmit: (pin) async {
                if (!await checkPin(pin)) return 'Wrong PIN';
                _session.start();
                return null;
              },
            ),
    );
  }
}
