import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../../data/services/security_service.dart';
import 'pin_pad.dart';

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  bool? _bioAvailable;

  @override
  void initState() {
    super.initState();
    ref.read(securityServiceProvider).biometricsAvailable().then((v) {
      if (mounted) setState(() => _bioAvailable = v);
    });
  }

  Future<void> _enable() async {
    final pin = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const PinSetupScreen()));
    if (pin == null) return;
    final salt = SecurityService.newSalt();
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(
        lockEnabled: true, pinSalt: salt, pinHash: SecurityService.hashPin(pin, salt)));
    if (mounted) showMessage(context, 'App lock is on');
  }

  Future<bool> _verifyCurrent() async {
    final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const PinVerifyScreen()));
    return ok ?? false;
  }

  Future<void> _disable() async {
    if (!await _verifyCurrent()) return;
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(
        lockEnabled: false, pinHash: null, pinSalt: null, biometricEnabled: false));
    if (mounted) showMessage(context, 'App lock is off');
  }

  Future<void> _changePin() async {
    if (!await _verifyCurrent()) return;
    if (!mounted) return;
    final pin = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const PinSetupScreen()));
    if (pin == null) return;
    final salt = SecurityService.newSalt();
    await ref.read(settingsProvider.notifier).update(
        (s) => s.copyWith(pinSalt: salt, pinHash: SecurityService.hashPin(pin, salt)));
    if (mounted) showMessage(context, 'PIN changed');
  }

  Future<void> _toggleBio(bool v) async {
    if (v) {
      final ok = await ref.read(securityServiceProvider).authenticate();
      if (!ok) {
        if (mounted) showMessage(context, 'Biometric check was not completed', error: true);
        return;
      }
    }
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(biometricEnabled: v));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final p = context.palette;
    final on = s.lockEnabled && s.pinHash != null;
    return Scaffold(
      appBar: AppBar(title: const Text('App lock')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Protect ALTRA with a PIN that only works on this device. '
            'Your PIN is stored as a secure hash and is never shared.',
            style: TextStyle(color: p.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          AltraCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('PIN lock'),
                  subtitle: Text(on ? 'On' : 'Off', style: TextStyle(color: p.muted)),
                  value: on,
                  onChanged: (v) => v ? _enable() : _disable(),
                ),
                if (on) ...[
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.pin_outlined),
                    title: const Text('Change PIN'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _changePin,
                  ),
                  const Divider(),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: const Text('Unlock with biometrics'),
                    subtitle: Text(
                      _bioAvailable == false
                          ? 'No fingerprint or face unlock is set up on this device'
                          : 'Use fingerprint or face unlock; PIN still works',
                      style: TextStyle(color: p.muted),
                    ),
                    value: s.biometricEnabled,
                    onChanged: _bioAvailable == true ? _toggleBio : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Enter a new PIN twice. Pops with the PIN on success.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  String? _first;
  String? _error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Set PIN')),
      body: SafeArea(
        child: PinPad(
          key: ValueKey(_first == null),
          title: _first == null ? 'Choose a 4–6 digit PIN' : 'Confirm your PIN',
          subtitle: _first == null ? 'Tap the arrow when done' : 'Enter the same PIN again',
          error: _error,
          onSubmit: (pin) {
            final invalid = SecurityService.validatePin(pin);
            if (invalid != null) {
              setState(() => _error = invalid);
              return false;
            }
            if (_first == null) {
              setState(() {
                _first = pin;
                _error = null;
              });
              return true;
            }
            if (pin != _first) {
              setState(() {
                _first = null;
                _error = "PINs didn't match. Start again.";
              });
              return false;
            }
            Navigator.pop(context, pin);
            return true;
          },
        ),
      ),
    );
  }
}

/// Confirms the current PIN. Pops with true when correct.
class PinVerifyScreen extends ConsumerStatefulWidget {
  const PinVerifyScreen({super.key});

  @override
  ConsumerState<PinVerifyScreen> createState() => _PinVerifyScreenState();
}

class _PinVerifyScreenState extends ConsumerState<PinVerifyScreen> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm PIN')),
      body: SafeArea(
        child: PinPad(
          title: 'Enter your current PIN',
          error: _error,
          onSubmit: (pin) {
            if (SecurityService.verifyPin(pin, s.pinSalt, s.pinHash)) {
              Navigator.pop(context, true);
              return true;
            }
            setState(() => _error = 'Incorrect PIN');
            return false;
          },
        ),
      ),
    );
  }
}
