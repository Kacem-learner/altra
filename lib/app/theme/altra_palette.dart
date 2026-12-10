import 'package:material_ui/material_ui.dart';

/// ALTRA brand colors, exposed as a ThemeExtension so every widget reads
/// colors from the active theme (dark is the default brand theme).
@immutable
class AltraPalette extends ThemeExtension<AltraPalette> {
  const AltraPalette({
    required this.background,
    required this.surface,
    required this.card,
    required this.leather,
    required this.darkLeather,
    required this.gold,
    required this.goldSecondary,
    required this.champagne,
    required this.text,
    required this.muted,
    required this.border,
    required this.income,
    required this.expense,
    required this.warning,
    required this.onGold,
  });

  final Color background;
  final Color surface;
  final Color card;
  final Color leather;
  final Color darkLeather;
  final Color gold;
  final Color goldSecondary;
  final Color champagne;
  final Color text;
  final Color muted;
  final Color border;
  final Color income;
  final Color expense;
  final Color warning;
  final Color onGold;

  static const dark = AltraPalette(
    background: Color(0xFF111111),
    surface: Color(0xFF191919),
    card: Color(0xFF201C18),
    leather: Color(0xFF70452D),
    darkLeather: Color(0xFF39251B),
    gold: Color(0xFFF5C94B),
    goldSecondary: Color(0xFFE9B936),
    champagne: Color(0xFFD6B98C),
    text: Color(0xFFF5F1E8),
    muted: Color(0xFF99918A),
    border: Color(0xFF39312A),
    income: Color(0xFF7CC59A),
    expense: Color(0xFFE8826F),
    warning: Color(0xFFF0A645),
    onGold: Color(0xFF111111),
  );

  /// Warm light variant for users who prefer a light theme.
  static const light = AltraPalette(
    background: Color(0xFFF7F3EC),
    surface: Color(0xFFFFFCF6),
    card: Color(0xFFFFFFFF),
    leather: Color(0xFF70452D),
    darkLeather: Color(0xFFE9DCCB),
    gold: Color(0xFF9A6E0E),
    goldSecondary: Color(0xFFB8860B),
    champagne: Color(0xFF8A6A3E),
    text: Color(0xFF1E1A16),
    muted: Color(0xFF6E655D),
    border: Color(0xFFE3D8C8),
    income: Color(0xFF2E7D4F),
    expense: Color(0xFFC0442F),
    warning: Color(0xFFB86E00),
    onGold: Color(0xFFFFFFFF),
  );

  /// Categorical chart colors, validated for color-vision deficiency on the
  /// card surface (fixed order; slices past 5 fold into "Other").
  List<Color> get chartColors => brightnessDark
      ? const [Color(0xFFD28E05), Color(0xFF00A888), Color(0xFFE76624), Color(0xFF338CED), Color(0xFFE24D8B)]
      : const [Color(0xFFB87800), Color(0xFF00957A), Color(0xFFE0601F), Color(0xFF257DE0), Color(0xFFD6457F)];

  /// "Other" slice color.
  Color get chartOther => muted;

  /// Income vs expense series (blue/gold pair, CVD-safe).
  Color get chartIncome => brightnessDark ? const Color(0xFF338CED) : const Color(0xFF257DE0);
  Color get chartExpense => brightnessDark ? const Color(0xFFD28E05) : const Color(0xFFB87800);

  bool get brightnessDark => background.computeLuminance() < 0.2;

  @override
  AltraPalette copyWith() => this;

  @override
  AltraPalette lerp(ThemeExtension<AltraPalette>? other, double t) =>
      t < 0.5 ? this : (other as AltraPalette? ?? this);
}

extension AltraPaletteX on BuildContext {
  AltraPalette get palette =>
      Theme.of(this).extension<AltraPalette>() ?? AltraPalette.dark;
}
