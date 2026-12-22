import 'package:flutter/material.dart';

import '../theme.dart';
import 'haptics.dart';

/// The one big call-to-action: violet-to-cyan gradient with a soft neon glow.
class NeonButton extends StatefulWidget {
  const NeonButton({super.key, required this.label, required this.onTap, this.icon});

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  State<NeonButton> createState() => _NeonButtonState();
}

class _NeonButtonState extends State<NeonButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: enabled
            ? () {
                Haptics.tileTap();
                widget.onTap!();
              }
            : null,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: AtMotion.fast,
          child: AnimatedOpacity(
            duration: AtMotion.medium,
            opacity: enabled ? 1 : 0.4,
            child: Container(
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: AtColors.brandGradient,
                borderRadius: BorderRadius.circular(20),
                boxShadow: enabled
                    ? [
                        BoxShadow(
                            color: AtColors.violet.withValues(alpha: 0.55), blurRadius: 26, offset: const Offset(-6, 8)),
                        BoxShadow(color: AtColors.cyan.withValues(alpha: 0.45), blurRadius: 26, offset: const Offset(6, 8)),
                      ]
                    : null,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, color: Colors.white),
                  const SizedBox(width: 10),
                ],
                Text(widget.label,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet secondary action (outline, glass).
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AtColors.stroke)),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap == null
              ? null
              : () {
                  Haptics.tileTap();
                  onTap!();
                },
          child: SizedBox(
            height: 54,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 20, color: AtColors.cyan),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}
