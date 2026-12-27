import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';
import '../../models/call_status.dart';
import '../../state/call_controller.dart';
import '../../widgets/status_pill.dart';
import 'call_controls.dart';

/// Screen 3: Active Voice Call.
///
/// Shows the real call: status, timer, mute, speaker and End call.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.controller});

  /// Runs the call. The call screen starts it and disposes it.
  final CallController controller;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late final CallController _controller;
  int _lastNoticeSeq = 0;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller;
    _lastNoticeSeq = _controller.noticeSeq;
    _controller.addListener(_onControllerChanged);
    _controller.start();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  /// Show a short message when the controller sets a new notice.
  void _onControllerChanged() {
    final seq = _controller.noticeSeq;
    if (seq == _lastNoticeSeq) {
      return;
    }
    _lastNoticeSeq = seq;
    final message = _controller.notice;
    if (message == null || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _onShareMusicPressed() async {
    if (_controller.shareMusicBusy) {
      return;
    }
    if (_controller.peerSharingMusic && !_controller.sharingMusic) {
      return;
    }
    if (_controller.sharingMusic) {
      await _controller.stopShareMusic();
      return;
    }
    if (!await _controller.canStartShareMusic()) {
      return;
    }
    if (!mounted) {
      return;
    }
    final bool? shouldContinue = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Share Music'),
        content: const Text(
          'VoiceLink will share the sound this phone plays from other apps '
          '(music, videos, games) with the other phone, together with your '
          'voice. Some apps block this. Use headphones to stop echo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (shouldContinue == true) {
      await _controller.startShareMusic();
    }
  }

  Future<void> _confirmEndCall() async {
    if (_controller.isEnded) {
      return;
    }
    final bool? shouldEnd = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('End call?'),
        content: const Text('The voice call will stop.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('End call'),
          ),
        ],
      ),
    );
    if (shouldEnd == true) {
      _controller.endCall();
    }
  }

  void _goHome() {
    // Close only this screen. The screen that opened the call (host waiting
    // or QR scanner) closes itself and returns to Home.
    Navigator.of(context).pop();
  }

  Color _statusColor(CallStatus status) => switch (status) {
    CallStatus.connecting || CallStatus.reconnecting => AppColors.warningOnDark,
    CallStatus.connected => AppColors.connectedOnDark,
    CallStatus.ended => AppColors.dangerOnDark,
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          return;
        }
        if (_controller.isEnded) {
          _goHome();
        } else {
          _confirmEndCall();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.callBackground,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final status = _controller.status;
              final ended = _controller.isEnded;

              return Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StatusPill(
                        label: status.label,
                        dotColor: _statusColor(status),
                        backgroundColor: AppColors.callSurface,
                        textColor: AppColors.callOnSurface,
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _controller.peerName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.callOnSurface,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _controller.formattedElapsed,
                              style: const TextStyle(
                                color: AppColors.callOnSurface,
                                fontSize: 52,
                                fontWeight: FontWeight.w300,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _controller.detailText,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.callMuted,
                                fontSize: 14,
                              ),
                            ),
                            if (_controller.sharingMusic) ...[
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.callSurface,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.music_note,
                                      color: AppColors.callOnSurface,
                                      size: 18,
                                    ),
                                    SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'Sharing music. Use headphones to stop '
                                        'echo.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AppColors.callOnSurface,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (_controller.peerSharingMusic) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.callSurface,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.music_note,
                                      color: AppColors.callOnSurface,
                                      size: 18,
                                    ),
                                    SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'The other phone is sharing music.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AppColors.callOnSurface,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (ended)
                      OutlinedButton.icon(
                        onPressed: _goHome,
                        icon: const Icon(Icons.home_outlined),
                        label: const Text('Back to Home'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.callOnSurface,
                          side: const BorderSide(
                            color: AppColors.callMuted,
                            width: 1.5,
                          ),
                        ),
                      )
                    else
                      CallControls(
                        muted: _controller.muted,
                        speakerOn: _controller.speakerOn,
                        sharingMusic: _controller.sharingMusic,
                        peerSharingMusic: _controller.peerSharingMusic,
                        shareMusicBusy: _controller.shareMusicBusy,
                        onToggleMute: _controller.toggleMute,
                        onToggleSpeaker: _controller.toggleSpeaker,
                        onToggleShareMusic: () =>
                            unawaited(_onShareMusicPressed()),
                        onEndCall: _confirmEndCall,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
