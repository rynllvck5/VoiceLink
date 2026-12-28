import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';
import '../../services/audio_route.dart';

/// Icon for an audio output mode.
IconData audioOutputIcon(AudioOutputMode mode) => switch (mode) {
  AudioOutputMode.loudspeaker => Icons.volume_up,
  AudioOutputMode.phone => Icons.phone,
  AudioOutputMode.headset => Icons.headset,
};

/// Round call buttons: Mute/Unmute, audio output, Share Music, End call.
class CallControls extends StatelessWidget {
  const CallControls({
    super.key,
    required this.muted,
    required this.audioOutput,
    required this.headsetAvailable,
    required this.sharingMusic,
    required this.peerSharingMusic,
    required this.shareMusicBusy,
    required this.onToggleMute,
    required this.onAudioPressed,
    required this.onToggleShareMusic,
    required this.onEndCall,
  });

  final bool muted;
  final AudioOutputMode audioOutput;
  final bool headsetAvailable;
  final bool sharingMusic;
  final bool peerSharingMusic;
  final bool shareMusicBusy;
  final VoidCallback onToggleMute;

  /// Toggle loudspeaker/phone, or open the output menu when a headset is on.
  final VoidCallback onAudioPressed;
  final VoidCallback onToggleShareMusic;
  final VoidCallback onEndCall;

  @override
  Widget build(BuildContext context) {
    final sharedByPeer = peerSharingMusic && !sharingMusic;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _RoundCallButton(
              icon: muted ? Icons.mic_off : Icons.mic,
              label: muted ? 'Unmute' : 'Mute',
              semanticLabel: muted ? 'Unmute microphone' : 'Mute microphone',
              active: !muted,
              onTap: onToggleMute,
            ),
          ),
          Expanded(
            child: _RoundCallButton(
              icon: audioOutputIcon(audioOutput),
              label: audioOutput.shortLabel,
              semanticLabel: 'Audio output: ${audioOutput.menuLabel}',
              active: true,
              showMenuHint: headsetAvailable,
              onTap: onAudioPressed,
            ),
          ),
          Expanded(
            child: _RoundCallButton(
              icon: sharingMusic
                  ? Icons.stop_circle_outlined
                  : Icons.music_note,
              label: sharingMusic
                  ? 'Stop sharing'
                  : (sharedByPeer ? 'Other shares' : 'Share Music'),
              semanticLabel: sharingMusic
                  ? 'Stop sharing music'
                  : (sharedByPeer
                        ? 'The other phone is sharing music'
                        : 'Share music in the call'),
              active: sharingMusic,
              busy: shareMusicBusy,
              onTap: shareMusicBusy || sharedByPeer ? null : onToggleShareMusic,
            ),
          ),
          Expanded(
            child: _RoundCallButton(
              icon: Icons.call_end,
              label: 'End call',
              semanticLabel: 'End call',
              size: 72,
              active: false,
              background: AppColors.danger,
              foreground: Colors.white,
              onTap: onEndCall,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundCallButton extends StatelessWidget {
  const _RoundCallButton({
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.active,
    required this.onTap,
    this.size = 64,
    this.busy = false,
    this.showMenuHint = false,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final String semanticLabel;
  final bool active;
  final VoidCallback? onTap;
  final double size;
  final bool busy;

  /// Shows a small down arrow when a menu opens on tap.
  final bool showMenuHint;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    // Active controls are white; inactive ones are soft translucent white.
    final Color effectiveBackground =
        background ?? (active ? Colors.white : AppColors.callSurface);
    final Color effectiveForeground =
        foreground ??
        (active ? AppColors.callBackground : AppColors.callOnSurface);

    final disabled = onTap == null && !busy;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: disabled ? 0.4 : 1,
          child: Semantics(
            button: true,
            label: semanticLabel,
            excludeSemantics: true,
            child: Material(
              color: effectiveBackground,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: busy
                      ? Padding(
                          padding: EdgeInsets.all(size * 0.3),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: effectiveForeground,
                          ),
                        )
                      : Stack(
                          alignment: Alignment.center,
                          children: [
                            Icon(
                              icon,
                              color: effectiveForeground,
                              size: size * 0.42,
                            ),
                            if (showMenuHint)
                              Positioned(
                                right: size * 0.12,
                                bottom: size * 0.12,
                                child: Icon(
                                  Icons.arrow_drop_down,
                                  color: effectiveForeground,
                                  size: size * 0.28,
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(
              color: AppColors.callOnSurface,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
