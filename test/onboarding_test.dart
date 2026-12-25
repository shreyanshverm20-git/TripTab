import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_splitter/main.dart';
import 'package:trip_splitter/services/local_profile_store.dart';

void main() {
  testWidgets('Continue offline for now goes to empty welcome state', (
    WidgetTester tester,
  ) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const TripSplitterApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('onboarding_offline_button')));
    await tester.pumpAndSettle();

    expect(find.text('Create Trip'), findsOneWidget);
    expect(find.text('Join Trip'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Back up your trips with Google'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString(kLocalProfilePrefsKey)!)
        as Map<String, dynamic>;
    expect(saved['isOfflineMode'], isTrue);
    expect(saved['displayName'], 'Me');
  });

  testWidgets('Reserved username shows inline error and keeps Continue disabled', (
    WidgetTester tester,
  ) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const TripSplitterApp());
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('onboarding_username_field')),
      'admin',
    );
    await tester.pumpAndSettle();

    expect(find.text('This username is reserved.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('onboarding_continue_button')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('Valid username persists profile and shows dismissible backup banner', (
    WidgetTester tester,
  ) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const TripSplitterApp());
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('onboarding_name_field')),
      'Priya',
    );
    await tester.enterText(
      find.byKey(const ValueKey('onboarding_username_field')),
      'Priya_07',
    );
    // Allow 280ms debounce timer + async mock check to finish.
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('@priya_07 is available'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding_continue_button')));
    await tester.pumpAndSettle();

    expect(find.text('Create Trip'), findsOneWidget);
    expect(find.text('@priya_07'), findsOneWidget);
    expect(find.text('Back up your trips with Google'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString(kLocalProfilePrefsKey)!)
        as Map<String, dynamic>;
    expect(saved['username'], 'priya_07');
    expect(saved['displayName'], 'Priya');
    expect(saved['isOfflineMode'], isFalse);
    expect(saved['isLinked'], isFalse);

    // Dismiss the backup banner and confirm it disappears.
    await tester.tap(
      find.byKey(const ValueKey('dismiss_backup_banner_button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Back up your trips with Google'), findsNothing);
  });
}
