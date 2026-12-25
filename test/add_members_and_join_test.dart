import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_splitter/core/online_models.dart';
import 'package:trip_splitter/core/trip_invite_service.dart';
import 'package:trip_splitter/main.dart';
import 'package:trip_splitter/services/local_profile_store.dart';

void main() {
  const ownerProfile = UserProfile(
    id: 'u_owner',
    username: 'owner_01',
    displayName: 'Owner',
    isLinked: false,
    isOfflineMode: false,
  );

  const joinerProfile = UserProfile(
    id: 'u_joiner',
    username: 'joiner_01',
    displayName: 'Priya',
    isLinked: false,
    isOfflineMode: false,
  );

  testWidgets(
    'Code chip opens AddMembersSheet with copy, share, pause, and reset code',
    (WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedText = args['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final service = LocalMockTripInviteService(
        random: Random(11),
        seedProfiles: kMockSearchSampleProfiles,
      );

      await tester.pumpWidget(
        TripSplitterApp(
          initialProfile: ownerProfile,
          inviteService: service,
        ),
      );
      await tester.pumpAndSettle();

      // Create an online trip first
      await tester.tap(find.byKey(const ValueKey('welcome_create_trip_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('create_trip_name_field')),
        'Goa Squad',
      );
      await tester.tap(find.byKey(const ValueKey('create_trip_submit_button')));
      await tester.pumpAndSettle();

      final initialChip = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('trip_invite_code_chip')),
          matching: find.byType(Text),
        ),
      );
      final oldCode = initialChip.data!.replaceFirst('Code: ', '');

      // Tap Code chip to open AddMembersSheet
      await tester.tap(find.byKey(const ValueKey('trip_invite_code_chip')));
      await tester.pumpAndSettle();

      expect(find.text('Add Members'), findsOneWidget);

      // Copy code
      await tester.tap(find.byKey(const ValueKey('add_members_copy_code_button')));
      await tester.pumpAndSettle();
      expect(copiedText, oldCode);

      // Share message
      await tester.tap(find.byKey(const ValueKey('add_members_share_button')));
      await tester.pumpAndSettle();
      expect(copiedText, contains('Goa Squad'));
      expect(copiedText, contains(oldCode));

      // Pause invites
      await tester.tap(find.byKey(const ValueKey('pause_invites_switch')));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);

      // Reset code
      await tester.tap(find.byKey(const ValueKey('reset_invite_code_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_reset_code_button')));
      await tester.pumpAndSettle();

      // Close sheet and verify old code no longer resolves while chip updated
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pumpAndSettle();

      final updatedChip = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('trip_invite_code_chip')),
          matching: find.byType(Text),
        ),
      );
      final newCode = updatedChip.data!.replaceFirst('Code: ', '');
      expect(newCode, isNot(oldCode));

      await expectLater(
        () => service.previewTripByCode(
          code: oldCode,
          viewerUserId: joinerProfile.id,
        ),
        throwsA(isA<InviteServiceException>()),
      );
    },
  );

  testWidgets(
    'AddMembersSheet searches @sample_rahul (Guest), invites Pending, and adds Local guest name',
    (WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      final service = LocalMockTripInviteService(
        random: Random(19),
        seedProfiles: kMockSearchSampleProfiles,
      );

      await tester.pumpWidget(
        TripSplitterApp(
          initialProfile: ownerProfile,
          inviteService: service,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('welcome_create_trip_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('create_trip_name_field')),
        'Manali Trip',
      );
      await tester.tap(find.byKey(const ValueKey('create_trip_submit_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('trip_invite_code_chip')));
      await tester.pumpAndSettle();

      // Search for @sample_rahul
      await tester.enterText(
        find.byKey(const ValueKey('invite_username_search_field')),
        'sample_rahul',
      );
      await tester.pump(const Duration(milliseconds: 280));
      await tester.pumpAndSettle();

      expect(find.text('@sample_rahul'), findsOneWidget);
      expect(find.text('Guest'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('invite_user_sample_rahul')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pending'), findsOneWidget);

      // Add name-only local guest
      await tester.ensureVisible(
        find.byKey(const ValueKey('add_guest_name_field')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('add_guest_name_field')),
        'Vikram',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('add_guest_name_button')),
      );
      await tester.tap(find.byKey(const ValueKey('add_guest_name_button')));
      await tester.pumpAndSettle();

      expect(find.text('Vikram'), findsNWidgets(2));
      expect(find.text('Local'), findsOneWidget);
    },
  );

  testWidgets(
    'JoinTripSheet previews trip, claims guest slot, and handles already-joined idempotently',
    (WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      final service = LocalMockTripInviteService(random: Random(23));
      final created = await service.createOnlineTripWithCode(
        tripName: 'Jaipur Weekend',
        creator: ownerProfile,
      );
      final guestSlot = await service.addGuestMember(
        tripId: created.settings.tripId,
        actorUserId: ownerProfile.id,
        displayName: 'Priya Guest',
      );
      final code = created.settings.inviteCode;

      await tester.pumpWidget(
        TripSplitterApp(
          initialProfile: joinerProfile,
          inviteService: service,
        ),
      );
      await tester.pumpAndSettle();

      // Open Join Trip from empty welcome screen
      await tester.tap(find.byKey(const ValueKey('welcome_join_trip_button')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('join_code_field')), code);
      await tester.tap(find.byKey(const ValueKey('join_check_button')));
      await tester.pumpAndSettle();

      expect(find.text('Jaipur Weekend'), findsOneWidget);
      expect(find.text("Claim Priya Guest's spot"), findsOneWidget);
      expect(find.text('Join as new member'), findsOneWidget);

      // Claim the guest slot
      await tester.tap(find.byKey(ValueKey('claim_slot_${guestSlot.id}')));
      await tester.tap(find.byKey(const ValueKey('confirm_join_trip_button')));
      await tester.pumpAndSettle();

      expect(find.text('Jaipur Weekend'), findsOneWidget);

      // Re-entering same code shows "You're already in this trip"
      await tester.tap(find.byTooltip('Switch / Create Trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('join_code_field')), code);
      await tester.tap(find.byKey(const ValueKey('join_check_button')));
      await tester.pumpAndSettle();

      expect(find.text("You're already in this trip"), findsOneWidget);
      expect(find.text('Open trip'), findsOneWidget);
    },
  );
}
