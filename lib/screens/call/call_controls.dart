import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';

/// Round call buttons: Mute/Unmute, Speaker, Share Music, End call.
class CallControls extends StatelessWidget {
  const CallControls({
    super.key,
    required this.muted,
    required this.speakerOn,
    required this.sharingMusic,
    required this.peerSharingMusic,
    required this.shareMusicBusy,
    required this.onToggleMute,
    required this.onToggleSpeaker,
    required this.onToggleShareMusic,
    required this.onEndCall,
  });

  final bool muted;
  final bool speakerOn;
  final bool sharingMusic;
  final bool peerSharingMusic;
  final bool shareMusicBusy;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleSpeaker;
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
              icon: speakerOn ? Icons.volume_up : Icons.volume_off,
              label: 'Speaker',
              semanticLabel: speakerOn ? 'Speaker on' : 'Speaker off',
              active: speakerOn,
              onTap: onToggleSpeaker,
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
                      : Icon(
                          icon,
                          color: effectiveForeground,
                          size: size * 0.42,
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
