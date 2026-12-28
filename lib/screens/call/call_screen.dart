import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';
import '../../models/call_status.dart';
import '../../services/audio_route.dart';
import '../../state/call_controller.dart';
import '../../widgets/status_pill.dart';
import 'call_controls.dart';

/// Screen 3: Active Voice Call.
///
/// Shows the real call: status, timer, mute, speaker and End call.
/// Simple confirm pop-up for the call screen.
///
/// A rounded card with an icon, a title, one short sentence and two buttons
/// that always sit side by side.
class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.icon,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.destructive,
  });

  final IconData icon;
  final String title;
  final String message;
  final String confirmLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final accent = destructive ? AppColors.danger : AppColors.primary;
    return Dialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accent, size: 26),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 15,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textDark,
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One choice in the audio output menu.
class _AudioOptionTile extends StatelessWidget {
  const _AudioOptionTile({required this.mode, required this.onTap});

  final AudioOutputMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.infoBackground,
          shape: BoxShape.circle,
        ),
        child: Icon(audioOutputIcon(mode), color: AppColors.primary, size: 22),
      ),
      title: Text(
        mode.menuLabel,
        style: const TextStyle(
          color: AppColors.textDark,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
    );
  }
}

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
    final shouldContinue = await _showConfirmDialog(
      icon: Icons.music_note,
      title: 'Share Music',
      message: 'Share the sound this phone plays with the other phone.',
      confirmLabel: 'Continue',
    );
    if (shouldContinue) {
      await _controller.startShareMusic();
    }
  }

  Future<void> _onAudioPressed() async {
    final controller = _controller;
    if (controller.isEnded) {
      return;
    }
    if (!controller.headsetAvailable) {
      // No headset: switch between the loudspeaker and the earpiece.
      controller.toggleSpeaker();
      return;
    }
    final active = controller.audioOutput;
    final options = AudioOutputMode.values
        .where((mode) => mode != active)
        .where(
          (mode) => mode != AudioOutputMode.headset || controller.headsetAvailable,
        )
        .toList();
    if (options.isEmpty) {
      return;
    }
    final chosen = await showModalBottomSheet<AudioOutputMode>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 4),
                  child: Text(
                    'Audio output',
                    style: TextStyle(
                      color: AppColors.textDark,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final mode in options)
                  _AudioOptionTile(
                    mode: mode,
                    onTap: () => Navigator.of(sheetContext).pop(mode),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null && mounted) {
      await _controller.selectAudioOutput(chosen);
    }
  }

  Future<void> _confirmEndCall() async {
    if (_controller.isEnded) {
      return;
    }
    final shouldEnd = await _showConfirmDialog(
      icon: Icons.call_end,
      title: 'End call?',
      message: 'This will stop the call and music sharing.',
      confirmLabel: 'End call',
      destructive: true,
    );
    if (shouldEnd) {
      _controller.endCall();
    }
  }

  Future<bool> _showConfirmDialog({
    required IconData icon,
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _ConfirmDialog(
        icon: icon,
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        destructive: destructive,
      ),
    );
    return result == true;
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
                        audioOutput: _controller.audioOutput,
                        headsetAvailable: _controller.headsetAvailable,
                        sharingMusic: _controller.sharingMusic,
                        peerSharingMusic: _controller.peerSharingMusic,
                        shareMusicBusy: _controller.shareMusicBusy,
                        onToggleMute: _controller.toggleMute,
                        onAudioPressed: () => unawaited(_onAudioPressed()),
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
