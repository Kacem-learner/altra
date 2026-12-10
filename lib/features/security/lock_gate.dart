import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import 'pin_pad.dart';

/// Covers the app with the lock screen on launch and when returning after
/// more than [_grace] in the background (if the optional lock is enabled).
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> with WidgetsBindingObserver {
  static const _grace = Duration(seconds: 30);
  late bool _locked;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final s = ref.read(settingsProvider);
    _locked = s.lockEnabled && s.pinHash != null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(todayProvider.notifier).refresh();
      final s = ref.read(settingsProvider);
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (s.lockEnabled && s.pinHash != null && away > _grace && !_locked) {
        setState(() => _locked = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: LockScreen(onUnlocked: () => setState(() => _locked = false)),
          ),
      ],
    );
  }
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String? _error;
  int _attempts = 0;
  DateTime? _blockedUntil;

  @override
  void initState() {
    super.initState();
    if (ref.read(settingsProvider).biometricEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometric());
    }
  }

  Future<void> _biometric() async {
    final ok = await ref.read(securityServiceProvider).authenticate();
    if (ok && mounted) widget.onUnlocked();
  }

  bool _check(String pin) {
    final now = DateTime.now();
    if (_blockedUntil != null && now.isBefore(_blockedUntil!)) {
      final secs = _blockedUntil!.difference(now).inSeconds + 1;
      setState(() => _error = 'Too many attempts. Try again in ${secs}s.');
      return false;
    }
    final s = ref.read(settingsProvider);
    if (SecurityServiceX.verify(pin, s.pinSalt, s.pinHash)) {
      widget.onUnlocked();
      return true;
    }
    _attempts++;
    setState(() {
      if (_attempts >= 5) {
        _blockedUntil = now.add(const Duration(seconds: 30));
        _attempts = 0;
        _error = 'Too many attempts. Try again in 30s.';
      } else {
        _error = 'Incorrect PIN';
      }
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: PinPad(
          title: 'Enter your PIN',
          subtitle: 'ALTRA is locked',
          error: _error,
          maxLength: 6,
          onSubmit: _check,
          header: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.asset('assets/branding/altra_mark.png', width: 84, height: 84),
          ),
          extraAction: s.biometricEnabled
              ? IconButton(
                  tooltip: 'Use biometrics',
                  iconSize: 30,
                  onPressed: _biometric,
                  icon: const Icon(Icons.fingerprint_rounded),
                )
              : null,
        ),
      ),
    );
  }
}
