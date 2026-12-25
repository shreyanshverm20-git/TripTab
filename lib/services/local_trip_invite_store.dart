import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/online_models.dart';

/// Dedicated versioned key storing basic invite settings per local trip id.
/// Intentionally separate from `tripsplit_storage_v2`.
const String kTripInvitesPrefsKey = 'triptab_trip_invites_v1';

/// Persists local `TripInviteSettings` keyed by the local trip ID.
class LocalTripInviteStore {
  Future<Map<String, TripInviteSettings>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(kTripInvitesPrefsKey);
    if (raw == null || raw.isEmpty) return <String, TripInviteSettings>{};

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, TripInviteSettings>{};
      decoded.forEach((localTripId, value) {
        if (value is Map<String, dynamic>) {
          final inviteCode = value['inviteCode'] as String?;
          final tripId = value['tripId'] as String?;
          final tripName = value['tripName'] as String?;
          if (inviteCode != null && tripId != null && tripName != null) {
            final expiresRaw = value['expiresAt'] as String?;
            result[localTripId] = TripInviteSettings(
              tripId: tripId,
              tripName: tripName,
              inviteCode: inviteCode,
              invitesEnabled: (value['invitesEnabled'] as bool?) ?? true,
              expiresAt:
                  expiresRaw != null ? DateTime.tryParse(expiresRaw) : null,
            );
          }
        }
      });
      return result;
    } catch (_) {
      return <String, TripInviteSettings>{};
    }
  }

  Future<void> saveForTrip(
    String localTripId,
    TripInviteSettings settings,
  ) async {
    final all = await loadAll();
    all[localTripId] = settings;
    await _writeAll(all);
  }

  Future<void> removeForTrip(String localTripId) async {
    final all = await loadAll();
    if (all.remove(localTripId) != null) {
      await _writeAll(all);
    }
  }

  Future<void> _writeAll(Map<String, TripInviteSettings> all) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = all.map(
      (localId, s) => MapEntry(localId, {
        'tripId': s.tripId,
        'tripName': s.tripName,
        'inviteCode': s.inviteCode,
        'invitesEnabled': s.invitesEnabled,
        'expiresAt': s.expiresAt?.toIso8601String(),
      }),
    );
    await prefs.setString(kTripInvitesPrefsKey, jsonEncode(encoded));
  }
}
