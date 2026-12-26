/// Pure-Dart immutable models for TripTab online identity and trip invites.
library;

/// Membership status for a participant slot inside a trip.
enum MemberStatus { local, pending, accepted, declined }

/// Role of a participant slot inside a trip.
enum MemberRole { owner, member }

/// Full profile model owned by the current signed-in or offline user.
class UserProfile {
  final String id;
  final String? username;
  final String displayName;
  final bool isLinked;
  final bool isOfflineMode;
  final String? upiId;

  const UserProfile({
    required this.id,
    this.username,
    required this.displayName,
    required this.isLinked,
    required this.isOfflineMode,
    this.upiId,
  });

  UserProfile copyWith({
    String? username,
    String? displayName,
    bool? isLinked,
    bool? isOfflineMode,
    String? upiId,
  }) {
    return UserProfile(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      isLinked: isLinked ?? this.isLinked,
      isOfflineMode: isOfflineMode ?? this.isOfflineMode,
      upiId: upiId ?? this.upiId,
    );
  }
}

/// Public-only user summary safe to expose in username search results.
///
/// Intentionally omits private fields such as `upiId` and `isOfflineMode`.
class PublicProfileSummary {
  final String id;
  final String username;
  final String displayName;
  final bool isLinked;

  const PublicProfileSummary({
    required this.id,
    required this.username,
    required this.displayName,
    required this.isLinked,
  });
}

/// A member or claimable guest slot inside an online trip.
class TripMemberSlot {
  final String id;
  final String tripId;
  final String displayName;
  final String? userId;
  final String? username;
  final MemberStatus status;
  final MemberRole role;

  const TripMemberSlot({
    required this.id,
    required this.tripId,
    required this.displayName,
    this.userId,
    this.username,
    required this.status,
    required this.role,
  });

  bool get isGuestSlot => userId == null && status == MemberStatus.local;

  TripMemberSlot copyWith({
    String? displayName,
    String? userId,
    String? username,
    MemberStatus? status,
    MemberRole? role,
  }) {
    return TripMemberSlot(
      id: id,
      tripId: tripId,
      displayName: displayName ?? this.displayName,
      userId: userId ?? this.userId,
      username: username ?? this.username,
      status: status ?? this.status,
      role: role ?? this.role,
    );
  }
}

/// Invite configuration and metadata for a trip.
class TripInviteSettings {
  final String tripId;
  final String tripName;
  final String inviteCode;
  final bool invitesEnabled;
  final DateTime? expiresAt;

  const TripInviteSettings({
    required this.tripId,
    required this.tripName,
    required this.inviteCode,
    required this.invitesEnabled,
    this.expiresAt,
  });

  TripInviteSettings copyWith({
    String? tripName,
    String? inviteCode,
    bool? invitesEnabled,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
  }) {
    return TripInviteSettings(
      tripId: tripId,
      tripName: tripName ?? this.tripName,
      inviteCode: inviteCode ?? this.inviteCode,
      invitesEnabled: invitesEnabled ?? this.invitesEnabled,
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
    );
  }
}

/// Preview shown to a user before confirming a trip join by invite code.
class TripPreview {
  final String tripId;
  final String tripName;
  final String creatorDisplayName;
  final String creatorUsername;
  final int memberCount;
  final List<TripMemberSlot> guestSlots;
  final bool alreadyJoined;
  final bool hasPendingInvite;
  final bool invitesEnabled;

  const TripPreview({
    required this.tripId,
    required this.tripName,
    required this.creatorDisplayName,
    required this.creatorUsername,
    required this.memberCount,
    required this.guestSlots,
    required this.alreadyJoined,
    this.hasPendingInvite = false,
    required this.invitesEnabled,
  });
}

/// A pending `@username` trip invite returned by `get_my_pending_invites`.
class PendingTripInvite {
  final String memberSlotId;
  final String tripId;
  final String tripName;
  final String creatorDisplayName;
  final String creatorUsername;
  final int memberCount;
  final DateTime invitedAt;

  const PendingTripInvite({
    required this.memberSlotId,
    required this.tripId,
    required this.tripName,
    required this.creatorDisplayName,
    required this.creatorUsername,
    required this.memberCount,
    required this.invitedAt,
  });

  factory PendingTripInvite.fromJson(Map<String, dynamic> json) {
    final rawInvitedAt = json['invited_at']?.toString();
    return PendingTripInvite(
      memberSlotId: (json['member_slot_id'] ?? '').toString(),
      tripId: (json['trip_id'] ?? '').toString(),
      tripName: (json['trip_name'] ?? 'Trip').toString(),
      creatorDisplayName: (json['creator_display_name'] ?? 'Trip Owner').toString(),
      creatorUsername: (json['creator_username'] ?? '').toString(),
      memberCount: (json['member_count'] as num?)?.toInt() ?? 0,
      invitedAt: rawInvitedAt != null
          ? (DateTime.tryParse(rawInvitedAt) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}
