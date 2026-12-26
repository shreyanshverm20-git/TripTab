import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'usp_features.dart';
import 'extra_features.dart';
import 'core/online_models.dart';
import 'core/trip_invite_service.dart';
import 'services/local_profile_store.dart';
import 'services/local_trip_invite_store.dart';
import 'services/supabase_config.dart';
import 'services/supabase_trip_invite_service.dart';
import 'onboarding_screen.dart';
import 'join_trip_sheet.dart';
import 'add_members_sheet.dart';

const String _themePrefsKey = 'triptab_dark_mode';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final savedDarkMode = prefs.getBool(_themePrefsKey) ?? false;
  final profileStore = LocalProfileStore();
  UserProfile? savedProfile = await profileStore.load();
  final bannerDismissed = await profileStore.isBackupBannerDismissed();

  TripInviteService inviteService;
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
    );
    final supabaseService = SupabaseTripInviteService(Supabase.instance.client);
    final liveProfile = await supabaseService.loadCurrentUserProfile();
    if (liveProfile != null) {
      savedProfile = liveProfile;
      await profileStore.save(liveProfile);
    }
    inviteService = supabaseService;
  } else {
    inviteService = createSharedMockInviteService();
  }

  runApp(
    TripSplitterApp(
      initialDarkMode: savedDarkMode,
      initialProfile: savedProfile,
      profileLoaded: true,
      initialBackupBannerDismissed: bannerDismissed,
      profileStore: profileStore,
      inviteService: inviteService,
    ),
  );
}

class TripSplitterApp extends StatefulWidget {
  final bool initialDarkMode;
  final UserProfile? initialProfile;
  final bool profileLoaded;
  final bool initialBackupBannerDismissed;
  final LocalProfileStore? profileStore;
  final TripInviteService? inviteService;

  const TripSplitterApp({
    super.key,
    this.initialDarkMode = false,
    this.initialProfile,
    this.profileLoaded = false,
    this.initialBackupBannerDismissed = false,
    this.profileStore,
    this.inviteService,
  });

  @override
  State<TripSplitterApp> createState() => _TripSplitterAppState();
}

class _TripSplitterAppState extends State<TripSplitterApp> {
  late bool _isDarkMode;
  late final LocalProfileStore _profileStore;
  late final TripInviteService _inviteService;
  UserProfile? _profile;
  late bool _profileLoaded;
  late bool _backupBannerDismissed;

  @override
  void initState() {
    super.initState();
    _isDarkMode = widget.initialDarkMode;
    _profileStore = widget.profileStore ?? LocalProfileStore();
    _inviteService = widget.inviteService ?? createSharedMockInviteService();
    _profile = widget.initialProfile;
    _profileLoaded = widget.profileLoaded || widget.initialProfile != null;
    _backupBannerDismissed = widget.initialBackupBannerDismissed;

    if (!_profileLoaded) {
      _loadProfile();
    }
  }

  Future<void> _loadProfile() async {
    final loadedProfile = await _profileStore.load();
    final dismissed = await _profileStore.isBackupBannerDismissed();
    if (!mounted) return;
    setState(() {
      _profile = loadedProfile;
      _backupBannerDismissed = dismissed;
      _profileLoaded = true;
    });
  }

  Future<void> _handleProfileSaved(UserProfile profile) async {
    await _profileStore.save(profile);
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _profileLoaded = true;
      if (!profile.isOfflineMode && !profile.isLinked) {
        _backupBannerDismissed = false;
      }
    });
    if (!profile.isOfflineMode && !profile.isLinked) {
      await _profileStore.setBackupBannerDismissed(false);
    }
  }

  Future<void> _dismissBackupBanner() async {
    setState(() => _backupBannerDismissed = true);
    await _profileStore.setBackupBannerDismissed(true);
  }

  Future<void> _toggleTheme() async {
    final nextMode = !_isDarkMode;
    setState(() {
      _isDarkMode = nextMode;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_themePrefsKey, nextMode);
  }

  @override
  Widget build(BuildContext context) {
    final Widget homeWidget;
    if (!_profileLoaded) {
      homeWidget = const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    } else if (_profile == null) {
      homeWidget = OnboardingScreen(
        inviteService: _inviteService,
        onComplete: _handleProfileSaved,
      );
    } else {
      homeWidget = TripDashboardScreen(
        isDarkMode: _isDarkMode,
        onToggleTheme: _toggleTheme,
        profile: _profile!,
        inviteService: _inviteService,
        backupBannerDismissed: _backupBannerDismissed,
        onDismissBackupBanner: _dismissBackupBanner,
        onProfileUpdated: _handleProfileSaved,
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TripTab',
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4338CA),
          primary: const Color(0xFF4338CA),
          secondary: const Color(0xFF10B981),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          brightness: Brightness.dark,
          seedColor: const Color(0xFF6366F1),
          primary: const Color(0xFF818CF8),
          secondary: const Color(0xFF34D399),
        ),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        useMaterial3: true,
      ),
      home: homeWidget,
    );
  }
}

// --- DATA MODELS WITH JSON SERIALIZATION ---
class Member {
  final String id;
  final String name;
  String? upiId;

  Member({
    required this.id,
    required this.name,
    this.upiId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'upiId': upiId,
      };

  factory Member.fromJson(Map<String, dynamic> json) => Member(
        id: json['id'] as String,
        name: json['name'] as String,
        upiId: json['upiId'] as String?,
      );
}

class Expense {
  final String id;
  final String title;
  final double amount;
  final String paidById;
  final Map<String, double> splits;
  final String category;
  final DateTime date;
  final bool isSettlement;

  Expense({
    required this.id,
    required this.title,
    required this.amount,
    required this.paidById,
    required this.splits,
    required this.category,
    required this.date,
    this.isSettlement = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'paidById': paidById,
        'splits': splits,
        'category': category,
        'date': date.toIso8601String(),
        'isSettlement': isSettlement,
      };

  factory Expense.fromJson(Map<String, dynamic> json) {
    final rawSplits = (json['splits'] as Map<String, dynamic>?) ?? {};
    return Expense(
      id: json['id'] as String,
      title: json['title'] as String,
      amount: (json['amount'] as num).toDouble(),
      paidById: json['paidById'] as String,
      splits: rawSplits.map((k, v) => MapEntry(k, (v as num).toDouble())),
      category: (json['category'] as String?) ?? 'Other',
      date: DateTime.tryParse((json['date'] as String?) ?? '') ?? DateTime.now(),
      isSettlement: (json['isSettlement'] as bool?) ?? false,
    );
  }
}

class Trip {
  final String id;
  String name;
  final List<Member> members;
  final List<Expense> expenses;

  Trip({
    required this.id,
    required this.name,
    required this.members,
    required this.expenses,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'members': members.map((m) => m.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
      };

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
        id: json['id'] as String,
        name: json['name'] as String,
        members: ((json['members'] as List<dynamic>?) ?? [])
            .map((m) => Member.fromJson(m as Map<String, dynamic>))
            .toList(),
        expenses: ((json['expenses'] as List<dynamic>?) ?? [])
            .map((e) => Expense.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Transfer {
  final String fromId;
  final String fromName;
  final String toId;
  final String toName;
  final String? toUpiId;
  final double amount;

  Transfer({
    required this.fromId,
    required this.fromName,
    required this.toId,
    required this.toName,
    this.toUpiId,
    required this.amount,
  });
}

// --- CUSTOM DONUT CHART PAINTER ---
class DonutChartPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  final Color emptyColor;

  DonutChartPainter({
    required this.values,
    required this.colors,
    required this.emptyColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 12;
    const strokeWidth = 22.0;

    final total = values.fold(0.0, (a, b) => a + b);
    if (total <= 0) {
      final bgPaint = Paint()
        ..color = emptyColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, radius, bgPaint);
      return;
    }

    double startAngle = -math.pi / 2;
    final gapAngle = values.where((v) => v > 0).length > 1 ? 0.04 : 0.0;

    for (int i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweepAngle = (values[i] / total) * (2 * math.pi);
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle + gapAngle / 2,
        math.max(0.02, sweepAngle - gapAngle),
        false,
        paint,
      );
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant DonutChartPainter oldDelegate) => true;
}

// --- MAIN DASHBOARD ---
class TripDashboardScreen extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback onToggleTheme;
  final UserProfile profile;
  final TripInviteService inviteService;
  final bool backupBannerDismissed;
  final VoidCallback onDismissBackupBanner;
  final ValueChanged<UserProfile> onProfileUpdated;

  const TripDashboardScreen({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
    required this.profile,
    required this.inviteService,
    required this.backupBannerDismissed,
    required this.onDismissBackupBanner,
    required this.onProfileUpdated,
  });

  @override
  State<TripDashboardScreen> createState() => _TripDashboardScreenState();
}

class _TripDashboardScreenState extends State<TripDashboardScreen>
    with SingleTickerProviderStateMixin {
  static const String _storageKey = 'tripsplit_storage_v2';

  late TabController _tabController;
  final TextEditingController _memberNameCtrl = TextEditingController();
  final TextEditingController _memberUpiCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  final TripTabExtraStore _extraStore = TripTabExtraStore();
  final LocalTripInviteStore _tripInviteStore = LocalTripInviteStore();

  List<Trip> _trips = [];
  Map<String, TripInviteSettings> _tripInvites = {};
  int _activeTripIndex = 0;
  String _selectedFilter = 'All';
  String _searchQuery = '';
  bool _isLoading = true;
  int _pendingInviteCount = 0;

  Trip get _currentTrip => _trips[_activeTripIndex];

  bool get _isOnlineUser =>
      !widget.profile.isOfflineMode && widget.profile.username != null;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadFromStorage();
    _refreshPendingInviteCount();
  }

  Future<void> _refreshPendingInviteCount() async {
    if (!_isOnlineUser) {
      if (mounted && _pendingInviteCount != 0) {
        setState(() => _pendingInviteCount = 0);
      }
      return;
    }
    try {
      final invites = await widget.inviteService.getMyPendingInvites();
      if (!mounted) return;
      setState(() => _pendingInviteCount = invites.length);
    } catch (_) {
      // Keep badge silent when offline or unavailable.
    }
  }

  Future<void> _loadFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    await _extraStore.load();
    final savedInvites = await _tripInviteStore.loadAll();
    final rawJson = prefs.getString(_storageKey);

    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        final tripList = (decoded['trips'] as List<dynamic>)
            .map((t) => Trip.fromJson(t as Map<String, dynamic>))
            .toList();
        final savedIndex = (decoded['activeIndex'] as int?) ?? 0;

        if (tripList.isNotEmpty) {
          _restoreSavedInvites(tripList, savedInvites);
          if (!mounted) return;
          setState(() {
            _trips = tripList;
            _tripInvites = savedInvites;
            _activeTripIndex = savedIndex.clamp(0, tripList.length - 1);
            _isLoading = false;
          });
          await _runAutoBillsCatchUp();
          return;
        }
      } catch (_) {
        // Fallback to empty state if storage data cannot be parsed
      }
    }

    if (!mounted) return;
    setState(() {
      _trips = [];
      _tripInvites = savedInvites;
      _activeTripIndex = 0;
      _isLoading = false;
    });
    await _saveToStorage();
    await _runAutoBillsCatchUp();
  }

  void _restoreSavedInvites(
    List<Trip> trips,
    Map<String, TripInviteSettings> savedInvites,
  ) {
    final service = widget.inviteService;
    if (service is! LocalMockTripInviteService) return;
    if (widget.profile.isOfflineMode || widget.profile.username == null) return;

    for (final trip in trips) {
      final settings = savedInvites[trip.id];
      if (settings != null) {
        service.restorePersistedTrip(
          settings: settings,
          owner: widget.profile,
        );
      }
    }
  }

  Future<void> _saveToStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode({
      'activeIndex': _activeTripIndex,
      'trips': _trips.map((t) => t.toJson()).toList(),
    });
    await prefs.setString(_storageKey, payload);
  }

  Future<void> _runAutoBillsCatchUp() async {
    final bills = await _extraStore.runDueAutoBills();
    if (bills.isNotEmpty && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Auto-Bills: ${bills.length} scheduled bill(s) logged in Auto-Bills history.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _memberNameCtrl.dispose();
    _memberUpiCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Expense> get _realExpenses =>
      _currentTrip.expenses.where((e) => !e.isSettlement).toList();

  double get totalSpend =>
      _realExpenses.fold(0.0, (sum, e) => sum + e.amount);

  double get perPersonAvg => _currentTrip.members.isEmpty
      ? 0
      : totalSpend / _currentTrip.members.length;

  Map<String, double> get categoryTotals {
    final map = <String, double>{};
    for (var e in _realExpenses) {
      map[e.category] = (map[e.category] ?? 0.0) + e.amount;
    }
    return map;
  }

  Member? _memberById(String id) {
    final found = _currentTrip.members.where((m) => m.id == id);
    return found.isEmpty ? null : found.first;
  }

  String _memberNameById(String id) => _memberById(id)?.name ?? 'Unknown';

  Map<String, double> calculatePaidByMember() {
    final paid = <String, double>{
      for (var m in _currentTrip.members) m.id: 0.0
    };
    for (var e in _realExpenses) {
      paid[e.paidById] = (paid[e.paidById] ?? 0.0) + e.amount;
    }
    return paid;
  }

  Map<String, double> calculateShareByMember() {
    final shares = <String, double>{
      for (var m in _currentTrip.members) m.id: 0.0
    };
    for (var e in _realExpenses) {
      e.splits.forEach((memberId, shareAmt) {
        shares[memberId] = (shares[memberId] ?? 0.0) + shareAmt;
      });
    }
    return shares;
  }

  Map<String, double> calculateBalances() {
    final balances = <String, double>{
      for (var m in _currentTrip.members) m.id: 0.0
    };

    for (var e in _currentTrip.expenses) {
      balances[e.paidById] = (balances[e.paidById] ?? 0.0) + e.amount;
      e.splits.forEach((memberId, shareAmount) {
        balances[memberId] = (balances[memberId] ?? 0.0) - shareAmount;
      });
    }
    return balances;
  }

  List<Transfer> calculateSettlements() {
    final balances = calculateBalances();
    final List<MapEntry<String, double>> creditors = [];
    final List<MapEntry<String, double>> debtors = [];

    balances.forEach((id, bal) {
      if (bal > 0.5) {
        creditors.add(MapEntry(id, bal));
      } else if (bal < -0.5) {
        debtors.add(MapEntry(id, bal.abs()));
      }
    });

    creditors.sort((a, b) => b.value.compareTo(a.value));
    debtors.sort((a, b) => b.value.compareTo(a.value));

    int cIdx = 0;
    int dIdx = 0;
    final List<Transfer> transfers = [];

    while (cIdx < creditors.length && dIdx < debtors.length) {
      final creditor = creditors[cIdx];
      final debtor = debtors[dIdx];
      final receiver = _memberById(creditor.key);

      final settleAmount =
          creditor.value < debtor.value ? creditor.value : debtor.value;

      transfers.add(
        Transfer(
          fromId: debtor.key,
          fromName: _memberNameById(debtor.key),
          toId: creditor.key,
          toName: receiver?.name ?? 'Unknown',
          toUpiId: receiver?.upiId,
          amount: settleAmount,
        ),
      );

      creditors[cIdx] = MapEntry(creditor.key, creditor.value - settleAmount);
      debtors[dIdx] = MapEntry(debtor.key, debtor.value - settleAmount);

      if (creditors[cIdx].value < 0.5) cIdx++;
      if (debtors[dIdx].value < 0.5) dIdx++;
    }

    return transfers;
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Food':
        return Icons.restaurant;
      case 'Stay':
        return Icons.home_work;
      case 'Travel':
        return Icons.local_taxi;
      case 'Fun':
        return Icons.surfing;
      case 'Settlement':
        return Icons.handshake;
      default:
        return Icons.receipt_long;
    }
  }

  Color _getCategoryColor(String category) {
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

  void _showExpenseReceiptSheet(Expense exp) {
    final payerName = _memberNameById(exp.paidById);
    final catColor = _getCategoryColor(exp.category);
    final existingPin = _extraStore.tagFor(exp.id);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: catColor.withValues(alpha: 0.15),
                    child: Icon(_getCategoryIcon(exp.category), color: catColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          exp.title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${exp.category} • Paid by $payerName',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '\u20B9${exp.amount.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              const Text(
                'Split Breakdown',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 10),
              ...exp.splits.entries.map((entry) {
                final memberName = _memberNameById(entry.key);
                final isPayer = entry.key == exp.paidById;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            child: Text(
                              memberName.isNotEmpty
                                  ? memberName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isPayer ? '$memberName (Paid)' : memberName,
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                      Text(
                        '\u20B9${entry.value.toStringAsFixed(0)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 16),
              if (!exp.isSettlement) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    showTagExpenseLocationSheet(
                      context,
                      expenseTitle: exp.title,
                      existingTag: existingPin,
                      onSave: (tag) async {
                        if (tag == null) {
                          await _extraStore.removeTag(exp.id);
                        } else {
                          await _extraStore.setTag(exp.id, tag);
                        }
                        if (mounted) setState(() {});
                      },
                    );
                  },
                  icon: Icon(
                    existingPin != null
                        ? Icons.edit_location_alt_outlined
                        : Icons.add_location_alt_outlined,
                  ),
                  label: Text(
                    existingPin != null
                        ? 'Map Pin: ${existingPin.spotName}'
                        : 'Pin on Spend Map',
                  ),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _currentTrip.expenses
                        .removeWhere((item) => item.id == exp.id);
                  });
                  _extraStore.removeTag(exp.id);
                  _saveToStorage();
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                label: const Text(
                  'Delete This Entry',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showUpiPaymentSheet(Transfer transfer) {
    showUpiQrSheet(
      context,
      fromName: transfer.fromName,
      toName: transfer.toName,
      amount: transfer.amount,
      tripName: _currentTrip.name,
      initialUpiId: transfer.toUpiId ?? '',
      onUpiChanged: (val) {
        final receiver = _memberById(transfer.toId);
        if (receiver != null) {
          setState(() {
            receiver.upiId = val.isEmpty ? null : val;
          });
          _saveToStorage();
        }
      },
      onMarkPaid: () => _recordSettlementPayment(transfer),
    );
  }

  void _editMemberUpiDialog(Member member) {
    final ctrl = TextEditingController(text: member.upiId ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("${member.name}'s UPI ID"),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. rahul@okaxis',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                final val = ctrl.text.trim();
                member.upiId = val.isEmpty ? null : val;
              });
              _saveToStorage();
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _recordSettlementPayment(Transfer transfer) {
    setState(() {
      _currentTrip.expenses.insert(
        0,
        Expense(
          id: 'settle_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Paid ${transfer.toName}',
          amount: transfer.amount,
          paidById: transfer.fromId,
          splits: {transfer.toId: transfer.amount},
          category: 'Settlement',
          date: DateTime.now(),
          isSettlement: true,
        ),
      );
    });
    _saveToStorage();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Marked \u20B9${transfer.amount.toStringAsFixed(0)} paid (${transfer.fromName} ➔ ${transfer.toName}) ✅',
        ),
      ),
    );
  }

  void _openTripSwitcherSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Your Trips & Groups',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openJoinTripSheet();
                        },
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Join'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showCreateTripDialog();
                        },
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Create'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...List.generate(_trips.length, (idx) {
                    final trip = _trips[idx];
                    final isSelected = idx == _activeTripIndex;
                    final tripTotal = trip.expenses
                        .where((e) => !e.isSettlement)
                        .fold(0.0, (s, e) => s + e.amount);

                    return Card(
                      color: isSelected
                          ? Theme.of(context)
                              .colorScheme
                              .primaryContainer
                              .withValues(alpha: 0.5)
                          : null,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey.shade300,
                          child: Icon(
                            Icons.luggage,
                            color: isSelected ? Colors.white : Colors.black87,
                          ),
                        ),
                        title: Text(
                          trip.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${trip.members.length} members • \u20B9${tripTotal.toStringAsFixed(0)} spent',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Rename',
                              icon: const Icon(Icons.edit, size: 18),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _editTripNameDialog(idx);
                              },
                            ),
                            if (_trips.length > 1)
                              IconButton(
                                tooltip: 'Delete Trip',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: Colors.red,
                                ),
                                onPressed: () {
                                  final removedId = _trips[idx].id;
                                  setState(() {
                                    _trips.removeAt(idx);
                                    _tripInvites.remove(removedId);
                                    if (_activeTripIndex >= _trips.length) {
                                      _activeTripIndex = _trips.length - 1;
                                    }
                                    _selectedFilter = 'All';
                                  });
                                  _tripInviteStore.removeForTrip(removedId);
                                  _saveToStorage();
                                  setModalState(() {});
                                },
                              ),
                          ],
                        ),
                        onTap: () {
                          setState(() {
                            _activeTripIndex = idx;
                            _selectedFilter = 'All';
                            _searchQuery = '';
                            _searchCtrl.clear();
                          });
                          _saveToStorage();
                          Navigator.pop(ctx);
                        },
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openAddMembersSheet() {
    if (_trips.isEmpty) return;
    final currentTrip = _currentTrip;
    showAddMembersSheet(
      context,
      tripName: currentTrip.name,
      profile: widget.profile,
      inviteService: widget.inviteService,
      initialSettings: _tripInvites[currentTrip.id],
      localMemberNames: currentTrip.members.map((m) => m.name).toList(),
      onClaimUsername: _openClaimUsername,
      onSettingsChanged: (updated) {
        setState(() {
          _tripInvites[currentTrip.id] = updated;
        });
        _tripInviteStore.saveForTrip(currentTrip.id, updated);
      },
      onAddLocalMember: (name) {
        final alreadyExists = currentTrip.members.any(
          (m) => m.name.toLowerCase() == name.toLowerCase(),
        );
        if (!alreadyExists) {
          setState(() {
            currentTrip.members.add(
              Member(
                id: 'm_${DateTime.now().microsecondsSinceEpoch}',
                name: name,
              ),
            );
          });
          _saveToStorage();
        }
      },
    );
  }

  void _openExistingTripByRemoteId(String remoteTripId) {
    final idx = _trips.indexWhere(
      (t) => _tripInvites[t.id]?.tripId == remoteTripId,
    );
    if (idx >= 0) {
      setState(() {
        _activeTripIndex = idx;
        _selectedFilter = 'All';
        _searchQuery = '';
        _searchCtrl.clear();
      });
      _saveToStorage();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Opened ${_trips[idx].name}.'),
        ),
      );
    }
  }

  void _openJoinTripSheet() {
    showJoinTripSheet(
      context,
      profile: widget.profile,
      inviteService: widget.inviteService,
      onClaimUsername: _openClaimUsername,
      onOpenExistingTrip: _openExistingTripByRemoteId,
      onJoinedTrip: (preview, inviteCode, membership) async {
        final existingIdx = _trips.indexWhere(
          (t) =>
              _tripInvites[t.id]?.tripId == preview.tripId ||
              _tripInvites[t.id]?.inviteCode == inviteCode,
        );
        if (existingIdx >= 0) {
          setState(() {
            _activeTripIndex = existingIdx;
            _selectedFilter = 'All';
            _searchQuery = '';
            _searchCtrl.clear();
          });
          _saveToStorage();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Opened ${_trips[existingIdx].name}.'),
            ),
          );
          return;
        }

        final remoteMembers = await widget.inviteService.getTripMembers(
          tripId: preview.tripId,
        );
        final localMembers = remoteMembers.isNotEmpty
            ? remoteMembers
                .map(
                  (slot) => Member(
                    id: slot.id,
                    name: slot.displayName,
                  ),
                )
                .toList()
            : <Member>[
                Member(id: membership.id, name: membership.displayName),
              ];

        final localTripId = 'trip_${DateTime.now().microsecondsSinceEpoch}';
        final settings = TripInviteSettings(
          tripId: preview.tripId,
          tripName: preview.tripName,
          inviteCode: inviteCode,
          invitesEnabled: preview.invitesEnabled,
        );
        await _tripInviteStore.saveForTrip(localTripId, settings);
        if (!mounted) return;
        setState(() {
          _trips.insert(
            0,
            Trip(
              id: localTripId,
              name: preview.tripName,
              members: localMembers,
              expenses: [],
            ),
          );
          _tripInvites[localTripId] = settings;
          _activeTripIndex = 0;
          _selectedFilter = 'All';
          _searchQuery = '';
          _searchCtrl.clear();
        });
        _saveToStorage();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Joined ${preview.tripName}!'),
          ),
        );
      },
    );
  }

  void _showCreateTripDialog() {
    final nameCtrl = TextEditingController();
    final membersCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create New Trip'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('create_trip_name_field'),
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Trip / Group Name',
                hintText: 'e.g. Manali Trip 🏔️',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: membersCtrl,
              decoration: const InputDecoration(
                labelText: 'Members (comma separated)',
                hintText: 'e.g. Friend 1, Friend 2, Friend 3',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('create_trip_submit_button'),
            onPressed: () async {
              final tripTitle = nameCtrl.text.trim();
              if (tripTitle.isEmpty) return;

              final rawNames = membersCtrl.text
                  .split(',')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList();

              final memberObjs = (rawNames.isEmpty ? ['Me'] : rawNames)
                  .asMap()
                  .entries
                  .map(
                    (entry) => Member(
                      id: 'm_${DateTime.now().millisecondsSinceEpoch}_${entry.key}',
                      name: entry.value,
                    ),
                  )
                  .toList();

              final localTripId = 'trip_${DateTime.now().millisecondsSinceEpoch}';
              setState(() {
                _trips.insert(
                  0,
                  Trip(
                    id: localTripId,
                    name: tripTitle,
                    members: memberObjs,
                    expenses: [],
                  ),
                );
                _activeTripIndex = 0;
                _selectedFilter = 'All';
                _searchQuery = '';
                _searchCtrl.clear();
              });
              _saveToStorage();
              Navigator.pop(ctx);

              if (widget.profile.isOfflineMode ||
                  widget.profile.username == null) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      'Trip created offline. Turn on internet and add a username to get an invite code.',
                    ),
                  ),
                );
                return;
              }

              try {
                final created =
                    await widget.inviteService.createOnlineTripWithCode(
                  tripName: tripTitle,
                  creator: widget.profile,
                );
                await _tripInviteStore.saveForTrip(
                  localTripId,
                  created.settings,
                );
                if (!mounted) return;
                setState(() {
                  _tripInvites[localTripId] = created.settings;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      'Trip created! Invite code: ${created.settings.inviteCode}',
                    ),
                  ),
                );
              } on InviteServiceException catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(e.message),
                  ),
                );
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _editTripNameDialog(int index) {
    final ctrl = TextEditingController(text: _trips[index].name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Trip'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                setState(() => _trips[index].name = ctrl.text.trim());
                _saveToStorage();
              }
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _addMember() {
    final name = _memberNameCtrl.text.trim();
    if (name.isEmpty) return;
    final upi = _memberUpiCtrl.text.trim();
    setState(() {
      _currentTrip.members.add(
        Member(
          id: 'm_${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          upiId: upi.isEmpty ? null : upi,
        ),
      );
      _memberNameCtrl.clear();
      _memberUpiCtrl.clear();
    });
    _saveToStorage();
  }

  void _deleteMember(Member member) {
    if (_currentTrip.members.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('At least 1 member is required in a trip.'),
        ),
      );
      return;
    }

    final linkedExpenses = _currentTrip.expenses
        .where(
          (e) => e.paidById == member.id || e.splits.containsKey(member.id),
        )
        .toList();

    void performDelete() {
      setState(() {
        // 1. Remove expenses paid by this member
        _currentTrip.expenses.removeWhere((e) => e.paidById == member.id);

        // 2. Remove member from remaining splits and rebalance shares
        for (int i = _currentTrip.expenses.length - 1; i >= 0; i--) {
          final exp = _currentTrip.expenses[i];
          if (exp.splits.containsKey(member.id)) {
            exp.splits.remove(member.id);
            if (exp.splits.isEmpty) {
              _currentTrip.expenses.removeAt(i);
            } else {
              final remainingSum =
                  exp.splits.values.fold(0.0, (sum, v) => sum + v);
              exp.splits.updateAll(
                (key, val) => remainingSum > 0
                    ? (val / remainingSum) * exp.amount
                    : exp.amount / exp.splits.length,
              );
            }
          }
        }

        // 3. Remove member from trip
        _currentTrip.members.removeWhere((m) => m.id == member.id);
      });
      _saveToStorage();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${member.name} removed from trip.')),
      );
    }

    if (linkedExpenses.isEmpty) {
      performDelete();
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${member.name}?'),
        content: Text(
          '${member.name} is part of ${linkedExpenses.length} expense(s). '
          'Removing them will delete bills they paid and re-split shared bills among remaining members.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              performDelete();
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _copyWhatsAppSummary(List<Transfer> settlements) {
    final buffer = StringBuffer();
    buffer.writeln('*${_currentTrip.name} — Expense Summary*');
    buffer.writeln('Total Spend: \u20B9${totalSpend.toStringAsFixed(0)}');
    buffer.writeln(
      'Per Person Avg: \u20B9${perPersonAvg.toStringAsFixed(0)} (${_currentTrip.members.length} members)\n',
    );

    if (settlements.isEmpty) {
      buffer.writeln('✅ Everyone is settled up!');
    } else {
      buffer.writeln('*Smart Settle Plan:*');
      for (var t in settlements) {
        buffer.writeln(
          '• ${t.fromName} ➔ ${t.toName} : \u20B9${t.amount.toStringAsFixed(0)}',
        );
        if (t.toUpiId != null && t.toUpiId!.isNotEmpty) {
          buffer.writeln('   UPI: ${t.toUpiId}');
        }
      }
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Summary with UPI IDs copied for WhatsApp 📋'),
      ),
    );
  }

  void _showAddExpenseSheet() {
    final members = _currentTrip.members;
    if (members.isEmpty) return;

    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String selectedCategory = 'Food';
    String paidById = members.first.id;
    bool isCustomSplit = false;

    final selectedEqualIds = members.map((m) => m.id).toList();
    final customCtrls = <String, TextEditingController>{
      for (var m in members) m.id: TextEditingController(),
    };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final totalAmt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
            final perHead = selectedEqualIds.isEmpty
                ? 0.0
                : totalAmt / selectedEqualIds.length;

            double customEnteredSum = 0.0;
            for (var m in members) {
              customEnteredSum +=
                  double.tryParse(customCtrls[m.id]!.text.trim()) ?? 0.0;
            }
            final remainingCustom = totalAmt - customEnteredSum;
            final isCustomValid = totalAmt > 0 && remainingCustom.abs() < 0.5;

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
                left: 20,
                right: 20,
                top: 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Add New Expense',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Expense Title',
                        hintText: 'e.g. Dinner at Beach Shack',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.edit_note),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setModalState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Total Amount (\u20B9)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.currency_rupee),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Category',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: ['Food', 'Stay', 'Travel', 'Fun', 'Other']
                          .map(
                            (cat) => ChoiceChip(
                              label: Text(cat),
                              selected: selectedCategory == cat,
                              onSelected: (_) =>
                                  setModalState(() => selectedCategory = cat),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Paid By',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: members
                          .map(
                            (m) => ChoiceChip(
                              label: Text(m.name),
                              selected: paidById == m.id,
                              onSelected: (_) =>
                                  setModalState(() => paidById = m.id),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Split Mode',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: false, label: Text('Equal')),
                            ButtonSegment(
                              value: true,
                              label: Text('Custom \u20B9'),
                            ),
                          ],
                          selected: {isCustomSplit},
                          onSelectionChanged: (val) {
                            setModalState(() {
                              isCustomSplit = val.first;
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (!isCustomSplit) ...[
                      if (totalAmt > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '\u20B9${perHead.toStringAsFixed(0)} / person (${selectedEqualIds.length} selected)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        children: members.map((m) {
                          final isSelected = selectedEqualIds.contains(m.id);
                          return FilterChip(
                            label: Text(m.name),
                            selected: isSelected,
                            onSelected: (selected) {
                              setModalState(() {
                                if (selected) {
                                  selectedEqualIds.add(m.id);
                                } else if (selectedEqualIds.length > 1) {
                                  selectedEqualIds.remove(m.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isCustomValid
                              ? Colors.green.withValues(alpha: 0.12)
                              : Colors.orange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          isCustomValid
                              ? '✅ Exact match: \u20B9${totalAmt.toStringAsFixed(0)}'
                              : 'Remaining to assign: \u20B9${remainingCustom.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: isCustomValid
                                ? Colors.green.shade700
                                : Colors.orange.shade800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...members.map((m) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: customCtrls[m.id],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => setModalState(() {}),
                                  decoration: const InputDecoration(
                                    prefixText: '\u20B9',
                                    hintText: '0',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.all(16),
                      ),
                      onPressed: () {
                        final title = titleCtrl.text.trim();
                        final amount = double.tryParse(amountCtrl.text.trim());
                        if (title.isEmpty || amount == null || amount <= 0) {
                          return;
                        }

                        final Map<String, double> finalSplits = {};
                        if (!isCustomSplit) {
                          final share = amount / selectedEqualIds.length;
                          for (var id in selectedEqualIds) {
                            finalSplits[id] = share;
                          }
                        } else {
                          if (!isCustomValid) return;
                          for (var m in members) {
                            final val = double.tryParse(
                                    customCtrls[m.id]!.text.trim()) ??
                                0.0;
                            if (val > 0) {
                              finalSplits[m.id] = val;
                            }
                          }
                          if (finalSplits.isEmpty) return;
                        }

                        setState(() {
                          _currentTrip.expenses.insert(
                            0,
                            Expense(
                              id: DateTime.now()
                                  .millisecondsSinceEpoch
                                  .toString(),
                              title: title,
                              amount: amount,
                              paidById: paidById,
                              splits: finalSplits,
                              category: selectedCategory,
                              date: DateTime.now(),
                            ),
                          );
                        });
                        _saveToStorage();
                        Navigator.pop(context);
                      },
                      icon: const Icon(Icons.check),
                      label: const Text(
                        'Save Expense',
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  bool get _shouldShowBackupBanner =>
      !widget.profile.isOfflineMode &&
      widget.profile.username != null &&
      !widget.profile.isLinked &&
      !widget.backupBannerDismissed;

  void _showGoogleBackupDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Back up your trips with Google'),
        content: const Text(
          'Google sign-in will connect in the upcoming online update so your trips stay safely backed up across devices. Your data stays on this phone for now.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.onDismissBackupBanner();
            },
            child: const Text('Dismiss'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Okay'),
          ),
        ],
      ),
    );
  }

  void _openClaimUsername() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeCtx) => OnboardingScreen(
          inviteService: widget.inviteService,
          initialProfile: widget.profile,
          allowCancel: true,
          onComplete: (updated) {
            widget.onProfileUpdated(updated);
            Navigator.of(routeCtx).pop();
          },
        ),
      ),
    );
  }

  void _showProfileSheet() {
    final p = widget.profile;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.displayName),
        content: Text(
          p.isOfflineMode || p.username == null
              ? 'You are using TripTab in offline mode. Claim a username anytime to get ready for shared trips.'
              : 'Signed in as @${p.username}\nBackup: Not linked yet',
        ),
        actions: [
          if (p.isOfflineMode || p.username == null)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _openClaimUsername();
              },
              child: const Text('Claim username'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileChip() {
    final p = widget.profile;
    final label =
        p.isOfflineMode || p.username == null ? 'Offline' : '@${p.username}';
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: ActionChip(
        key: const ValueKey('profile_status_chip'),
        visualDensity: VisualDensity.compact,
        avatar: Icon(
          p.isOfflineMode || p.username == null
              ? Icons.cloud_off_rounded
              : Icons.alternate_email_rounded,
          size: 14,
        ),
        label: Text(
          label,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
        onPressed: _showProfileSheet,
      ),
    );
  }

  Widget _buildInvitesButton() {
    if (!_isOnlineUser) return const SizedBox.shrink();
    return IconButton(
      key: const ValueKey('invites_inbox_button'),
      tooltip: 'Pending Invites',
      onPressed: _openInvitesInboxSheet,
      icon: Badge(
        isLabelVisible: _pendingInviteCount > 0,
        label: Text('$_pendingInviteCount'),
        child: const Icon(Icons.mail_outline_rounded),
      ),
    );
  }

  Future<void> _acceptPendingInvite(PendingTripInvite invite) async {
    final membership = await widget.inviteService.respondToTripInvite(
      tripId: invite.tripId,
      accept: true,
    );

    final existingIdx = _trips.indexWhere(
      (t) => _tripInvites[t.id]?.tripId == invite.tripId,
    );
    if (existingIdx >= 0) {
      if (!mounted) return;
      setState(() {
        _activeTripIndex = existingIdx;
        _selectedFilter = 'All';
        _searchQuery = '';
        _searchCtrl.clear();
      });
      _saveToStorage();
      return;
    }

    TripInviteSettings? settings;
    try {
      settings = await widget.inviteService.getTripInviteSettings(
        tripId: invite.tripId,
      );
    } catch (_) {
      settings = null;
    }

    List<TripMemberSlot> remoteMembers = const [];
    try {
      remoteMembers = await widget.inviteService.getTripMembers(
        tripId: invite.tripId,
      );
    } catch (_) {
      remoteMembers = const [];
    }

    final localMembers = remoteMembers.isNotEmpty
        ? remoteMembers
            .map((s) => Member(id: s.id, name: s.displayName))
            .toList()
        : <Member>[Member(id: membership.id, name: membership.displayName)];

    final localTripId = 'trip_${DateTime.now().microsecondsSinceEpoch}';
    if (settings != null) {
      await _tripInviteStore.saveForTrip(localTripId, settings);
    }

    if (!mounted) return;
    setState(() {
      _trips.insert(
        0,
        Trip(
          id: localTripId,
          name: invite.tripName,
          members: localMembers,
          expenses: [],
        ),
      );
      if (settings != null) {
        _tripInvites[localTripId] = settings;
      }
      _activeTripIndex = 0;
      _selectedFilter = 'All';
      _searchQuery = '';
      _searchCtrl.clear();
    });
    _saveToStorage();
  }

  Future<void> _openInvitesInboxSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        bool loading = true;
        String? errorMsg;
        List<PendingTripInvite> invites = [];
        String? busyTripId;

        Future<void> loadInvites(StateSetter setModalState) async {
          setModalState(() {
            loading = true;
            errorMsg = null;
          });
          try {
            final result = await widget.inviteService.getMyPendingInvites();
            if (!mounted) return;
            setState(() => _pendingInviteCount = result.length);
            setModalState(() {
              invites = result;
              loading = false;
            });
          } on InviteServiceException catch (e) {
            setModalState(() {
              errorMsg = e.message;
              loading = false;
            });
          } catch (_) {
            setModalState(() {
              errorMsg = 'Could not load invites right now. Please try again.';
              loading = false;
            });
          }
        }

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            if (loading && invites.isEmpty && errorMsg == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (loading && invites.isEmpty && errorMsg == null) {
                  loadInvites(setModalState);
                }
              });
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Pending Invites',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (errorMsg != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Column(
                        children: [
                          Text(
                            errorMsg!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.red.shade700),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () => loadInvites(setModalState),
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    )
                  else if (invites.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          Icon(
                            Icons.mark_email_read_outlined,
                            size: 40,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'No pending invites right now',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: invites.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final invite = invites[i];
                          final isBusy = busyTripId == invite.tripId;
                          return Card(
                            margin: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    invite.tripName,
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Invited by ${invite.creatorDisplayName} '
                                    '(@${invite.creatorUsername}) • '
                                    '${invite.memberCount} member${invite.memberCount == 1 ? '' : 's'}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          key: ValueKey('accept_invite_${invite.tripId}'),
                                          onPressed: isBusy
                                              ? null
                                              : () async {
                                                  final messenger =
                                                      ScaffoldMessenger.of(context);
                                                  setModalState(
                                                    () => busyTripId = invite.tripId,
                                                  );
                                                  try {
                                                    await _acceptPendingInvite(invite);
                                                    final remaining = invites
                                                        .where(
                                                          (x) =>
                                                              x.tripId != invite.tripId,
                                                        )
                                                        .toList();
                                                    if (mounted) {
                                                      setState(
                                                        () => _pendingInviteCount =
                                                            remaining.length,
                                                      );
                                                    }
                                                    setModalState(() {
                                                      invites = remaining;
                                                      busyTripId = null;
                                                    });
                                                    messenger.showSnackBar(
                                                      SnackBar(
                                                        behavior:
                                                            SnackBarBehavior.floating,
                                                        content: Text(
                                                          'Joined ${invite.tripName}!',
                                                        ),
                                                      ),
                                                    );
                                                  } on InviteServiceException catch (e) {
                                                    setModalState(
                                                      () => busyTripId = null,
                                                    );
                                                    messenger.showSnackBar(
                                                      SnackBar(
                                                        behavior:
                                                            SnackBarBehavior.floating,
                                                        content: Text(e.message),
                                                      ),
                                                    );
                                                  } catch (_) {
                                                    setModalState(
                                                      () => busyTripId = null,
                                                    );
                                                    messenger.showSnackBar(
                                                      const SnackBar(
                                                        behavior:
                                                            SnackBarBehavior.floating,
                                                        content: Text(
                                                          'Could not accept that invite. Please try again.',
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                },
                                          child: const Text('Accept'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton(
                                          key: ValueKey('decline_invite_${invite.tripId}'),
                                          onPressed: isBusy
                                              ? null
                                              : () async {
                                                  final messenger =
                                                      ScaffoldMessenger.of(context);
                                                  setModalState(
                                                    () => busyTripId = invite.tripId,
                                                  );
                                                  try {
                                                    await widget.inviteService
                                                        .respondToTripInvite(
                                                      tripId: invite.tripId,
                                                      accept: false,
                                                    );
                                                    final remaining = invites
                                                        .where(
                                                          (x) =>
                                                              x.tripId != invite.tripId,
                                                        )
                                                        .toList();
                                                    if (mounted) {
                                                      setState(
                                                        () => _pendingInviteCount =
                                                            remaining.length,
                                                      );
                                                    }
                                                    setModalState(() {
                                                      invites = remaining;
                                                      busyTripId = null;
                                                    });
                                                    messenger.showSnackBar(
                                                      SnackBar(
                                                        behavior:
                                                            SnackBarBehavior.floating,
                                                        content: Text(
                                                          'Declined invite to ${invite.tripName}.',
                                                        ),
                                                      ),
                                                    );
                                                  } on InviteServiceException catch (e) {
                                                    setModalState(
                                                      () => busyTripId = null,
                                                    );
                                                    messenger.showSnackBar(
                                                      SnackBar(
                                                        behavior:
                                                            SnackBarBehavior.floating,
                                                        content: Text(e.message),
                                                      ),
                                                    );
                                                  } catch (_) {
                                                    setModalState(
                                                      () => busyTripId = null,
                                                    );
                                                    messenger.showSnackBar(
                                                      const SnackBar(
                                                        behavior:
                                                            SnackBarBehavior.floating,
                                                        content: Text(
                                                          'Could not decline that invite. Please try again.',
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                },
                                          child: const Text('Decline'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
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
      },
    );
  }

  Widget _buildBackupBanner() {
    return Container(
      key: const ValueKey('google_backup_banner'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E1B4B)
            : const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF4338CA).withValues(alpha: 0.25),
        ),
      ),
      child: InkWell(
        onTap: _showGoogleBackupDialog,
        borderRadius: BorderRadius.circular(10),
        child: Row(
          children: [
            const Icon(
              Icons.cloud_upload_outlined,
              size: 20,
              color: Color(0xFF4338CA),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Back up your trips with Google',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              key: const ValueKey('dismiss_backup_banner_button'),
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: widget.onDismissBackupBanner,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_trips.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'TripTab',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            _buildInvitesButton(),
            _buildProfileChip(),
            IconButton(
              tooltip: 'Toggle Theme',
              icon: Icon(
                widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
              ),
              onPressed: widget.onToggleTheme,
            ),
          ],
        ),
        body: Column(
          children: [
            if (_shouldShowBackupBanner) _buildBackupBanner(),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.12),
                        child: Icon(
                          Icons.luggage_rounded,
                          size: 38,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Welcome to TripTab',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Create your first trip, hostel group, or flatmate ledger. Everything stays offline on your phone.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        key: const ValueKey('welcome_create_trip_button'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                        ),
                        onPressed: _showCreateTripDialog,
                        icon: const Icon(Icons.add),
                        label: const Text(
                          'Create Trip',
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const ValueKey('welcome_join_trip_button'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                        onPressed: _openJoinTripSheet,
                        icon: const Icon(Icons.group_add_outlined),
                        label: const Text(
                          'Join Trip',
                          style: TextStyle(fontSize: 15),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton.icon(
                        key: const ValueKey('welcome_auto_bills_button'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: const Text('Auto-Bills'),
                                ),
                                body: AutoBillsTab(
                                  store: _extraStore,
                                  onStoreChanged: () {
                                    if (mounted) setState(() {});
                                  },
                                ),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.event_repeat_rounded),
                        label: Text(
                          'Auto-Bills (${_extraStore.activeAutoBillCount})',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final members = _currentTrip.members;
    final expenses = _currentTrip.expenses;
    final balances = calculateBalances();
    final paidMap = calculatePaidByMember();
    final shareMap = calculateShareByMember();
    final settlements = calculateSettlements();
    final catMap = categoryTotals;
    final categories = ['All', 'Food', 'Stay', 'Travel', 'Fun', 'Other'];

    final filteredExpenses = expenses.where((e) {
      final matchesCat =
          _selectedFilter == 'All' || e.category == _selectedFilter;
      final payer = _memberNameById(e.paidById).toLowerCase();
      final q = _searchQuery.toLowerCase();
      final matchesSearch =
          q.isEmpty || e.title.toLowerCase().contains(q) || payer.contains(q);
      return matchesCat && matchesSearch;
    }).toList();

    String topSpenderName = '—';
    double topSpenderAmount = 0.0;
    paidMap.forEach((id, amt) {
      if (amt > topSpenderAmount) {
        topSpenderAmount = amt;
        topSpenderName = _memberNameById(id);
      }
    });

    Expense? biggestExpense;
    for (var e in _realExpenses) {
      if (biggestExpense == null || e.amount > biggestExpense.amount) {
        biggestExpense = e;
      }
    }

    final sortedCats = catMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: InkWell(
          onTap: _openTripSwitcherSheet,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _currentTrip.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded),
              ],
            ),
          ),
        ),
        actions: [
          _buildProfileChip(),
          IconButton(
            tooltip: 'TripTab Wrapped',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: () {
              showTripTabWrapped(
                context,
                tripName: _currentTrip.name,
                members: members.map((m) => m.name).toList(),
                expenses: _realExpenses
                    .map(
                      (e) => WrappedExpenseItem(
                        title: e.title,
                        amount: e.amount,
                        category: e.category,
                        paidBy: _memberNameById(e.paidById),
                      ),
                    )
                    .toList(),
                optimizedTransfers: settlements.length,
              );
            },
          ),
          IconButton(
            tooltip: 'Toggle Theme',
            icon: Icon(
              widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
            ),
            onPressed: widget.onToggleTheme,
          ),
          _buildInvitesButton(),
          IconButton(
            tooltip: 'Switch / Create Trip',
            icon: const Icon(Icons.luggage_outlined),
            onPressed: _openTripSwitcherSheet,
          ),
          IconButton(
            tooltip: 'Copy WhatsApp Summary',
            icon: const Icon(Icons.share),
            onPressed: () => _copyWhatsAppSummary(settlements),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_shouldShowBackupBanner) _buildBackupBanner(),
          // HERO SUMMARY CARD
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4338CA), Color(0xFF312E81)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4338CA).withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'LIVE TRIP BALANCE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '\u20B9${perPersonAvg.toStringAsFixed(0)} / person',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '\u20B9${totalSpend.toStringAsFixed(0)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (_tripInvites[_currentTrip.id] != null)
                      InkWell(
                        onTap: _openAddMembersSheet,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          key: const ValueKey('trip_invite_code_chip'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.vpn_key_outlined,
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Code: ${_tripInvites[_currentTrip.id]!.inviteCode}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    InkWell(
                      onTap: _openAddMembersSheet,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        key: const ValueKey('hero_add_members_chip'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.person_add_alt_1_outlined,
                              size: 13,
                              color: Colors.white,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Add members',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (totalSpend > 0 && sortedCats.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 7,
                      child: Row(
                        children: sortedCats.map((entry) {
                          final flexVal = ((entry.value / totalSpend) * 100)
                              .round()
                              .clamp(1, 100);
                          return Expanded(
                            flex: flexVal,
                            child: Container(
                              color: _getCategoryColor(entry.key),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: members.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final m = members[index];
                      final bal = balances[m.id] ?? 0.0;
                      final isPos = bal > 0.5;
                      final isNeg = bal < -0.5;

                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              m.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              isPos
                                  ? '+\u20B9${bal.toStringAsFixed(0)}'
                                  : isNeg
                                      ? '-\u20B9${bal.abs().toStringAsFixed(0)}'
                                      : 'Settled',
                              style: TextStyle(
                                color: isPos
                                    ? const Color(0xFF6EE7B7)
                                    : isNeg
                                        ? const Color(0xFFFCA5A5)
                                        : Colors.white70,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // 6-TAB BAR
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Expenses (${expenses.length})'),
              Tab(text: 'Members (${members.length})'),
              const Tab(text: 'Analytics 📊'),
              Tab(text: 'Settle Up (${settlements.length})'),
              const Tab(text: 'Map'),
              Tab(
                text: 'Auto-Bills (${_extraStore.activeAutoBillCount})',
              ),
            ],
          ),

          // TAB VIEWS
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // TAB 1: SMART QUICK-ADD + SEARCH + EXPENSES LIST
                CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: SmartQuickAddCard(
                        members: members.map((m) => m.name).toList(),
                        defaultPayer:
                            members.isNotEmpty ? members.first.name : null,
                        onAdd: (item) {
                          if (members.isEmpty) return;
                          final payer = members.firstWhere(
                            (m) =>
                                m.name.toLowerCase() ==
                                item.paidBy.toLowerCase(),
                            orElse: () => members.first,
                          );
                          final share = item.amount / members.length;
                          final splits = <String, double>{
                            for (final m in members) m.id: share,
                          };
                          setState(() {
                            _currentTrip.expenses.insert(
                              0,
                              Expense(
                                id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
                                title: item.title,
                                amount: item.amount,
                                paidById: payer.id,
                                splits: splits,
                                category: item.category,
                                date: DateTime.now(),
                              ),
                            );
                          });
                          _saveToStorage();
                        },
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (val) =>
                              setState(() => _searchQuery = val),
                          decoration: InputDecoration(
                            hintText: 'Search expense or payer...',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 48,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          scrollDirection: Axis.horizontal,
                          itemCount: categories.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(width: 8),
                          itemBuilder: (context, idx) {
                            final cat = categories[idx];
                            return ChoiceChip(
                              label: Text(cat),
                              selected: _selectedFilter == cat,
                              onSelected: (_) =>
                                  setState(() => _selectedFilter = cat),
                            );
                          },
                        ),
                      ),
                    ),
                    if (filteredExpenses.isEmpty)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            'No matching expenses found.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, idx) {
                              final exp = filteredExpenses[idx];
                              final payerName = _memberNameById(exp.paidById);
                              final catColor = _getCategoryColor(exp.category);
                              final splitText = exp.isSettlement
                                  ? 'Settlement payment'
                                  : exp.splits.length == members.length
                                      ? 'Split among all ${members.length}'
                                      : 'Split among ${exp.splits.length} members';

                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                elevation: 0.5,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: ListTile(
                                  onTap: () => _showExpenseReceiptSheet(exp),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        catColor.withValues(alpha: 0.15),
                                    child: Icon(
                                      _getCategoryIcon(exp.category),
                                      color: catColor,
                                    ),
                                  ),
                                  title: Text(
                                    exp.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    exp.isSettlement
                                        ? '✅ $splitText'
                                        : 'Paid by $payerName • $splitText',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: Text(
                                    '\u20B9${exp.amount.toStringAsFixed(0)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: exp.isSettlement
                                          ? Colors.green
                                          : null,
                                    ),
                                  ),
                                ),
                              );
                            },
                            childCount: filteredExpenses.length,
                          ),
                        ),
                      ),
                  ],
                ),

                // TAB 2: MEMBERS, UPI IDs & BALANCES
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _memberNameCtrl,
                              decoration: const InputDecoration(
                                hintText: 'Friend name...',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _memberUpiCtrl,
                              onSubmitted: (_) => _addMember(),
                              decoration: const InputDecoration(
                                hintText: 'UPI ID (optional)',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _addMember,
                            child: const Icon(Icons.person_add),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.builder(
                          itemCount: members.length,
                          itemBuilder: (context, idx) {
                            final m = members[idx];
                            final bal = balances[m.id] ?? 0.0;
                            final paid = paidMap[m.id] ?? 0.0;
                            final share = shareMap[m.id] ?? 0.0;
                            final isPos = bal > 0.5;
                            final isNeg = bal < -0.5;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: ListTile(
                                onTap: () => _editMemberUpiDialog(m),
                                leading: CircleAvatar(
                                  child: Text(
                                    m.name.isNotEmpty
                                        ? m.name[0].toUpperCase()
                                        : '?',
                                  ),
                                ),
                                title: Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  'Paid \u20B9${paid.toStringAsFixed(0)} • Share \u20B9${share.toStringAsFixed(0)}'
                                  '${m.upiId != null ? '\nUPI: ${m.upiId}' : '\nTap to add UPI ID'}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                isThreeLine: true,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isPos
                                            ? Colors.green
                                                .withValues(alpha: 0.14)
                                            : isNeg
                                                ? Colors.red
                                                    .withValues(alpha: 0.14)
                                                : Colors.grey
                                                    .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        isPos
                                            ? '+\u20B9${bal.toStringAsFixed(0)}'
                                            : isNeg
                                                ? '-\u20B9${bal.abs().toStringAsFixed(0)}'
                                                : 'Settled',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: isPos
                                              ? Colors.green.shade700
                                              : isNeg
                                                  ? Colors.red.shade700
                                                  : Colors.grey,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove Member',
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Colors.redAccent,
                                        size: 20,
                                      ),
                                      onPressed: () => _deleteMember(m),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                // TAB 3: ANALYTICS & DONUT CHART
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            children: [
                              const Text(
                                'Spending Breakdown',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: 170,
                                height: 170,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    CustomPaint(
                                      size: const Size(170, 170),
                                      painter: DonutChartPainter(
                                        values: sortedCats
                                            .map((e) => e.value)
                                            .toList(),
                                        colors: sortedCats
                                            .map(
                                              (e) => _getCategoryColor(e.key),
                                            )
                                            .toList(),
                                        emptyColor:
                                            Colors.grey.withValues(alpha: 0.2),
                                      ),
                                    ),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'TOTAL',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.grey,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          '\u20B9${totalSpend.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              if (sortedCats.isEmpty)
                                const Text(
                                  'Add expenses to see category insights!',
                                  style: TextStyle(color: Colors.grey),
                                )
                              else
                                ...sortedCats.map((entry) {
                                  final pct = totalSpend > 0
                                      ? (entry.value / totalSpend) * 100
                                      : 0.0;
                                  final color = _getCategoryColor(entry.key);

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(
                                                  _getCategoryIcon(entry.key),
                                                  size: 16,
                                                  color: color,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  entry.key,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Text(
                                              '\u20B9${entry.value.toStringAsFixed(0)} (${pct.toStringAsFixed(0)}%)',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: LinearProgressIndicator(
                                            value: pct / 100,
                                            minHeight: 7,
                                            color: color,
                                            backgroundColor:
                                                color.withValues(alpha: 0.15),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Card(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '🏆 TOP SPENDER',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amber,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      topSpenderName,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      'Paid \u20B9${topSpenderAmount.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Card(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '🧾 BIGGEST BILL',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.indigoAccent,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      biggestExpense != null
                                          ? '\u20B9${biggestExpense.amount.toStringAsFixed(0)}'
                                          : '—',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      biggestExpense?.title ?? 'No expenses',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // TAB 4: SETTLE UP + LIVE SCANNABLE UPI QR SHEET
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: settlements.isEmpty
                            ? const Center(
                                child: Text(
                                  '🎉 All debts are settled!',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: settlements.length,
                                itemBuilder: (context, idx) {
                                  final t = settlements[idx];
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        t.fromName,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 15,
                                                        ),
                                                      ),
                                                    ),
                                                    const Padding(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                      ),
                                                      child: Icon(
                                                        Icons
                                                            .arrow_forward_rounded,
                                                        size: 18,
                                                        color:
                                                            Color(0xFF4338CA),
                                                      ),
                                                    ),
                                                    Flexible(
                                                      child: Text(
                                                        t.toName,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 15,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  '\u20B9${t.amount.toStringAsFixed(0)}'
                                                  '${t.toUpiId != null ? ' • ${t.toUpiId}' : ''}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 15,
                                                    color: Color(0xFF059669),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          FilledButton.tonalIcon(
                                            onPressed: () =>
                                                _showUpiPaymentSheet(t),
                                            icon: const Icon(
                                              Icons.qr_code_2,
                                              size: 18,
                                            ),
                                            label: const Text('Pay / Settle'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          padding: const EdgeInsets.all(16),
                        ),
                        onPressed: () => _copyWhatsAppSummary(settlements),
                        icon: const Icon(Icons.copy),
                        label: const Text(
                          'Copy Summary for WhatsApp',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // TAB 5: TRIP SPEND MAP
                TripSpendMapTab(
                  tripId: _currentTrip.id,
                  tripName: _currentTrip.name,
                  expenses: _realExpenses
                      .map(
                        (e) => ExtraExpenseInfo(
                          id: e.id,
                          title: e.title,
                          amount: e.amount,
                          category: e.category,
                          paidByName: _memberNameById(e.paidById),
                          date: e.date,
                        ),
                      )
                      .toList(),
                  store: _extraStore,
                  onStoreChanged: () => setState(() {}),
                ),

                // TAB 6: INDEPENDENT AUTO-BILLS
                AutoBillsTab(
                  store: _extraStore,
                  onStoreChanged: () => setState(() {}),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddExpenseSheet,
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
      ),
    );
  }
}