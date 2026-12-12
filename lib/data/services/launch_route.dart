import 'dart:io';

import 'package:flutter/services.dart';

/// Pages that Android can open directly: the launcher shortcut opens the
/// Quick Expense Pad, and the home-screen widget's "Full entry" opens the
/// full transaction form. Anything else is ignored.
class LaunchRoute {
  LaunchRoute._();

  static const _channel = MethodChannel('altra/launch');
  static const allowed = {'/quick', '/tx/new'};

  static String? clean(Object? raw) {
    if (raw is! String) return null;
    final path = Uri.tryParse(raw)?.path;
    return allowed.contains(path) ? path : null;
  }

  /// The page asked for when Android started the app, if any (taken once).
  static Future<String?> take() async {
    if (!Platform.isAndroid) return null;
    try {
      return clean(await _channel.invokeMethod<String>('take'));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Pages asked for while the app is already running.
  static void listen(void Function(String route) open) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'open') return;
      final route = clean(call.arguments);
      if (route != null) open(route);
    });
  }
}
