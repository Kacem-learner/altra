import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/widgets/common.dart';

class ModeCard extends StatelessWidget {
  const ModeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      selected: selected,
      button: true,
      child: AltraCard(
        onTap: onTap,
        borderColor: selected ? p.gold : p.border,
        color: selected ? p.gold.withValues(alpha: 0.07) : p.card,
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: p.darkLeather,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: p.gold),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(description, style: TextStyle(color: p.muted, height: 1.35)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: selected ? p.gold : p.muted,
            ),
          ],
        ),
      ),
    );
  }
}
