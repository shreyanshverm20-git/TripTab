import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

// ============================================================================
// 1. SMART QUICK-ADD (Offline Natural-Text Parser + Live Preview Card)
// ============================================================================

class QuickAddExpense {
  final String title;
  final double amount;
  final String category;
  final String paidBy;
  final bool payerMatched;

  const QuickAddExpense({
    required this.title,
    required this.amount,
    required this.category,
    required this.paidBy,
    required this.payerMatched,
  });
}

class QuickAddParser {
  static QuickAddExpense? parse(
    String input, {
    required List<String> members,
    String? defaultPayer,
  }) {
    var working = input.trim();
    if (working.isEmpty) return null;

    // Remove commas inside numbers (supports Indian format like 1,23,456)
    for (var i = 0; i < 2; i++) {
      working = working.replaceAllMapped(
        RegExp(r'(\d),(\d)'),
        (m) => '${m[1]}${m[2]}',
      );
    }

    // Strip currency prefixes attached to numbers (₹600, Rs. 600, INR 600)
    working = working.replaceAllMapped(
      RegExp(r'(?:\u20B9|\brs\.?\s*|\binr\s*)(\d)', caseSensitive: false),
      (m) => m[1]!,
    );

    // Extract first standalone amount token
    final amountMatch =
        RegExp(r'(?:^|\s)(\d+(?:\.\d{1,2})?)(?=\s|$)').firstMatch(working);
    if (amountMatch == null) return null;
    final amount = double.tryParse(amountMatch.group(1)!);
    if (amount == null || amount <= 0) return null;
    working = working.replaceRange(amountMatch.start, amountMatch.end, ' ');

    // Match member names (longest first to avoid partial collisions)
    final sortedMembers = members
        .where((m) => m.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));

    String? matchedPayer;
    for (final m in sortedMembers) {
      final byRegex = RegExp(
        '(?:^|\\s)(?:paid\\s+)?by\\s+${RegExp.escape(m.trim())}(?=\\s|\$)',
        caseSensitive: false,
      );
      final match = byRegex.firstMatch(working);
      if (match != null) {
        matchedPayer = m;
        working = working.replaceRange(match.start, match.end, ' ');
        break;
      }
    }

    if (matchedPayer == null) {
      for (final m in sortedMembers) {
        final plainRegex = RegExp(
          '(?:^|\\s)${RegExp.escape(m.trim())}(?=\\s|\$)',
          caseSensitive: false,
        );
        final match = plainRegex.firstMatch(working);
        if (match != null) {
          matchedPayer = m;
          working = working.replaceRange(match.start, match.end, ' ');
          break;
        }
      }
    }

    // Clean leftover connector words at start/end
    working = working.replaceAll(RegExp(r'\s+'), ' ').trim();
    working = working.replaceAll(
      RegExp(
        r'^(?:paid\s+by|by|paid|for|at|on|in|[-:|,]+)\s+',
        caseSensitive: false,
      ),
      '',
    );
    working = working.replaceAll(
      RegExp(
        r'\s+(?:paid\s+by|by|paid|for|at|on|in|[-:|,]+)$',
        caseSensitive: false,
      ),
      '',
    );
    working = working.trim();
    if (RegExp(
      r'^(?:by|paid|for|at|on|in|[-:|,]+)$',
      caseSensitive: false,
    ).hasMatch(working)) {
      working = '';
    }

    final category = _detectCategory(working);
    final title = working.isEmpty ? category : _titleCase(working);
    final fallbackPayer = defaultPayer ??
        (members.isNotEmpty ? members.first : 'Me');

    return QuickAddExpense(
      title: title,
      amount: amount,
      category: category,
      paidBy: matchedPayer ?? fallbackPayer,
      payerMatched: matchedPayer != null,
    );
  }

  static String _detectCategory(String text) {
    final lower = text.toLowerCase();
    bool hasAny(List<String> words) {
      return words.any(
        (w) => RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(lower),
      );
    }

    if (hasAny(const [
      'dinner', 'lunch', 'breakfast', 'brunch', 'food', 'chai', 'tea',
      'coffee', 'cafe', 'snack', 'snacks', 'pizza', 'burger', 'momos',
      'maggi', 'meal', 'restaurant', 'dominos', 'zomato', 'swiggy',
      'biryani', 'paratha', 'drink', 'drinks', 'water', 'juice', 'dessert',
      'cake', 'sweets', 'bar', 'beer', 'thali', 'dosa', 'samosa', 'nashta',
      'nasta', 'pani puri', 'ice cream', 'icecream', 'dhaba',
    ])) {
      return 'Food';
    }
    if (hasAny(const [
      'hotel', 'hostel', 'stay', 'room', 'resort', 'villa', 'airbnb',
      'oyo', 'lodge', 'homestay', 'booking', 'camp', 'tent', 'night',
    ])) {
      return 'Stay';
    }
    if (hasAny(const [
      'cab', 'uber', 'ola', 'rapido', 'auto', 'rickshaw', 'bus', 'train',
      'flight', 'metro', 'petrol', 'diesel', 'fuel', 'gas', 'toll',
      'parking', 'taxi', 'bike', 'scooty', 'car', 'ride', 'fare',
      'travel', 'irctc', 'indigo',
    ])) {
      return 'Travel';
    }
    if (hasAny(const [
      'movie', 'cinema', 'pvr', 'inox', 'club', 'party', 'game', 'games',
      'boating', 'safari', 'entry', 'museum', 'fort', 'taj', 'show',
      'concert', 'shopping', 'souvenir', 'gift', 'fun', 'beach', 'pool',
      'trek', 'adventure', 'ticket', 'tickets',
    ])) {
      return 'Fun';
    }
    return 'Other';
  }

  static String _titleCase(String text) {
    return text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + (w.length > 1 ? w.substring(1) : ''))
        .join(' ');
  }
}

class SmartQuickAddCard extends StatefulWidget {
  final List<String> members;
  final String? defaultPayer;
  final ValueChanged<QuickAddExpense> onAdd;
  final Color accentColor;

  const SmartQuickAddCard({
    super.key,
    required this.members,
    required this.onAdd,
    this.defaultPayer,
    this.accentColor = const Color(0xFF4338CA),
  });

  @override
  State<SmartQuickAddCard> createState() => _SmartQuickAddCardState();
}

class _SmartQuickAddCardState extends State<SmartQuickAddCard> {
  final TextEditingController _controller = TextEditingController();
  QuickAddExpense? _parsed;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {
      _parsed = QuickAddParser.parse(
        value,
        members: widget.members,
        defaultPayer: widget.defaultPayer,
      );
    });
  }

  void _applySample(String base) {
    final sample =
        widget.members.isNotEmpty ? '$base by ${widget.members.first}' : base;
    _controller.text = sample;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: sample.length),
    );
    _onChanged(sample);
  }

  void _submit() {
    final item = _parsed;
    if (item == null) return;
    widget.onAdd(item);
    _controller.clear();
    setState(() => _parsed = null);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Quick-added ${item.title} (\u20B9${item.amount.toStringAsFixed(0)})',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1E1B3A) : Colors.white;
    final borderColor = widget.accentColor.withValues(alpha: isDark ? 0.45 : 0.22);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: widget.accentColor.withValues(alpha: isDark ? 0.18 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: widget.accentColor, size: 18),
              const SizedBox(width: 6),
              const Text(
                'Smart Quick-Add',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: widget.accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'OFFLINE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: widget.accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  onChanged: _onChanged,
                  onSubmitted: (_) => _submit(),
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    hintText: widget.members.isNotEmpty
                        ? 'Try: dinner 1200 by ${widget.members.first}'
                        : 'Try: dinner 1200',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.grey.shade100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _parsed == null ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: widget.accentColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_parsed != null)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _previewChip(Icons.label_outline, _parsed!.title, widget.accentColor),
                _previewChip(
                  Icons.currency_rupee_rounded,
                  _parsed!.amount.toStringAsFixed(
                    _parsed!.amount % 1 == 0 ? 0 : 2,
                  ),
                  Colors.green.shade700,
                ),
                _previewChip(Icons.category_outlined, _parsed!.category, Colors.orange.shade800),
                _previewChip(
                  _parsed!.payerMatched
                      ? Icons.person_rounded
                      : Icons.person_outline,
                  _parsed!.paidBy,
                  _parsed!.payerMatched ? Colors.blue.shade700 : Colors.grey.shade700,
                ),
              ],
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _sampleChip('chai 180'),
                _sampleChip('cab 640'),
                _sampleChip('taj ticket 500'),
              ],
            ),
        ],
      ),
    );
  }

  Widget _previewChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sampleChip(String label) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      onPressed: () => _applySample(label),
    );
  }
}

// ============================================================================
// 2. TRIPTAB WRAPPED (3-Slide Story Card + Algorithm Savings Flex)
// ============================================================================

class WrappedExpenseItem {
  final String title;
  final double amount;
  final String category;
  final String paidBy;

  const WrappedExpenseItem({
    required this.title,
    required this.amount,
    required this.category,
    required this.paidBy,
  });
}

Future<void> showTripTabWrapped(
  BuildContext context, {
  required String tripName,
  required List<String> members,
  required List<WrappedExpenseItem> expenses,
  required int optimizedTransfers,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => TripTabWrappedSheet(
      tripName: tripName,
      members: members,
      expenses: expenses,
      optimizedTransfers: optimizedTransfers,
    ),
  );
}

class _SquadPersona {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;

  const _SquadPersona(this.title, this.subtitle, this.icon, this.accent);
}

class TripTabWrappedSheet extends StatefulWidget {
  final String tripName;
  final List<String> members;
  final List<WrappedExpenseItem> expenses;
  final int optimizedTransfers;

  const TripTabWrappedSheet({
    super.key,
    required this.tripName,
    required this.members,
    required this.expenses,
    required this.optimizedTransfers,
  });

  @override
  State<TripTabWrappedSheet> createState() => _TripTabWrappedSheetState();
}

class _TripTabWrappedSheetState extends State<TripTabWrappedSheet> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  _SquadPersona _personaFor(String topCategory) {
    switch (topCategory.toLowerCase()) {
      case 'food':
        return const _SquadPersona(
          'Certified Foodie Squad',
          'Most of the trip budget went straight into vibes and bites.',
          Icons.restaurant_rounded,
          Color(0xFFFB923C),
        );
      case 'travel':
        return const _SquadPersona(
          'Roadtrip Nomads',
          'Wheels kept spinning and memories kept stacking up.',
          Icons.directions_car_rounded,
          Color(0xFF38BDF8),
        );
      case 'stay':
        return const _SquadPersona(
          'Boutique Chillers',
          'Prioritized great stays and slow mornings together.',
          Icons.hotel_rounded,
          Color(0xFFA78BFA),
        );
      case 'fun':
        return const _SquadPersona(
          'Main Character Energy',
          'Zero boring hours. Maximum stories per rupee.',
          Icons.celebration_rounded,
          Color(0xFFF472B6),
        );
      default:
        return const _SquadPersona(
          'Balanced Explorers',
          'Clean splits across food, rides, and spontaneous plans.',
          Icons.explore_rounded,
          Color(0xFF34D399),
        );
    }
  }

  void _goToPage(int index) {
    _pageController.animateToPage(
      index.clamp(0, 2),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalSpend = widget.expenses.fold<double>(
      0.0,
      (sum, e) => sum + e.amount,
    );
    final memberCount = widget.members.isEmpty ? 1 : widget.members.length;
    final perPerson = totalSpend / memberCount;

    final paidMap = <String, double>{};
    final catMap = <String, double>{};
    WrappedExpenseItem? biggest;

    for (final e in widget.expenses) {
      paidMap.update(e.paidBy, (v) => v + e.amount, ifAbsent: () => e.amount);
      catMap.update(e.category, (v) => v + e.amount, ifAbsent: () => e.amount);
      if (biggest == null || e.amount > biggest.amount) {
        biggest = e;
      }
    }

    final sortedPaid = paidMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedCats = catMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final topCategory = sortedCats.isNotEmpty ? sortedCats.first.key : 'Other';
    final persona = _personaFor(topCategory);
    final mvpName = sortedPaid.isNotEmpty ? sortedPaid.first.key : '-';
    final mvpAmount = sortedPaid.isNotEmpty ? sortedPaid.first.value : 0.0;
    final mvpPct = totalSpend > 0 ? (mvpAmount / totalSpend * 100).round() : 0;

    final n = widget.members.length;
    final pairwiseBefore = n < 2 ? 0 : (n * (n - 1)) ~/ 2;
    final after = widget.optimizedTransfers;
    final savedCount = (pairwiseBefore - after).clamp(0, pairwiseBefore);
    final savedPct =
        pairwiseBefore > 0 ? (savedCount / pairwiseBefore * 100).round() : 0;

    final summaryText = [
      'TripTab Wrapped: ${widget.tripName}',
      'Total Spend: \u20B9${totalSpend.toStringAsFixed(0)} (\u20B9${perPerson.toStringAsFixed(0)}/person)',
      'Squad Persona: ${persona.title}',
      'Squad MVP: $mvpName (\u20B9${mvpAmount.toStringAsFixed(0)})',
      if (biggest != null)
        'Biggest Bill: ${biggest.title} (\u20B9${biggest.amount.toStringAsFixed(0)})',
      if (widget.expenses.isNotEmpty && pairwiseBefore > 0)
        'Smart Split: $pairwiseBefore pairwise transfers reduced to $after ($savedPct% saved)',
    ].join('\n');

    final height = MediaQuery.of(context).size.height * 0.80;

    return Container(
      height: height,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF312E81),
            Color(0xFF5B21B6),
          ],
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 6),
            child: Column(
              children: [
                Row(
                  children: List.generate(3, (i) {
                    return Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: i <= _pageIndex
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'TRIPTAB WRAPPED',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (i) => setState(() => _pageIndex = i),
              children: [
                _buildHeroSlide(totalSpend, perPerson, persona),
                _buildHallOfFameSlide(
                  mvpName,
                  mvpAmount,
                  mvpPct,
                  biggest,
                  sortedCats,
                  totalSpend,
                ),
                _buildImpactSlide(
                  pairwiseBefore,
                  after,
                  savedPct,
                  summaryText,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Row(
              children: [
                if (_pageIndex > 0)
                  OutlinedButton(
                    onPressed: () => _goToPage(_pageIndex - 1),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Text('Back'),
                  )
                else
                  Text(
                    'Swipe for more',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 12,
                    ),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: () {
                    if (_pageIndex < 2) {
                      _goToPage(_pageIndex + 1);
                    } else {
                      Navigator.of(context).pop();
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF1E1B4B),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                  ),
                  child: Text(_pageIndex < 2 ? 'Next' : 'Done'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroSlide(
    double totalSpend,
    double perPerson,
    _SquadPersona persona,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: persona.accent.withValues(alpha: 0.2),
              border: Border.all(
                color: persona.accent.withValues(alpha: 0.7),
                width: 2,
              ),
            ),
            child: Icon(persona.icon, size: 44, color: persona.accent),
          ),
          const SizedBox(height: 18),
          Text(
            widget.tripName.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 12,
              letterSpacing: 1.8,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '\u20B9${totalSpend.toStringAsFixed(0)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 48,
              fontWeight: FontWeight.w900,
              letterSpacing: -1,
            ),
          ),
          Text(
            'Total spent  |  \u20B9${perPerson.toStringAsFixed(0)} per person',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 26),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Column(
              children: [
                Text(
                  'SQUAD PERSONA',
                  style: TextStyle(
                    color: persona.accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  persona.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  persona.subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              _darkStatPill('${widget.members.length} members'),
              _darkStatPill('${widget.expenses.length} bills'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHallOfFameSlide(
    String mvpName,
    double mvpAmount,
    int mvpPct,
    WrappedExpenseItem? biggest,
    List<MapEntry<String, double>> sortedCats,
    double totalSpend,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hall of Fame',
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Who carried the bills and where it went.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFFFBBF24),
                  child: Text(
                    mvpName.isNotEmpty ? mvpName[0].toUpperCase() : '?',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF1E1B4B),
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'SQUAD MVP (TOP SPENDER)',
                        style: TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        mvpName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '\u20B9${mvpAmount.toStringAsFixed(0)} paid ($mvpPct% of trip)',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'BIGGEST SPLURGE',
                  style: TextStyle(
                    color: Color(0xFFF472B6),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  biggest != null
                      ? '${biggest.title}  \u2022  \u20B9${biggest.amount.toStringAsFixed(0)}'
                      : 'No expenses yet',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (biggest != null)
                  Text(
                    'Paid by ${biggest.paidBy} (${biggest.category})',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 12.5,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Top Categories',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (sortedCats.isEmpty)
            Text(
              'Add expenses to unlock category breakdown.',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
            )
          else
            ...sortedCats.take(4).map((entry) {
              final ratio = totalSpend > 0 ? entry.value / totalSpend : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          entry.key,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '\u20B9${entry.value.toStringAsFixed(0)} (${(ratio * 100).round()}%)',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 7,
                        backgroundColor: Colors.white.withValues(alpha: 0.14),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFF38BDF8),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildImpactSlide(
    int before,
    int after,
    int savedPct,
    String summaryText,
  ) {
    final hasSavings = widget.expenses.isNotEmpty && before > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'SMART SPLIT IMPACT',
            style: TextStyle(
              color: Color(0xFF34D399),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Min-Cash-Flow Engine',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 24),
          if (hasSavings) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _metricBox('$before', 'Pairwise\nmax'),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    color: Color(0xFF34D399),
                    size: 30,
                  ),
                ),
                _metricBox(
                  '$after',
                  'TripTab\npayments',
                  highlight: true,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF34D399).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFF34D399).withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                '$savedPct% fewer transfers needed',
                style: const TextStyle(
                  color: Color(0xFF6EE7B7),
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
            ),
          ] else
            Text(
              'Add a few expenses to see how many payments TripTab saves.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.78)),
            ),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: summaryText));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('Wrapped summary copied for WhatsApp!'),
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy Wrapped Summary'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricBox(String big, String label, {bool highlight = false}) {
    return Container(
      width: 112,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      decoration: BoxDecoration(
        color: highlight
            ? const Color(0xFF34D399).withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlight
              ? const Color(0xFF34D399)
              : Colors.white.withValues(alpha: 0.18),
          width: highlight ? 1.8 : 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            big,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 38,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _darkStatPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ============================================================================
// 3. LIVE SCANNABLE UPI QR CODE SHEET
// ============================================================================

Future<void> showUpiQrSheet(
  BuildContext context, {
  required String fromName,
  required String toName,
  required double amount,
  required String tripName,
  String initialUpiId = '',
  ValueChanged<String>? onUpiChanged,
  VoidCallback? onMarkPaid,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => UpiQrSheet(
      fromName: fromName,
      toName: toName,
      amount: amount,
      tripName: tripName,
      initialUpiId: initialUpiId,
      onUpiChanged: onUpiChanged,
      onMarkPaid: onMarkPaid,
    ),
  );
}

class UpiQrSheet extends StatefulWidget {
  final String fromName;
  final String toName;
  final double amount;
  final String tripName;
  final String initialUpiId;
  final ValueChanged<String>? onUpiChanged;
  final VoidCallback? onMarkPaid;

  const UpiQrSheet({
    super.key,
    required this.fromName,
    required this.toName,
    required this.amount,
    required this.tripName,
    this.initialUpiId = '',
    this.onUpiChanged,
    this.onMarkPaid,
  });

  static String buildUpiUri({
    required String upiId,
    required String payeeName,
    required double amount,
    required String note,
  }) {
    // Keep '@' unencoded in pa= for wider PhonePe / GPay / Paytm compatibility
    final cleanUpi = upiId.trim();
    final cleanName =
        payeeName.trim().isEmpty ? 'TripTab User' : payeeName.trim();
    final cleanNote =
        note.trim().isEmpty ? 'TripTab Settlement' : note.trim();
    final parts = <String>[
      'pa=$cleanUpi',
      'pn=${Uri.encodeComponent(cleanName)}',
      if (amount > 0) 'am=${amount.toStringAsFixed(2)}',
      'cu=INR',
      'tn=${Uri.encodeComponent(cleanNote)}',
    ];
    return 'upi://pay?${parts.join('&')}';
  }

  @override
  State<UpiQrSheet> createState() => _UpiQrSheetState();
}

class _UpiQrSheetState extends State<UpiQrSheet> {
  static final RegExp _upiRegex =
      RegExp(r'^[a-zA-Z0-9.\-_]{2,}@[a-zA-Z]{2,}$');

  late final TextEditingController _upiController;
  bool _demoOneRupee = false;

  @override
  void initState() {
    super.initState();
    _upiController = TextEditingController(text: widget.initialUpiId);
  }

  @override
  void dispose() {
    _upiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final upiId = _upiController.text.trim();
    final isValid = _upiRegex.hasMatch(upiId);
    final activeAmount = _demoOneRupee ? 1.0 : widget.amount;
    final upiUri = isValid
        ? UpiQrSheet.buildUpiUri(
            upiId: upiId,
            payeeName: widget.toName,
            amount: activeAmount,
            note: 'TripTab ${widget.tripName}',
          )
        : '';

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Row(
            children: [
              const Icon(Icons.qr_code_2_rounded, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.fromName} \u2192 ${widget.toName}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Scan with GPay, PhonePe, Paytm or BHIM',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF4338CA).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '\u20B9${activeAmount.toStringAsFixed(activeAmount % 1 == 0 ? 0 : 2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Color(0xFF4338CA),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _upiController,
            onChanged: (value) {
              setState(() {});
              widget.onUpiChanged?.call(value.trim());
            },
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Receiver UPI ID (${widget.toName})',
              hintText: 'e.g. name@oksbi or name@ybl',
              prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              suffixIcon: isValid
                  ? const Icon(Icons.check_circle_rounded, color: Colors.green)
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ChoiceChip(
                label: Text('Exact \u20B9${widget.amount.toStringAsFixed(0)}'),
                selected: !_demoOneRupee,
                onSelected: (_) => setState(() => _demoOneRupee = false),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Demo Test \u20B91'),
                selected: _demoOneRupee,
                onSelected: (_) => setState(() => _demoOneRupee = true),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey.shade300),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: isValid
                ? QrImageView(
                    data: upiUri,
                    version: QrVersions.auto,
                    size: 205,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    padding: const EdgeInsets.all(12),
                    errorStateBuilder: (_, __) => const SizedBox(
                      width: 205,
                      height: 205,
                      child: Center(
                        child: Text(
                          'Could not generate QR',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  )
                : SizedBox(
                    width: 205,
                    height: 185,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.qr_code_rounded,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Enter a valid UPI ID above\nto generate live scannable QR',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: !isValid
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: upiId));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text('UPI ID copied'),
                            ),
                          );
                        },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Copy ID'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: !isValid
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: upiUri));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text('UPI payment link copied'),
                            ),
                          );
                        },
                  icon: const Icon(Icons.link_rounded, size: 17),
                  label: const Text('Copy Link'),
                ),
              ),
            ],
          ),
          if (widget.onMarkPaid != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onMarkPaid!();
                },
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('Mark Settlement as Paid'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}