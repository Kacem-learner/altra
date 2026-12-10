import 'package:material_ui/material_ui.dart';

class BuiltInAvatar {
  const BuiltInAvatar(this.icon, this.background, this.foreground);
  final IconData icon;
  final List<Color> background;
  final Color foreground;
}

/// Built-in avatars in the ALTRA leather-and-gold style.
const builtInAvatars = <BuiltInAvatar>[
  BuiltInAvatar(Icons.account_balance_wallet_rounded,
      [Color(0xFF70452D), Color(0xFF39251B)], Color(0xFFF5C94B)),
  BuiltInAvatar(Icons.savings_rounded,
      [Color(0xFFF5C94B), Color(0xFFE9B936)], Color(0xFF39251B)),
  BuiltInAvatar(Icons.diamond_rounded,
      [Color(0xFF2A2520), Color(0xFF111111)], Color(0xFFD6B98C)),
  BuiltInAvatar(Icons.auto_awesome_rounded,
      [Color(0xFF39251B), Color(0xFF201C18)], Color(0xFFF5C94B)),
  BuiltInAvatar(Icons.local_cafe_rounded,
      [Color(0xFFD6B98C), Color(0xFFB59468)], Color(0xFF39251B)),
  BuiltInAvatar(Icons.school_rounded,
      [Color(0xFF70452D), Color(0xFF4E2F1F)], Color(0xFFF5F1E8)),
  BuiltInAvatar(Icons.workspace_premium_rounded,
      [Color(0xFF201C18), Color(0xFF39312A)], Color(0xFFE9B936)),
  BuiltInAvatar(Icons.rocket_launch_rounded,
      [Color(0xFFE9B936), Color(0xFFB8860B)], Color(0xFF201C18)),
  BuiltInAvatar(Icons.pets_rounded,
      [Color(0xFF4E3B2E), Color(0xFF2B211A)], Color(0xFFD6B98C)),
  BuiltInAvatar(Icons.music_note_rounded,
      [Color(0xFF39312A), Color(0xFF191919)], Color(0xFFF5C94B)),
  BuiltInAvatar(Icons.spa_rounded,
      [Color(0xFF8C6A4F), Color(0xFF5C4331)], Color(0xFFF5F1E8)),
  BuiltInAvatar(Icons.star_rounded,
      [Color(0xFFF5C94B), Color(0xFFD6B98C)], Color(0xFF70452D)),
];
