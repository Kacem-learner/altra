import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models/app_settings.dart';
import '../data/providers.dart';
import '../features/allowance/allowance_history_screen.dart';
import '../features/allowance/allowance_setup_screen.dart';
import '../features/budgets/budget_screen.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/plan/plan_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/quick_add/quick_add_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/security/security_screen.dart';
import '../features/settings/about_screen.dart';
import '../features/settings/categories_screen.dart';
import '../features/settings/notifications_screen.dart';
import '../features/settings/quick_entry_settings_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/subscriptions/subscription_detail_screen.dart';
import '../features/subscriptions/subscription_form_screen.dart';
import '../features/subscriptions/subscriptions_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/transactions/history_screen.dart';
import '../features/transactions/transaction_detail_screen.dart';
import '../features/transactions/transaction_form_screen.dart';
import 'home_shell.dart';

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/splash',
    redirect: (context, state) {
      final onboarded = ref.read(settingsProvider).onboarded;
      final loc = state.matchedLocation;
      if (loc == '/splash') return null;
      if (!onboarded && loc != '/onboarding') return '/onboarding';
      if (onboarded && loc == '/onboarding') return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/home', builder: (_, _) => const DashboardScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/plan', builder: (_, _) => const PlanScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/history',
              builder: (_, state) => CalendarScreen(
                  focusDate: DateTime.tryParse(state.uri.queryParameters['date'] ?? '')),
              routes: [
                GoRoute(path: 'list', builder: (_, _) => const HistoryScreen()),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/reports', builder: (_, _) => const ReportsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
          ]),
        ],
      ),
      GoRoute(
        path: '/quick',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const QuickPadScreen(),
      ),
      GoRoute(
        path: '/tx/new',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => TransactionFormScreen(
          initialType: state.uri.queryParameters['type'] == 'income'
              ? TxType.income
              : TxType.expense,
          initialDate: DateTime.tryParse(state.uri.queryParameters['date'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/tx/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) =>
            TransactionDetailScreen(id: int.tryParse(state.pathParameters['id']!) ?? -1),
      ),
      GoRoute(
        path: '/tx/:id/edit',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => TransactionFormScreen(
            editId: int.tryParse(state.pathParameters['id']!) ?? -1),
      ),
      GoRoute(
        path: '/subscriptions',
        builder: (_, _) => const SubscriptionsScreen(),
        routes: [
          GoRoute(path: 'new', builder: (_, _) => const SubscriptionFormScreen()),
          GoRoute(
            path: ':id',
            builder: (_, state) => SubscriptionDetailScreen(
              id: int.tryParse(state.pathParameters['id']!) ?? -1,
              cycleKey: state.uri.queryParameters['cycle'],
            ),
          ),
          GoRoute(
            path: ':id/edit',
            builder: (_, state) => SubscriptionFormScreen(
                editId: int.tryParse(state.pathParameters['id']!) ?? -1),
          ),
        ],
      ),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
      GoRoute(path: '/categories', builder: (_, _) => const CategoriesScreen()),
      GoRoute(path: '/quick-entry', builder: (_, _) => const QuickEntrySettingsScreen()),
      GoRoute(path: '/security', builder: (_, _) => const SecurityScreen()),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/budgets', builder: (_, _) => const BudgetScreen(standalone: true)),
      GoRoute(path: '/allowance/setup', builder: (_, _) => const AllowanceSetupScreen()),
      GoRoute(
          path: '/allowance/history', builder: (_, _) => const AllowanceHistoryScreen()),
      GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
    ],
  );
});
