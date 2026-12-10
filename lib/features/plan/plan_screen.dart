import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../allowance/allowance_screen.dart';
import '../budgets/budget_screen.dart';

/// Second tab: Allowance (Student Mode) or Budget (Personal Mode).
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStudent = ref.watch(settingsProvider.select((s) => s.isStudent));
    return isStudent ? const AllowanceScreen() : const BudgetScreen();
  }
}
