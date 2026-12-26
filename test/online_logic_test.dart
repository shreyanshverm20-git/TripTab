import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_splitter/core/invite_code.dart';
import 'package:trip_splitter/core/online_models.dart';
import 'package:trip_splitter/core/trip_invite_service.dart';
import 'package:trip_splitter/core/username.dart';

Matcher _throwsServiceCode(InviteServiceErrorCode expected) => throwsA(
      isA<InviteServiceException>().having((e) => e.code, 'code', expected),
    );

void main() {
  group('username helpers', () {
    test('normalizes whitespace, single leading @, and casing', () {
      expect(normalizeUsername('  @Rahul_99  '), 'rahul_99');
      expect(normalizeUsername('Priya'), 'priya');
      expect(normalizeUsername('@@double'), '@double');
    });

    test('validates length limits, allowed characters, and leading char', () {
      expect(validateUsername('@ab'), isNotNull);
      expect(validateUsername('a' * 21), isNotNull);
      expect(validateUsername('_alice'), isNotNull);
      expect(validateUsername('alice-bob'), isNotNull);
      expect(validateUsername('@@alice'), isNotNull);

      expect(validateUsername('@abc'), isNull);
      expect(validateUsername('1_user_20_chars_long'), isNull);
      expect(validateUsername('Rahul_07'), isNull);
    });

    test('blocks all reserved usernames case-insensitively', () {
      for (final word in kReservedUsernames) {
        expect(validateUsername(word), isNotNull, reason: 'word=$word');
        expect(
          validateUsername('@${word.toUpperCase()}'),
          isNotNull,
          reason: 'upper=$word',
        );
      }
    });
  });

  group('invite code helpers', () {
    test('generates 6-char codes strictly from unambiguous alphabet', () {
      final rng = Random(42);
      for (var i = 0; i < 200; i++) {
        final code = generateInviteCode(random: rng);
        expect(code.length, 6);
        expect(code.contains('0'), isFalse);
        expect(code.contains('O'), isFalse);
        expect(code.contains('1'), isFalse);
        expect(code.contains('I'), isFalse);
        expect(isValidInviteCode(code), isTrue);
      }
    });

    test('normalizes spaces/hyphens and validates alphabet membership', () {
      expect(normalizeInviteCode(' abc-234 '), 'ABC234');
      expect(isValidInviteCode('abc - 234'), isTrue);
      expect(isValidInviteCode('ABC01O'), isFalse);
      expect(isValidInviteCode('ABC23I'), isFalse);
      expect(isValidInviteCode('ABC23'), isFalse);
      expect(isValidInviteCode('ABC2345'), isFalse);
    });

    test('formats WhatsApp invite message with trip name and normalized code', () {
      final msg = buildWhatsAppInviteMessage(
        tripName: 'Goa Weekend',
        code: 'ab-c 234',
      );
      expect(msg, contains('Goa Weekend'));
      expect(msg, contains('ABC234'));
    });
  });

  group('LocalMockTripInviteService', () {
    late DateTime currentTime;
    late LocalMockTripInviteService service;

    setUp(() {
      currentTime = DateTime(2026, 12, 25, 12, 0);
      service = LocalMockTripInviteService(
        now: () => currentTime,
        random: Random(7),
      );
    });

    test('checks username availability with case-insensitive uniqueness', () async {
      expect(await service.isUsernameAvailable('@Rahul'), isTrue);
      final rahul = await service.createAnonymousProfile(
        username: '  @Rahul ',
        displayName: 'Rahul',
        upiId: 'rahul@okaxis',
      );
      expect(rahul.username, 'rahul');
      expect(await service.isUsernameAvailable('rahul'), isFalse);
      expect(await service.isUsernameAvailable('RAHUL'), isFalse);
      expect(
        () => service.createAnonymousProfile(
          username: 'rahul',
          displayName: 'Clone',
        ),
        _throwsServiceCode(InviteServiceErrorCode.usernameTaken),
      );
    });

    test('searchByUsername returns PublicProfileSummary without private fields', () async {
      await service.createAnonymousProfile(
        username: 'rahul_dev',
        displayName: 'Rahul Dev',
        upiId: 'secret@upi',
      );
      final results = await service.searchByUsername('@RAHUL');
      expect(results.length, 1);
      expect(results.first, isA<PublicProfileSummary>());
      expect(results.first.username, 'rahul_dev');
      expect(results.first.displayName, 'Rahul Dev');
      expect(results.first.isLinked, isFalse);
    });

    test('resetInviteCode invalidates old code and rejects non-owners', () async {
      final owner = await service.createAnonymousProfile(
        username: 'owner1',
        displayName: 'Owner',
      );
      final other = await service.createAnonymousProfile(
        username: 'member1',
        displayName: 'Member',
      );
      final created = await service.createOnlineTripWithCode(
        tripName: 'Manali',
        creator: owner,
      );
      final oldCode = created.settings.inviteCode;

      expect(
        () => service.resetInviteCode(
          tripId: created.settings.tripId,
          actorUserId: other.id,
        ),
        _throwsServiceCode(InviteServiceErrorCode.notOwner),
      );

      final updated = await service.resetInviteCode(
        tripId: created.settings.tripId,
        actorUserId: owner.id,
      );
      expect(updated.inviteCode, isNot(oldCode));

      expect(
        () => service.previewTripByCode(
          code: oldCode,
          viewerUserId: other.id,
        ),
        _throwsServiceCode(InviteServiceErrorCode.codeNotFound),
      );
      final preview = await service.previewTripByCode(
        code: updated.inviteCode,
        viewerUserId: other.id,
      );
      expect(preview.tripName, 'Manali');
    });

    test('rejects paused invites and expired codes on join', () async {
      final owner = await service.createAnonymousProfile(
        username: 'alice',
        displayName: 'Alice',
      );
      final bob = await service.createAnonymousProfile(
        username: 'bob01',
        displayName: 'Bob',
      );
      final created = await service.createOnlineTripWithCode(
        tripName: 'Jaipur',
        creator: owner,
        expiresAt: currentTime.add(const Duration(hours: 2)),
      );
      final code = created.settings.inviteCode;

      await service.setInvitesEnabled(
        tripId: created.settings.tripId,
        actorUserId: owner.id,
        enabled: false,
      );
      // Aligned with SQL RPC preview_trip_by_code: raises invitesPaused for non-members
      expect(
        () => service.previewTripByCode(code: code, viewerUserId: bob.id),
        _throwsServiceCode(InviteServiceErrorCode.invitesPaused),
      );
      expect(
        () => service.joinTripByCode(code: code, user: bob),
        _throwsServiceCode(InviteServiceErrorCode.invitesPaused),
      );

      await service.setInvitesEnabled(
        tripId: created.settings.tripId,
        actorUserId: owner.id,
        enabled: true,
      );
      currentTime = currentTime.add(const Duration(hours: 3));
      expect(
        () => service.previewTripByCode(code: code, viewerUserId: bob.id),
        _throwsServiceCode(InviteServiceErrorCode.codeExpired),
      );
      expect(
        () => service.joinTripByCode(code: code, user: bob),
        _throwsServiceCode(InviteServiceErrorCode.codeExpired),
      );
    });

    test('supports idempotent duplicate join and guest slot claiming', () async {
      final owner = await service.createAnonymousProfile(
        username: 'host01',
        displayName: 'Host',
      );
      final priya = await service.createAnonymousProfile(
        username: 'priya',
        displayName: 'Priya',
      );
      final amit = await service.createAnonymousProfile(
        username: 'amit01',
        displayName: 'Amit',
      );
      final created = await service.createOnlineTripWithCode(
        tripName: 'Agra',
        creator: owner,
      );
      final code = created.settings.inviteCode;

      final guestSlot = await service.addGuestMember(
        tripId: created.settings.tripId,
        actorUserId: owner.id,
        displayName: 'Guest Priya',
      );
      expect(guestSlot.isGuestSlot, isTrue);

      final claimed = await service.joinTripByCode(
        code: code,
        user: priya,
        claimMemberSlotId: guestSlot.id,
      );
      expect(claimed.id, guestSlot.id);
      expect(claimed.userId, priya.id);
      expect(claimed.status, MemberStatus.accepted);

      // Duplicate join returns existing slot idempotently
      final duplicate = await service.joinTripByCode(code: code, user: priya);
      expect(duplicate.id, claimed.id);

      // Another user cannot claim the already-claimed slot
      expect(
        () => service.joinTripByCode(
          code: code,
          user: amit,
          claimMemberSlotId: guestSlot.id,
        ),
        _throwsServiceCode(InviteServiceErrorCode.slotAlreadyClaimed),
      );

      // Joining without a slot creates a new member slot
      final joinedAsNew = await service.joinTripByCode(code: code, user: amit);
      expect(joinedAsNew.id, isNot(guestSlot.id));
      expect(joinedAsNew.userId, amit.id);
      expect(joinedAsNew.role, MemberRole.member);
    });

    test('throws offline error code when offline', () async {
      service.isOffline = true;
      expect(
        () => service.isUsernameAvailable('rahul'),
        _throwsServiceCode(InviteServiceErrorCode.offline),
      );
      expect(
        () => service.searchByUsername('rahul'),
        _throwsServiceCode(InviteServiceErrorCode.offline),
      );
      expect(
        () => service.previewTripByCode(code: 'ABC234', viewerUserId: 'u1'),
        _throwsServiceCode(InviteServiceErrorCode.offline),
      );
    });
  });
}
