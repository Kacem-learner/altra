import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// App lock helpers. The PIN never leaves the device and is stored only as a
/// salted SHA-256 hash.
class SecurityService {
  final _auth = LocalAuthentication();

  static String newSalt() {
    final r = Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  static String hashPin(String pin, String salt) {
    List<int> digest = utf8.encode('$salt:$pin');
    for (var i = 0; i < 5000; i++) {
      digest = sha256.convert(digest).bytes;
    }
    return base64UrlEncode(digest);
  }

  static bool verifyPin(String pin, String? salt, String? hash) {
    if (salt == null || hash == null) return false;
    return hashPin(pin, salt) == hash;
  }

  static String? validatePin(String pin) {
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) return 'PIN must be 4 to 6 digits';
    return null;
  }

  Future<bool> biometricsAvailable() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      final types = await _auth.getAvailableBiometrics();
      return types.isNotEmpty;
    } catch (e) {
      debugPrint('Biometric check failed: $e');
      return false;
    }
  }

  Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock ALTRA',
        biometricOnly: true,
      );
    } catch (e) {
      debugPrint('Biometric auth failed: $e');
      return false;
    }
  }
}
