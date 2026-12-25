/// Pure-Dart helpers for normalizing and validating `@username` handles.
library;

/// Reserved usernames that cannot be claimed by end users.
const Set<String> kReservedUsernames = {
  'admin',
  'root',
  'support',
  'triptab',
  'official',
  'system',
  'help',
  'null',
  'guest',
  'owner',
  'me',
  'you',
};

final RegExp _startsWithAlnum = RegExp(r'^[a-z0-9]');
final RegExp _allowedChars = RegExp(r'^[a-z0-9_]+$');

/// Trims whitespace, removes a single leading `@`, and lowercases [raw].
String normalizeUsername(String raw) {
  var value = raw.trim();
  if (value.startsWith('@')) {
    value = value.substring(1);
  }
  return value.toLowerCase();
}

/// Validates [raw] after normalization.
///
/// Returns a short plain-English error message if invalid, or `null` if valid.
///
/// Rules:
/// - 3 to 20 characters long
/// - Only lowercase letters, digits, and underscores (`[a-z0-9_]`)
/// - Must start with a letter or digit (no leading `_`)
/// - Cannot be one of [kReservedUsernames]
String? validateUsername(String raw) {
  final normalized = normalizeUsername(raw);

  if (normalized.length < 3) {
    return 'Username must be at least 3 characters.';
  }
  if (normalized.length > 20) {
    return 'Username must be 20 characters or fewer.';
  }
  if (!_startsWithAlnum.hasMatch(normalized)) {
    return 'Username must start with a letter or number.';
  }
  if (!_allowedChars.hasMatch(normalized)) {
    return 'Use only letters, numbers, and underscores.';
  }
  if (kReservedUsernames.contains(normalized)) {
    return 'This username is reserved.';
  }

  return null;
}
