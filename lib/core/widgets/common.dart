import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../data/providers.dart';
import '../../data/services/budget_calculator.dart';
import '../constants/avatars.dart';
import '../constants/category_icons.dart';
import '../utils/money.dart';

/// Formats cents in the user's selected currency.
extension MoneyRef on WidgetRef {
  String money(int cents, {bool showCents = true}) =>
      Money.format(cents, watch(currencyProvider).symbol, showCents: showCents);
}

class AltraCard extends StatelessWidget {
  const AltraCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.color,
    this.borderColor,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: color ?? p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor ?? p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                style: Theme.of(context).textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({super.key, required this.iconKey, this.isIncome = false, this.size = 42});
  final String iconKey;
  final bool isIncome;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = isIncome ? p.income : p.gold;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: fg.withValues(alpha: 0.22)),
      ),
      child: Icon(iconForKey(iconKey), color: fg, size: size * 0.5),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: compact ? 20 : 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 52 : 72,
            height: compact ? 52 : 72,
            decoration: BoxDecoration(
              color: p.gold.withValues(alpha: 0.10),
              shape: BoxShape.circle,
              border: Border.all(color: p.gold.withValues(alpha: 0.25)),
            ),
            child: Icon(icon, color: p.gold, size: compact ? 26 : 34),
          ),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(message,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, height: 1.4)),
          if (actionLabel != null) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded),
              label: Text(actionLabel!),
              style: FilledButton.styleFrom(minimumSize: const Size(160, 46)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Progress bar colored by budget level.
class LevelBar extends StatelessWidget {
  const LevelBar({super.key, required this.ratio, required this.level, this.height = 8});
  final double ratio;
  final BudgetLevel level;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = switch (level) {
      BudgetLevel.ok => p.gold,
      BudgetLevel.warning => p.warning,
      BudgetLevel.exceeded => p.expense,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: ratio.isNaN ? 0 : ratio.clamp(0.0, 1.0),
        minHeight: height,
        color: color,
        backgroundColor: p.border,
      ),
    );
  }
}

BudgetLevel levelForRatio(double ratio) {
  if (ratio > 1) return BudgetLevel.exceeded;
  if (ratio >= 0.8) return BudgetLevel.warning;
  return BudgetLevel.ok;
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.avatar, this.name = '', this.size = 44});
  final String? avatar;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = avatar;
    if (a != null && a.startsWith('file:')) {
      final file = File(a.substring(5));
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.gold.withValues(alpha: 0.6), width: 1.5),
        ),
        child: ClipOval(
          child: Image.file(
            file,
            fit: BoxFit.cover,
            width: size,
            height: size,
            errorBuilder: (_, _, _) => _initials(p),
          ),
        ),
      );
    }
    if (a != null && a.startsWith('avatar:')) {
      final i = int.tryParse(a.substring(7)) ?? 0;
      if (i >= 0 && i < builtInAvatars.length) {
        return BuiltInAvatarView(avatar: builtInAvatars[i], size: size);
      }
    }
    return _initials(p);
  }

  Widget _initials(AltraPalette p) {
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '' : trimmed.characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.darkLeather,
        border: Border.all(color: p.gold.withValues(alpha: 0.6), width: 1.5),
      ),
      alignment: Alignment.center,
      child: initial.isEmpty
          ? Icon(Icons.person_rounded, color: p.gold, size: size * 0.55)
          : Text(initial,
              style: TextStyle(
                  color: p.gold, fontWeight: FontWeight.w700, fontSize: size * 0.42)),
    );
  }
}

class BuiltInAvatarView extends StatelessWidget {
  const BuiltInAvatarView({super.key, required this.avatar, this.size = 44});
  final BuiltInAvatar avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: avatar.background,
        ),
        border: Border.all(color: const Color(0xFFF5C94B).withValues(alpha: 0.55), width: 1.5),
      ),
      child: Icon(avatar.icon, color: avatar.foreground, size: size * 0.5),
    );
  }
}

/// Shows a confirmation dialog. Returns true when confirmed.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final p = context.palette;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message, style: TextStyle(color: p.muted, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: TextButton.styleFrom(foregroundColor: p.text),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(
            backgroundColor: destructive ? p.expense : p.gold,
            foregroundColor: destructive ? Colors.white : p.onGold,
            minimumSize: const Size(88, 44),
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showMessage(BuildContext context, String message, {bool error = false}) {
  final p = context.palette;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              color: error ? p.expense : p.gold, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ));
}

/// Readable message for an exception thrown by a repository.
String errorText(Object e) {
  if (e is StateError) return e.message;
  if (e is ArgumentError) return '${e.message}';
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring(11) : s;
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
}

class ErrorView extends StatelessWidget {
  const ErrorView(this.error, {super.key});
  final Object error;
  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Something went wrong',
        message: 'Your data could not be loaded. Please restart ALTRA.\n(${errorText(error)})',
      );
}

extension SafePop on BuildContext {
  /// Closes this screen, or goes Home when it was opened directly (from the
  /// launcher shortcut or the widget) with nothing underneath.
  void popOrHome() => canPop() ? pop() : go('/home');
}
