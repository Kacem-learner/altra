import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/altra_palette.dart';
import '../../data/services/security_service.dart';

class SecurityServiceX {
  static bool verify(String pin, String? salt, String? hash) =>
      SecurityService.verifyPin(pin, salt, hash);
}

/// Numeric keypad for PIN entry (no system keyboard needed).
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.title,
    required this.onSubmit,
    this.subtitle,
    this.error,
    this.header,
    this.extraAction,
    this.minLength = 4,
    this.maxLength = 6,
  });

  final String title;
  final String? subtitle;
  final String? error;
  final Widget? header;
  final Widget? extraAction;
  final int minLength;
  final int maxLength;

  /// Returns true if the PIN was accepted; the field clears either way.
  final bool Function(String pin) onSubmit;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';

  void _tap(String d) {
    if (_pin.length >= widget.maxLength) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += d);
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _submit() {
    if (_pin.length < widget.minLength) return;
    final pin = _pin;
    setState(() => _pin = '');
    widget.onSubmit(pin);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget key(String label) => _Key(
          onTap: () => _tap(label),
          child: Text(label,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: p.text)),
        );
    return LayoutBuilder(builder: (context, c) {
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.header != null) ...[widget.header!, const SizedBox(height: 20)],
                Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(widget.subtitle!, style: TextStyle(color: p.muted)),
                ],
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < widget.maxLength; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        margin: const EdgeInsets.symmetric(horizontal: 7),
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _pin.length ? p.gold : Colors.transparent,
                          border: Border.all(
                              color: i < _pin.length ? p.gold : p.border, width: 1.5),
                        ),
                      ),
                  ],
                ),
                SizedBox(
                  height: 36,
                  child: Center(
                    child: widget.error == null
                        ? null
                        : Text(widget.error!, style: TextStyle(color: p.expense)),
                  ),
                ),
                for (final row in const [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                ])
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [for (final d in row) key(d)],
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Key(
                      onTap: _back,
                      child: Icon(Icons.backspace_outlined, color: p.muted),
                    ),
                    key('0'),
                    _Key(
                      onTap: _pin.length >= widget.minLength ? _submit : null,
                      child: Icon(Icons.arrow_forward_rounded,
                          color: _pin.length >= widget.minLength ? p.gold : p.border,
                          size: 28),
                    ),
                  ],
                ),
                if (widget.extraAction != null) ...[
                  const SizedBox(height: 12),
                  widget.extraAction!,
                ],
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        width: 76,
        height: 64,
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
