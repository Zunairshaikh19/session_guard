import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'session_config.dart';
import 'session_controller.dart';
import 'session_warning.dart';

/// Builds the screen where a locked-out user signs in again.
typedef SessionLockBuilder =
    Widget Function(BuildContext context, SessionController session);

/// Watches for activity and covers the app when the session runs out.
///
/// Put it in the `builder` of your `MaterialApp`, `CupertinoApp` or
/// `WidgetsApp`, so it covers every route, dialog and bottom sheet:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => SessionGuard(
///     controller: session,
///     lockBuilder: (context, session) => const PinScreen(),
///     child: child!,
///   ),
/// );
/// ```
///
/// The app stays in the tree while it is locked, so pages, scroll positions
/// and half-filled forms are still there after the user signs in again.
class SessionGuard extends StatefulWidget {
  /// Creates a guard around [child].
  const SessionGuard({
    super.key,
    required this.controller,
    required this.lockBuilder,
    this.warningBuilder,
    this.warningStyle,
    this.warningStrings = const SessionWarningStrings(),
    required this.child,
  });

  /// The session to watch.
  final SessionController controller;

  /// Builds the re-login screen. Call [SessionController.tryUnlock] from it.
  ///
  /// It gets its own navigator, so it can open dialogs and hold text fields.
  /// The app behind it is not painted, even if this screen is see-through.
  final SessionLockBuilder lockBuilder;

  /// Replaces the built-in [SessionWarning].
  final SessionLockBuilder? warningBuilder;

  /// Colours for the built-in warning.
  final SessionWarningStyle? warningStyle;

  /// Text for the built-in warning.
  final SessionWarningStrings warningStrings;

  /// The app.
  final Widget child;

  /// The controller of the nearest guard.
  static SessionController of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_SessionScope>();
    assert(scope != null, 'No SessionGuard found above this context');
    return scope!.controller;
  }

  @override
  State<SessionGuard> createState() => _SessionGuardState();
}

class _SessionGuardState extends State<SessionGuard> {
  final GlobalKey<NavigatorState> _layerKey = GlobalKey<NavigatorState>();
  final GlobalKey _childKey = GlobalKey();
  final Map<ModalRoute<dynamic>, _BackBlocker> _blockedRoutes =
      <ModalRoute<dynamic>, _BackBlocker>{};

  late SessionStatus _status = widget.controller.status;
  FocusNode? _focusToRestore;
  TextSelection? _selectionToRestore;
  TextEditingController? _typingIn;
  TextEditingValue? _lastTyped;

  SessionController get _session => widget.controller;

  bool get _covered =>
      _status == SessionStatus.warning || _status == SessionStatus.locked;

  @override
  void initState() {
    super.initState();
    _attach(_session);
    HardwareKeyboard.instance.addHandler(_onKey);
    SemanticsBinding.instance.addSemanticsActionListener(_onSemanticsAction);
    FocusManager.instance.addListener(_onFocusChange);
    if (_covered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _covered) _blockBack();
      });
    }
  }

  @override
  void didUpdateWidget(SessionGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != _session) {
      _detach(oldWidget.controller);
      _attach(_session);
      _status = _session.status;
    }
  }

  @override
  void dispose() {
    _detach(_session);
    HardwareKeyboard.instance.removeHandler(_onKey);
    SemanticsBinding.instance.removeSemanticsActionListener(_onSemanticsAction);
    FocusManager.instance.removeListener(_onFocusChange);
    _typingIn?.removeListener(_onTyped);
    _blockedRoutes.clear();
    super.dispose();
  }

  void _attach(SessionController session) {
    session.addListener(_onSessionChange);
    session.onBackWhileCovered = _onBack;
  }

  void _detach(SessionController session) {
    session.removeListener(_onSessionChange);
    if (session.onBackWhileCovered == _onBack) {
      session.onBackWhileCovered = null;
    }
  }

  void _onSessionChange() {
    final wasCovered = _covered;
    if (_session.status == _status) return;
    if (!wasCovered) {
      _focusToRestore = FocusManager.instance.primaryFocus;
      _selectionToRestore = _fieldOf(
        _focusToRestore,
      )?.widget.controller.selection;
    }
    setState(() => _status = _session.status);

    if (_covered && !wasCovered) {
      _blockBack();
    } else if (!_covered && wasCovered) {
      _unblockBack();
      _restoreFocus();
    }
  }

  static EditableTextState? _fieldOf(FocusNode? node) =>
      node?.context?.findAncestorStateOfType<EditableTextState>();

  void _restoreFocus() {
    final focus = _focusToRestore;
    final selection = _selectionToRestore;
    _focusToRestore = null;
    _selectionToRestore = null;
    if (focus == null) return;

    bool canRestore() =>
        mounted && !_covered && (focus.context?.mounted ?? false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!canRestore()) return;
      focus.requestFocus();
      if (selection == null) return;

      // Some platforms select everything in a field that gains focus, so the
      // next key would wipe what the user had typed. Put the cursor back.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (!canRestore()) return;
          final controller = _fieldOf(focus)?.widget.controller;
          if (controller != null && selection.end <= controller.text.length) {
            controller.selection = selection;
          }
        })
        ..scheduleFrame();
    });
  }

  // Back button ---------------------------------------------------------------

  void _onBack() {
    final layer = _layerKey.currentState;
    if (layer != null && layer.canPop()) {
      unawaited(layer.maybePop());
    } else if (_status == SessionStatus.warning) {
      _session.extend();
    }
  }

  /// Stops predictive back gestures from popping pages behind the layer.
  ///
  /// Flutter offers those gestures to every page rather than to the first
  /// taker, so claiming them in the controller is not enough.
  void _blockBack() {
    void visit(Element element) {
      if (element is StatefulElement && element.state is NavigatorState) {
        final navigator = element.state as NavigatorState;
        Route<dynamic>? top;
        navigator.popUntil((route) {
          top = route;
          return true;
        });
        final route = top;
        if (route is ModalRoute<dynamic> &&
            !_blockedRoutes.containsKey(route)) {
          final blocker = _BackBlocker();
          route.registerPopEntry(blocker);
          _blockedRoutes[route] = blocker;
        }
      }
      element.visitChildren(visit);
    }

    _childKey.currentContext?.visitChildElements(visit);
  }

  void _unblockBack() {
    _blockedRoutes
      ..forEach((route, blocker) {
        if (route.isActive) route.unregisterPopEntry(blocker);
      })
      ..clear();
  }

  // Activity ------------------------------------------------------------------

  void _onPointer(PointerEvent _) => _session.recordActivity();

  bool _onKey(KeyEvent _) {
    _session.recordActivity();
    return false;
  }

  void _onSemanticsAction(SemanticsActionEvent event) {
    // Focus moves are sent by the system as well as by the user.
    if (event.type == SemanticsAction.didGainAccessibilityFocus ||
        event.type == SemanticsAction.didLoseAccessibilityFocus) {
      return;
    }
    _session.recordActivity();
  }

  /// On-screen keyboards send text, not key events, so typing is followed
  /// through the focused field instead.
  void _onFocusChange() {
    final controller = _fieldOf(
      FocusManager.instance.primaryFocus,
    )?.widget.controller;
    if (controller == _typingIn) return;
    _typingIn?.removeListener(_onTyped);
    _typingIn = controller?..addListener(_onTyped);
    _lastTyped = controller?.value;
  }

  void _onTyped() {
    final value = _typingIn?.value;
    if (value == _lastTyped) return;
    _lastTyped = value;
    _session.recordActivity();
  }

  // Build ---------------------------------------------------------------------

  Widget _buildLayer(BuildContext context) {
    if (_status == SessionStatus.locked) {
      return widget.lockBuilder(context, _session);
    }
    return widget.warningBuilder?.call(context, _session) ??
        SessionWarning(
          controller: _session,
          style: widget.warningStyle,
          strings: widget.warningStrings,
        );
  }

  @override
  Widget build(BuildContext context) {
    final locked = _status == SessionStatus.locked;
    return _SessionScope(
      controller: _session,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointer,
        onPointerMove: _onPointer,
        onPointerHover: _onPointer,
        onPointerSignal: _onPointer,
        onPointerPanZoomUpdate: _onPointer,
        child: Stack(
          fit: StackFit.expand,
          textDirection: TextDirection.ltr,
          children: <Widget>[
            Offstage(
              key: _childKey,
              offstage: locked,
              child: TickerMode(
                enabled: !locked,
                child: ExcludeFocus(
                  excluding: _covered,
                  child: ExcludeSemantics(
                    excluding: _covered,
                    child: widget.child,
                  ),
                ),
              ),
            ),
            if (_covered)
              _Layer(
                // A new key drops anything the warning had open once it locks.
                key: ValueKey<SessionStatus>(_status),
                navigatorKey: _layerKey,
                builder: _buildLayer,
              ),
          ],
        ),
      ),
    );
  }
}

class _SessionScope extends InheritedWidget {
  const _SessionScope({required this.controller, required super.child});

  final SessionController controller;

  @override
  bool updateShouldNotify(_SessionScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Hosts the warning or lock screen in a navigator of its own.
class _Layer extends StatelessWidget {
  const _Layer({super.key, required this.navigatorKey, required this.builder});

  final GlobalKey<NavigatorState> navigatorKey;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    // The app's navigator tells the system whether it can handle back. This
    // one must not overwrite that answer.
    return NotificationListener<NavigationNotification>(
      onNotification: (_) => true,
      child: _LayerContent(
        builder: builder,
        child: HeroControllerScope.none(
          child: Navigator(
            key: navigatorKey,
            onGenerateRoute: (settings) => PageRouteBuilder<void>(
              settings: settings,
              opaque: false,
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (context, _, _) =>
                  _LayerContent.of(context).builder(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets the page inside the navigator rebuild when the guard's builders change.
class _LayerContent extends InheritedWidget {
  const _LayerContent({required this.builder, required super.child});

  final WidgetBuilder builder;

  static _LayerContent of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LayerContent>()!;

  @override
  bool updateShouldNotify(_LayerContent oldWidget) => true;
}

class _BackBlocker extends PopEntry<dynamic> {
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(false);

  @override
  void onPopInvokedWithResult(bool didPop, dynamic result) {}
}
