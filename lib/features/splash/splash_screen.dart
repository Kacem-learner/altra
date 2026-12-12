import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../data/services/launch_route.dart';
import '../../data/services/subscription_reminders.dart';

/// Shows the official ALTRA logo briefly, then continues.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1400), () async {
      if (!mounted) return;
      final onboarded = ref.read(settingsProvider).onboarded;
      // Opened from the launcher shortcut, the widget or a reminder: go to that page,
      // on top of Home so Back returns there.
      final launched = onboarded ? await LaunchRoute.take() : null;
      // Or from a subscription reminder.
      final route = launched ??
          (onboarded
              ? reminderRoute(
                  (await ref.read(notificationServiceProvider).launchResponse())?.payload)
              : null);
      if (!mounted) return;
      context.go(onboarded ? '/home' : '/onboarding');
      if (route != null) context.push(route);
    });
  }

  @override
  Widget build(BuildContext context) {
    // The logo has a black background, so the splash always uses the brand
    // background regardless of theme.
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 500),
          builder: (_, v, child) => Opacity(opacity: v, child: child),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Image.asset('assets/branding/altra_logo.png',
                semanticLabel: 'ALTRA. Spend wisely. Save consistently.'),
          ),
        ),
      ),
    );
  }
}
