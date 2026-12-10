import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/widgets/common.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget point(IconData icon, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: p.gold),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('About ALTRA')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.asset('assets/branding/altra_logo.png',
                semanticLabel: 'ALTRA. Spend wisely. Save consistently.'),
          ),
          const SizedBox(height: 16),
          Center(child: Text('Version 1.0.0', style: TextStyle(color: p.muted))),
          const SizedBox(height: 16),
          AltraCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('A personal finance tracker', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                point(Icons.edit_note_rounded,
                    'ALTRA tracks money you record yourself. It does not hold, transfer, or manage money.'),
                point(Icons.link_off_rounded,
                    'It never connects to GCash, Maya, banks, or any financial account, and never asks for bank passwords, PINs, or OTPs.'),
                point(Icons.account_balance_wallet_outlined,
                    'Your tracked balance comes only from your starting balance and the transactions you record. Payment labels are for sorting only.'),
                point(Icons.phone_android_rounded,
                    'Everything is stored offline on this device. Backups and exports go only where you choose to save them.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
