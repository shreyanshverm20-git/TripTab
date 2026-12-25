import 'dart:async';

import 'package:flutter/material.dart';

import 'core/online_models.dart';
import 'core/trip_invite_service.dart';
import 'core/username.dart';

enum _AvailabilityState {
  idle,
  invalid,
  checking,
  available,
  taken,
  error,
}

/// Lightweight local onboarding screen for setting a display name and `@username`,
/// with a plain escape hatch to continue offline.
class OnboardingScreen extends StatefulWidget {
  final TripInviteService inviteService;
  final ValueChanged<UserProfile> onComplete;
  final UserProfile? initialProfile;
  final bool allowCancel;

  const OnboardingScreen({
    super.key,
    required this.inviteService,
    required this.onComplete,
    this.initialProfile,
    this.allowCancel = false,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const Color _primary = Color(0xFF4338CA);
  static const Color _emerald = Color(0xFF10B981);

  late final TextEditingController _nameCtrl;
  late final TextEditingController _usernameCtrl;

  Timer? _debounceTimer;
  int _checkVersion = 0;
  String _normalizedUsername = '';
  String? _statusMessage;
  _AvailabilityState _availability = _AvailabilityState.idle;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.initialProfile?.displayName == 'Me'
          ? ''
          : (widget.initialProfile?.displayName ?? ''),
    );
    _usernameCtrl = TextEditingController(
      text: widget.initialProfile?.username ?? '',
    );
    if (_usernameCtrl.text.trim().isNotEmpty) {
      _onUsernameChanged(_usernameCtrl.text);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  void _onUsernameChanged(String raw) {
    _debounceTimer?.cancel();
    final version = ++_checkVersion;
    final trimmed = raw.trim();

    if (trimmed.isEmpty) {
      setState(() {
        _normalizedUsername = '';
        _availability = _AvailabilityState.idle;
        _statusMessage = null;
      });
      return;
    }

    final normalized = normalizeUsername(trimmed);
    final error = validateUsername(trimmed);

    if (error != null) {
      setState(() {
        _normalizedUsername = normalized;
        _availability = _AvailabilityState.invalid;
        _statusMessage = error;
      });
      return;
    }

    setState(() {
      _normalizedUsername = normalized;
      _availability = _AvailabilityState.checking;
      _statusMessage = 'Checking @$normalized...';
    });

    _debounceTimer = Timer(const Duration(milliseconds: 280), () async {
      try {
        final available = await widget.inviteService.isUsernameAvailable(
          normalized,
        );
        if (!mounted || version != _checkVersion) return;
        setState(() {
          _availability = available
              ? _AvailabilityState.available
              : _AvailabilityState.taken;
          _statusMessage = available
              ? '@$normalized is available'
              : '@$normalized is already taken';
        });
      } on InviteServiceException catch (e) {
        if (!mounted || version != _checkVersion) return;
        setState(() {
          _availability = e.code == InviteServiceErrorCode.invalidUsername
              ? _AvailabilityState.invalid
              : _AvailabilityState.error;
          _statusMessage = e.message;
        });
      } catch (_) {
        if (!mounted || version != _checkVersion) return;
        setState(() {
          _availability = _AvailabilityState.error;
          _statusMessage = 'Could not check right now. You can continue offline.';
        });
      }
    });
  }

  bool get _canContinue =>
      !_isSubmitting && _availability == _AvailabilityState.available;

  Future<void> _submitOnlineProfile() async {
    if (!_canContinue) return;
    setState(() => _isSubmitting = true);

    final rawName = _nameCtrl.text.trim();
    final displayName = rawName.isEmpty ? _normalizedUsername : rawName;

    try {
      final profile = await widget.inviteService.createAnonymousProfile(
        username: _normalizedUsername,
        displayName: displayName,
        upiId: widget.initialProfile?.upiId,
      );
      if (!mounted) return;
      widget.onComplete(profile);
    } on InviteServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _availability = e.code == InviteServiceErrorCode.usernameTaken
            ? _AvailabilityState.taken
            : _AvailabilityState.error;
        _statusMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _availability = _AvailabilityState.error;
        _statusMessage = 'Something went wrong. Please try again.';
      });
    }
  }

  void _continueOffline() {
    if (_isSubmitting) return;
    final rawName = _nameCtrl.text.trim();
    final displayName = rawName.isEmpty ? 'Me' : rawName;
    final profile = UserProfile(
      id: widget.initialProfile?.id ??
          'local_${DateTime.now().microsecondsSinceEpoch}',
      username: null,
      displayName: displayName,
      isLinked: false,
      isOfflineMode: true,
      upiId: widget.initialProfile?.upiId,
    );
    widget.onComplete(profile);
  }

  Widget _buildStatusLine() {
    switch (_availability) {
      case _AvailabilityState.idle:
        return Text(
          'Use 3–20 letters, numbers, or underscores.',
          key: const ValueKey('status_idle'),
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
        );
      case _AvailabilityState.checking:
        return Row(
          key: const ValueKey('status_checking'),
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _statusMessage ?? 'Checking...',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
              ),
            ),
          ],
        );
      case _AvailabilityState.available:
        return Row(
          key: const ValueKey('status_available'),
          children: [
            const Icon(Icons.check_circle_rounded, size: 16, color: _emerald),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _statusMessage ?? 'Available',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF047857),
                ),
              ),
            ),
          ],
        );
      case _AvailabilityState.invalid:
      case _AvailabilityState.taken:
        return Row(
          key: ValueKey('status_${_availability.name}'),
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 16,
              color: Colors.red.shade600,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _statusMessage ?? 'Username unavailable',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.red.shade700,
                ),
              ),
            ),
          ],
        );
      case _AvailabilityState.error:
        return Row(
          key: const ValueKey('status_error'),
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 16,
              color: Colors.orange.shade800,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _statusMessage ?? 'Could not check availability right now.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.orange.shade900,
                ),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : const Color(0xFFE2E8F0);

    return Scaffold(
      appBar: widget.allowCancel
          ? AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              title: const Text('Claim your username'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_primary, Color(0xFF312E81)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: _primary.withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.luggage_rounded,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    widget.allowCancel
                        ? 'Pick a TripTab username'
                        : 'Welcome to TripTab',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Pick a name and username so friends can split trips with you easily.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: isDark ? Colors.white70 : Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: borderColor),
                      boxShadow: isDark
                          ? const []
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const ValueKey('onboarding_name_field'),
                          controller: _nameCtrl,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: 'Your name',
                            hintText: 'e.g. Rahul',
                            prefixIcon: const Icon(Icons.person_outline_rounded),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          key: const ValueKey('onboarding_username_field'),
                          controller: _usernameCtrl,
                          onChanged: _onUsernameChanged,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submitOnlineProfile(),
                          decoration: InputDecoration(
                            labelText: 'Choose a username',
                            hintText: 'rahul_07',
                            prefixText: '@',
                            prefixStyle: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_normalizedUsername.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    'Preview: @$_normalizedUsername',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? const Color(0xFFA5B4FC)
                                          : _primary,
                                    ),
                                  ),
                                ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                child: _buildStatusLine(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'You can link Google later to back up your trips.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? Colors.white60
                                : Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: _canContinue ? 1.0 : 0.65,
                          child: FilledButton(
                            key: const ValueKey('onboarding_continue_button'),
                            onPressed:
                                _canContinue ? _submitOnlineProfile : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: _primary,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      key: ValueKey('btn_loading'),
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'Continue',
                                      key: ValueKey('btn_label'),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!widget.allowCancel) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      key: const ValueKey('onboarding_offline_button'),
                      onPressed: _isSubmitting ? null : _continueOffline,
                      child: const Text(
                        'Continue offline for now',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
