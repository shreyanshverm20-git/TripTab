import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_splitter/main.dart';
import 'package:trip_splitter/services/local_profile_store.dart';

void main() {
  testWidgets('Fresh install shows OnboardingScreen first', (
    WidgetTester tester,
  ) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const TripSplitterApp());
    await tester.pumpAndSettle();

    expect(find.text('Your name'), findsOneWidget);
    expect(find.text('Choose a username'), findsOneWidget);
    expect(find.text('Continue offline for now'), findsOneWidget);
  });

  testWidgets('Returning user with saved profile skips onboarding', (
    WidgetTester tester,
  ) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      kLocalProfilePrefsKey: jsonEncode({
        'id': 'u_saved',
        'displayName': 'Rahul',
        'username': 'rahul_saved',
        'isLinked': false,
        'isOfflineMode': false,
      }),
    });

    await tester.pumpWidget(const TripSplitterApp());
    await tester.pumpAndSettle();

    expect(find.text('Choose a username'), findsNothing);
    expect(find.text('Create Trip'), findsOneWidget);
    expect(find.text('Join Trip'), findsOneWidget);
    expect(find.text('@rahul_saved'), findsOneWidget);
    expect(find.text('Back up your trips with Google'), findsOneWidget);
  });
}
