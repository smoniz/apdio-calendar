import 'dart:convert';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

import 'models.dart';

/// The feed failed a security or format check and must not be used.
class FeedRejected implements Exception {
  const FeedRejected(this.reason);
  final String reason;
  @override
  String toString() => 'FeedRejected: $reason';
}

/// Accepts `events.json` only when `manifest.json` carries a valid Ed25519
/// signature from the publishing pipeline and lists the SHA-256 of these
/// exact bytes. A tampered host or network therefore cannot inject events.
Future<Feed> verifyFeed({
  required List<int> manifest,
  required List<int> signature,
  required List<int> events,
  required List<int> publicKey,
}) async {
  final List<int> rawSignature;
  try {
    rawSignature = base64.decode(utf8.decode(signature).trim());
  } on FormatException {
    throw const FeedRejected('signature is not readable');
  }
  if (publicKey.length != 32 || rawSignature.length != 64) {
    throw const FeedRejected('signature or key has the wrong size');
  }
  final signed = await Ed25519().verify(
    manifest,
    signature: Signature(
      rawSignature,
      publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
    ),
  );
  if (!signed) throw const FeedRejected('signature does not match');

  try {
    final files = (jsonDecode(utf8.decode(manifest)) as Map<String, Object?>)['files'];
    final entry = (files as Map<String, Object?>)['events.json'] as Map<String, Object?>;
    if (entry['sha256'] != hash.sha256.convert(events).toString()) {
      throw const FeedRejected('events.json does not match the signed manifest');
    }
    return Feed.from(jsonDecode(utf8.decode(events)));
  } on FeedRejected {
    rethrow;
  } on FormatException catch (error) {
    throw FeedRejected('feed format: ${error.message}');
  } on TypeError {
    throw const FeedRejected('feed format is not valid');
  }
}
