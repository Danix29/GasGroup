import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Stateless SHA-256 PIN hashing and verification utility.
abstract final class PinHasher {
  /// Computes a salted SHA-256 hex digest for [pin] using [salt].
  static String hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  /// Verifies [pin] and [salt] against [expectedHash] in constant time.
  static bool verifyPin(String pin, String salt, String expectedHash) {
    if (expectedHash.isEmpty) return false;
    final actual = hashPin(pin, salt);
    final expected = expectedHash.toLowerCase();
    if (actual.length != expected.length) return false;

    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual.codeUnitAt(i) ^ expected.codeUnitAt(i);
    }
    return diff == 0;
  }
}
