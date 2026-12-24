import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_splitter/main.dart';

void main() {
  testWidgets('TripSplitterApp builds and shows empty welcome state', (
    WidgetTester tester,
  ) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const TripSplitterApp());
    await tester.pumpAndSettle();

    expect(find.text('Welcome to TripTab'), findsOneWidget);
    expect(find.text('Create Your First Trip'), findsOneWidget);
  });
}
