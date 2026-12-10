import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/utils/money.dart';
import '../../data/models/app_settings.dart';
import '../../data/providers.dart';
import 'mode_card.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _balance = TextEditingController();
  int _page = 0;
  AppMode? _mode;
  bool _saving = false;

  @override
  void dispose() {
    _pages.dispose();
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  void _go(int page) {
    FocusScope.of(context).unfocus();
    _pages.animateToPage(page,
        duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  Future<void> _finish() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final opening = _balance.text.trim().isEmpty ? 0 : Money.tryParse(_balance.text)!;
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(
          onboarded: true,
          mode: _mode,
          displayName: _name.text.trim(),
          openingBalanceCents: opening,
        ));
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  if (_page > 0)
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => _go(_page - 1),
                      icon: const Icon(Icons.arrow_back_rounded),
                    )
                  else
                    const SizedBox(height: 48),
                  const Spacer(),
                  for (var i = 0; i < 3; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(left: 6),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? p.gold : p.border,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _page = i),
                children: [_welcome(p), _modePage(p), _profilePage(p)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _welcome(AltraPalette p) {
    Widget point(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: p.gold, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(text, style: TextStyle(color: p.muted, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 1.15,
            child: Image.asset('assets/branding/altra_logo.png',
                fit: BoxFit.cover,
                semanticLabel: 'ALTRA. Spend wisely. Save consistently.'),
          ),
        ),
        const SizedBox(height: 24),
        Text('See where your money goes',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        point(Icons.edit_note_rounded, 'Record in seconds',
            'Log income and expenses with just an amount and a category.'),
        point(Icons.insights_rounded, 'Understand your spending',
            'Simple summaries and charts show where your money goes.'),
        point(Icons.lock_outline_rounded, 'Private and offline',
            'Everything stays on this phone. No sign-up, no bank links.'),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => _go(1), child: const Text('Get started')),
      ],
    );
  }

  Widget _modePage(AltraPalette p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Text('How will you use ALTRA?',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text('You can switch anytime in Settings. Your data is kept.',
            style: TextStyle(color: p.muted)),
        const SizedBox(height: 24),
        ModeCard(
          icon: Icons.school_rounded,
          title: 'Student Mode',
          description:
              'Track your allowance, see what is left, and get a suggested daily spending limit.',
          selected: _mode == AppMode.student,
          onTap: () => setState(() => _mode = AppMode.student),
        ),
        const SizedBox(height: 14),
        ModeCard(
          icon: Icons.person_rounded,
          title: 'Personal Mode',
          description:
              'Track income and expenses, set budgets, and review spending reports.',
          selected: _mode == AppMode.personal,
          onTap: () => setState(() => _mode = AppMode.personal),
        ),
        const SizedBox(height: 28),
        FilledButton(
          onPressed: _mode == null ? null : () => _go(2),
          child: const Text('Continue'),
        ),
      ],
    );
  }

  Widget _profilePage(AltraPalette p) {
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          Text('Almost done',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('Both fields are optional.', style: TextStyle(color: p.muted)),
          const SizedBox(height: 24),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: 'Your name',
              hintText: 'What should we call you?',
              prefixIcon: Icon(Icons.badge_outlined),
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _balance,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(
              labelText: 'Starting balance',
              hintText: '0.00',
              prefixText: '${ref.watch(currencyProvider).symbol} ',
              prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
            ),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? null : Money.validate(v, allowZero: true),
          ),
          const SizedBox(height: 8),
          Text(
            'Money you already have right now. ALTRA adds your income and subtracts '
            'your expenses from it. You can change it later in Settings.',
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _saving ? null : _finish,
            child: _saving
                ? const SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Start tracking'),
          ),
        ],
      ),
    );
  }
}
