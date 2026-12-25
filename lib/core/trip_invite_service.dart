/// Pure-Dart service contract and in-memory mock for username identity and trip invites.
library;

import 'dart:math';

import 'invite_code.dart';
import 'online_models.dart';
import 'username.dart';

/// Typed failure codes raised by [TripInviteService] operations.
enum InviteServiceErrorCode {
  offline,
  invalidUsername,
  usernameTaken,
  invalidCode,
  codeNotFound,
  invitesPaused,
  codeExpired,
  slotAlreadyClaimed,
  alreadyJoined,
  notOwner,
  unauthorized,
}

/// Typed exception thrown by [TripInviteService] implementations.
class InviteServiceException implements Exception {
  final InviteServiceErrorCode code;
  final String message;

  const InviteServiceException(this.code, this.message);

  @override
  String toString() => 'InviteServiceException(${code.name}): $message';
}

/// Service interface for `@username` identity and 6-character trip invite flows.
abstract class TripInviteService {
  Future<bool> isUsernameAvailable(String username);

  Future<UserProfile> createAnonymousProfile({
    required String username,
    required String displayName,
    String? upiId,
  });

  /// Returns public-only summaries matching [query].
  Future<List<PublicProfileSummary>> searchByUsername(String query);

  Future<({TripInviteSettings settings, List<TripMemberSlot> members})>
      createOnlineTripWithCode({
    required String tripName,
    required UserProfile creator,
    DateTime? expiresAt,
  });

  Future<TripInviteSettings> resetInviteCode({
    required String tripId,
    required String actorUserId,
  });

  Future<TripInviteSettings> setInvitesEnabled({
    required String tripId,
    required String actorUserId,
    required bool enabled,
  });

  Future<TripMemberSlot> addGuestMember({
    required String tripId,
    required String actorUserId,
    required String displayName,
  });

  Future<TripMemberSlot> inviteMemberByUsername({
    required String tripId,
    required String actorUserId,
    required String username,
  });

  Future<TripPreview> previewTripByCode({
    required String code,
    required String viewerUserId,
  });

  Future<TripInviteSettings?> getTripInviteSettings({required String tripId});

  Future<List<TripMemberSlot>> getTripMembers({required String tripId});

  /// Joins a trip via invite [code].
  ///
  /// When [claimMemberSlotId] is provided, claims an unclaimed guest slot.
  /// If [user] is already a member of the trip, returns the existing membership
  /// idempotently.
  Future<TripMemberSlot> joinTripByCode({
    required String code,
    required UserProfile user,
    String? claimMemberSlotId,
  });
}

class _MockTripRecord {
  TripInviteSettings settings;
  final String creatorId;
  final List<TripMemberSlot> members;

  _MockTripRecord({
    required this.settings,
    required this.creatorId,
    required this.members,
  });
}

/// In-memory mock implementation of [TripInviteService] for UI development and tests.
class LocalMockTripInviteService implements TripInviteService {
  bool isOffline;
  final DateTime Function() _now;
  final Random _random;

  final Map<String, UserProfile> _profilesById = {};
  final Map<String, String> _userIdByUsername = {};
  final Map<String, _MockTripRecord> _tripsById = {};
  final Map<String, String> _tripIdByCode = {};
  int _idCounter = 0;

  LocalMockTripInviteService({
    this.isOffline = false,
    DateTime Function()? now,
    Random? random,
    Iterable<UserProfile> seedProfiles = const [],
  })  : _now = now ?? DateTime.now,
        _random = random ?? Random.secure() {
    for (final profile in seedProfiles) {
      _profilesById[profile.id] = profile;
      if (profile.username != null) {
        final norm = normalizeUsername(profile.username!);
        _userIdByUsername[norm] = profile.id;
      }
    }
  }

  String _nextId(String prefix) => '${prefix}_${++_idCounter}';

  void _requireOnline() {
    if (isOffline) {
      throw const InviteServiceException(
        InviteServiceErrorCode.offline,
        'You appear to be offline. Please reconnect and try again.',
      );
    }
  }

  String _generateUniqueCode() {
    for (var attempt = 0; attempt < 20; attempt++) {
      final candidate = generateInviteCode(random: _random);
      if (!_tripIdByCode.containsKey(candidate)) return candidate;
    }
    throw const InviteServiceException(
      InviteServiceErrorCode.invalidCode,
      'Could not generate a unique invite code.',
    );
  }

  _MockTripRecord _requireTripById(String tripId) {
    final record = _tripsById[tripId];
    if (record == null) {
      throw const InviteServiceException(
        InviteServiceErrorCode.codeNotFound,
        'Trip not found.',
      );
    }
    return record;
  }

  void _requireOwner(_MockTripRecord record, String actorUserId) {
    if (record.creatorId != actorUserId) {
      throw const InviteServiceException(
        InviteServiceErrorCode.notOwner,
        'Only the trip owner can perform this action.',
      );
    }
  }

  _MockTripRecord _requireTripByCode(String rawCode) {
    if (!isValidInviteCode(rawCode)) {
      throw const InviteServiceException(
        InviteServiceErrorCode.invalidCode,
        'Enter a valid 6-character invite code.',
      );
    }
    final normalized = normalizeInviteCode(rawCode);
    final tripId = _tripIdByCode[normalized];
    if (tripId == null) {
      throw const InviteServiceException(
        InviteServiceErrorCode.codeNotFound,
        'No trip found for that invite code.',
      );
    }
    return _tripsById[tripId]!;
  }

  bool _isExpired(TripInviteSettings settings) {
    final expiresAt = settings.expiresAt;
    if (expiresAt == null) return false;
    return !_now().isBefore(expiresAt);
  }

  @override
  Future<bool> isUsernameAvailable(String username) async {
    _requireOnline();
    final validationError = validateUsername(username);
    if (validationError != null) {
      throw InviteServiceException(
        InviteServiceErrorCode.invalidUsername,
        validationError,
      );
    }
    final normalized = normalizeUsername(username);
    return !_userIdByUsername.containsKey(normalized);
  }

  @override
  Future<UserProfile> createAnonymousProfile({
    required String username,
    required String displayName,
    String? upiId,
  }) async {
    _requireOnline();
    final validationError = validateUsername(username);
    if (validationError != null) {
      throw InviteServiceException(
        InviteServiceErrorCode.invalidUsername,
        validationError,
      );
    }
    final normalized = normalizeUsername(username);
    if (_userIdByUsername.containsKey(normalized)) {
      throw const InviteServiceException(
        InviteServiceErrorCode.usernameTaken,
        'That username is already taken.',
      );
    }

    final cleanName =
        displayName.trim().isEmpty ? normalized : displayName.trim();
    final profile = UserProfile(
      id: _nextId('user'),
      username: normalized,
      displayName: cleanName,
      isLinked: false,
      isOfflineMode: false,
      upiId: upiId?.trim().isEmpty == true ? null : upiId?.trim(),
    );

    _profilesById[profile.id] = profile;
    _userIdByUsername[normalized] = profile.id;
    return profile;
  }

  @override
  Future<List<PublicProfileSummary>> searchByUsername(String query) async {
    _requireOnline();
    final normalized = normalizeUsername(query);
    if (normalized.isEmpty) return const [];

    final matches = _profilesById.values
        .where((p) => p.username != null && p.username!.contains(normalized))
        .map(
          (p) => PublicProfileSummary(
            id: p.id,
            username: p.username!,
            displayName: p.displayName,
            isLinked: p.isLinked,
          ),
        )
        .toList()
      ..sort((a, b) => a.username.compareTo(b.username));

    return matches;
  }

  @override
  Future<({TripInviteSettings settings, List<TripMemberSlot> members})>
      createOnlineTripWithCode({
    required String tripName,
    required UserProfile creator,
    DateTime? expiresAt,
  }) async {
    _requireOnline();
    final cleanName = tripName.trim().isEmpty ? 'Untitled Trip' : tripName.trim();
    final tripId = _nextId('trip');
    final code = _generateUniqueCode();

    _profilesById.putIfAbsent(creator.id, () => creator);
    if (creator.username != null) {
      _userIdByUsername.putIfAbsent(
        normalizeUsername(creator.username!),
        () => creator.id,
      );
    }

    final settings = TripInviteSettings(
      tripId: tripId,
      tripName: cleanName,
      inviteCode: code,
      invitesEnabled: true,
      expiresAt: expiresAt,
    );
    final ownerSlot = TripMemberSlot(
      id: _nextId('slot'),
      tripId: tripId,
      displayName: creator.displayName,
      userId: creator.id,
      username: creator.username,
      status: MemberStatus.accepted,
      role: MemberRole.owner,
    );

    _tripsById[tripId] = _MockTripRecord(
      settings: settings,
      creatorId: creator.id,
      members: [ownerSlot],
    );
    _tripIdByCode[code] = tripId;

    return (settings: settings, members: [ownerSlot]);
  }

  @override
  Future<TripInviteSettings> resetInviteCode({
    required String tripId,
    required String actorUserId,
  }) async {
    _requireOnline();
    final record = _requireTripById(tripId);
    _requireOwner(record, actorUserId);

    final oldCode = record.settings.inviteCode;
    final newCode = _generateUniqueCode();
    _tripIdByCode.remove(oldCode);
    _tripIdByCode[newCode] = tripId;
    record.settings = record.settings.copyWith(inviteCode: newCode);

    return record.settings;
  }

  @override
  Future<TripInviteSettings> setInvitesEnabled({
    required String tripId,
    required String actorUserId,
    required bool enabled,
  }) async {
    _requireOnline();
    final record = _requireTripById(tripId);
    _requireOwner(record, actorUserId);

    record.settings = record.settings.copyWith(invitesEnabled: enabled);
    return record.settings;
  }

  @override
  Future<TripMemberSlot> addGuestMember({
    required String tripId,
    required String actorUserId,
    required String displayName,
  }) async {
    _requireOnline();
    final record = _requireTripById(tripId);
    _requireOwner(record, actorUserId);

    final cleanName = displayName.trim().isEmpty ? 'Guest' : displayName.trim();
    final slot = TripMemberSlot(
      id: _nextId('slot'),
      tripId: tripId,
      displayName: cleanName,
      status: MemberStatus.local,
      role: MemberRole.member,
    );
    record.members.add(slot);
    return slot;
  }

  @override
  Future<TripMemberSlot> inviteMemberByUsername({
    required String tripId,
    required String actorUserId,
    required String username,
  }) async {
    _requireOnline();
    final record = _requireTripById(tripId);
    _requireOwner(record, actorUserId);

    final validationError = validateUsername(username);
    if (validationError != null) {
      throw InviteServiceException(
        InviteServiceErrorCode.invalidUsername,
        validationError,
      );
    }

    final normalized = normalizeUsername(username);
    final targetUserId = _userIdByUsername[normalized];
    if (targetUserId == null) {
      throw const InviteServiceException(
        InviteServiceErrorCode.codeNotFound,
        'No user found with that username.',
      );
    }

    final alreadyInTrip = record.members.any((m) => m.userId == targetUserId);
    if (alreadyInTrip) {
      throw const InviteServiceException(
        InviteServiceErrorCode.alreadyJoined,
        'This user is already in the trip.',
      );
    }

    final targetProfile = _profilesById[targetUserId]!;
    final slot = TripMemberSlot(
      id: _nextId('slot'),
      tripId: tripId,
      displayName: targetProfile.displayName,
      userId: targetProfile.id,
      username: targetProfile.username,
      status: MemberStatus.pending,
      role: MemberRole.member,
    );
    record.members.add(slot);
    return slot;
  }

  @override
  Future<TripPreview> previewTripByCode({
    required String code,
    required String viewerUserId,
  }) async {
    _requireOnline();
    final record = _requireTripByCode(code);

    if (_isExpired(record.settings)) {
      throw const InviteServiceException(
        InviteServiceErrorCode.codeExpired,
        'This invite code has expired.',
      );
    }

    final creator = _profilesById[record.creatorId];
    final guestSlots = record.members.where((m) => m.isGuestSlot).toList();
    final alreadyJoined = record.members.any((m) => m.userId == viewerUserId);

    return TripPreview(
      tripId: record.settings.tripId,
      tripName: record.settings.tripName,
      creatorDisplayName: creator?.displayName ?? 'Trip Owner',
      creatorUsername: creator?.username ?? 'owner',
      memberCount: record.members.length,
      guestSlots: guestSlots,
      alreadyJoined: alreadyJoined,
      invitesEnabled: record.settings.invitesEnabled,
    );
  }

  /// Restores a previously saved local owner trip back into memory on startup.
  ///
  /// Safe to call repeatedly; existing trips with the same `tripId` are kept.
  void restorePersistedTrip({
    required TripInviteSettings settings,
    required UserProfile owner,
    Iterable<TripMemberSlot> existingMembers = const [],
  }) {
    if (_tripsById.containsKey(settings.tripId)) return;

    _profilesById.putIfAbsent(owner.id, () => owner);
    if (owner.username != null) {
      _userIdByUsername.putIfAbsent(
        normalizeUsername(owner.username!),
        () => owner.id,
      );
    }

    final memberList = existingMembers.isNotEmpty
        ? existingMembers.toList()
        : <TripMemberSlot>[
            TripMemberSlot(
              id: _nextId('slot'),
              tripId: settings.tripId,
              displayName: owner.displayName,
              userId: owner.id,
              username: owner.username,
              status: MemberStatus.accepted,
              role: MemberRole.owner,
            ),
          ];

    _tripsById[settings.tripId] = _MockTripRecord(
      settings: settings,
      creatorId: owner.id,
      members: memberList,
    );
    _tripIdByCode[normalizeInviteCode(settings.inviteCode)] = settings.tripId;
  }

  @override
  Future<TripInviteSettings?> getTripInviteSettings({
    required String tripId,
  }) async {
    return _tripsById[tripId]?.settings;
  }

  @override
  Future<List<TripMemberSlot>> getTripMembers({
    required String tripId,
  }) async {
    final record = _tripsById[tripId];
    if (record == null) return const [];
    return List<TripMemberSlot>.unmodifiable(record.members);
  }

  @override
  Future<TripMemberSlot> joinTripByCode({
    required String code,
    required UserProfile user,
    String? claimMemberSlotId,
  }) async {
    _requireOnline();
    final record = _requireTripByCode(code);

    // Idempotent duplicate join: return existing membership if already joined.
    final existingIdx = record.members.indexWhere((m) => m.userId == user.id);
    if (existingIdx >= 0) {
      return record.members[existingIdx];
    }

    if (!record.settings.invitesEnabled) {
      throw const InviteServiceException(
        InviteServiceErrorCode.invitesPaused,
        'Invites are currently paused for this trip.',
      );
    }

    if (_isExpired(record.settings)) {
      throw const InviteServiceException(
        InviteServiceErrorCode.codeExpired,
        'This invite code has expired.',
      );
    }

    _profilesById.putIfAbsent(user.id, () => user);
    if (user.username != null) {
      _userIdByUsername.putIfAbsent(
        normalizeUsername(user.username!),
        () => user.id,
      );
    }

    if (claimMemberSlotId != null) {
      final slotIdx =
          record.members.indexWhere((m) => m.id == claimMemberSlotId);
      if (slotIdx < 0) {
        throw const InviteServiceException(
          InviteServiceErrorCode.codeNotFound,
          'Selected guest slot was not found.',
        );
      }
      final targetSlot = record.members[slotIdx];
      if (!targetSlot.isGuestSlot) {
        throw const InviteServiceException(
          InviteServiceErrorCode.slotAlreadyClaimed,
          'This guest slot has already been claimed.',
        );
      }
      final claimed = targetSlot.copyWith(
        displayName: user.displayName,
        userId: user.id,
        username: user.username,
        status: MemberStatus.accepted,
      );
      record.members[slotIdx] = claimed;
      return claimed;
    }

    final slot = TripMemberSlot(
      id: _nextId('slot'),
      tripId: record.settings.tripId,
      displayName: user.displayName,
      userId: user.id,
      username: user.username,
      status: MemberStatus.accepted,
      role: MemberRole.member,
    );
    record.members.add(slot);
    return slot;
  }
}
