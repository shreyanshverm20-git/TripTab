import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_splitter/core/online_models.dart';
import 'package:trip_splitter/extra_features.dart';
import 'package:trip_splitter/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Auto-Bills independence from trips', () {
    testWidgets(
      'opening Auto-Bills and Add Auto-Bill sheet does not pre-load trip members',
      (tester) async {
        final store = TripTabExtraStore();
        await store.load();

        final tripPayload = jsonEncode({
          'activeIndex': 0,
          'trips': [
            {
              'id': 'trip_1',
              'name': 'Goa Trip',
              'members': [
                {'id': 'm1', 'name': 'Aman'},
                {'id': 'm2', 'name': 'Neha'},
              ],
              'expenses': <Map<String, dynamic>>[],
            },
          ],
        });
        SharedPreferences.setMockInitialValues({
          'tripsplit_storage_v2': tripPayload,
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AutoBillsTab(
                store: store,
                onStoreChanged: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Separate from your trips — add its own members here.'),
          findsOneWidget,
        );
        expect(find.text('Aman'), findsNothing);
        expect(find.text('Neha'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('new_auto_bill_button')));
        await tester.pumpAndSettle();

        expect(find.text('Aman'), findsNothing);
        expect(find.text('Neha'), findsNothing);
        expect(
          find.textContaining('No Auto-Bill members yet'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'adding independent members creates rule and posts to Auto-Bill history without touching trips',
      (tester) async {
        final tripPayload = jsonEncode({
          'activeIndex': 0,
          'trips': [
            {
              'id': 'trip_1',
              'name': 'Goa Trip',
              'members': [
                {'id': 'm1', 'name': 'Aman'},
                {'id': 'm2', 'name': 'Neha'},
              ],
              'expenses': <Map<String, dynamic>>[],
            },
          ],
        });
        SharedPreferences.setMockInitialValues({
          'tripsplit_storage_v2': tripPayload,
        });

        final store = TripTabExtraStore();
        await store.load();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AutoBillsTab(
                store: store,
                onStoreChanged: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('new_auto_bill_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Bill Name'),
          'Flat Wi-Fi',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Amount (₹)'),
          '1000',
        );

        final memberInput = find.byKey(const ValueKey('auto_bill_member_input'));
        final addMemberBtn =
            find.byKey(const ValueKey('auto_bill_add_member_button'));

        await tester.ensureVisible(memberInput);
        await tester.enterText(memberInput, 'Rohan');
        await tester.tap(addMemberBtn);
        await tester.pumpAndSettle();

        await tester.enterText(memberInput, 'Kabir');
        await tester.tap(addMemberBtn);
        await tester.pumpAndSettle();

        expect(store.autoBillMembers.map((m) => m.name).toList(), [
          'Rohan',
          'Kabir',
        ]);

        final logSwitch = find.text('Log first bill right now');
        await tester.ensureVisible(logSwitch);
        await tester.tap(logSwitch);
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const ValueKey('auto_bill_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(store.allAutoBills, hasLength(1));
        expect(store.allAutoBills.first.title, 'Flat Wi-Fi');
        expect(store.autoBillHistory, hasLength(1));
        expect(store.autoBillHistory.first.amount, 1000);
        expect(store.autoBillHistory.first.paidByName, 'Rohan');
        expect(store.autoBillHistory.first.splits.length, 2);

        // Verify trip storage was never mutated
        final prefs = await SharedPreferences.getInstance();
        final savedTripsRaw = prefs.getString('tripsplit_storage_v2')!;
        final decoded = jsonDecode(savedTripsRaw) as Map<String, dynamic>;
        final trip = (decoded['trips'] as List<dynamic>).first as Map<String, dynamic>;
        final tripMembers = (trip['members'] as List<dynamic>)
            .map((m) => (m as Map<String, dynamic>)['name'])
            .toList();
        expect(tripMembers, ['Aman', 'Neha']);
        expect(trip['expenses'] as List<dynamic>, isEmpty);
      },
    );

    test(
      'legacy Auto-Bill JSON containing tripId deserializes safely and stays visible with no trip filter',
      () async {
        final legacyPayload = jsonEncode({
          'locationTags': <String, dynamic>{},
          'autoBills': [
            {
              'id': 'legacy_1',
              'tripId': 'old_deleted_trip_99',
              'title': 'Old Hostel Rent',
              'amount': 6000,
              'category': 'Stay',
              'paidById': 'legacy_m1',
              'splitMemberIds': ['legacy_m1', 'legacy_m2'],
              'frequency': 'monthly',
              'dueDay': 1,
              'intervalDays': 30,
              'isActive': true,
              'nextDueDate': DateTime(2026, 1, 1).toIso8601String(),
              'generatedCount': 2,
            },
          ],
        });
        SharedPreferences.setMockInitialValues({
          'triptab_extra_v1': legacyPayload,
        });

        final store = TripTabExtraStore();
        await store.load();

        expect(store.allAutoBills, hasLength(1));
        expect(store.allAutoBills.first.title, 'Old Hostel Rent');
        expect(store.allAutoBills.first.tripId, 'old_deleted_trip_99');
        expect(store.autoBillMembers, isEmpty);
        expect(store.autoBillHistory, isEmpty);
        expect(store.activeAutoBillCount, 1);
      },
    );

    testWidgets(
      'Auto-Bills is accessible from the main screen when zero trips exist',
      (tester) async {
        final legacyRule = AutoBillRule(
          id: 'r_no_trip',
          title: 'Gym Membership',
          amount: 1200,
          category: 'Other',
          paidById: 'abm_1',
          splitMemberIds: const ['abm_1'],
          frequency: BillFrequency.monthly,
          dueDay: 10,
          intervalDays: 30,
          isActive: true,
          nextDueDate: DateTime(2027, 1, 10),
        );
        SharedPreferences.setMockInitialValues({
          'triptab_extra_v1': jsonEncode({
            'locationTags': <String, dynamic>{},
            'autoBills': [legacyRule.toJson()],
            'autoBillMembers': [
              {'id': 'abm_1', 'name': 'Rohan'},
            ],
            'autoBillHistory': <Map<String, dynamic>>[],
          }),
        });

        await tester.pumpWidget(
          const TripSplitterApp(
            initialProfile: UserProfile(
              id: 'local_offline',
              displayName: 'Me',
              isLinked: false,
              isOfflineMode: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final autoBillsBtn =
            find.byKey(const ValueKey('welcome_auto_bills_button'));
        expect(autoBillsBtn, findsOneWidget);
        expect(find.text('Auto-Bills (1)'), findsOneWidget);

        await tester.tap(autoBillsBtn);
        await tester.pumpAndSettle();

        expect(find.text('Gym Membership'), findsOneWidget);
      },
    );
  });
}
