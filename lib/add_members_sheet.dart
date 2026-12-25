import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/invite_code.dart';
import 'core/online_models.dart';
import 'core/trip_invite_service.dart';

/// Opens the Add Members & Invite Settings modal sheet for a trip.
Future<void> showAddMembersSheet(
  BuildContext context, {
  required String tripName,
  required UserProfile profile,
  required TripInviteService inviteService,
  required TripInviteSettings? initialSettings,
  required List<String> localMemberNames,
  required VoidCallback onClaimUsername,
  required ValueChanged<TripInviteSettings> onSettingsChanged,
  required ValueChanged<String> onAddLocalMember,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _AddMembersSheet(
      tripName: tripName,
      profile: profile,
      inviteService: inviteService,
      initialSettings: initialSettings,
      localMemberNames: localMemberNames,
      onClaimUsername: onClaimUsername,
      onSettingsChanged: onSettingsChanged,
      onAddLocalMember: onAddLocalMember,
    ),
  );
}

class _AddMembersSheet extends StatefulWidget {
  final String tripName;
  final UserProfile profile;
  final TripInviteService inviteService;
  final TripInviteSettings? initialSettings;
  final List<String> localMemberNames;
  final VoidCallback onClaimUsername;
  final ValueChanged<TripInviteSettings> onSettingsChanged;
  final ValueChanged<String> onAddLocalMember;

  const _AddMembersSheet({
    required this.tripName,
    required this.profile,
    required this.inviteService,
    required this.initialSettings,
    required this.localMemberNames,
    required this.onClaimUsername,
    required this.onSettingsChanged,
    required this.onAddLocalMember,
  });

  @override
  State<_AddMembersSheet> createState() => _AddMembersSheetState();
}

class _AddMembersSheetState extends State<_AddMembersSheet> {
  static const Color _primary = Color(0xFF4338CA);
  static const Color _emerald = Color(0xFF10B981);

  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _guestCtrl = TextEditingController();

  Timer? _searchDebounce;
  TripInviteSettings? _settings;
  List<TripMemberSlot> _members = [];
  List<PublicProfileSummary> _searchResults = [];
  bool _isSearching = false;
  bool _isUpdatingSettings = false;
  String? _searchError;
  late List<String> _localNames;

  bool get _isOfflineProfile =>
      widget.profile.isOfflineMode || widget.profile.username == null;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _localNames = List<String>.from(widget.localMemberNames);
    if (_settings != null) {
      _loadRemoteMembers();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _guestCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRemoteMembers() async {
    final tripId = _settings?.tripId;
    if (tripId == null) return;
    final loaded = await widget.inviteService.getTripMembers(tripId: tripId);
    final latestSettings =
        await widget.inviteService.getTripInviteSettings(tripId: tripId);
    if (!mounted) return;
    setState(() {
      _members = loaded;
      if (latestSettings != null) _settings = latestSettings;
    });
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(message),
      ),
    );
  }

  void _copyCode() {
    final code = _settings?.inviteCode;
    if (code == null) return;
    Clipboard.setData(ClipboardData(text: code));
    _showSnack('Invite code $code copied.');
  }

  void _shareWhatsAppMessage() {
    final settings = _settings;
    if (settings == null) return;
    final message = buildWhatsAppInviteMessage(
      tripName: settings.tripName,
      code: settings.inviteCode,
    );
    Clipboard.setData(ClipboardData(text: message));
    _showSnack('Invite message copied — paste it in WhatsApp.');
  }

  Future<void> _toggleInvitesPaused(bool paused) async {
    final settings = _settings;
    if (settings == null || _isUpdatingSettings) return;
    setState(() => _isUpdatingSettings = true);
    try {
      final updated = await widget.inviteService.setInvitesEnabled(
        tripId: settings.tripId,
        actorUserId: widget.profile.id,
        enabled: !paused,
      );
      if (!mounted) return;
      setState(() {
        _settings = updated;
        _isUpdatingSettings = false;
      });
      widget.onSettingsChanged(updated);
    } on InviteServiceException catch (e) {
      if (!mounted) return;
      setState(() => _isUpdatingSettings = false);
      _showSnack(e.message);
    }
  }

  Future<void> _confirmResetCode() async {
    final settings = _settings;
    if (settings == null || _isUpdatingSettings) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset invite code?'),
        content: const Text(
          'The old code will stop working immediately. Anyone who still needs to join will need the new code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm_reset_code_button'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset code'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isUpdatingSettings = true);
    try {
      final updated = await widget.inviteService.resetInviteCode(
        tripId: settings.tripId,
        actorUserId: widget.profile.id,
      );
      if (!mounted) return;
      setState(() {
        _settings = updated;
        _isUpdatingSettings = false;
      });
      widget.onSettingsChanged(updated);
      _showSnack('New invite code: ${updated.inviteCode}');
    } on InviteServiceException catch (e) {
      if (!mounted) return;
      setState(() => _isUpdatingSettings = false);
      _showSnack(e.message);
    }
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    final query = raw.trim();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
        _searchError = null;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchError = null;
    });

    _searchDebounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final results = await widget.inviteService.searchByUsername(query);
        if (!mounted) return;
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      } on InviteServiceException catch (e) {
        if (!mounted) return;
        setState(() {
          _searchResults = [];
          _isSearching = false;
          _searchError = e.message;
        });
      }
    });
  }

  Future<void> _inviteUser(PublicProfileSummary user) async {
    final settings = _settings;
    if (settings == null) return;
    try {
      final slot = await widget.inviteService.inviteMemberByUsername(
        tripId: settings.tripId,
        actorUserId: widget.profile.id,
        username: user.username,
      );
      if (!mounted) return;
      setState(() {
        _members = [..._members, slot];
      });
      _showSnack('Invited @${user.username}');
    } on InviteServiceException catch (e) {
      _showSnack(e.message);
    }
  }

  Future<void> _addGuestName() async {
    final name = _guestCtrl.text.trim();
    if (name.isEmpty) return;

    final settings = _settings;
    if (settings != null && !_isOfflineProfile) {
      try {
        final slot = await widget.inviteService.addGuestMember(
          tripId: settings.tripId,
          actorUserId: widget.profile.id,
          displayName: name,
        );
        if (!mounted) return;
        setState(() {
          _members = [..._members, slot];
        });
      } on InviteServiceException catch (e) {
        _showSnack(e.message);
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _localNames = [..._localNames, name];
      _guestCtrl.clear();
    });
    widget.onAddLocalMember(name);
    _showSnack('Added $name to ${widget.tripName}.');
  }

  bool _isAlreadyMember(String userId) {
    return _members.any((m) => m.userId == userId);
  }

  String _badgeLabel(TripMemberSlot slot) {
    if (slot.role == MemberRole.owner) return 'Owner';
    switch (slot.status) {
      case MemberStatus.accepted:
        return 'Joined';
      case MemberStatus.pending:
        return 'Pending';
      case MemberStatus.declined:
        return 'Declined';
      case MemberStatus.local:
        return 'Local';
    }
  }

  Color _badgeColor(TripMemberSlot slot) {
    if (slot.role == MemberRole.owner) return _primary;
    switch (slot.status) {
      case MemberStatus.accepted:
        return const Color(0xFF047857);
      case MemberStatus.pending:
        return Colors.orange.shade800;
      case MemberStatus.declined:
        return Colors.red.shade700;
      case MemberStatus.local:
        return Colors.blueGrey.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + bottomInset),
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
                const Icon(Icons.group_add_rounded, color: _primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Add Members',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        widget.tripName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_isOfflineProfile || _settings == null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Connect to the internet and pick a username to get an invite code.',
                      style: TextStyle(fontSize: 13.5, height: 1.35),
                    ),
                    if (_isOfflineProfile) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onClaimUsername();
                        },
                        child: const Text('Pick username'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              // Invite Code Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'INVITE CODE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        if (!_settings!.invitesEnabled)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.orange.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Paused',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.orange.shade900,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Align(
                        key: ValueKey(_settings!.inviteCode),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _settings!.inviteCode,
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 4,
                            color: _primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const ValueKey('add_members_copy_code_button'),
                            onPressed: _copyCode,
                            style: FilledButton.styleFrom(
                              backgroundColor: _primary,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Copy code'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const ValueKey('add_members_share_button'),
                            onPressed: _shareWhatsAppMessage,
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.share_outlined, size: 16),
                            label: const Text('Share message'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        key: const ValueKey('pause_invites_switch'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'Pause invites',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          _settings!.invitesEnabled
                              ? 'Friends with the code can join.'
                              : 'New joins are blocked right now.',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: !_settings!.invitesEnabled,
                        onChanged:
                            _isUpdatingSettings ? null : _toggleInvitesPaused,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('reset_invite_code_button'),
                        onPressed:
                            _isUpdatingSettings ? null : _confirmResetCode,
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Reset code'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Search & invite by @username
              const Text(
                'Add by @username',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('invite_username_search_field'),
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: 'Search @username...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                alignment: Alignment.topCenter,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isSearching)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    else if (_searchError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _searchError!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.red.shade700,
                          ),
                        ),
                      )
                    else if (_searchResults.isNotEmpty)
                      ..._searchResults.map((user) {
                        final already = _isAlreadyMember(user.id);
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          leading: CircleAvatar(
                            radius: 17,
                            child: Text(
                              user.displayName.isNotEmpty
                                  ? user.displayName[0].toUpperCase()
                                  : '?',
                            ),
                          ),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  user.displayName,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (!user.isLinked) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'Guest',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text('@${user.username}'),
                          trailing: already
                              ? const Text(
                                  'In trip',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _emerald,
                                  ),
                                )
                              : FilledButton.tonal(
                                  key: ValueKey('invite_user_${user.username}'),
                                  onPressed: () => _inviteUser(user),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text('Invite'),
                                ),
                        );
                      })
                    else if (_searchCtrl.text.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'No matching usernames found.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Add name only (guest slot)
            const Text(
              'Add name only',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('add_guest_name_field'),
                    controller: _guestCtrl,
                    textCapitalization: TextCapitalization.words,
                    onSubmitted: (_) => _addGuestName(),
                    decoration: InputDecoration(
                      hintText: 'Friend without TripTab yet',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('add_guest_name_button'),
                  onPressed: _addGuestName,
                  style: FilledButton.styleFrom(
                    backgroundColor: _primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Current members list
            const Text(
              'Members',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            if (_members.isNotEmpty)
              ..._members.map((slot) {
                final color = _badgeColor(slot);
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: color.withValues(alpha: 0.14),
                    child: Text(
                      slot.displayName.isNotEmpty
                          ? slot.displayName[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                  title: Text(
                    slot.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: slot.username != null
                      ? Text('@${slot.username}')
                      : const Text('No TripTab account yet'),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _badgeLabel(slot),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                );
              })
            else
              ..._localNames.map((name) {
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?'),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blueGrey.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Local',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.blueGrey.shade700,
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
