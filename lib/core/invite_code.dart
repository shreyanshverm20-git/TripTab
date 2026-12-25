/// Pure-Dart helpers for 6-character unambiguous trip invite codes.
library;

import 'dart:math';

/// Unambiguous 32-character alphabet (excludes `0`, `O`, `1`, and `I`).
const String kInviteCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Fixed length for TripTab invite codes.
const int kInviteCodeLength = 6;

/// Generates a random 6-character invite code from [kInviteCodeAlphabet].
String generateInviteCode({Random? random}) {
  final rng = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < kInviteCodeLength; i++) {
    buffer.write(kInviteCodeAlphabet[rng.nextInt(kInviteCodeAlphabet.length)]);
  }
  return buffer.toString();
}

/// Normalizes a user-entered invite code by stripping spaces/hyphens and uppercasing.
String normalizeInviteCode(String raw) {
  return raw.replaceAll(RegExp(r'[\s-]+'), '').toUpperCase();
}

/// Returns `true` if [raw] normalizes to a 6-character code using only [kInviteCodeAlphabet].
bool isValidInviteCode(String raw) {
  final normalized = normalizeInviteCode(raw);
  if (normalized.length != kInviteCodeLength) return false;
  for (var i = 0; i < normalized.length; i++) {
    if (!kInviteCodeAlphabet.contains(normalized[i])) return false;
  }
  return true;
}

/// Formats a ready-to-share WhatsApp invite message containing the trip name and code.
String buildWhatsAppInviteMessage({
  required String tripName,
  required String code,
}) {
  final normalizedCode = normalizeInviteCode(code);
  return 'Join my trip "$tripName" on TripTab!\n'
      'Invite Code: $normalizedCode\n'
      'Open TripTab -> Join Trip -> enter $normalizedCode to split expenses together.';
}
