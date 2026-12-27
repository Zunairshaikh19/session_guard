import 'package:material_ui/material_ui.dart';
import 'package:session_guard/session_guard.dart';

import 'theme.dart';

class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    // The session must not lock halfway through a payment.
    await widget.session.holdWhile(
      () => Future<void>.delayed(const Duration(seconds: 3)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Money sent')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Send money',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              TextField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Send to'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  prefixText: 'PKR ',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _note,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _sending ? null : _send,
                child: Text(_sending ? 'Sending...' : 'Send'),
              ),
              const SizedBox(height: 16),
              const Text(
                'Fill this in, then let the app lock. Everything you typed is '
                'still here after you enter your PIN.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: BankColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
