import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/invite_code.dart';
import '../core/online_models.dart';
import '../core/trip_invite_service.dart';
import '../core/username.dart';

/// Generates an RFC 4122 version-4 UUID string using [Random.secure()].
String generateUuidV4([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 10xx
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20, 32)}';
}

/// Pure mapper converting uppercase SQL exception tags from `002_rpc_functions.sql`
/// into typed [InviteServiceException]s with plain-English messages.
InviteServiceException mapSupabaseErrorTag(String rawMessage) {
  final upper = rawMessage.toUpperCase();

  if (upper.contains('PROFILE_ALREADY_EXISTS')) {
    return const InviteServiceException(
      InviteServiceErrorCode.profileAlreadyExists,
      'You already have a username profile on this account.',
    );
  }
  if (upper.contains('PROFILE_REQUIRED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.profileRequired,
      'Claim a username first to use online trips.',
    );
  }
  if (upper.contains('INVALID_DISPLAY_NAME')) {
    return const InviteServiceException(
      InviteServiceErrorCode.invalidDisplayName,
      'Enter a display name between 1 and 60 characters.',
    );
  }
  if (upper.contains('INVALID_TRIP_NAME')) {
    return const InviteServiceException(
      InviteServiceErrorCode.invalidTripName,
      'Enter a trip name between 1 and 80 characters.',
    );
  }
  if (upper.contains('TRIP_ID_CONFLICT')) {
    return const InviteServiceException(
      InviteServiceErrorCode.tripIdConflict,
      'That trip already exists. Please refresh and try again.',
    );
  }
  if (upper.contains('CODE_GENERATION_FAILED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.codeGenerationFailed,
      'Could not create an invite code right now. Please try again.',
    );
  }
  if (upper.contains('INVALID_USERNAME')) {
    return const InviteServiceException(
      InviteServiceErrorCode.invalidUsername,
      'Use 3–20 letters, numbers, or underscores starting with a letter or number.',
    );
  }
  if (upper.contains('USERNAME_TAKEN')) {
    return const InviteServiceException(
      InviteServiceErrorCode.usernameTaken,
      'That username is already taken.',
    );
  }
  if (upper.contains('INVALID_CODE')) {
    return const InviteServiceException(
      InviteServiceErrorCode.invalidCode,
      'Enter a valid 6-character invite code.',
    );
  }
  if (upper.contains('CODE_NOT_FOUND')) {
    return const InviteServiceException(
      InviteServiceErrorCode.codeNotFound,
      'No trip found for that invite code.',
    );
  }
  if (upper.contains('INVITES_PAUSED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.invitesPaused,
      'Invites are currently paused for this trip.',
    );
  }
  if (upper.contains('CODE_EXPIRED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.codeExpired,
      'This invite code has expired.',
    );
  }
  if (upper.contains('USER_NOT_FOUND')) {
    return const InviteServiceException(
      InviteServiceErrorCode.userNotFound,
      'No user found with that username.',
    );
  }
  if (upper.contains('ALREADY_INVITED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.alreadyInvited,
      'An invite is already pending for this user.',
    );
  }
  if (upper.contains('INVITE_NOT_FOUND')) {
    return const InviteServiceException(
      InviteServiceErrorCode.inviteNotFound,
      'That invite is no longer available.',
    );
  }
  if (upper.contains('SLOT_NOT_FOUND')) {
    return const InviteServiceException(
      InviteServiceErrorCode.slotNotFound,
      'Selected guest spot was not found.',
    );
  }
  if (upper.contains('SLOT_ALREADY_CLAIMED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.slotAlreadyClaimed,
      'This guest spot has already been claimed.',
    );
  }
  if (upper.contains('ALREADY_JOINED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.alreadyJoined,
      'This user is already in the trip.',
    );
  }
  if (upper.contains('NOT_OWNER')) {
    return const InviteServiceException(
      InviteServiceErrorCode.notOwner,
      'Only the trip owner can do that.',
    );
  }
  if (upper.contains('UNAUTHORIZED')) {
    return const InviteServiceException(
      InviteServiceErrorCode.unauthorized,
      'Please sign in with a username to continue.',
    );
  }

  return const InviteServiceException(
    InviteServiceErrorCode.unknown,
    'Something went wrong. Please try again.',
  );
}

/// Real Supabase-backed implementation of [TripInviteService].
class SupabaseTripInviteService implements TripInviteService {
  final SupabaseClient _client;
  final Random _random;

  SupabaseTripInviteService(
    this._client, {
    Random? random,
  }) : _random = random ?? Random.secure();

  Never _rethrowMapped(Object error) {
    if (error is InviteServiceException) {
      throw error;
    }
    if (error is PostgrestException) {
      throw mapSupabaseErrorTag(error.message);
    }
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('network') || msg.contains('socket')) {
        throw const InviteServiceException(
          InviteServiceErrorCode.offline,
          'You appear to be offline. Please check your connection and try again.',
        );
      }
      throw const InviteServiceException(
        InviteServiceErrorCode.unauthorized,
        'Could not sign in right now. Please try again.',
      );
    }
    if (error is SocketException || error is TimeoutException) {
      throw const InviteServiceException(
        InviteServiceErrorCode.offline,
        'You appear to be offline. Please check your connection and try again.',
      );
    }
    throw const InviteServiceException(
      InviteServiceErrorCode.unknown,
      'Something went wrong. Please try again.',
    );
  }

  Future<UserProfile> _ensureSessionAndFetchOwnProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const InviteServiceException(
        InviteServiceErrorCode.unauthorized,
        'Please sign in with a username to continue.',
      );
    }
    final row = await _client
        .from('profiles')
        .select('id, username, display_name, is_linked, upi_id')
        .eq('id', user.id)
        .maybeSingle();
    if (row == null) {
      throw const InviteServiceException(
        InviteServiceErrorCode.profileRequired,
        'Claim a username first to use online trips.',
      );
    }
    return _profileFromJson(row);
  }

  /// Restores the active Supabase user's profile on app startup.
  /// Returns `null` if there is no active session or profile yet.
  Future<UserProfile?> loadCurrentUserProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final row = await _client
          .from('profiles')
          .select('id, username, display_name, is_linked, upi_id')
          .eq('id', user.id)
          .maybeSingle();
      if (row == null) return null;
      return _profileFromJson(row);
    } catch (_) {
      return null;
    }
  }

  UserProfile _profileFromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] ?? '').toString(),
      username: json['username']?.toString(),
      displayName: (json['display_name'] ?? 'Me').toString(),
      isLinked: (json['is_linked'] as bool?) ?? false,
      isOfflineMode: false,
      upiId: json['upi_id']?.toString(),
    );
  }

  TripInviteSettings _settingsFromJson(Map<String, dynamic> json) {
    final expiresRaw = json['invite_expires_at']?.toString();
    return TripInviteSettings(
      tripId: (json['trip_id'] ?? json['id'] ?? '').toString(),
      tripName: (json['trip_name'] ?? json['name'] ?? 'Trip').toString(),
      inviteCode: (json['invite_code'] ?? '').toString(),
      invitesEnabled: (json['invites_enabled'] as bool?) ?? true,
      expiresAt: expiresRaw != null ? DateTime.tryParse(expiresRaw) : null,
    );
  }

  MemberStatus _parseStatus(String? raw) {
    return MemberStatus.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => MemberStatus.local,
    );
  }

  MemberRole _parseRole(String? raw) {
    return MemberRole.values.firstWhere(
      (r) => r.name == raw,
      orElse: () => MemberRole.member,
    );
  }

  TripMemberSlot _slotFromJson(Map<String, dynamic> json) {
    return TripMemberSlot(
      id: (json['id'] ?? '').toString(),
      tripId: (json['trip_id'] ?? '').toString(),
      displayName: (json['display_name'] ?? 'Member').toString(),
      userId: json['user_id']?.toString(),
      username: json['username']?.toString(),
      status: _parseStatus(json['status']?.toString()),
      role: _parseRole(json['role']?.toString()),
    );
  }

  @override
  Future<bool> isUsernameAvailable(String username) async {
    final validationError = validateUsername(username);
    if (validationError != null) {
      throw InviteServiceException(
        InviteServiceErrorCode.invalidUsername,
        validationError,
      );
    }
    try {
      final result = await _client.rpc(
        'check_username_available',
        params: {'p_username': normalizeUsername(username)},
      );
      return result == true;
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<UserProfile> createAnonymousProfile({
    required String username,
    required String displayName,
    String? upiId,
  }) async {
    final validationError = validateUsername(username);
    if (validationError != null) {
      throw InviteServiceException(
        InviteServiceErrorCode.invalidUsername,
        validationError,
      );
    }
    try {
      if (_client.auth.currentSession == null) {
        await _client.auth.signInAnonymously();
      }
      final normalized = normalizeUsername(username);
      final cleanName = displayName.trim().isEmpty ? normalized : displayName.trim();

      try {
        final raw = await _client.rpc(
          'claim_profile',
          params: {
            'p_username': normalized,
            'p_display_name': cleanName,
          },
        );
        return _profileFromJson(Map<String, dynamic>.from(raw as Map));
      } on PostgrestException catch (e) {
        if (e.message.toUpperCase().contains('PROFILE_ALREADY_EXISTS')) {
          return await _ensureSessionAndFetchOwnProfile();
        }
        rethrow;
      }
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<List<PublicProfileSummary>> searchByUsername(String query) async {
    final normalized = normalizeUsername(query);
    if (normalized.length < 2) return const [];
    try {
      final raw = await _client.rpc(
        'search_public_profiles',
        params: {'p_query': normalized},
      );
      final rows = (raw as List<dynamic>? ?? const []);
      return rows
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .map(
            (row) => PublicProfileSummary(
              id: (row['id'] ?? '').toString(),
              username: (row['username'] ?? '').toString(),
              displayName: (row['display_name'] ?? 'Member').toString(),
              isLinked: (row['is_linked'] as bool?) ?? false,
            ),
          )
          .toList();
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<({TripInviteSettings settings, List<TripMemberSlot> members})>
      createOnlineTripWithCode({
    required String tripName,
    required UserProfile creator,
    DateTime? expiresAt,
  }) async {
    final cleanName = tripName.trim().isEmpty ? 'Untitled Trip' : tripName.trim();
    try {
      final raw = await _client.rpc(
        'create_trip_with_code',
        params: {
          'p_trip_id': generateUuidV4(_random),
          'p_name': cleanName,
          'p_owner_display_name': creator.displayName,
        },
      );
      final data = Map<String, dynamic>.from(raw as Map);
      final tripJson = Map<String, dynamic>.from(data['trip'] as Map);
      final ownerJson = Map<String, dynamic>.from(data['owner_member'] as Map);
      return (
        settings: _settingsFromJson(tripJson),
        members: <TripMemberSlot>[_slotFromJson(ownerJson)],
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripInviteSettings> resetInviteCode({
    required String tripId,
    required String actorUserId,
  }) async {
    try {
      final raw = await _client.rpc(
        'reset_trip_invite_code',
        params: {'p_trip_id': tripId},
      );
      return _settingsFromJson(Map<String, dynamic>.from(raw as Map));
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripInviteSettings> setInvitesEnabled({
    required String tripId,
    required String actorUserId,
    required bool enabled,
  }) async {
    try {
      final raw = await _client.rpc(
        'set_trip_invites_enabled',
        params: {
          'p_trip_id': tripId,
          'p_enabled': enabled,
        },
      );
      return _settingsFromJson(Map<String, dynamic>.from(raw as Map));
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripMemberSlot> addGuestMember({
    required String tripId,
    required String actorUserId,
    required String displayName,
  }) async {
    final cleanName = displayName.trim().isEmpty ? 'Guest' : displayName.trim();
    try {
      final row = await _client
          .from('trip_members')
          .insert({
            'id': generateUuidV4(_random),
            'trip_id': tripId,
            'display_name': cleanName,
            'user_id': null,
            'status': MemberStatus.local.name,
            'role': MemberRole.member.name,
          })
          .select('id, trip_id, display_name, user_id, status, role')
          .single();
      return _slotFromJson(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripMemberSlot> inviteMemberByUsername({
    required String tripId,
    required String actorUserId,
    required String username,
  }) async {
    final validationError = validateUsername(username);
    if (validationError != null) {
      throw InviteServiceException(
        InviteServiceErrorCode.invalidUsername,
        validationError,
      );
    }
    try {
      final raw = await _client.rpc(
        'invite_member_by_username',
        params: {
          'p_trip_id': tripId,
          'p_username': normalizeUsername(username),
        },
      );
      return _slotFromJson(Map<String, dynamic>.from(raw as Map));
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<List<PendingTripInvite>> getMyPendingInvites() async {
    try {
      final raw = await _client.rpc('get_my_pending_invites');
      final rows = (raw as List<dynamic>? ?? const []);
      return rows
          .whereType<Map>()
          .map((item) => PendingTripInvite.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripMemberSlot> respondToTripInvite({
    required String tripId,
    required bool accept,
  }) async {
    try {
      final raw = await _client.rpc(
        'respond_to_trip_invite',
        params: {
          'p_trip_id': tripId,
          'p_accept': accept,
        },
      );
      return _slotFromJson(Map<String, dynamic>.from(raw as Map));
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripPreview> previewTripByCode({
    required String code,
    required String viewerUserId,
  }) async {
    if (!isValidInviteCode(code)) {
      throw const InviteServiceException(
        InviteServiceErrorCode.invalidCode,
        'Enter a valid 6-character invite code.',
      );
    }
    try {
      final raw = await _client.rpc(
        'preview_trip_by_code',
        params: {'p_code': normalizeInviteCode(code)},
      );
      final data = Map<String, dynamic>.from(raw as Map);
      final rawGuests = (data['guest_slots'] as List<dynamic>? ?? const []);
      final guestSlots = rawGuests
          .whereType<Map>()
          .map((item) => _slotFromJson(Map<String, dynamic>.from(item)))
          .toList();
      return TripPreview(
        tripId: (data['trip_id'] ?? '').toString(),
        tripName: (data['trip_name'] ?? 'Trip').toString(),
        creatorDisplayName: (data['creator_display_name'] ?? 'Trip Owner').toString(),
        creatorUsername: (data['creator_username'] ?? '').toString(),
        memberCount: (data['member_count'] as num?)?.toInt() ?? 0,
        guestSlots: guestSlots,
        alreadyJoined: (data['already_joined'] as bool?) ?? false,
        hasPendingInvite: (data['has_pending_invite'] as bool?) ?? false,
        invitesEnabled: (data['invites_enabled'] as bool?) ?? true,
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripInviteSettings?> getTripInviteSettings({
    required String tripId,
  }) async {
    try {
      final row = await _client
          .from('trips')
          .select('id, name, invite_code, invites_enabled, invite_expires_at')
          .eq('id', tripId)
          .isFilter('deleted_at', null)
          .maybeSingle();
      if (row == null) return null;
      return _settingsFromJson(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<List<TripMemberSlot>> getTripMembers({
    required String tripId,
  }) async {
    try {
      // Read display_name directly from trip_members (profiles SELECT RLS only
      // allows reading your own row).
      final rows = await _client
          .from('trip_members')
          .select('id, trip_id, display_name, user_id, status, role')
          .eq('trip_id', tripId)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: true);
      return (rows as List<dynamic>)
          .whereType<Map>()
          .map((item) => _slotFromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<TripMemberSlot> joinTripByCode({
    required String code,
    required UserProfile user,
    String? claimMemberSlotId,
  }) async {
    if (!isValidInviteCode(code)) {
      throw const InviteServiceException(
        InviteServiceErrorCode.invalidCode,
        'Enter a valid 6-character invite code.',
      );
    }
    try {
      final raw = await _client.rpc(
        'join_trip_by_code',
        params: {
          'p_code': normalizeInviteCode(code),
          'p_claim_member_id': claimMemberSlotId,
        },
      );
      return _slotFromJson(Map<String, dynamic>.from(raw as Map));
    } catch (e) {
      _rethrowMapped(e);
    }
  }
}
