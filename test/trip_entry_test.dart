import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_splitter/core/invite_code.dart';
import 'package:trip_splitter/core/online_models.dart';
import 'package:trip_splitter/core/trip_invite_service.dart';
import 'package:trip_splitter/main.dart';
import 'package:trip_splitter/services/local_trip_invite_store.dart';

void main() {
  const onlineProfile = UserProfile(
    id: 'u_online',
    username: 'rahul_07',
    displayName: 'Rahul',
    isLinked: false,
    isOfflineMode: false,
  );

  const offlineProfile = UserProfile(
    id: 'local_offline',
    displayName: 'Me',
    isLinked: false,
    isOfflineMode: true,
  );

  testWidgets('Empty welcome screen shows Create Trip and Join Trip', (
    WidgetTester tester,
  ) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      TripSplitterApp(
        initialProfile: onlineProfile,
        inviteService: LocalMockTripInviteService(random: Random(1)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create Trip'), findsOneWidget);
    expect(find.text('Join Trip'), findsOneWidget);
  });

  testWidgets(
    'Offline user creates trip without code and sees offline message on Join Trip',
    (WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        TripSplitterApp(
          initialProfile: offlineProfile,
          inviteService: LocalMockTripInviteService(random: Random(2)),
        ),
      );
      await tester.pumpAndSettle();

      // Join Trip explains offline requirement
      await tester.tap(find.byKey(const ValueKey('welcome_join_trip_button')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Connect to the internet and pick a username'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Create Trip succeeds locally without invite code
      await tester.tap(find.byKey(const ValueKey('welcome_create_trip_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('create_trip_name_field')),
        'Offline Goa',
      );
      await tester.tap(find.byKey(const ValueKey('create_trip_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Offline Goa'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip_invite_code_chip')), findsNothing);
      expect(find.textContaining('Trip created offline.'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kTripInvitesPrefsKey), isNull);
    },
  );

  testWidgets(
    'Online user creating a trip generates and persists a valid 6-char code',
    (WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        TripSplitterApp(
          initialProfile: onlineProfile,
          inviteService: LocalMockTripInviteService(random: Random(42)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('welcome_create_trip_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('create_trip_name_field')),
        'Manali Squad',
      );
      await tester.tap(find.byKey(const ValueKey('create_trip_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Manali Squad'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip_invite_code_chip')), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      final rawInvites = prefs.getString(kTripInvitesPrefsKey);
      expect(rawInvites, isNotNull);
      final map = jsonDecode(rawInvites!) as Map<String, dynamic>;
      expect(map.length, 1);
      final savedCode = (map.values.first as Map<String, dynamic>)['inviteCode']
          as String;
      expect(isValidInviteCode(savedCode), isTrue);
      expect(find.text('Code: $savedCode'), findsOneWidget);
    },
  );

  testWidgets(
    'Join Trip validates bad format and reports unknown valid code cleanly',
    (WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        TripSplitterApp(
          initialProfile: onlineProfile,
          inviteService: LocalMockTripInviteService(random: Random(5)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('welcome_join_trip_button')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('join_code_field')), '01O');
      await tester.tap(find.byKey(const ValueKey('join_check_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a valid 6-character code (no 0, O, 1, or I).'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('join_code_field')),
        'ABC234',
      );
      await tester.tap(find.byKey(const ValueKey('join_check_button')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Invite code not found'),
        findsOneWidget,
      );
    },
  );
}
