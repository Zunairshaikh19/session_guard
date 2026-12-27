import 'package:material_ui/material_ui.dart';
import 'package:session_guard/session_guard.dart';

import 'theme.dart';
import 'transfer_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.session});

  final SessionController session;

  static const _payments = [
    (Icons.shopping_basket_outlined, 'Imtiaz Store', 'Today', '- 4,250'),
    (Icons.work_outline_rounded, 'Salary', 'Yesterday', '+ 185,000'),
    (Icons.bolt_outlined, 'K-Electric', '24 Dec', '- 12,480'),
    (Icons.local_taxi_outlined, 'Careem', '23 Dec', '- 860'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Juniper Bank',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'Lock now',
            onPressed: session.lock,
            icon: const Icon(Icons.lock_outline_rounded),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: session.signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              const _BalanceCard(),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TransferScreen(session: session),
                  ),
                ),
                icon: const Icon(Icons.north_east_rounded, size: 20),
                label: const Text('Send money'),
              ),
              const SizedBox(height: 28),
              const Text(
                'Recent payments',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final (icon, name, date, amount) in _payments)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: BankColors.greenSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(icon, size: 21, color: BankColors.green),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              date,
                              style: const TextStyle(
                                fontSize: 13,
                                color: BankColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        amount,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              const Text(
                'Leave the app alone for 15 seconds to see the warning. '
                'It locks 15 seconds later.',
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

class _BalanceCard extends StatelessWidget {
  const _BalanceCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: BankColors.green,
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current account',
            style: TextStyle(color: BankColors.greenSoft, fontSize: 14),
          ),
          SizedBox(height: 10),
          Text(
            'PKR 342,910',
            style: TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
            ),
          ),
          SizedBox(height: 18),
          Text(
            'Account ending 4417',
            style: TextStyle(color: BankColors.greenSoft, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
