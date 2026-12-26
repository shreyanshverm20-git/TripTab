import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_splitter/core/online_models.dart';
import 'package:trip_splitter/core/trip_invite_service.dart';
import 'package:trip_splitter/services/supabase_config.dart';
import 'package:trip_splitter/services/supabase_trip_invite_service.dart';

void main() {
  group('SupabaseConfig', () {
    test('isConfigured is false by default without dart-define values', () {
      expect(SupabaseConfig.url, isEmpty);
      expect(SupabaseConfig.anonKey, isEmpty);
      expect(SupabaseConfig.isConfigured, isFalse);
    });
  });

  group('mapSupabaseErrorTag', () {
    const cases = <String, InviteServiceErrorCode>{
      'PROFILE_ALREADY_EXISTS': InviteServiceErrorCode.profileAlreadyExists,
      'PROFILE_REQUIRED': InviteServiceErrorCode.profileRequired,
      'INVALID_DISPLAY_NAME': InviteServiceErrorCode.invalidDisplayName,
      'INVALID_TRIP_NAME': InviteServiceErrorCode.invalidTripName,
      'TRIP_ID_CONFLICT': InviteServiceErrorCode.tripIdConflict,
      'CODE_GENERATION_FAILED': InviteServiceErrorCode.codeGenerationFailed,
      'INVALID_USERNAME': InviteServiceErrorCode.invalidUsername,
      'USERNAME_TAKEN': InviteServiceErrorCode.usernameTaken,
      'INVALID_CODE': InviteServiceErrorCode.invalidCode,
      'CODE_NOT_FOUND': InviteServiceErrorCode.codeNotFound,
      'INVITES_PAUSED': InviteServiceErrorCode.invitesPaused,
      'CODE_EXPIRED': InviteServiceErrorCode.codeExpired,
      'USER_NOT_FOUND': InviteServiceErrorCode.userNotFound,
      'ALREADY_INVITED': InviteServiceErrorCode.alreadyInvited,
      'INVITE_NOT_FOUND': InviteServiceErrorCode.inviteNotFound,
      'SLOT_NOT_FOUND': InviteServiceErrorCode.slotNotFound,
      'SLOT_ALREADY_CLAIMED': InviteServiceErrorCode.slotAlreadyClaimed,
      'ALREADY_JOINED': InviteServiceErrorCode.alreadyJoined,
      'NOT_OWNER': InviteServiceErrorCode.notOwner,
      'UNAUTHORIZED': InviteServiceErrorCode.unauthorized,
    };

    test('maps every SQL exception tag to the expected InviteServiceErrorCode', () {
      cases.forEach((tag, expectedCode) {
        final mapped = mapSupabaseErrorTag('ERROR: $tag');
        expect(mapped.code, expectedCode, reason: 'Failed for tag $tag');
        expect(mapped.message, isNotEmpty);
        expect(mapped.message, isNot(contains(tag)));
      });
    });

    test('falls back to unknown with a safe message for unexpected errors', () {
      final mapped = mapSupabaseErrorTag('PostgrestException: internal stack');
      expect(mapped.code, InviteServiceErrorCode.unknown);
      expect(mapped.message, isNot(contains('Postgrest')));
    });
  });

  group('generateUuidV4', () {
    test('produces a valid RFC 4122 v4 UUID string', () {
      final uuid = generateUuidV4(Random(42));
      final v4Regex = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      expect(v4Regex.hasMatch(uuid), isTrue, reason: 'Got $uuid');
    });
  });

  group('PendingTripInvite.fromJson', () {
    test('parses all fields from get_my_pending_invites row', () {
      final invite = PendingTripInvite.fromJson({
        'member_slot_id': 'slot_1',
        'trip_id': 'trip_1',
        'trip_name': 'Goa Trip',
        'creator_display_name': 'Rahul',
        'creator_username': 'rahul_07',
        'member_count': 4,
        'invited_at': '2026-12-26T10:00:00.000Z',
      });
      expect(invite.memberSlotId, 'slot_1');
      expect(invite.tripId, 'trip_1');
      expect(invite.tripName, 'Goa Trip');
      expect(invite.creatorDisplayName, 'Rahul');
      expect(invite.creatorUsername, 'rahul_07');
      expect(invite.memberCount, 4);
      expect(invite.invitedAt.toUtc().year, 2026);
    });
  });

  group('LocalMockTripInviteService aligned SQL semantics', () {
    const owner = UserProfile(
      id: 'u_owner',
      username: 'owner_01',
      displayName: 'Owner',
      isLinked: false,
      isOfflineMode: false,
    );
    const friend = UserProfile(
      id: 'u_friend',
      username: 'friend_01',
      displayName: 'Friend',
      isLinked: false,
      isOfflineMode: false,
    );
    const third = UserProfile(
      id: 'u_third',
      username: 'third_01',
      displayName: 'Third',
      isLinked: false,
      isOfflineMode: false,
    );

    test('invite errors, decline/re-invite, pending inbox, and member invite', () async {
      final service = LocalMockTripInviteService(
        random: Random(7),
        seedProfiles: const [owner, friend, third],
      );
      final created = await service.createOnlineTripWithCode(
        tripName: 'Rishikesh',
        creator: owner,
      );
      final tripId = created.settings.tripId;

      // Missing user -> userNotFound
      await expectLater(
        () => service.inviteMemberByUsername(
          tripId: tripId,
          actorUserId: owner.id,
          username: 'no_such_user',
        ),
        throwsA(
          isA<InviteServiceException>().having(
            (e) => e.code,
            'code',
            InviteServiceErrorCode.userNotFound,
          ),
        ),
      );

      // Invite friend
      await service.inviteMemberByUsername(
        tripId: tripId,
        actorUserId: owner.id,
        username: 'friend_01',
      );

      // Duplicate pending invite -> alreadyInvited
      await expectLater(
        () => service.inviteMemberByUsername(
          tripId: tripId,
          actorUserId: owner.id,
          username: 'friend_01',
        ),
        throwsA(
          isA<InviteServiceException>().having(
            (e) => e.code,
            'code',
            InviteServiceErrorCode.alreadyInvited,
          ),
        ),
      );

      // Friend sees invite and declines
      service.setCurrentUserId(friend.id);
      final pending = await service.getMyPendingInvites();
      expect(pending, hasLength(1));
      expect(pending.first.tripName, 'Rishikesh');

      await service.respondToTripInvite(tripId: tripId, accept: false);
      expect(await service.getMyPendingInvites(), isEmpty);

      // Re-inviting declined friend succeeds
      await service.inviteMemberByUsername(
        tripId: tripId,
        actorUserId: owner.id,
        username: 'friend_01',
      );
      service.setCurrentUserId(friend.id);
      await service.respondToTripInvite(tripId: tripId, accept: true);

      // Non-owner accepted member can invite another user
      await service.inviteMemberByUsername(
        tripId: tripId,
        actorUserId: friend.id,
        username: 'third_01',
      );
      service.setCurrentUserId(third.id);
      expect(await service.getMyPendingInvites(), hasLength(1));
    });

    test('join preserves guest displayName, throws slotNotFound, and preview allows paused for joined member', () async {
      final service = LocalMockTripInviteService(
        random: Random(9),
        seedProfiles: const [owner, friend],
      );
      final created = await service.createOnlineTripWithCode(
        tripName: 'Kasol',
        creator: owner,
      );
      final guest = await service.addGuestMember(
        tripId: created.settings.tripId,
        actorUserId: owner.id,
        displayName: 'Original Guest Name',
      );

      await expectLater(
        () => service.joinTripByCode(
          code: created.settings.inviteCode,
          user: friend,
          claimMemberSlotId: 'does_not_exist',
        ),
        throwsA(
          isA<InviteServiceException>().having(
            (e) => e.code,
            'code',
            InviteServiceErrorCode.slotNotFound,
          ),
        ),
      );

      final claimed = await service.joinTripByCode(
        code: created.settings.inviteCode,
        user: friend,
        claimMemberSlotId: guest.id,
      );
      expect(claimed.displayName, 'Original Guest Name');
      expect(claimed.status, MemberStatus.accepted);

      await service.setInvitesEnabled(
        tripId: created.settings.tripId,
        actorUserId: owner.id,
        enabled: false,
      );

      // Already-joined member can still preview paused trip
      final preview = await service.previewTripByCode(
        code: created.settings.inviteCode,
        viewerUserId: friend.id,
      );
      expect(preview.alreadyJoined, isTrue);
    });
  });
}
