import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// SHA-256 hashing for duplicate-image detection (RM Pulse Section 7).
class Hashing {
  Hashing._();

  static Future<String> sha256OfFile(String path) async {
    final bytes = await File(path).readAsBytes();
    return sha256.convert(bytes).toString();
  }

  /// SHA-256 of a string — used to derive a stable, opaque per-user key from
  /// the login credential without storing the credential itself.
  static String sha256OfString(String input) =>
      sha256.convert(utf8.encode(input)).toString();
}
