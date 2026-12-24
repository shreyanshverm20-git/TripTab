/// Pure-Dart integer paise helpers for exact, deterministic INR arithmetic.
///
/// All monetary calculations operate on integer paise (`1 INR = 100 paise`)
/// to avoid binary floating-point rounding drift.
library;

/// Converts a rupee amount to the nearest integer paise using rounding.
///
/// Throws [ArgumentError] if [rupees] is `NaN` or infinite.
int rupeesToPaise(num rupees) {
  if (rupees.isNaN || rupees.isInfinite) {
    throw ArgumentError.value(rupees, 'rupees', 'Amount must be finite.');
  }
  return (rupees * 100).round();
}

/// Formats integer [paise] as an Indian Rupee string with Indian digit grouping.
///
/// Whole rupee amounts omit `.00` (e.g. `125000` -> `₹1,250`).
/// Fractional amounts display exactly two decimal digits (e.g. `125050` -> `₹1,250.50`).
/// Negative amounts place the minus sign before the symbol (e.g. `-50000` -> `-₹500`).
String formatPaise(int paise, {bool includeSymbol = true}) {
  final isNegative = paise < 0;
  final absPaise = paise.abs();
  final whole = absPaise ~/ 100;
  final frac = absPaise % 100;

  final groupedWhole = _formatIndianGrouping(whole);
  final decimals = frac == 0 ? '' : '.${frac.toString().padLeft(2, '0')}';
  final sign = isNegative ? '-' : '';
  final symbol = includeSymbol ? '\u20B9' : '';

  return '$sign$symbol$groupedWhole$decimals';
}

String _formatIndianGrouping(int value) {
  final digits = value.toString();
  if (digits.length <= 3) return digits;

  final lastThree = digits.substring(digits.length - 3);
  final prefix = digits.substring(0, digits.length - 3);
  final groups = <String>[];

  for (var end = prefix.length; end > 0; end -= 2) {
    final start = end - 2 < 0 ? 0 : end - 2;
    groups.add(prefix.substring(start, end));
  }

  return '${groups.reversed.join(',')},$lastThree';
}

/// Splits [totalPaise] equally across [count] participants.
///
/// Uses integer division and distributes the remainder (1 paisa each) to the
/// first entries so the returned list always sums exactly to [totalPaise].
/// Handles negative totals symmetrically.
///
/// Throws [ArgumentError] if [count] is less than or equal to 0.
List<int> splitEquallyPaise(int totalPaise, int count) {
  if (count <= 0) {
    throw ArgumentError.value(count, 'count', 'Count must be greater than 0.');
  }

  final sign = totalPaise < 0 ? -1 : 1;
  final absTotal = totalPaise.abs();
  final base = absTotal ~/ count;
  final remainder = absTotal % count;

  return List<int>.generate(
    count,
    (index) => sign * (base + (index < remainder ? 1 : 0)),
  );
}

/// Proportionally scales [baseSplits] so the values sum exactly to [targetTotalPaise].
///
/// Adjusts ±1 paisa remainders deterministically (by largest remainder, then
/// ascending key order) so `sum(result.values) == targetTotalPaise`.
///
/// If [baseSplits] is empty and [targetTotalPaise] is 0, returns `{}`.
/// Throws [ArgumentError] if [baseSplits] is empty and [targetTotalPaise] != 0.
/// If all entries in [baseSplits] sum to 0, falls back to an equal split.
Map<String, int> scaleSplitsPaise(
  Map<String, int> baseSplits,
  int targetTotalPaise,
) {
  if (baseSplits.isEmpty) {
    if (targetTotalPaise == 0) return <String, int>{};
    throw ArgumentError.value(
      baseSplits,
      'baseSplits',
      'Cannot scale empty splits to a non-zero total.',
    );
  }

  if (targetTotalPaise == 0) {
    return <String, int>{for (final key in baseSplits.keys) key: 0};
  }

  final baseSum = baseSplits.values.fold<int>(0, (sum, v) => sum + v);
  if (baseSum == 0) {
    final keys = baseSplits.keys.toList();
    final equal = splitEquallyPaise(targetTotalPaise, keys.length);
    return <String, int>{
      for (var i = 0; i < keys.length; i++) keys[i]: equal[i],
    };
  }

  // Normalize denominator to positive so remainder sign always matches step.
  final denom = baseSum.abs();
  final signFlip = baseSum < 0 ? -1 : 1;

  final result = <String, int>{};
  final remainders = <({String key, int rem})>[];
  var assigned = 0;

  for (final entry in baseSplits.entries) {
    final numerator = signFlip * entry.value * targetTotalPaise;
    final quotient = numerator ~/ denom;
    final remainder = numerator - quotient * denom;
    result[entry.key] = quotient;
    remainders.add((key: entry.key, rem: remainder));
    assigned += quotient;
  }

  var diff = targetTotalPaise - assigned;
  if (diff != 0) {
    final step = diff > 0 ? 1 : -1;
    remainders.sort((a, b) {
      final remCmp =
          step > 0 ? b.rem.compareTo(a.rem) : a.rem.compareTo(b.rem);
      return remCmp != 0 ? remCmp : a.key.compareTo(b.key);
    });
    var idx = 0;
    while (diff != 0) {
      final key = remainders[idx % remainders.length].key;
      result[key] = result[key]! + step;
      diff -= step;
      idx++;
    }
  }

  return result;
}

/// An immutable settlement transfer measured in integer paise.
class PaiseTransfer {
  final String fromId;
  final String toId;
  final int amountPaise;

  const PaiseTransfer({
    required this.fromId,
    required this.toId,
    required this.amountPaise,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is PaiseTransfer &&
            other.fromId == fromId &&
            other.toId == toId &&
            other.amountPaise == amountPaise);
  }

  @override
  int get hashCode => Object.hash(fromId, toId, amountPaise);

  @override
  String toString() =>
      'PaiseTransfer(fromId: $fromId, toId: $toId, amountPaise: $amountPaise)';
}

/// Computes a deterministic greedy min-cash-flow settlement plan in integer paise.
///
/// Positive balances represent creditors (owed money); negative balances
/// represent debtors (owing money). Members with a balance of `0` are ignored.
///
/// Throws [ArgumentError] if the balances do not sum to `0`.
List<PaiseTransfer> calculateSettlementsPaise(Map<String, int> balancesPaise) {
  final netSum = balancesPaise.values.fold<int>(0, (sum, v) => sum + v);
  if (netSum != 0) {
    throw ArgumentError.value(
      balancesPaise,
      'balancesPaise',
      'Balances must sum to 0, got $netSum paise.',
    );
  }

  final creditors = <MapEntry<String, int>>[];
  final debtors = <MapEntry<String, int>>[];

  balancesPaise.forEach((id, balance) {
    if (balance > 0) {
      creditors.add(MapEntry(id, balance));
    } else if (balance < 0) {
      debtors.add(MapEntry(id, balance.abs()));
    }
  });

  int compareDescThenId(MapEntry<String, int> a, MapEntry<String, int> b) {
    final amountCmp = b.value.compareTo(a.value);
    return amountCmp != 0 ? amountCmp : a.key.compareTo(b.key);
  }

  creditors.sort(compareDescThenId);
  debtors.sort(compareDescThenId);

  final transfers = <PaiseTransfer>[];
  var cIdx = 0;
  var dIdx = 0;

  while (cIdx < creditors.length && dIdx < debtors.length) {
    final creditor = creditors[cIdx];
    final debtor = debtors[dIdx];
    final amount =
        creditor.value < debtor.value ? creditor.value : debtor.value;

    transfers.add(
      PaiseTransfer(
        fromId: debtor.key,
        toId: creditor.key,
        amountPaise: amount,
      ),
    );

    final remainingCreditor = creditor.value - amount;
    final remainingDebtor = debtor.value - amount;
    creditors[cIdx] = MapEntry(creditor.key, remainingCreditor);
    debtors[dIdx] = MapEntry(debtor.key, remainingDebtor);

    if (remainingCreditor == 0) cIdx++;
    if (remainingDebtor == 0) dIdx++;
  }

  return transfers;
}
