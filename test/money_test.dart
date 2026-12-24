import 'package:flutter_test/flutter_test.dart';
import 'package:trip_splitter/core/money.dart';

void main() {
  group('rupeesToPaise', () {
    test('converts zero, whole, and fractional rupee amounts accurately', () {
      expect(rupeesToPaise(0), 0);
      expect(rupeesToPaise(0.1 + 0.2), 30);
      expect(rupeesToPaise(19.99), 1999);
      expect(rupeesToPaise(1005.75), 100575);
      expect(rupeesToPaise(-42.5), -4250);
    });

    test('throws ArgumentError for NaN and infinite values', () {
      expect(() => rupeesToPaise(double.nan), throwsArgumentError);
      expect(() => rupeesToPaise(double.infinity), throwsArgumentError);
      expect(
        () => rupeesToPaise(double.negativeInfinity),
        throwsArgumentError,
      );
    });
  });

  group('formatPaise', () {
    test('formats whole amounts without .00 and fractional with 2 decimals', () {
      expect(formatPaise(0), '\u20B90');
      expect(formatPaise(0, includeSymbol: false), '0');
      expect(formatPaise(50000), '\u20B9500');
      expect(formatPaise(50050), '\u20B9500.50');
      expect(formatPaise(50005), '\u20B9500.05');
    });

    test('applies Indian digit grouping', () {
      expect(formatPaise(100000), '\u20B91,000');
      expect(formatPaise(12345600), '\u20B91,23,456');
      expect(formatPaise(1234567890), '\u20B91,23,45,678.90');
      expect(formatPaise(12345600, includeSymbol: false), '1,23,456');
    });

    test('places minus sign before currency symbol', () {
      expect(formatPaise(-50000), '-\u20B9500');
      expect(formatPaise(-123450), '-\u20B91,234.50');
      expect(formatPaise(-123450, includeSymbol: false), '-1,234.50');
    });
  });

  group('splitEquallyPaise', () {
    test('distributes remainder paise to first entries and preserves sum', () {
      expect(splitEquallyPaise(10000, 3), [3334, 3333, 3333]);
      expect(splitEquallyPaise(100, 6), [17, 17, 17, 17, 16, 16]);
      expect(splitEquallyPaise(500, 1), [500]);
      expect(splitEquallyPaise(0, 4), [0, 0, 0, 0]);
    });

    test('handles negative totals cleanly', () {
      final result = splitEquallyPaise(-10000, 3);
      expect(result, [-3334, -3333, -3333]);
      expect(result.reduce((a, b) => a + b), -10000);
    });

    test('throws ArgumentError when count <= 0', () {
      expect(() => splitEquallyPaise(100, 0), throwsArgumentError);
      expect(() => splitEquallyPaise(100, -2), throwsArgumentError);
    });
  });

  group('scaleSplitsPaise', () {
    test('preserves exact sum when rebalancing after member removal', () {
      // Suppose ₹100 was originally split 50/25/25 and one 25-rupee member left
      final scaled = scaleSplitsPaise({'a': 5000, 'b': 2500}, 10000);
      expect(scaled.values.reduce((a, b) => a + b), 10000);
      expect(scaled['a'], 6667);
      expect(scaled['b'], 3333);
    });

    test('preserves exact sum across uneven ratios', () {
      final scaled = scaleSplitsPaise({'a': 1, 'b': 1, 'c': 1}, 10000);
      expect(scaled.values.reduce((a, b) => a + b), 10000);
      expect(scaled, {'a': 3334, 'b': 3333, 'c': 3333});
    });

    test('handles zero edge cases safely', () {
      expect(scaleSplitsPaise({}, 0), {});
      expect(() => scaleSplitsPaise({}, 500), throwsArgumentError);
      expect(scaleSplitsPaise({'a': 100, 'b': 200}, 0), {'a': 0, 'b': 0});
      expect(scaleSplitsPaise({'a': 0, 'b': 0, 'c': 0}, 100), {
        'a': 34,
        'b': 33,
        'c': 33,
      });
    });
  });

  group('calculateSettlementsPaise', () {
    Map<String, int> applyTransfers(
      Map<String, int> balances,
      List<PaiseTransfer> transfers,
    ) {
      final net = Map<String, int>.from(balances);
      for (final t in transfers) {
        expect(t.amountPaise, greaterThan(0));
        net[t.fromId] = net[t.fromId]! + t.amountPaise;
        net[t.toId] = net[t.toId]! - t.amountPaise;
      }
      return net;
    }

    test('handles 2-person settlement and already-settled groups', () {
      final balances = {'alice': 50000, 'bob': -50000};
      final transfers = calculateSettlementsPaise(balances);
      expect(transfers, [
        const PaiseTransfer(fromId: 'bob', toId: 'alice', amountPaise: 50000),
      ]);
      expect(applyTransfers(balances, transfers).values, everyElement(0));

      expect(calculateSettlementsPaise({'a': 0, 'b': 0}), isEmpty);
    });

    test('settles 3+ person chains and ignores zero-balance members', () {
      final balances = {
        'a': 3334,
        'b': -1667,
        'c': -1667,
        'd': 0,
      };
      final transfers = calculateSettlementsPaise(balances);
      expect(transfers.length, 2);
      expect(transfers, [
        const PaiseTransfer(fromId: 'b', toId: 'a', amountPaise: 1667),
        const PaiseTransfer(fromId: 'c', toId: 'a', amountPaise: 1667),
      ]);
      expect(applyTransfers(balances, transfers).values, everyElement(0));
    });

    test('produces deterministic output for tied balances', () {
      final first = calculateSettlementsPaise({
        'd': -100,
        'c': -100,
        'b': 100,
        'a': 100,
      });
      final second = calculateSettlementsPaise({
        'a': 100,
        'c': -100,
        'd': -100,
        'b': 100,
      });
      expect(first, second);
      expect(first, [
        const PaiseTransfer(fromId: 'c', toId: 'a', amountPaise: 100),
        const PaiseTransfer(fromId: 'd', toId: 'b', amountPaise: 100),
      ]);
    });

    test('throws ArgumentError when balances do not sum to zero', () {
      expect(
        () => calculateSettlementsPaise({'a': 100, 'b': -99}),
        throwsArgumentError,
      );
    });
  });
}
