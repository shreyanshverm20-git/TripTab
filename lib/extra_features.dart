import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ============================================================================
// SHARED LIGHTWEIGHT MODELS & CATEGORY HELPERS
// ============================================================================

class ExtraMemberInfo {
  final String id;
  final String name;

  const ExtraMemberInfo({
    required this.id,
    required this.name,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
      };

  factory ExtraMemberInfo.fromJson(Map<String, dynamic> json) {
    return ExtraMemberInfo(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Member',
    );
  }
}

class ExtraExpenseInfo {
  final String id;
  final String title;
  final double amount;
  final String category;
  final String paidByName;
  final DateTime date;

  const ExtraExpenseInfo({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.paidByName,
    required this.date,
  });
}

Color _extraCategoryColor(String category) {
  switch (category) {
    case 'Food':
      return const Color(0xFFF97316);
    case 'Stay':
      return const Color(0xFFA855F7);
    case 'Travel':
      return const Color(0xFF3B82F6);
    case 'Fun':
      return const Color(0xFF14B8A6);
    case 'Settlement':
      return const Color(0xFF10B981);
    default:
      return const Color(0xFF6366F1);
  }
}

IconData _extraCategoryIcon(String category) {
  switch (category) {
    case 'Food':
      return Icons.restaurant_rounded;
    case 'Stay':
      return Icons.home_work_rounded;
    case 'Travel':
      return Icons.directions_car_rounded;
    case 'Fun':
      return Icons.celebration_rounded;
    case 'Settlement':
      return Icons.handshake_rounded;
    default:
      return Icons.receipt_long_rounded;
  }
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

const List<String> _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const List<String> _weekdayNames = [
  'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
];

String _formatShortDate(DateTime d) => '${d.day} ${_monthNames[d.month - 1]}';

String _formatMonthYear(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';

// ============================================================================
// LOCATION TAGS & PRESET COORDINATES (APPROXIMATE CITY COORDINATES)
// ============================================================================

class ExpenseLocationTag {
  final String spotName;
  final double lat;
  final double lng;
  final String? note;

  const ExpenseLocationTag({
    required this.spotName,
    required this.lat,
    required this.lng,
    this.note,
  });

  Map<String, dynamic> toJson() => {
        'spotName': spotName,
        'lat': lat,
        'lng': lng,
        'note': note,
      };

  factory ExpenseLocationTag.fromJson(Map<String, dynamic> json) {
    return ExpenseLocationTag(
      spotName: (json['spotName'] as String?) ?? 'Pinned Spot',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      note: json['note'] as String?,
    );
  }
}

class PresetSpot {
  final String region;
  final String name;
  final double lat;
  final double lng;

  const PresetSpot(this.region, this.name, this.lat, this.lng);
}

// Approximate coordinates for quick offline pinning
const List<PresetSpot> kPresetSpots = [
  // Agra
  PresetSpot('Agra', 'Taj Mahal', 27.1751, 78.0421),
  PresetSpot('Agra', 'Agra Fort', 27.1795, 78.0211),
  PresetSpot('Agra', 'Sadar Bazaar', 27.1605, 78.0124),
  PresetSpot('Agra', 'Mehtab Bagh', 27.1800, 78.0422),
  PresetSpot('Agra', 'Agra Cantt', 27.1583, 77.9912),
  // Goa
  PresetSpot('Goa', 'Baga Beach', 15.5553, 73.7517),
  PresetSpot('Goa', 'Anjuna Beach', 15.5736, 73.7407),
  PresetSpot('Goa', 'Calangute', 15.5439, 73.7553),
  PresetSpot('Goa', 'Panaji Market', 15.4989, 73.8278),
  PresetSpot('Goa', 'Vagator Fort', 15.6030, 73.7366),
  // Manali
  PresetSpot('Manali', 'Mall Road', 32.2432, 77.1892),
  PresetSpot('Manali', 'Old Manali', 32.2570, 77.1815),
  PresetSpot('Manali', 'Solang Valley', 32.3166, 77.1575),
  PresetSpot('Manali', 'Hadimba Temple', 32.2484, 77.1809),
  // Jaipur
  PresetSpot('Jaipur', 'Hawa Mahal', 26.9239, 75.8267),
  PresetSpot('Jaipur', 'Amber Fort', 26.9855, 75.8513),
  PresetSpot('Jaipur', 'Bapu Bazaar', 26.9181, 75.8240),
  PresetSpot('Jaipur', 'Jal Mahal', 26.9535, 75.8462),
];

// ============================================================================
// AUTO-BILL RULE MODEL
// ============================================================================

enum BillFrequency { monthly, weekly, customDays }

class AutoBillRule {
  final String id;
  // Kept optional purely for backward-compatible deserialization of legacy data.
  // Auto-Bills are completely independent of trips and never filter by tripId.
  final String? tripId;
  final String title;
  final double amount;
  final String category;
  final String paidById;
  final List<String> splitMemberIds;
  final BillFrequency frequency;
  final int dueDay; // 1..28 for monthly, 1..7 (Mon..Sun) for weekly
  final int intervalDays; // used for customDays
  final bool isActive;
  final DateTime nextDueDate;
  final DateTime? lastGeneratedDate;
  final int generatedCount;

  const AutoBillRule({
    required this.id,
    this.tripId,
    required this.title,
    required this.amount,
    required this.category,
    required this.paidById,
    required this.splitMemberIds,
    required this.frequency,
    required this.dueDay,
    required this.intervalDays,
    required this.isActive,
    required this.nextDueDate,
    this.lastGeneratedDate,
    this.generatedCount = 0,
  });

  AutoBillRule copyWith({
    String? tripId,
    String? title,
    double? amount,
    String? category,
    String? paidById,
    List<String>? splitMemberIds,
    BillFrequency? frequency,
    int? dueDay,
    int? intervalDays,
    bool? isActive,
    DateTime? nextDueDate,
    DateTime? lastGeneratedDate,
    int? generatedCount,
  }) {
    return AutoBillRule(
      id: id,
      tripId: tripId ?? this.tripId,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      paidById: paidById ?? this.paidById,
      splitMemberIds: splitMemberIds ?? this.splitMemberIds,
      frequency: frequency ?? this.frequency,
      dueDay: dueDay ?? this.dueDay,
      intervalDays: intervalDays ?? this.intervalDays,
      isActive: isActive ?? this.isActive,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      lastGeneratedDate: lastGeneratedDate ?? this.lastGeneratedDate,
      generatedCount: generatedCount ?? this.generatedCount,
    );
  }

  String get scheduleLabel {
    switch (frequency) {
      case BillFrequency.monthly:
        return 'Monthly \u2022 Day $dueDay';
      case BillFrequency.weekly:
        final wd = _weekdayNames[(dueDay.clamp(1, 7)) - 1];
        return 'Weekly \u2022 $wd';
      case BillFrequency.customDays:
        return 'Every $intervalDays days';
    }
  }

  double get monthlyEquivalent {
    if (!isActive) return 0.0;
    switch (frequency) {
      case BillFrequency.monthly:
        return amount;
      case BillFrequency.weekly:
        return amount * 4.33;
      case BillFrequency.customDays:
        return amount * (30.0 / math.max(1, intervalDays));
    }
  }

  static DateTime safeMonthDate(int year, int month, int targetDay) {
    final normalized = DateTime(year, month, 1);
    final daysInMonth = DateTime(normalized.year, normalized.month + 1, 0).day;
    return DateTime(
      normalized.year,
      normalized.month,
      targetDay.clamp(1, daysInMonth),
    );
  }

  static DateTime initialDueDate({
    required BillFrequency frequency,
    required int dueDay,
    required int intervalDays,
    bool startToday = false,
  }) {
    final today = _dateOnly(DateTime.now());
    if (startToday) return today;

    switch (frequency) {
      case BillFrequency.monthly:
        final candidate = safeMonthDate(today.year, today.month, dueDay);
        if (candidate.isBefore(today)) {
          return safeMonthDate(today.year, today.month + 1, dueDay);
        }
        return candidate;
      case BillFrequency.weekly:
        final target = dueDay.clamp(1, 7);
        int delta = target - today.weekday;
        if (delta < 0) delta += 7;
        return DateTime(today.year, today.month, today.day + delta);
      case BillFrequency.customDays:
        return DateTime(
          today.year,
          today.month,
          today.day + intervalDays.clamp(1, 365),
        );
    }
  }

  DateTime advanceFrom(DateTime current) {
    switch (frequency) {
      case BillFrequency.monthly:
        return safeMonthDate(current.year, current.month + 1, dueDay);
      case BillFrequency.weekly:
        return DateTime(current.year, current.month, current.day + 7);
      case BillFrequency.customDays:
        return DateTime(
          current.year,
          current.month,
          current.day + intervalDays.clamp(1, 365),
        );
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (tripId != null) 'tripId': tripId,
        'title': title,
        'amount': amount,
        'category': category,
        'paidById': paidById,
        'splitMemberIds': splitMemberIds,
        'frequency': frequency.name,
        'dueDay': dueDay,
        'intervalDays': intervalDays,
        'isActive': isActive,
        'nextDueDate': nextDueDate.toIso8601String(),
        'lastGeneratedDate': lastGeneratedDate?.toIso8601String(),
        'generatedCount': generatedCount,
      };

  factory AutoBillRule.fromJson(Map<String, dynamic> json) {
    final freqRaw = (json['frequency'] as String?) ?? 'monthly';
    final freq = BillFrequency.values.firstWhere(
      (f) => f.name == freqRaw,
      orElse: () => BillFrequency.monthly,
    );
    final rawSplitIds = (json['splitMemberIds'] as List<dynamic>?) ?? [];
    final legacyTripId = json['tripId']?.toString();
    return AutoBillRule(
      id: json['id'] as String,
      tripId: (legacyTripId != null && legacyTripId.isNotEmpty)
          ? legacyTripId
          : null,
      title: (json['title'] as String?) ?? 'Recurring Bill',
      amount: (json['amount'] as num).toDouble(),
      category: (json['category'] as String?) ?? 'Other',
      paidById: (json['paidById'] as String?) ?? '',
      splitMemberIds: rawSplitIds.map((e) => e.toString()).toList(),
      frequency: freq,
      dueDay: (json['dueDay'] as int?) ?? 1,
      intervalDays: (json['intervalDays'] as int?) ?? 30,
      isActive: (json['isActive'] as bool?) ?? true,
      nextDueDate:
          DateTime.tryParse((json['nextDueDate'] as String?) ?? '') ??
              _dateOnly(DateTime.now()),
      lastGeneratedDate: json['lastGeneratedDate'] != null
          ? DateTime.tryParse(json['lastGeneratedDate'] as String)
          : null,
      generatedCount: (json['generatedCount'] as int?) ?? 0,
    );
  }
}

class GeneratedAutoBill {
  final String id;
  final String ruleId;
  final String title;
  final double amount;
  final String category;
  final String paidById;
  final String paidByName;
  final Map<String, double> splits;
  final Map<String, String> splitNames;
  final DateTime dueDate;

  const GeneratedAutoBill({
    this.id = '',
    required this.ruleId,
    required this.title,
    required this.amount,
    required this.category,
    required this.paidById,
    this.paidByName = '',
    required this.splits,
    this.splitNames = const {},
    required this.dueDate,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'ruleId': ruleId,
        'title': title,
        'amount': amount,
        'category': category,
        'paidById': paidById,
        'paidByName': paidByName,
        'splits': splits,
        'splitNames': splitNames,
        'dueDate': dueDate.toIso8601String(),
      };

  factory GeneratedAutoBill.fromJson(Map<String, dynamic> json) {
    final rawSplits = (json['splits'] as Map<String, dynamic>?) ?? {};
    final parsedSplits = <String, double>{};
    rawSplits.forEach((k, v) {
      if (v is num) parsedSplits[k] = v.toDouble();
    });
    final rawSplitNames = (json['splitNames'] as Map<String, dynamic>?) ?? {};
    final parsedSplitNames = <String, String>{};
    rawSplitNames.forEach((k, v) {
      parsedSplitNames[k] = v.toString();
    });
    return GeneratedAutoBill(
      id: (json['id'] as String?) ?? '',
      ruleId: (json['ruleId'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Auto-Bill',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      category: (json['category'] as String?) ?? 'Other',
      paidById: (json['paidById'] as String?) ?? '',
      paidByName: (json['paidByName'] as String?) ?? '',
      splits: parsedSplits,
      splitNames: parsedSplitNames,
      dueDate: DateTime.tryParse((json['dueDate'] as String?) ?? '') ??
          _dateOnly(DateTime.now()),
    );
  }
}

// ============================================================================
// STANDALONE LOCAL STORE (DOES NOT TOUCH EXISTING tripsplit_storage_v2)
// ============================================================================

class TripTabExtraStore {
  static const String _storageKey = 'triptab_extra_v1';

  final Map<String, ExpenseLocationTag> _locationTags = {};
  final List<AutoBillRule> _autoBills = [];
  final List<ExtraMemberInfo> _autoBillMembers = [];
  final List<GeneratedAutoBill> _autoBillHistory = [];
  bool _loaded = false;

  bool get isLoaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    _locationTags.clear();
    _autoBills.clear();
    _autoBillMembers.clear();
    _autoBillHistory.clear();

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final tagsJson = (decoded['locationTags'] as Map<String, dynamic>?) ?? {};
        tagsJson.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            _locationTags[key] = ExpenseLocationTag.fromJson(value);
          }
        });
        final rulesJson = (decoded['autoBills'] as List<dynamic>?) ?? [];
        for (final item in rulesJson) {
          if (item is Map<String, dynamic>) {
            try {
              _autoBills.add(AutoBillRule.fromJson(item));
            } catch (_) {
              // Skip any malformed legacy rule without wiping the rest
            }
          }
        }
        final membersJson =
            (decoded['autoBillMembers'] as List<dynamic>?) ?? [];
        for (final item in membersJson) {
          if (item is Map<String, dynamic>) {
            final member = ExtraMemberInfo.fromJson(item);
            if (member.id.isNotEmpty && member.name.trim().isNotEmpty) {
              _autoBillMembers.add(member);
            }
          }
        }
        final historyJson =
            (decoded['autoBillHistory'] as List<dynamic>?) ?? [];
        for (final item in historyJson) {
          if (item is Map<String, dynamic>) {
            _autoBillHistory.add(GeneratedAutoBill.fromJson(item));
          }
        }
      } catch (_) {
        // Keep empty store if saved payload cannot be decoded
      }
    }
    _loaded = true;
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode({
      'locationTags': _locationTags.map((k, v) => MapEntry(k, v.toJson())),
      'autoBills': _autoBills.map((r) => r.toJson()).toList(),
      'autoBillMembers': _autoBillMembers.map((m) => m.toJson()).toList(),
      'autoBillHistory': _autoBillHistory.map((h) => h.toJson()).toList(),
    });
    await prefs.setString(_storageKey, payload);
  }

  // --- Location Tags ---
  ExpenseLocationTag? tagFor(String expenseId) => _locationTags[expenseId];

  Future<void> setTag(String expenseId, ExpenseLocationTag tag) async {
    _locationTags[expenseId] = tag;
    await save();
  }

  Future<void> removeTag(String expenseId) async {
    _locationTags.remove(expenseId);
    await save();
  }

  // --- Independent Auto-Bill Members ---
  List<ExtraMemberInfo> get autoBillMembers =>
      List.unmodifiable(_autoBillMembers);

  Future<ExtraMemberInfo?> addAutoBillMember(String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty) return null;
    final duplicate = _autoBillMembers.any(
      (m) => m.name.toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) return null;
    final member = ExtraMemberInfo(
      id: 'abm_${DateTime.now().microsecondsSinceEpoch}_${_autoBillMembers.length}',
      name: name,
    );
    _autoBillMembers.add(member);
    await save();
    return member;
  }

  Future<void> removeAutoBillMember(String memberId) async {
    _autoBillMembers.removeWhere((m) => m.id == memberId);
    await save();
  }

  // --- Independent Auto-Bill History ---
  List<GeneratedAutoBill> get autoBillHistory =>
      List.unmodifiable(_autoBillHistory);

  // --- Auto-Bills (completely independent of trips) ---
  List<AutoBillRule> get allAutoBills {
    final list = List<AutoBillRule>.from(_autoBills);
    list.sort((a, b) {
      if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
      return a.nextDueDate.compareTo(b.nextDueDate);
    });
    return list;
  }

  int get activeAutoBillCount =>
      _autoBills.where((r) => r.isActive).length;

  int get dueAutoBillCount {
    final today = _dateOnly(DateTime.now());
    return _autoBills
        .where(
          (r) =>
              r.isActive && !_dateOnly(r.nextDueDate).isAfter(today),
        )
        .length;
  }

  Future<void> upsertRule(AutoBillRule rule) async {
    final idx = _autoBills.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      _autoBills[idx] = rule;
    } else {
      _autoBills.add(rule);
    }
    await save();
  }

  Future<void> deleteRule(String ruleId) async {
    _autoBills.removeWhere((r) => r.id == ruleId);
    await save();
  }

  Future<void> toggleRule(String ruleId, bool active) async {
    final idx = _autoBills.indexWhere((r) => r.id == ruleId);
    if (idx >= 0) {
      _autoBills[idx] = _autoBills[idx].copyWith(isActive: active);
      await save();
    }
  }

  Map<String, double> _buildEqualSplits(
    double amount,
    List<String> validMemberIds,
  ) {
    final count = validMemberIds.length;
    if (count == 0) return {};
    final baseShare = double.parse((amount / count).toStringAsFixed(2));
    final splits = <String, double>{};
    double assigned = 0.0;
    for (int i = 0; i < count; i++) {
      if (i == count - 1) {
        splits[validMemberIds[i]] =
            double.parse((amount - assigned).toStringAsFixed(2));
      } else {
        splits[validMemberIds[i]] = baseShare;
        assigned += baseShare;
      }
    }
    return splits;
  }

  List<String> _resolveMembers(
    List<String> savedIds,
    List<ExtraMemberInfo> currentMembers,
  ) {
    final available = currentMembers.map((m) => m.id).toSet();
    final matched = savedIds.where(available.contains).toList();
    if (matched.isNotEmpty) return matched;
    return currentMembers.map((m) => m.id).toList();
  }

  String _resolvePayer(String savedId, List<ExtraMemberInfo> currentMembers) {
    if (currentMembers.any((m) => m.id == savedId)) return savedId;
    return currentMembers.first.id;
  }

  String _memberNameInList(String id, List<ExtraMemberInfo> currentMembers) {
    final found = currentMembers.where((m) => m.id == id);
    return found.isEmpty ? 'Member' : found.first.name;
  }

  GeneratedAutoBill _buildHistoryBill(
    AutoBillRule rule,
    DateTime dueDate,
    String suffix,
    int seq,
  ) {
    final payerId = _resolvePayer(rule.paidById, _autoBillMembers);
    final splitIds = _resolveMembers(rule.splitMemberIds, _autoBillMembers);
    final splitNames = <String, String>{
      for (final id in splitIds) id: _memberNameInList(id, _autoBillMembers),
    };
    return GeneratedAutoBill(
      id: 'abh_${DateTime.now().microsecondsSinceEpoch}_${seq}_${rule.id}',
      ruleId: rule.id,
      title: '${rule.title} ($suffix)',
      amount: rule.amount,
      category: rule.category,
      paidById: payerId,
      paidByName: _memberNameInList(payerId, _autoBillMembers),
      splits: _buildEqualSplits(rule.amount, splitIds),
      splitNames: splitNames,
      dueDate: dueDate,
    );
  }

  Future<List<GeneratedAutoBill>> runDueAutoBills() async {
    if (_autoBillMembers.isEmpty) return [];
    final today = _dateOnly(DateTime.now());
    final generated = <GeneratedAutoBill>[];
    bool changed = false;

    for (int i = 0; i < _autoBills.length; i++) {
      var rule = _autoBills[i];
      if (!rule.isActive) continue;

      int cycles = 0;
      while (!_dateOnly(rule.nextDueDate).isAfter(today) && cycles < 12) {
        final due = _dateOnly(rule.nextDueDate);
        final suffix = rule.frequency == BillFrequency.monthly
            ? _formatMonthYear(due)
            : _formatShortDate(due);

        final bill = _buildHistoryBill(rule, due, suffix, generated.length);
        generated.add(bill);
        _autoBillHistory.insert(0, bill);

        rule = rule.copyWith(
          lastGeneratedDate: due,
          nextDueDate: rule.advanceFrom(due),
          generatedCount: rule.generatedCount + 1,
        );
        cycles++;
        changed = true;
      }

      if (cycles > 0) {
        _autoBills[i] = rule;
      }
    }

    if (changed) {
      await save();
    }
    return generated;
  }

  Future<GeneratedAutoBill?> triggerRuleNow({
    required String ruleId,
  }) async {
    if (_autoBillMembers.isEmpty) return null;
    final idx = _autoBills.indexWhere((r) => r.id == ruleId);
    if (idx < 0) return null;

    final rule = _autoBills[idx];
    final today = _dateOnly(DateTime.now());
    final suffix = rule.frequency == BillFrequency.monthly
        ? _formatMonthYear(today)
        : _formatShortDate(today);

    final bill = _buildHistoryBill(rule, DateTime.now(), suffix, 0);
    _autoBillHistory.insert(0, bill);

    _autoBills[idx] = rule.copyWith(
      lastGeneratedDate: today,
      generatedCount: rule.generatedCount + 1,
    );
    await save();
    return bill;
  }
}

// ============================================================================
// FEATURE 1: TRIP SPEND MAP (OFFLINE COORDINATE TRAIL + HEAT PINS)
// ============================================================================

Future<void> showTagExpenseLocationSheet(
  BuildContext context, {
  required String expenseTitle,
  ExpenseLocationTag? existingTag,
  required ValueChanged<ExpenseLocationTag?> onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _TagLocationSheet(
      expenseTitle: expenseTitle,
      existingTag: existingTag,
      onSave: onSave,
    ),
  );
}

class _TagLocationSheet extends StatefulWidget {
  final String expenseTitle;
  final ExpenseLocationTag? existingTag;
  final ValueChanged<ExpenseLocationTag?> onSave;

  const _TagLocationSheet({
    required this.expenseTitle,
    required this.existingTag,
    required this.onSave,
  });

  @override
  State<_TagLocationSheet> createState() => _TagLocationSheetState();
}

class _TagLocationSheetState extends State<_TagLocationSheet> {
  static const List<String> _regions = ['Agra', 'Goa', 'Manali', 'Jaipur', 'Custom'];

  late String _selectedRegion;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
  late final TextEditingController _noteCtrl;

  @override
  void initState() {
    super.initState();
    _selectedRegion = 'Agra';
    _nameCtrl = TextEditingController(text: widget.existingTag?.spotName ?? '');
    _latCtrl = TextEditingController(
      text: widget.existingTag != null
          ? widget.existingTag!.lat.toStringAsFixed(4)
          : '',
    );
    _lngCtrl = TextEditingController(
      text: widget.existingTag != null
          ? widget.existingTag!.lng.toStringAsFixed(4)
          : '',
    );
    _noteCtrl = TextEditingController(text: widget.existingTag?.note ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _pickPreset(PresetSpot spot) {
    setState(() {
      _nameCtrl.text = spot.name;
      _latCtrl.text = spot.lat.toStringAsFixed(4);
      _lngCtrl.text = spot.lng.toStringAsFixed(4);
    });
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final lat = double.tryParse(_latCtrl.text.trim());
    final lng = double.tryParse(_lngCtrl.text.trim());
    if (name.isEmpty || lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Pick a preset spot or enter valid name, lat and lng.'),
        ),
      );
      return;
    }
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Latitude must be -90..90 and longitude -180..180.'),
        ),
      );
      return;
    }
    final note = _noteCtrl.text.trim();
    Navigator.of(context).pop();
    widget.onSave(
      ExpenseLocationTag(
        spotName: name,
        lat: lat,
        lng: lng,
        note: note.isEmpty ? null : note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final presets = kPresetSpots.where((s) => s.region == _selectedRegion).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Row(
            children: [
              const Icon(Icons.location_on_rounded, color: Color(0xFF4338CA)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pin Expense on Spend Map',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      widget.expenseTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _regions.map((region) {
              return ChoiceChip(
                label: Text(region),
                selected: _selectedRegion == region,
                onSelected: (_) => setState(() => _selectedRegion = region),
              );
            }).toList(),
          ),
          if (_selectedRegion != 'Custom') ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: presets.map((spot) {
                final selected =
                    _nameCtrl.text.trim().toLowerCase() == spot.name.toLowerCase();
                return ActionChip(
                  avatar: Icon(
                    selected ? Icons.check_circle_rounded : Icons.place_outlined,
                    size: 16,
                    color: selected ? const Color(0xFF4338CA) : null,
                  ),
                  label: Text(spot.name),
                  onPressed: () => _pickPreset(spot),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Spot Name',
              hintText: 'e.g. Taj Mahal or Beach Cafe',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _latCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Latitude',
                    hintText: '27.1751',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _lngCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Longitude',
                    hintText: '78.0421',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Short Note (optional)',
              hintText: 'e.g. Sunset chai & tickets',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (widget.existingTag != null) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onSave(null);
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                  label: const Text('Remove', style: TextStyle(color: Colors.red)),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Icons.push_pin_rounded, size: 18),
                  label: const Text('Save Pin'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpotCluster {
  final String spotName;
  final double lat;
  final double lng;
  final double totalAmount;
  final String dominantCategory;
  final DateTime earliestDate;
  final List<ExtraExpenseInfo> expenses;

  const _SpotCluster({
    required this.spotName,
    required this.lat,
    required this.lng,
    required this.totalAmount,
    required this.dominantCategory,
    required this.earliestDate,
    required this.expenses,
  });
}

class TripSpendMapTab extends StatefulWidget {
  final String tripId;
  final String tripName;
  final List<ExtraExpenseInfo> expenses;
  final TripTabExtraStore store;
  final VoidCallback onStoreChanged;

  const TripSpendMapTab({
    super.key,
    required this.tripId,
    required this.tripName,
    required this.expenses,
    required this.store,
    required this.onStoreChanged,
  });

  @override
  State<TripSpendMapTab> createState() => _TripSpendMapTabState();
}

class _TripSpendMapTabState extends State<TripSpendMapTab> {
  String _selectedCat = 'All';
  bool _showTrail = true;
  bool _showHeat = true;

  List<_SpotCluster> _buildClusters(List<ExtraExpenseInfo> filtered) {
    final grouped = <String, List<ExtraExpenseInfo>>{};
    for (final exp in filtered) {
      final tag = widget.store.tagFor(exp.id);
      if (tag == null) continue;
      final key = tag.spotName.trim().toLowerCase();
      grouped.putIfAbsent(key, () => []).add(exp);
    }

    final clusters = <_SpotCluster>[];
    grouped.forEach((_, expList) {
      double latSum = 0;
      double lngSum = 0;
      double total = 0;
      final catTotals = <String, double>{};
      DateTime earliest = expList.first.date;
      String displayName = widget.store.tagFor(expList.first.id)!.spotName;

      for (final e in expList) {
        final t = widget.store.tagFor(e.id)!;
        latSum += t.lat;
        lngSum += t.lng;
        total += e.amount;
        catTotals[e.category] = (catTotals[e.category] ?? 0.0) + e.amount;
        if (e.date.isBefore(earliest)) earliest = e.date;
      }

      final topCat = catTotals.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );

      expList.sort((a, b) => b.date.compareTo(a.date));
      clusters.add(
        _SpotCluster(
          spotName: displayName,
          lat: latSum / expList.length,
          lng: lngSum / expList.length,
          totalAmount: total,
          dominantCategory: topCat.key,
          earliestDate: earliest,
          expenses: expList,
        ),
      );
    });

    clusters.sort((a, b) => a.earliestDate.compareTo(b.earliestDate));
    return clusters;
  }

  Offset _projectSpot(
    _SpotCluster spot,
    double width,
    double height,
    double minLat,
    double maxLat,
    double minLng,
    double maxLng,
  ) {
    const padX = 56.0;
    const padY = 48.0;
    final usableW = math.max(1.0, width - padX * 2);
    final usableH = math.max(1.0, height - padY * 2);
    final spanLat = maxLat - minLat;
    final spanLng = maxLng - minLng;

    final nx = spanLng < 0.0005 ? 0.5 : (spot.lng - minLng) / spanLng;
    final ny = spanLat < 0.0005 ? 0.5 : 1.0 - ((spot.lat - minLat) / spanLat);
    return Offset(padX + nx * usableW, padY + ny * usableH);
  }

  void _openSpotSheet(_SpotCluster spot) {
    final color = _extraCategoryColor(spot.dominantCategory);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.16),
                    child: Icon(Icons.location_on_rounded, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          spot.spotName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Approx ${spot.lat.toStringAsFixed(4)}, ${spot.lng.toStringAsFixed(4)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '\u20B9${spot.totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const Divider(height: 22),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: spot.expenses.length,
                  itemBuilder: (_, idx) {
                    final e = spot.expenses[idx];
                    final tag = widget.store.tagFor(e.id);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        _extraCategoryIcon(e.category),
                        color: _extraCategoryColor(e.category),
                      ),
                      title: Text(
                        e.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${e.paidByName} \u2022 ${_formatShortDate(e.date)}'
                        '${tag?.note != null ? '\n${tag!.note}' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '\u20B9${e.amount.toStringAsFixed(0)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            tooltip: 'Edit Pin',
                            icon: const Icon(Icons.edit_location_alt_outlined, size: 19),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _promptTag(e);
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _promptTag(ExtraExpenseInfo exp) {
    showTagExpenseLocationSheet(
      context,
      expenseTitle: exp.title,
      existingTag: widget.store.tagFor(exp.id),
      onSave: (tag) async {
        if (tag == null) {
          await widget.store.removeTag(exp.id);
        } else {
          await widget.store.setTag(exp.id, tag);
        }
        if (mounted) {
          setState(() {});
          widget.onStoreChanged();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = widget.expenses.where((e) {
      return _selectedCat == 'All' || e.category == _selectedCat;
    }).toList();

    final spots = _buildClusters(filtered);
    final untagged = widget.expenses
        .where((e) => widget.store.tagFor(e.id) == null)
        .toList();
    final mappedTotal = spots.fold<double>(0.0, (sum, s) => sum + s.totalAmount);
    final maxSpotAmount = spots.isEmpty
        ? 1.0
        : spots.map((s) => s.totalAmount).reduce(math.max);

    final hotspots = List<_SpotCluster>.from(spots)
      ..sort((a, b) => b.totalAmount.compareTo(a.totalAmount));

    double minLat = 0, maxLat = 0, minLng = 0, maxLng = 0;
    if (spots.isNotEmpty) {
      minLat = spots.map((s) => s.lat).reduce(math.min);
      maxLat = spots.map((s) => s.lat).reduce(math.max);
      minLng = spots.map((s) => s.lng).reduce(math.min);
      maxLng = spots.map((s) => s.lng).reduce(math.max);
    }

    const categories = ['All', 'Food', 'Stay', 'Travel', 'Fun', 'Other'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // Stats Strip
        Row(
          children: [
            _mapStatCard(
              'SPOTS',
              '${spots.length}',
              Icons.place_rounded,
              const Color(0xFF4338CA),
            ),
            const SizedBox(width: 8),
            _mapStatCard(
              'MAPPED',
              '\u20B9${mappedTotal.toStringAsFixed(0)}',
              Icons.account_balance_wallet_rounded,
              const Color(0xFF059669),
            ),
            const SizedBox(width: 8),
            _mapStatCard(
              'HOTSPOT',
              hotspots.isNotEmpty ? hotspots.first.spotName : 'None',
              Icons.local_fire_department_rounded,
              const Color(0xFFF97316),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Layer Toggles + Category Filter
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: const Text('Trail'),
                selected: _showTrail,
                onSelected: (v) => setState(() => _showTrail = v),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Heat'),
                selected: _showHeat,
                onSelected: (v) => setState(() => _showHeat = v),
              ),
              const SizedBox(width: 10),
              ...categories.map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: _selectedCat == cat,
                    onSelected: (_) => setState(() => _selectedCat = cat),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Interactive Offline Coordinate Canvas
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Container(
            height: 320,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0B1120) : const Color(0xFFEEF2FF),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : const Color(0xFF4338CA).withValues(alpha: 0.18),
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: spots.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.map_outlined,
                            size: 48,
                            color: Colors.grey.shade500,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _selectedCat != 'All'
                                ? 'No pinned spots for $_selectedCat.'
                                : 'No expenses pinned yet.',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Pin bills below to draw your offline trip spend trail.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final mapW = constraints.maxWidth;
                      final mapH = constraints.maxHeight;
                      final points = spots
                          .map((s) => _projectSpot(s, mapW, mapH, minLat, maxLat, minLng, maxLng))
                          .toList();

                      return InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 4.0,
                        child: SizedBox(
                          width: mapW,
                          height: mapH,
                          child: Stack(
                            children: [
                              CustomPaint(
                                size: Size(mapW, mapH),
                                painter: _SpendMapPainter(
                                  points: points,
                                  spotAmounts: spots.map((s) => s.totalAmount).toList(),
                                  spotColors: spots
                                      .map((s) => _extraCategoryColor(s.dominantCategory))
                                      .toList(),
                                  maxAmount: maxSpotAmount,
                                  showTrail: _showTrail,
                                  showHeat: _showHeat,
                                  isDark: isDark,
                                  minLat: minLat,
                                  maxLat: maxLat,
                                  minLng: minLng,
                                  maxLng: maxLng,
                                ),
                              ),
                              for (int i = 0; i < spots.length; i++)
                                Positioned(
                                  left: (points[i].dx - 54).clamp(4.0, mapW - 112),
                                  top: (points[i].dy - 26).clamp(4.0, mapH - 56),
                                  width: 108,
                                  child: GestureDetector(
                                    onTap: () => _openSpotSheet(spots[i]),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? const Color(0xFF1E293B)
                                                : Colors.white,
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: _extraCategoryColor(
                                                spots[i].dominantCategory,
                                              ),
                                              width: 1.5,
                                            ),
                                            boxShadow: const [
                                              BoxShadow(
                                                color: Color(0x22000000),
                                                blurRadius: 6,
                                              ),
                                            ],
                                          ),
                                          child: Text(
                                            '${spots[i].spotName}\n\u20B9${spots[i].totalAmount.toStringAsFixed(0)}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              height: 1.15,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          width: 12,
                                          height: 12,
                                          margin: const EdgeInsets.only(top: 2),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: _extraCategoryColor(
                                              spots[i].dominantCategory,
                                            ),
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              Positioned(
                                right: 10,
                                bottom: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'Pinch to zoom \u2022 Tap pin',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),

        // Hotspots Ranking
        if (hotspots.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Top Spend Hotspots',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: hotspots.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final s = hotspots[idx];
                final color = _extraCategoryColor(s.dominantCategory);
                return InkWell(
                  onTap: () => _openSpotSheet(s),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: 155,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: color.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '#${idx + 1} ${s.spotName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          '\u20B9${s.totalAmount.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: color,
                          ),
                        ),
                        Text(
                          '${s.expenses.length} bill(s) \u2022 ${s.dominantCategory}',
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],

        // Untagged Expenses Quick-Pin List
        const SizedBox(height: 16),
        Text(
          'Untagged Bills (${untagged.length})',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (untagged.isEmpty)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'All expenses are mapped! Tap any pin above to inspect or move it.',
                style: TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
            ),
          )
        else
          ...untagged.map((exp) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor:
                      _extraCategoryColor(exp.category).withValues(alpha: 0.14),
                  child: Icon(
                    _extraCategoryIcon(exp.category),
                    size: 18,
                    color: _extraCategoryColor(exp.category),
                  ),
                ),
                title: Text(
                  exp.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '\u20B9${exp.amount.toStringAsFixed(0)} \u2022 ${exp.paidByName}',
                ),
                trailing: FilledButton.tonalIcon(
                  onPressed: () => _promptTag(exp),
                  icon: const Icon(Icons.push_pin_outlined, size: 16),
                  label: const Text('Pin'),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _mapStatCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 13, color: color),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpendMapPainter extends CustomPainter {
  final List<Offset> points;
  final List<double> spotAmounts;
  final List<Color> spotColors;
  final double maxAmount;
  final bool showTrail;
  final bool showHeat;
  final bool isDark;
  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;

  _SpendMapPainter({
    required this.points,
    required this.spotAmounts,
    required this.spotColors,
    required this.maxAmount,
    required this.showTrail,
    required this.showHeat,
    required this.isDark,
    required this.minLat,
    required this.maxLat,
    required this.minLng,
    required this.maxLng,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.06)
          : const Color(0xFF4338CA).withValues(alpha: 0.09)
      ..strokeWidth = 1.0;

    // Soft coordinate grid
    const step = 36.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Subtle compass coordinate tags
    final labelStyle = TextStyle(
      fontSize: 9,
      color: isDark ? Colors.white38 : Colors.black38,
      fontWeight: FontWeight.w600,
    );
    _drawText(canvas, '${maxLat.toStringAsFixed(3)}N', const Offset(10, 8), labelStyle);
    _drawText(
      canvas,
      '${minLat.toStringAsFixed(3)}N / ${minLng.toStringAsFixed(3)}E',
      Offset(10, size.height - 18),
      labelStyle,
    );

    // Heat bubbles behind pins
    if (showHeat) {
      for (int i = 0; i < points.length; i++) {
        final ratio = maxAmount > 0 ? (spotAmounts[i] / maxAmount) : 0.3;
        final radius = 28.0 + ratio * 34.0;
        final heatPaint = Paint()
          ..color = spotColors[i].withValues(alpha: isDark ? 0.24 : 0.20)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(points[i], radius, heatPaint);

        final outerRing = Paint()
          ..color = spotColors[i].withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawCircle(points[i], radius, outerRing);
      }
    }

    // Chronological dotted trail line with direction arrows
    if (showTrail && points.length > 1) {
      final trailPaint = Paint()
        ..color = isDark
            ? const Color(0xFF818CF8).withValues(alpha: 0.85)
            : const Color(0xFF4338CA).withValues(alpha: 0.78)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;

      final arrowPaint = Paint()
        ..color = isDark ? const Color(0xFFA5B4FC) : const Color(0xFF312E81)
        ..style = PaintingStyle.fill;

      for (int i = 0; i < points.length - 1; i++) {
        final a = points[i];
        final b = points[i + 1];
        final totalDist = (b - a).distance;
        if (totalDist <= 0.5) continue;
        final dir = (b - a) / totalDist;
        const dash = 7.0;
        const gap = 5.0;
        double d = 0.0;
        while (d < totalDist) {
          final end = math.min(d + dash, totalDist);
          canvas.drawLine(a + dir * d, a + dir * end, trailPaint);
          d += dash + gap;
        }
        if (totalDist > 42) {
          final mid = (a + b) / 2;
          final perp = Offset(-dir.dy, dir.dx);
          final tip = mid + dir * 5.5;
          final left = mid - dir * 4 + perp * 4;
          final right = mid - dir * 4 - perp * 4;
          final path = Path()
            ..moveTo(tip.dx, tip.dy)
            ..lineTo(left.dx, left.dy)
            ..lineTo(right.dx, right.dy)
            ..close();
          canvas.drawPath(path, arrowPaint);
        }
      }
    }
  }

  void _drawText(Canvas canvas, String text, Offset pos, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _SpendMapPainter oldDelegate) {
    return oldDelegate.points.length != points.length ||
        oldDelegate.showTrail != showTrail ||
        oldDelegate.showHeat != showHeat ||
        oldDelegate.isDark != isDark ||
        oldDelegate.maxAmount != maxAmount;
  }
}

// ============================================================================
// FEATURE 2: FLATMATE / HOSTEL AUTO-BILLS (RECURRING ENGINE)
// ============================================================================

class _BillTemplate {
  final String title;
  final String category;
  final double suggestedAmount;
  final BillFrequency frequency;
  final int dueDay;
  final int intervalDays;

  const _BillTemplate(
    this.title,
    this.category,
    this.suggestedAmount,
    this.frequency,
    this.dueDay,
    this.intervalDays,
  );
}

const List<_BillTemplate> _kBillTemplates = [
  _BillTemplate('Room Rent', 'Stay', 8000, BillFrequency.monthly, 1, 30),
  _BillTemplate('Wi-Fi Bill', 'Other', 699, BillFrequency.monthly, 5, 30),
  _BillTemplate('Electricity', 'Other', 1500, BillFrequency.monthly, 10, 30),
  _BillTemplate('Maid / Cook', 'Food', 3000, BillFrequency.monthly, 1, 30),
  _BillTemplate('Mess / Tiffin', 'Food', 4500, BillFrequency.monthly, 1, 30),
  _BillTemplate('Water Can', 'Food', 120, BillFrequency.weekly, 1, 7),
  _BillTemplate('Gas Cylinder', 'Other', 950, BillFrequency.customDays, 1, 45),
  _BillTemplate('OTT Pack', 'Fun', 499, BillFrequency.monthly, 15, 30),
];

class AutoBillsTab extends StatefulWidget {
  final TripTabExtraStore store;
  final VoidCallback onStoreChanged;

  const AutoBillsTab({
    super.key,
    required this.store,
    required this.onStoreChanged,
  });

  @override
  State<AutoBillsTab> createState() => _AutoBillsTabState();
}

class _AutoBillsTabState extends State<AutoBillsTab> {
  String _memberName(String id) {
    final found = widget.store.autoBillMembers.where((m) => m.id == id);
    return found.isEmpty ? 'Member' : found.first.name;
  }

  Future<void> _openForm({AutoBillRule? existing, _BillTemplate? template}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AutoBillFormSheet(
        store: widget.store,
        existing: existing,
        template: template,
        onSave: (rule, logNow) async {
          await widget.store.upsertRule(rule);
          if (logNow) {
            await widget.store.triggerRuleNow(ruleId: rule.id);
          }
          if (mounted) {
            setState(() {});
            widget.onStoreChanged();
          }
        },
        onMembersChanged: () {
          if (mounted) {
            setState(() {});
            widget.onStoreChanged();
          }
        },
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _checkDueNow() async {
    if (widget.store.autoBillMembers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Add Auto-Bill members inside a bill rule first.'),
        ),
      );
      return;
    }
    final bills = await widget.store.runDueAutoBills();
    if (!mounted) return;
    setState(() {});
    widget.onStoreChanged();
    if (bills.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Logged ${bills.length} recurring bill(s) in Auto-Bills history.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('No recurring bills are due today.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.store.autoBillMembers;
    final rules = widget.store.allAutoBills;
    final history = widget.store.autoBillHistory;
    final activeRules = rules.where((r) => r.isActive).toList();
    final totalMonthly =
        activeRules.fold<double>(0.0, (sum, r) => sum + r.monthlyEquivalent);
    final perPersonMonthly = members.isEmpty
        ? 0.0
        : totalMonthly / members.length;
    final dueNow = widget.store.dueAutoBillCount;
    final today = _dateOnly(DateTime.now());

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // Recurring Summary Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF115E59)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'EST. MONTHLY RECURRING',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${activeRules.length} active',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '\u20B9${totalMonthly.toStringAsFixed(0)} / month',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                members.isEmpty
                    ? 'No Auto-Bill members added yet'
                    '${dueNow > 0 ? '  \u2022  $dueNow due now' : ''}'
                    : '~\u20B9${perPersonMonthly.toStringAsFixed(0)} per person avg'
                    '${dueNow > 0 ? '  \u2022  $dueNow due now' : ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 4),
              const Text(
                'Separate from your trips — add its own members here.',
                style: TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('new_auto_bill_button'),
                      onPressed: () => _openForm(),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF0F766E),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New Auto-Bill'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _checkDueNow,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                    icon: const Icon(Icons.sync_rounded, size: 17),
                    label: const Text('Check Due'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 1-Tap Hostel / Flatmate Templates
        const Text(
          'Quick Templates',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _kBillTemplates.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, idx) {
              final tpl = _kBillTemplates[idx];
              return ActionChip(
                avatar: Icon(
                  _extraCategoryIcon(tpl.category),
                  size: 15,
                  color: _extraCategoryColor(tpl.category),
                ),
                label: Text(tpl.title, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                onPressed: () => _openForm(template: tpl),
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // Rules List
        Text(
          'Scheduled Bills (${rules.length})',
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (rules.isEmpty)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    Icons.event_repeat_rounded,
                    size: 42,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'No auto-bills scheduled yet',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap "New Auto-Bill" or a template above (Rent, Wi-Fi, Electricity). Auto-Bills stays separate from your trips and tracks its own members and history.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          )
        else
          ...rules.map((rule) {
            final daysLeft = _dateOnly(rule.nextDueDate).difference(today).inDays;
            final String dueBadge;
            final Color dueColor;
            if (!rule.isActive) {
              dueBadge = 'PAUSED';
              dueColor = Colors.grey;
            } else if (daysLeft < 0) {
              dueBadge = 'OVERDUE';
              dueColor = Colors.red.shade700;
            } else if (daysLeft == 0) {
              dueBadge = 'DUE TODAY';
              dueColor = Colors.orange.shade800;
            } else {
              dueBadge = 'In $daysLeft day${daysLeft == 1 ? '' : 's'}';
              dueColor = daysLeft <= 3 ? Colors.amber.shade800 : Colors.teal.shade700;
            }

            final catColor = _extraCategoryColor(rule.category);
            final splitCount = rule.splitMemberIds.isEmpty
                ? members.length
                : rule.splitMemberIds.length;

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: catColor.withValues(alpha: 0.14),
                          child: Icon(_extraCategoryIcon(rule.category), color: catColor),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rule.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                '${rule.scheduleLabel} \u2022 Next: ${_formatShortDate(rule.nextDueDate)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: rule.isActive,
                          onChanged: (v) async {
                            await widget.store.toggleRule(rule.id, v);
                            if (mounted) {
                              setState(() {});
                              widget.onStoreChanged();
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _pill(
                          '\u20B9${rule.amount.toStringAsFixed(0)}',
                          const Color(0xFF4338CA),
                        ),
                        _pill(dueBadge, dueColor),
                        _pill(
                          'Paid by ${_memberName(rule.paidById)}',
                          Colors.blueGrey,
                        ),
                        _pill('Split $splitCount ways', Colors.indigo),
                        if (rule.generatedCount > 0)
                          _pill('Logged ${rule.generatedCount}x', Colors.green.shade700),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final bill = await widget.store.triggerRuleNow(
                              ruleId: rule.id,
                            );
                            if (!mounted) return;
                            setState(() {});
                            widget.onStoreChanged();
                            if (bill == null) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(
                                    'Add at least one Auto-Bill member to log a bill.',
                                  ),
                                ),
                              );
                            } else {
                              messenger.showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(
                                    'Logged "${bill.title}" in Auto-Bills history.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.bolt_rounded, size: 16),
                          label: const Text('Log Now'),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Edit',
                          onPressed: () => _openForm(existing: rule),
                          icon: const Icon(Icons.edit_outlined, size: 20),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () async {
                            await widget.store.deleteRule(rule.id);
                            if (mounted) {
                              setState(() {});
                              widget.onStoreChanged();
                            }
                          },
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: Colors.redAccent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 14),

        // Logged Bill History (independent of trip expenses)
        Text(
          'Logged Bill History (${history.length})',
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (history.isEmpty)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No bills logged yet. Logged bills appear here instead of inside any trip.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ),
          )
        else
          ...history.map((entry) {
            final catColor = _extraCategoryColor(entry.category);
            final splitSummary = entry.splits.entries.map((e) {
              final name = entry.splitNames[e.key] ?? _memberName(e.key);
              return '$name: \u20B9${e.value.toStringAsFixed(e.value % 1 == 0 ? 0 : 2)}';
            }).join(' \u2022 ');
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: catColor.withValues(alpha: 0.14),
                  child: Icon(_extraCategoryIcon(entry.category), color: catColor),
                ),
                title: Text(
                  entry.title,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: Text(
                  '${_formatShortDate(entry.dueDate)} \u2022 Paid by '
                  '${entry.paidByName.isNotEmpty ? entry.paidByName : _memberName(entry.paidById)}'
                  '${splitSummary.isNotEmpty ? '\n$splitSummary' : ''}',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
                trailing: Text(
                  '\u20B9${entry.amount.toStringAsFixed(entry.amount % 1 == 0 ? 0 : 2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 6),
        Text(
          'Note: Auto-bills catch up automatically whenever you open TripTab and are stored separately from your trips. Use "Log Now" anytime to post early.',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _AutoBillFormSheet extends StatefulWidget {
  final TripTabExtraStore store;
  final AutoBillRule? existing;
  final _BillTemplate? template;
  final void Function(AutoBillRule rule, bool logNow) onSave;
  final VoidCallback onMembersChanged;

  const _AutoBillFormSheet({
    required this.store,
    this.existing,
    this.template,
    required this.onSave,
    required this.onMembersChanged,
  });

  @override
  State<_AutoBillFormSheet> createState() => _AutoBillFormSheetState();
}

class _AutoBillFormSheetState extends State<_AutoBillFormSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _intervalCtrl;
  final TextEditingController _newMemberCtrl = TextEditingController();
  late String _category;
  String? _paidById;
  late List<String> _splitIds;
  late BillFrequency _frequency;
  late int _dueDay;
  bool _logFirstImmediately = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final t = widget.template;
    final members = widget.store.autoBillMembers;
    _titleCtrl = TextEditingController(text: e?.title ?? t?.title ?? '');
    _amountCtrl = TextEditingController(
      text: e != null
          ? e.amount.toStringAsFixed(e.amount % 1 == 0 ? 0 : 2)
          : (t != null ? t.suggestedAmount.toStringAsFixed(0) : ''),
    );
    _intervalCtrl = TextEditingController(
      text: '${e?.intervalDays ?? t?.intervalDays ?? 30}',
    );
    _category = e?.category ?? t?.category ?? 'Stay';
    final availableIds = members.map((m) => m.id).toSet();
    if (members.isEmpty) {
      _paidById = null;
      _splitIds = [];
    } else {
      _paidById = (e != null && availableIds.contains(e.paidById))
          ? e.paidById
          : members.first.id;
      final existingSplits =
          e?.splitMemberIds.where(availableIds.contains).toList() ?? [];
      _splitIds = existingSplits.isNotEmpty
          ? existingSplits
          : members.map((m) => m.id).toList();
    }
    _frequency = e?.frequency ?? t?.frequency ?? BillFrequency.monthly;
    _dueDay = e?.dueDay ?? t?.dueDay ?? 1;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _intervalCtrl.dispose();
    _newMemberCtrl.dispose();
    super.dispose();
  }

  Future<void> _addMember() async {
    final added = await widget.store.addAutoBillMember(_newMemberCtrl.text);
    if (!mounted) return;
    if (added == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Enter a unique member name.'),
        ),
      );
      return;
    }
    _newMemberCtrl.clear();
    setState(() {
      _paidById ??= added.id;
      if (!_splitIds.contains(added.id)) {
        _splitIds.add(added.id);
      }
    });
    widget.onMembersChanged();
  }

  Future<void> _removeMember(ExtraMemberInfo member) async {
    await widget.store.removeAutoBillMember(member.id);
    if (!mounted) return;
    final remaining = widget.store.autoBillMembers;
    setState(() {
      _splitIds.remove(member.id);
      if (_paidById == member.id) {
        _paidById = remaining.isEmpty ? null : remaining.first.id;
      }
      if (_splitIds.isEmpty && remaining.isNotEmpty) {
        _splitIds.add(remaining.first.id);
      }
    });
    widget.onMembersChanged();
  }

  void _save() {
    final title = _titleCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim());
    final interval = (int.tryParse(_intervalCtrl.text.trim()) ?? 30).clamp(1, 365);
    final members = widget.store.autoBillMembers;
    if (title.isEmpty || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Enter a valid bill title and amount.'),
        ),
      );
      return;
    }
    if (members.isEmpty || _paidById == null || _splitIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Add at least one Auto-Bill member first.'),
        ),
      );
      return;
    }

    final safeDueDay =
        _frequency == BillFrequency.weekly ? _dueDay.clamp(1, 7) : _dueDay.clamp(1, 28);
    final nextDue = widget.existing != null
        ? widget.existing!.nextDueDate
        : AutoBillRule.initialDueDate(
            frequency: _frequency,
            dueDay: safeDueDay,
            intervalDays: interval,
          );

    final rule = AutoBillRule(
      id: widget.existing?.id ?? 'ab_${DateTime.now().millisecondsSinceEpoch}',
      tripId: widget.existing?.tripId,
      title: title,
      amount: amount,
      category: _category,
      paidById: _paidById!,
      splitMemberIds: List<String>.from(_splitIds),
      frequency: _frequency,
      dueDay: safeDueDay,
      intervalDays: interval,
      isActive: widget.existing?.isActive ?? true,
      nextDueDate: nextDue,
      lastGeneratedDate: widget.existing?.lastGeneratedDate,
      generatedCount: widget.existing?.generatedCount ?? 0,
    );

    Navigator.of(context).pop();
    widget.onSave(rule, widget.existing == null && _logFirstImmediately);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final members = widget.store.autoBillMembers;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Text(
            widget.existing != null ? 'Edit Auto-Bill' : 'New Auto-Bill',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            'Separate from your trips — add its own members here.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Bill Name',
              hintText: 'e.g. Room Rent or Wi-Fi',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount (\u20B9)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          const Text('Frequency', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<BillFrequency>(
            segments: const [
              ButtonSegment(value: BillFrequency.monthly, label: Text('Monthly')),
              ButtonSegment(value: BillFrequency.weekly, label: Text('Weekly')),
              ButtonSegment(value: BillFrequency.customDays, label: Text('Custom')),
            ],
            selected: {_frequency},
            onSelectionChanged: (val) => setState(() {
              _frequency = val.first;
              if (_frequency == BillFrequency.weekly && _dueDay > 7) {
                _dueDay = 1;
              }
            }),
          ),
          const SizedBox(height: 10),
          if (_frequency == BillFrequency.monthly) ...[
            Text(
              'Due Day: Day ${_dueDay.clamp(1, 28)} of every month',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            Slider(
              value: _dueDay.clamp(1, 28).toDouble(),
              min: 1,
              max: 28,
              divisions: 27,
              label: 'Day ${_dueDay.clamp(1, 28)}',
              onChanged: (v) => setState(() => _dueDay = v.round()),
            ),
          ] else if (_frequency == BillFrequency.weekly) ...[
            Wrap(
              spacing: 6,
              children: List.generate(7, (i) {
                final dayNum = i + 1;
                return ChoiceChip(
                  label: Text(_weekdayNames[i]),
                  selected: _dueDay.clamp(1, 7) == dayNum,
                  onSelected: (_) => setState(() => _dueDay = dayNum),
                );
              }),
            ),
          ] else ...[
            TextField(
              controller: _intervalCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Repeat every N days',
                hintText: 'e.g. 45',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Text('Category', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: ['Stay', 'Food', 'Travel', 'Fun', 'Other'].map((cat) {
              return ChoiceChip(
                label: Text(cat),
                selected: _category == cat,
                onSelected: (_) => setState(() => _category = cat),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          const Text(
            'Auto-Bill Members',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('auto_bill_member_input'),
                  controller: _newMemberCtrl,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addMember(),
                  decoration: const InputDecoration(
                    labelText: 'Add member name',
                    hintText: 'Separate from trip members',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: const ValueKey('auto_bill_add_member_button'),
                onPressed: _addMember,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          if (members.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'No Auto-Bill members yet. Add your own members above (trip members are not copied here).',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: members.map((m) {
                return InputChip(
                  label: Text(m.name),
                  onDeleted: () => _removeMember(m),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            const Text('Paid By', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: members.map((m) {
                return ChoiceChip(
                  label: Text(m.name),
                  selected: _paidById == m.id,
                  onSelected: (_) => setState(() => _paidById = m.id),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            const Text(
              'Split Equally Among',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: members.map((m) {
                final selected = _splitIds.contains(m.id);
                return FilterChip(
                  label: Text(m.name),
                  selected: selected,
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _splitIds.add(m.id);
                      } else if (_splitIds.length > 1) {
                        _splitIds.remove(m.id);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ],
          if (widget.existing == null) ...[
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Log first bill right now',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              value: _logFirstImmediately,
              onChanged: (v) => setState(() => _logFirstImmediately = v),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('auto_bill_save_button'),
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(widget.existing != null ? 'Update Schedule' : 'Save Auto-Bill'),
          ),
        ],
      ),
    );
  }
}