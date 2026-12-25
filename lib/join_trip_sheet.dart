import 'package:flutter/material.dart';

import 'core/invite_code.dart';
import 'core/online_models.dart';
import 'core/trip_invite_service.dart';

/// Opens a lightweight bottom sheet for joining a trip with a 6-character code.
Future<void> showJoinTripSheet(
  BuildContext context, {
  required UserProfile profile,
  required TripInviteService inviteService,
  required VoidCallback onClaimUsername,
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
    ),
  );
}

class _JoinTripSheet extends StatefulWidget {
  final UserProfile profile;
  final TripInviteService inviteService;
  final VoidCallback onClaimUsername;

  const _JoinTripSheet({
    required this.profile,
    required this.inviteService,
    required this.onClaimUsername,
  });

  @override
  State<_JoinTripSheet> createState() => _JoinTripSheetState();
}

class _JoinTripSheetState extends State<_JoinTripSheet> {
  final TextEditingController _codeCtrl = TextEditingController();
  bool _isChecking = false;
  String? _errorText;
  TripPreview? _preview;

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
      });
      return;
    }

    setState(() {
      _isChecking = true;
      _errorText = null;
      _preview = null;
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
              ),
            ),
            const SizedBox(height: 12),
            if (_preview != null) ...[
              Container(
                key: const ValueKey('join_preview_summary'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _preview!.tripName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_preview!.memberCount} member${_preview!.memberCount == 1 ? '' : 's'}'
                      ' • Created by @${_preview!.creatorUsername}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    if (!_preview!.invitesEnabled) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Invites are currently paused for this trip.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 6),
                      Text(
                        'Full join confirmation arrives in the next step.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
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
