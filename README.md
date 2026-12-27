# session_guard

Inactivity timeout for banking-style Flutter apps. It warns the user with a
countdown, locks the app in place, and after re-login puts them back exactly
where they were, with half-filled forms intact.

![A half-filled transfer, the countdown warning, the lock screen, and the same transfer after unlocking](docs/screens.png)

## What it does

- **Warns before locking.** A countdown dialog offers "Stay signed in" and
  "Sign out". You can restyle it, translate it or replace it.
- **Locks in place.** The lock screen covers every page, dialog and bottom
  sheet. The app stays in memory behind it, but is not painted and cannot be
  reached by touch, keyboard, screen reader or the Android back button.
- **Brings users back.** Pages, typed text, focus and cursor position are
  restored after unlocking.
- **Counts all kinds of activity.** Touch, mouse, trackpad, hardware keys,
  typing on the on-screen keyboard, and screen reader actions.
- **Times the background too.** The app can lock after a set time away, and it
  is already locked in the first frame when the user returns.
- **Cannot be fooled by the clock.** Setting the phone's time back does not
  extend a session.
- **Waits for payments.** A hold pauses the timeouts while money is being sent,
  and ends by itself if you forget to release it.
- **Limits wrong PINs.** The user is signed out after too many failed attempts.

It does not take over authentication. You supply the PIN, password or biometric
check. It works with Material, Cupertino or custom apps.

## Install

It is not on pub.dev yet, so add it from GitHub:

```yaml
dependencies:
  session_guard:
    git: https://github.com/Zunairshaikh19/session_guard.git
```

It needs Flutter 3.32 or newer.

## Use

Create the controller before `runApp`, then add the guard in your app's
`builder`:

```dart
void main() {
  final session = SessionController(
    config: const SessionConfig(
      idleTimeout: Duration(minutes: 5),
      warningDuration: Duration(minutes: 1), // the last minute of the five
      backgroundTimeout: Duration(seconds: 30),
    ),
    onExtend: api.refreshSession,
    onLock: (reason) => tokens.clear(),
  );

  runApp(
    MaterialApp(
      builder: (context, child) => SessionGuard(
        controller: session,
        lockBuilder: (context, session) => PinScreen(session: session),
        child: child!,
      ),
      home: const HomeScreen(),
    ),
  );
}
```

Start timing once the user signs in:

```dart
session.start();
```

On your lock screen, pass your own check to `tryUnlock`:

```dart
final result = await session.tryUnlock(() => api.checkPin(pin));

if (result == UnlockResult.rejected) {
  showError('Wrong PIN. Attempts left: ${session.attemptsLeft}');
}
```

If the check throws, for example because the phone is offline, no attempt is
used up and the error reaches your code.

### Don't lock during a payment

```dart
await session.holdWhile(() => api.sendMoney(transfer));
```

### Read the session anywhere

```dart
final session = SessionGuard.of(context);
session.lock();    // lock now
session.signOut(); // end the session
```

`SessionController` is a `ChangeNotifier`. Listen to it to show your sign-in
page when `status` becomes `SessionStatus.signedOut`.

## Settings

| `SessionConfig` | Default | Meaning |
| --- | --- | --- |
| `idleTimeout` | 5 minutes | Idle time before the app locks |
| `warningDuration` | 1 minute | How long before the lock the warning shows |
| `backgroundTimeout` | none | Time away before the app locks. Zero locks at once |
| `maxDuration` | none | Longest session, even for an active user |
| `maxUnlockAttempts` | 5 | Wrong attempts before the user is signed out |
| `anyActivityExtends` | false | Whether any tap dismisses the warning |

Change the warning with `warningStyle` and `warningStrings`, or replace it with
`warningBuilder`.

## Good to know

- This protects an unattended phone. Your server still has to expire its own
  sessions and tokens.
- Session state is kept in memory. If the system closes the app, treat the user
  as signed out on the next start.
- It does not block screenshots or hide the app in the recent-apps view.
- Taps inside a web view are invisible to Flutter. Call
  `session.recordActivity()` for those.

## Example

[`example/`](example) is the small banking app in the screenshots. It uses short
timings: a warning after 15 seconds and a lock 15 seconds later. The PIN is
1234.

```sh
cd example
flutter run
```

## Similar packages

[local_session_timeout](https://pub.dev/packages/local_session_timeout) and
[idle_logout](https://pub.dev/packages/idle_logout) tell your app when time is
up and leave the rest to you. Choose one of those if a callback is all you need.

## License

MIT. The example bundles the Inter font under the
[SIL Open Font License](example/fonts/LICENSE.txt).
