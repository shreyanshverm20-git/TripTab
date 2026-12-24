import 'package:flutter_test/flutter_test.dart';
import 'package:trip_splitter/extra_features.dart';
import 'package:trip_splitter/usp_features.dart';

void main() {
  group('QuickAddParser.parse', () {
    const members = ['Rahul', 'Priya', 'Amit'];

    test('parses rupee symbol, Rs., and INR prefixes', () {
      final a = QuickAddParser.parse('dinner ₹600 by Rahul', members: members);
      expect(a, isNotNull);
      expect(a!.amount, 600);
      expect(a.category, 'Food');
      expect(a.paidBy, 'Rahul');
      expect(a.payerMatched, isTrue);

      final b = QuickAddParser.parse('cab Rs. 450 Priya', members: members);
      expect(b, isNotNull);
      expect(b!.amount, 450);
      expect(b.category, 'Travel');
      expect(b.paidBy, 'Priya');
      expect(b.payerMatched, isTrue);

      final c = QuickAddParser.parse('hotel INR 2500', members: members);
      expect(c, isNotNull);
      expect(c!.amount, 2500);
      expect(c.category, 'Stay');
      expect(c.paidBy, 'Rahul');
      expect(c.payerMatched, isFalse);
    });

    test('parses Indian comma-formatted amounts', () {
      final a = QuickAddParser.parse('flight 1,250 by Amit', members: members);
      expect(a, isNotNull);
      expect(a!.amount, 1250);
      expect(a.category, 'Travel');
      expect(a.paidBy, 'Amit');

      final b = QuickAddParser.parse('villa 1,00,000', members: members);
      expect(b, isNotNull);
      expect(b!.amount, 100000);
      expect(b.category, 'Stay');
    });

    test('returns null for empty or amount-less input', () {
      expect(QuickAddParser.parse('', members: members), isNull);
      expect(QuickAddParser.parse('dinner with friends', members: members), isNull);
    });
  });

  group('AutoBillRule.advanceFrom', () {
    AutoBillRule buildRule({
      required BillFrequency frequency,
      int dueDay = 31,
      int intervalDays = 45,
    }) {
      return AutoBillRule(
        id: 'r1',
        tripId: 't1',
        title: 'Rent',
        amount: 8000,
        category: 'Stay',
        paidById: 'm1',
        splitMemberIds: const ['m1', 'm2'],
        frequency: frequency,
        dueDay: dueDay,
        intervalDays: intervalDays,
        isActive: true,
        nextDueDate: DateTime(2025, 1, 31),
      );
    }

    test('clamps monthly dueDay on short months and leap years', () {
      final rule = buildRule(frequency: BillFrequency.monthly, dueDay: 31);
      expect(rule.advanceFrom(DateTime(2025, 1, 31)), DateTime(2025, 2, 28));
      expect(rule.advanceFrom(DateTime(2024, 1, 31)), DateTime(2024, 2, 29));
      expect(rule.advanceFrom(DateTime(2025, 3, 31)), DateTime(2025, 4, 30));
    });

    test('advances weekly and customDays rules accurately', () {
      final weekly = buildRule(frequency: BillFrequency.weekly, dueDay: 1);
      expect(weekly.advanceFrom(DateTime(2025, 3, 3)), DateTime(2025, 3, 10));

      final custom = buildRule(
        frequency: BillFrequency.customDays,
        intervalDays: 45,
      );
      expect(custom.advanceFrom(DateTime(2025, 1, 1)), DateTime(2025, 2, 15));
    });
  });

  group('UpiQrSheet.buildUpiUri', () {
    test('builds valid UPI URI with unencoded @ in pa and encoded query params', () {
      final uri = UpiQrSheet.buildUpiUri(
        upiId: 'rahul@okaxis',
        payeeName: 'Rahul Sharma',
        amount: 1250.5,
        note: 'Goa Trip & Food',
      );

      expect(uri, startsWith('upi://pay?'));
      expect(uri, contains('pa=rahul@okaxis'));
      expect(uri, contains('pn=Rahul%20Sharma'));
      expect(uri, contains('am=1250.50'));
      expect(uri, contains('cu=INR'));
      expect(uri, contains('tn=Goa%20Trip%20%26%20Food'));
    });

    test('omits amount when amount is zero', () {
      final uri = UpiQrSheet.buildUpiUri(
        upiId: 'priya@ybl',
        payeeName: 'Priya',
        amount: 0,
        note: 'TripTab',
      );
      expect(uri, isNot(contains('am=')));
      expect(uri, contains('cu=INR'));
    });
  });
}
