import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';

/// Round call buttons: Mute/Unmute, Speaker, End call.
class CallControls extends StatelessWidget {
  const CallControls({
    super.key,
    required this.muted,
    required this.speakerOn,
    required this.onToggleMute,
    required this.onToggleSpeaker,
    required this.onEndCall,
  });

  final bool muted;
  final bool speakerOn;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleSpeaker;
  final VoidCallback onEndCall;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _RoundCallButton(
            icon: muted ? Icons.mic_off : Icons.mic,
            label: muted ? 'Unmute' : 'Mute',
            semanticLabel: muted ? 'Unmute microphone' : 'Mute microphone',
            active: !muted,
            onTap: onToggleMute,
          ),
          _RoundCallButton(
            icon: speakerOn ? Icons.volume_up : Icons.volume_off,
            label: 'Speaker',
            semanticLabel: speakerOn ? 'Speaker on' : 'Speaker off',
            active: speakerOn,
            onTap: onToggleSpeaker,
          ),
          _RoundCallButton(
            icon: Icons.call_end,
            label: 'End call',
            semanticLabel: 'End call',
            size: 76,
            active: false,
            background: AppColors.danger,
            foreground: Colors.white,
            onTap: onEndCall,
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
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final String semanticLabel;
  final bool active;
  final VoidCallback onTap;
  final double size;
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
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
                child: Icon(
                  icon,
                  color: effectiveForeground,
                  size: size * 0.42,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.callOnSurface,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
