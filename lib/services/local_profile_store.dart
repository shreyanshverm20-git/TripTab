import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/online_models.dart';
import '../core/trip_invite_service.dart';

/// Dedicated versioned key for the local user profile.
/// Intentionally separate from `tripsplit_storage_v2`.
const String kLocalProfilePrefsKey = 'triptab_local_profile_v1';

/// Dedicated key tracking whether the user dismissed the Google backup banner.
const String kBackupBannerDismissedPrefsKey =
    'triptab_backup_banner_dismissed_v1';

/// Clearly labeled sample profiles seeded only into the local mock invite service
/// for future `@username` search testing (no fake trips or expenses).
const List<UserProfile> kMockSearchSampleProfiles = [
  UserProfile(
    id: 'sample_u1',
    username: 'sample_rahul',
    displayName: 'Rahul (Sample)',
    isLinked: false,
    isOfflineMode: false,
  ),
  UserProfile(
    id: 'sample_u2',
    username: 'sample_priya',
    displayName: 'Priya (Sample)',
    isLinked: false,
    isOfflineMode: false,
  ),
  UserProfile(
    id: 'sample_u3',
    username: 'sample_amit',
    displayName: 'Amit (Sample)',
    isLinked: false,
    isOfflineMode: false,
  ),
];

/// Shared in-memory mock service used until the online backend is connected.
TripInviteService createSharedMockInviteService() {
  return LocalMockTripInviteService(seedProfiles: kMockSearchSampleProfiles);
}

/// Persists the user's local identity profile using [SharedPreferences].
class LocalProfileStore {
  Future<UserProfile?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(kLocalProfilePrefsKey);
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final id = decoded['id'] as String?;
      final displayName = decoded['displayName'] as String?;
      if (id == null || id.isEmpty || displayName == null || displayName.isEmpty) {
        return null;
      }
      return UserProfile(
        id: id,
        username: decoded['username'] as String?,
        displayName: displayName,
        isLinked: (decoded['isLinked'] as bool?) ?? false,
        isOfflineMode: (decoded['isOfflineMode'] as bool?) ?? false,
        upiId: decoded['upiId'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode({
      'id': profile.id,
      'displayName': profile.displayName,
      'username': profile.username,
      'isLinked': profile.isLinked,
      'isOfflineMode': profile.isOfflineMode,
      'upiId': profile.upiId,
    });
    await prefs.setString(kLocalProfilePrefsKey, payload);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kLocalProfilePrefsKey);
  }

  Future<bool> isBackupBannerDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kBackupBannerDismissedPrefsKey) ?? false;
  }

  Future<void> setBackupBannerDismissed(bool dismissed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kBackupBannerDismissedPrefsKey, dismissed);
  }
}
