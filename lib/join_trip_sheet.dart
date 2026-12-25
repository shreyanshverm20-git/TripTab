import 'package:flutter/material.dart';

import 'core/invite_code.dart';
import 'core/online_models.dart';
import 'core/trip_invite_service.dart';

/// Opens the Join Trip bottom sheet with invite-code preview and guest-slot claiming.
Future<void> showJoinTripSheet(
  BuildContext context, {
  required UserProfile profile,
  required TripInviteService inviteService,
  required VoidCallback onClaimUsername,
  required void Function(
    TripPreview preview,
    String inviteCode,
    TripMemberSlot membership,
  ) onJoinedTrip,
  required ValueChanged<String> onOpenExistingTrip,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _JoinTripSheet(
      profile: profile,
      inviteService: inviteService,
      onClaimUsername: onClaimUsername,
      onJoinedTrip: onJoinedTrip,
      onOpenExistingTrip: onOpenExistingTrip,
    ),
  );
}

class _JoinTripSheet extends StatefulWidget {
  final UserProfile profile;
  final TripInviteService inviteService;
  final VoidCallback onClaimUsername;
  final void Function(
    TripPreview preview,
    String inviteCode,
    TripMemberSlot membership,
  ) onJoinedTrip;
  final ValueChanged<String> onOpenExistingTrip;

  const _JoinTripSheet({
    required this.profile,
    required this.inviteService,
    required this.onClaimUsername,
    required this.onJoinedTrip,
    required this.onOpenExistingTrip,
  });

  @override
  State<_JoinTripSheet> createState() => _JoinTripSheetState();
}

class _JoinTripSheetState extends State<_JoinTripSheet> {
  final TextEditingController _codeCtrl = TextEditingController();
  bool _isChecking = false;
  bool _isJoining = false;
  String? _errorText;
  TripPreview? _preview;
  String? _selectedGuestSlotId;

  bool get _isOfflineProfile =>
      widget.profile.isOfflineMode || widget.profile.username == null;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onCodeChanged(String value) {
    final normalized = normalizeInviteCode(value);
    if (normalized != value) {
      _codeCtrl.value = TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
    }
    if (_errorText != null || _preview != null) {
      setState(() {
        _errorText = null;
        _preview = null;
        _selectedGuestSlotId = null;
      });
    }
  }

  String _friendlyError(InviteServiceException e) {
    switch (e.code) {
      case InviteServiceErrorCode.invalidCode:
        return 'Enter a valid 6-character code (no 0, O, 1, or I).';
      case InviteServiceErrorCode.codeNotFound:
        return 'Invite code not found. Double-check the 6 characters and try again.';
      case InviteServiceErrorCode.invitesPaused:
        return 'Invites are currently paused for this trip.';
      case InviteServiceErrorCode.codeExpired:
        return 'This invite code has expired. Ask the trip owner for a new one.';
      case InviteServiceErrorCode.slotAlreadyClaimed:
        return 'That spot was already claimed by someone else. Pick another option or join as a new member.';
      case InviteServiceErrorCode.alreadyJoined:
        return "You're already in this trip.";
      case InviteServiceErrorCode.offline:
        return 'You appear to be offline. Connect to the internet and try again.';
      default:
        return e.message;
    }
  }

  Future<void> _lookupTrip() async {
    final normalized = normalizeInviteCode(_codeCtrl.text);
    if (!isValidInviteCode(normalized)) {
      setState(() {
        _errorText = 'Enter a valid 6-character code (no 0, O, 1, or I).';
        _preview = null;
        _selectedGuestSlotId = null;
      });
      return;
    }

    setState(() {
      _isChecking = true;
      _errorText = null;
      _preview = null;
      _selectedGuestSlotId = null;
    });

    try {
      final preview = await widget.inviteService.previewTripByCode(
        code: normalized,
        viewerUserId: widget.profile.id,
      );
      if (!mounted) return;
      setState(() {
        _isChecking = false;
        _preview = preview;
        _selectedGuestSlotId =
            preview.guestSlots.isNotEmpty ? preview.guestSlots.first.id : null;
      });
    } on InviteServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _isChecking = false;
        _errorText = _friendlyError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isChecking = false;
        _errorText = 'Could not look up that code right now. Please try again.';
      });
    }
  }

  Future<void> _confirmJoin() async {
    final preview = _preview;
    if (preview == null || _isJoining) return;

    final normalized = normalizeInviteCode(_codeCtrl.text);
    setState(() {
      _isJoining = true;
      _errorText = null;
    });

    try {
      final membership = await widget.inviteService.joinTripByCode(
        code: normalized,
        user: widget.profile,
        claimMemberSlotId: _selectedGuestSlotId,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onJoinedTrip(preview, normalized, membership);
    } on InviteServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _isJoining = false;
        _errorText = _friendlyError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isJoining = false;
        _errorText = 'Could not join right now. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 22 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Row(
            children: [
              const Icon(Icons.group_add_rounded, color: Color(0xFF4338CA)),
              const SizedBox(width: 8),
              const Text(
                'Join Trip',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isOfflineProfile) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.3),
                ),
              ),
              child: const Text(
                'Connect to the internet and pick a username to join with a code, or create an offline trip.',
                style: TextStyle(fontSize: 13.5, height: 1.4),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onClaimUsername();
                    },
                    child: const Text('Pick username'),
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              'Enter the 6-character code shared by your friend.',
              style: TextStyle(fontSize: 13.5, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('join_code_field'),
              controller: _codeCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              maxLength: 8,
              onChanged: _onCodeChanged,
              onSubmitted: (_) => _lookupTrip(),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
              decoration: InputDecoration(
                labelText: 'Invite Code',
                hintText: 'e.g. ABC234',
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                errorText: _errorText,
                errorMaxLines: 2,
              ),
            ),
            const SizedBox(height: 12),
            if (_preview != null) ...[
              Container(
                key: const ValueKey('join_preview_summary'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _preview!.tripName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_preview!.memberCount} member${_preview!.memberCount == 1 ? '' : 's'}'
                      ' • Created by ${_preview!.creatorDisplayName} (@${_preview!.creatorUsername})',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    if (_preview!.alreadyJoined) ...[
                      const SizedBox(height: 10),
                      const Text(
                        "You're already in this trip",
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF047857),
                        ),
                      ),
                    ] else if (!_preview!.invitesEnabled) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Invites are currently paused for this trip.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ] else if (_preview!.guestSlots.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Were you already added by name?',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Material(
                        type: MaterialType.transparency,
                        child: RadioGroup<String?>(
                          groupValue: _selectedGuestSlotId,
                          onChanged: (value) {
                            setState(() => _selectedGuestSlotId = value);
                          },
                          child: Column(
                            children: [
                              ..._preview!.guestSlots.map(
                                (slot) => RadioListTile<String?>(
                                  key: ValueKey('claim_slot_${slot.id}'),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  value: slot.id,
                                  title: Text("Claim ${slot.displayName}'s spot"),
                                ),
                              ),
                              const RadioListTile<String?>(
                                key: ValueKey('join_as_new_member_radio'),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: null,
                                title: Text('Join as new member'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_preview!.alreadyJoined)
                FilledButton(
                  key: const ValueKey('open_existing_trip_button'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onOpenExistingTrip(_preview!.tripId);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF4338CA),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Open trip',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                )
              else
                FilledButton(
                  key: const ValueKey('confirm_join_trip_button'),
                  onPressed: (!_preview!.invitesEnabled || _isJoining)
                      ? null
                      : _confirmJoin,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF4338CA),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isJoining
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Join Trip',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
            ] else
              FilledButton(
                key: const ValueKey('join_check_button'),
                onPressed: _isChecking ? null : _lookupTrip,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF4338CA),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isChecking
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Find Trip',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
          ],
        ],
      ),
    );
  }
}
