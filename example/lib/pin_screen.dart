import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// PIN entry, used both for signing in and for unlocking.
class PinScreen extends StatefulWidget {
  const PinScreen({
    super.key,
    required this.title,
    required this.message,
    required this.onSubmit,
    this.onSignOut,
  });

  final String title;
  final String message;

  /// Checks the PIN. Returns an error to show, or null if there is none.
  final Future<String?> Function(String pin) onSubmit;

  final VoidCallback? onSignOut;

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  static const _length = 4;

  String _pin = '';
  String? _error;
  bool _checking = false;

  Future<void> _add(String digit) async {
    if (_checking) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length < _length) return;

    setState(() => _checking = true);
    final error = await widget.onSubmit(_pin);
    if (!mounted) return;
    setState(() {
      _pin = '';
      _error = error;
      _checking = false;
    });
  }

  void _delete() {
    if (_checking || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _delete();
      return KeyEventResult.handled;
    }
    final typed = event.character;
    if (typed != null && RegExp(r'^[0-9]$').hasMatch(typed)) {
      _add(typed);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: BankColors.green,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error ?? widget.message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: _error == null
                              ? BankColors.muted
                              : BankColors.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    _Dots(filled: _pin.length, total: _length),
                    const SizedBox(height: 28),
                    for (final row in const ['123', '456', '789'])
                      Row(
                        children: [
                          for (final digit in row.split(''))
                            _Key(label: digit, onTap: () => _add(digit)),
                        ],
                      ),
                    Row(
                      children: [
                        const Spacer(),
                        _Key(label: '0', onTap: () => _add('0')),
                        _Key(
                          label: 'Delete',
                          icon: Icons.backspace_outlined,
                          onTap: _delete,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Demo PIN: 1234',
                      style: TextStyle(color: BankColors.muted),
                    ),
                    if (widget.onSignOut != null)
                      TextButton(
                        onPressed: widget.onSignOut,
                        child: const Text('Not you? Sign out'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.filled, required this.total});

  final int filled;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$filled of $total digits entered',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < total; i++)
            Container(
              width: 14,
              height: 14,
              margin: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? BankColors.green : Colors.transparent,
                border: Border.all(
                  color: i < filled ? BankColors.green : BankColors.muted,
                  width: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap, this.icon});

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: icon == null ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            canRequestFocus: false,
            onTap: onTap,
            child: SizedBox(
              height: 60,
              child: Center(
                child: icon == null
                    ? Text(
                        label,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    : Icon(icon, semanticLabel: label),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
