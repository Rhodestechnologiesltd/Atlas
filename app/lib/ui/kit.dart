import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/reel_api.dart' show ReelApi;
import '../theme.dart';
import '../widgets/haptics.dart';

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// A flickering flame glyph.
class FlameGlyph extends StatefulWidget {
  const FlameGlyph({super.key, this.size = 20, this.color = AtColors.teal, this.core = const Color(0xFFE6FFFB)});
  final double size;
  final Color color, core;

  @override
  State<FlameGlyph> createState() => _FlameGlyphState();
}

class _FlameGlyphState extends State<FlameGlyph> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final v = _c.value * math.pi * 2;
            return Transform(
              alignment: const Alignment(0, 0.8),
              transform: Matrix4.diagonal3Values(1 + 0.05 * math.sin(v), 1 + 0.08 * math.sin(v * 2 + 1), 1)
                ..rotateZ(0.04 * math.sin(v + 2)),
              child: CustomPaint(size: Size.square(widget.size), painter: _FlamePainter(widget.color, widget.core)),
            );
          },
        ),
      );
}

class _FlamePainter extends CustomPainter {
  _FlamePainter(this.color, this.core);
  final Color color, core;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final outer = Path()
      ..moveTo(12, 2)
      ..cubicTo(13, 6, 17, 8, 17, 13)
      ..arcToPoint(const Offset(7, 13), radius: const Radius.circular(5))
      ..cubicTo(7, 11, 8, 9.5, 9, 8.5)
      ..cubicTo(9, 10.5, 10, 11.5, 11, 11.5)
      ..cubicTo(11, 8.5, 10, 5.5, 12, 2)
      ..close();
    canvas.drawPath(outer, Paint()..color = color);
    final inner = Path()
      ..moveTo(12, 12)
      ..cubicTo(12.6, 13.6, 14.4, 14.4, 14.4, 16.4)
      ..arcToPoint(const Offset(9.6, 16.4), radius: const Radius.circular(2.4))
      ..cubicTo(9.6, 15.1, 10.5, 14.4, 11, 13.8)
      ..cubicTo(11.1, 14.8, 11.5, 15.2, 12, 15.2)
      ..cubicTo(12, 14, 11.6, 13.1, 12, 12)
      ..close();
    canvas.drawPath(inner, Paint()..color = core);
  }

  @override
  bool shouldRepaint(_FlamePainter old) => old.color != color;
}

/// The main call to action: teal gradient, breathing glow, a light sweeping across.
class TealButton extends StatefulWidget {
  const TealButton({super.key, required this.label, this.onTap, this.flame = false, this.icon, this.busy = false, this.height = 58});
  final String label;
  final VoidCallback? onTap;
  final bool flame, busy;
  final IconData? icon;
  final double height;

  @override
  State<TealButton> createState() => _TealButtonState();
}

class _TealButtonState extends State<TealButton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  bool _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null && !widget.busy;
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
            opacity: widget.onTap == null ? 0.45 : 1,
            duration: AtMotion.medium,
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, child) {
                final g = 0.5 + 0.5 * math.sin(_c.value * math.pi * 2);
                return Container(
                  height: widget.height,
                  decoration: BoxDecoration(
                    gradient: AtColors.brandGradient,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(color: AtColors.aqua.withValues(alpha: 0.35 + 0.4 * g), spreadRadius: 0.5),
                      BoxShadow(color: AtColors.tealDeep.withValues(alpha: 0.35 + 0.35 * g), blurRadius: 30 + 14 * g, offset: const Offset(0, 10)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned.fill(
                        child: FractionallySizedBox(
                          widthFactor: 0.22,
                          alignment: Alignment(-1.6 + 3.6 * (_c.value * 1.6).clamp(0, 1), 0),
                          child: Transform(
                            transform: Matrix4.skewX(-0.35),
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [Color(0x00FFFFFF), Color(0x80FFFFFF), Color(0x00FFFFFF)]),
                              ),
                            ),
                          ),
                        ),
                      ),
                      child!,
                    ]),
                  ),
                );
              },
              child: widget.busy
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: AtColors.onTeal))
                  : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (widget.flame) ...[const FlameGlyph(size: 22, color: Color(0xFF053B37)), const SizedBox(width: 9)],
                      if (widget.icon != null) ...[Icon(widget.icon, color: AtColors.onTeal, size: 20), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(widget.label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontFamily: AtFonts.sans, fontWeight: FontWeight.w800, fontSize: 16.5, color: AtColors.onTeal)),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A quieter button: dark glass with a hairline border.
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.onTap, this.icon, this.height = 54, this.expand = true});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap == null
              ? null
              : () {
                  Haptics.tileTap();
                  onTap!();
                },
          child: Container(
            height: height,
            width: expand ? double.infinity : null,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0x9908110E),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x4DEAF6F2)),
            ),
            child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[Icon(icon, size: 19, color: AtColors.textHi), const SizedBox(width: 8)],
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AtColors.textHi)),
            ]),
          ),
        ),
      );
}

/// A round icon button on dark glass (44pt target).
class RoundIcon extends StatelessWidget {
  const RoundIcon({super.key, required this.icon, required this.label, this.onTap, this.size = 44});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
                color: const Color(0x73040907), shape: BoxShape.circle, border: Border.all(color: const Color(0x40EAF6F2))),
            child: Icon(icon, size: 20, color: AtColors.textHi),
          ),
        ),
      );
}

/// Frosted dark panel.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.radius = 20, this.glow = false});
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool glow;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: const Color(0xB808110E),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: glow ? AtColors.teal.withValues(alpha: 0.6) : AtColors.stroke),
            ),
            child: child,
          ),
        ),
      );
}

class AtChip extends StatelessWidget {
  const AtChip({super.key, required this.label, this.selected = false, this.onTap, this.leading, this.pro = false});
  final String label;
  final bool selected, pro;
  final VoidCallback? onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        child: GestureDetector(
          onTap: onTap == null
              ? null
              : () {
                  Haptics.tileTap();
                  onTap!();
                },
          child: AnimatedContainer(
            duration: AtMotion.medium,
            curve: AtMotion.curve,
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              gradient: selected ? const LinearGradient(colors: [AtColors.aqua, AtColors.teal]) : null,
              color: selected ? null : const Color(0x9908110E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? const Color(0xFF99F6E4) : const Color(0x38EAF6F2)),
              boxShadow: selected ? [BoxShadow(color: AtColors.teal.withValues(alpha: 0.35), blurRadius: 14)] : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (leading != null) ...[
                IconTheme(data: IconThemeData(color: selected ? AtColors.onTeal : AtColors.textHi, size: 15), child: leading!),
                const SizedBox(width: 6),
              ],
              Text(label,
                  style: TextStyle(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      fontSize: 13,
                      color: selected ? AtColors.onTeal : AtColors.textHi)),
              if (pro) ...[const SizedBox(width: 6), const ProBadge(small: true)],
            ]),
          ),
        ),
      );
}

class ProBadge extends StatelessWidget {
  const ProBadge({super.key, this.small = false, this.label = 'PRO'});
  final bool small;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: small ? 5 : 7, vertical: small ? 1 : 3),
        decoration: BoxDecoration(gradient: AtColors.goldGradient, borderRadius: BorderRadius.circular(small ? 5 : 7)),
        child: Text(label,
            style: TextStyle(
                fontSize: small ? 9 : 10, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: const Color(0xFF2B1D02))),
      );
}

class NewBadge extends StatelessWidget {
  const NewBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: AtColors.teal, borderRadius: BorderRadius.circular(6)),
        child: const Text('NEW', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AtColors.onTeal)),
      );
}

/// Pops a child in after [delay] (staggered entrances).
class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child, this.delay = Duration.zero, this.rise = false});
  final Widget child;
  final Duration delay;
  final bool rise;

  @override
  Widget build(BuildContext context) {
    final total = delay + const Duration(milliseconds: 520);
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      builder: (_, v, c) {
        final p = ((v - start) / (1 - start)).clamp(0.0, 1.0);
        final e = rise ? Curves.easeOutCubic.transform(p) : Curves.easeOutBack.transform(p);
        return Opacity(
          opacity: p,
          child: rise
              ? Transform.translate(offset: Offset(0, 14 * (1 - e)), child: c)
              : Transform.scale(scale: 0.6 + 0.4 * e, child: c),
        );
      },
      child: child,
    );
  }
}

/// Before → after: the refined picture wipes across the original with a glowing line.
/// Auto-plays; when [draggable], a finger takes over.
class BeforeAfter extends StatefulWidget {
  const BeforeAfter({super.key, required this.before, required this.after, this.radius = 16, this.draggable = false, this.period = 4.5, this.labels = true});
  final ImageProvider before, after;
  final double radius, period;
  final bool draggable, labels;

  @override
  State<BeforeAfter> createState() => _BeforeAfterState();
}

class _BeforeAfterState extends State<BeforeAfter> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: (widget.period * 1000).round()))..repeat();
  double? _manual;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _auto(double v) {
    // 0-10% hidden, wipe in to 50%, hold to 80%, wipe back.
    if (v < 0.1) return 0;
    if (v < 0.5) return Curves.easeInOutCubic.transform((v - 0.1) / 0.4);
    if (v < 0.8) return 1;
    return 1 - Curves.easeInOutCubic.transform((v - 0.8) / 0.2);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        Widget body = AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final p = _manual ?? _auto(_c.value);
            return ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: Stack(fit: StackFit.expand, children: [
                Image(image: widget.before, fit: BoxFit.cover, gaplessPlayback: true),
                ClipRect(
                  clipper: _WipeClip(p),
                  child: Image(image: widget.after, fit: BoxFit.cover, gaplessPlayback: true),
                ),
                if (p > 0.01 && p < 0.99)
                  Positioned(
                    left: box.maxWidth * p - 1,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(color: Colors.white, boxShadow: [
                        BoxShadow(color: AtColors.aqua.withValues(alpha: 0.9), blurRadius: 14, spreadRadius: 3),
                      ]),
                    ),
                  ),
                if (widget.labels) ...[
                  Positioned(left: 8, top: 8, child: _tag('BEFORE', p < 0.5)),
                  Positioned(right: 8, top: 8, child: _tag('REFINED', p >= 0.5, gold: true)),
                ],
              ]),
            );
          },
        );
        if (widget.draggable) {
          body = GestureDetector(
            onHorizontalDragUpdate: (d) => setState(() => _manual = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0)),
            onTapDown: (d) => setState(() => _manual = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0)),
            child: body,
          );
        }
        return Semantics(label: 'Before and after comparison', image: true, child: body);
      });

  Widget _tag(String t, bool on, {bool gold = false}) => AnimatedOpacity(
        opacity: on ? 1 : 0,
        duration: AtMotion.medium,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: gold ? null : const Color(0x99040907),
            gradient: gold ? const LinearGradient(colors: [AtColors.aqua, AtColors.teal]) : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(t, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.7, color: gold ? AtColors.onTeal : AtColors.textHi)),
        ),
      );
}

class _WipeClip extends CustomClipper<Rect> {
  _WipeClip(this.p);
  final double p;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * p, size.height);
  @override
  bool shouldReclip(_WipeClip old) => old.p != p;
}

/// Four-point gold stars twinkling around a child.
class Sparkles extends StatefulWidget {
  const Sparkles({super.key, required this.child, this.count = 5});
  final Widget child;
  final int count;

  @override
  State<Sparkles> createState() => _SparklesState();
}

class _SparklesState extends State<Sparkles> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  final _rng = math.Random(4);
  late final _pts = List.generate(widget.count, (_) => (_rng.nextDouble() * 1.1 - 0.05, _rng.nextDouble() * 1.1 - 0.05, 10 + _rng.nextDouble() * 10, _rng.nextDouble()));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => CustomPaint(painter: _SparklePainter(_pts, _c.value)),
            ),
          ),
        ),
      ]);
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.pts, this.t);
  final List<(double, double, double, double)> pts;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, y, s, ph) in pts) {
      final v = math.sin(((t + ph) % 1) * math.pi);
      if (v <= 0.02) continue;
      canvas.save();
      canvas.translate(x * size.width, y * size.height);
      canvas.rotate(v * math.pi / 2);
      canvas.scale(v * s / 24);
      final p = Path()
        ..moveTo(0, -12)
        ..lineTo(2.5, -2.5)
        ..lineTo(12, 0)
        ..lineTo(2.5, 2.5)
        ..lineTo(0, 12)
        ..lineTo(-2.5, 2.5)
        ..lineTo(-12, 0)
        ..lineTo(-2.5, -2.5)
        ..close();
      canvas.drawPath(p, Paint()..color = AtColors.gold.withValues(alpha: v));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => true;
}

/// Screen header: back button, italic title, gold subtitle.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.subtitle, this.onBack, this.trailing, this.close = false});
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool close;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
        child: Row(children: [
          if (onBack != null)
            IconButton(
              tooltip: close ? 'Close' : 'Back',
              onPressed: onBack,
              icon: Icon(close ? Icons.close_rounded : Icons.arrow_back_ios_new_rounded, size: 21, color: AtColors.textHi),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AtText.title.copyWith(fontSize: 25), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: AtText.goldNote, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// A recipe's animated cover: its two colours, drifting light, and its title in the recipe's style.
class RecipeArt extends StatefulWidget {
  const RecipeArt({super.key, required this.recipe, this.big = false});
  final Recipe recipe;
  final bool big;

  @override
  State<RecipeArt> createState() => _RecipeArtState();
}

class _RecipeArtState extends State<RecipeArt> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: (widget.recipe.seconds.clamp(4, 9) * 1000).round()))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.recipe;
    final scale = widget.big ? 2.0 : 1.0;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final v = _c.value;
        // Beat flash on the recipe's tempo.
        final beat = (v * r.seconds * r.bpm / 60) % 1;
        final flash = r.transition == 'flash' ? (1 - beat * 6).clamp(0.0, 1.0) * 0.35 : 0.0;
        final enter = Curves.easeOutBack.transform((v * 4).clamp(0.0, 1.0));
        return Stack(fit: StackFit.expand, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1 + math.sin(v * math.pi * 2) * 0.4, -1),
                end: Alignment(1, 1 + math.cos(v * math.pi * 2) * 0.4),
                colors: [r.palette.first, Color.lerp(r.palette.first, r.palette.last, 0.55)!, r.palette.last.withValues(alpha: 0.85)],
              ),
            ),
          ),
          CustomPaint(painter: _OrbPainter(v, r.palette.last)),
          Center(
            child: Opacity(
              opacity: enter.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: r.titleKind == 'slam' || r.titleKind == 'stack' ? 1.6 - 0.6 * enter : 0.9 + 0.1 * enter,
                child: Padding(padding: EdgeInsets.all(8 * scale), child: _title(r, scale)),
              ),
            ),
          ),
          if (flash > 0) ColoredBox(color: Colors.white.withValues(alpha: flash)),
        ]);
      },
    );
  }

  Widget _title(Recipe r, double s) {
    final shadow = [const Shadow(color: Color(0x99000000), blurRadius: 12, offset: Offset(0, 3))];
    final sub = r.titleSub.isEmpty
        ? null
        : Text(r.titleSub,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AtFonts.script, fontWeight: FontWeight.w700, fontSize: 20 * s, color: r.titleAccent, shadows: shadow, height: 1));
    switch (r.titleKind) {
      case 'slam':
      case 'stack':
        return FittedBox(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(r.title.toUpperCase(),
                style: TextStyle(fontFamily: AtFonts.display, fontSize: 46 * s, height: 0.9, letterSpacing: 1, color: r.titleColor, shadows: shadow)),
            if (sub != null) sub,
          ]),
        );
      case 'outline':
        return FittedBox(
          child: Text(r.title.toUpperCase(),
              style: TextStyle(
                  fontFamily: AtFonts.display,
                  fontSize: 48 * s,
                  height: 0.9,
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.4 * s
                    ..color = r.titleColor,
                  shadows: [Shadow(color: r.titleAccent, blurRadius: 14)])),
        );
      case 'script':
        return FittedBox(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(r.title, style: TextStyle(fontFamily: AtFonts.script, fontWeight: FontWeight.w700, fontSize: 36 * s, color: r.titleColor, shadows: shadow)),
            if (r.titleSub.isNotEmpty)
              Text(r.titleSub.toUpperCase().split('').join(' '),
                  style: TextStyle(fontSize: 8.5 * s, fontWeight: FontWeight.w700, letterSpacing: 2, color: r.titleAccent)),
          ]),
        );
      case 'retro':
        return FittedBox(
          child: Text(r.title,
              style: TextStyle(
                  fontFamily: AtFonts.serif,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w500,
                  fontSize: 30 * s,
                  color: r.titleColor,
                  shadows: [Shadow(color: r.titleAccent, offset: const Offset(2, 2))])),
        );
      default:
        return FittedBox(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(r.title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 24 * s, color: r.titleColor, shadows: shadow)),
            if (sub != null) sub,
          ]),
        );
    }
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (var k = 0; k < 3; k++) {
      final a = v * math.pi * 2 + k * 2.1;
      final c = Offset(size.width * (0.5 + 0.35 * math.cos(a)), size.height * (0.5 + 0.3 * math.sin(a * 1.3)));
      final r = size.shortestSide * (0.35 + 0.1 * k);
      canvas.drawCircle(c, r, Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(c, r, [color.withValues(alpha: 0.28), color.withValues(alpha: 0)]));
    }
    canvas.drawRect(Offset.zero & size, Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x66000000)])
          .createShader(Offset.zero & size));
  }

  @override
  bool shouldRepaint(_OrbPainter old) => old.v != v;
}

/// Art for an AI look: its scene (colours and a motif for the effect) with a glowing silhouette.
/// Real sample portraits can replace this once an AI model is connected.
class LookArt extends StatefulWidget {
  const LookArt({super.key, required this.look});
  final Look look;

  @override
  State<LookArt> createState() => _LookArtState();
}

class _LookArtState extends State<LookArt> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(painter: _LookPainter(widget.look, _c.value), size: Size.infinite),
        ),
      );
}

class _LookPainter extends CustomPainter {
  _LookPainter(this.look, this.t);
  final Look look;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, rect = Offset.zero & size;
    final a = look.palette.first, b = look.palette.last;
    canvas.drawRect(rect, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(a, b, 0.25)!, a]).createShader(rect));
    final rng = math.Random(look.id.hashCode);
    final glow = Paint()..blendMode = BlendMode.plus;
    switch (look.effect) {
      case 'space':
      case 'snow':
      case 'confetti':
      case 'sakura':
      case 'forest':
      case 'underwater':
        for (var k = 0; k < 26; k++) {
          final x = rng.nextDouble() * w;
          final y = (rng.nextDouble() * h + (look.effect == 'snow' || look.effect == 'sakura' ? t * h : -t * h * (look.effect == 'underwater' ? 1 : 0.2))) % h;
          final r = 0.8 + rng.nextDouble() * (look.effect == 'confetti' ? 3.5 : 2.2);
          canvas.drawCircle(Offset(x, y), r, Paint()..color = (k.isEven ? b : Colors.white).withValues(alpha: 0.55 + 0.4 * math.sin(t * 6 + k)));
        }
      case 'neon_city':
        for (var k = 0; k < 9; k++) {
          final bw = w / 9, bh = h * (0.25 + rng.nextDouble() * 0.45);
          canvas.drawRect(Rect.fromLTWH(k * bw, h - bh, bw - 2, bh), Paint()..color = const Color(0xCC0C0E22));
          for (var j = 0; j < 6; j++) {
            if (rng.nextBool()) {
              canvas.drawRect(Rect.fromLTWH(k * bw + 3, h - bh + 6 + j * 10, 3, 4), Paint()..color = (j.isEven ? b : const Color(0xFFFF46C8)).withValues(alpha: 0.6 + 0.4 * math.sin(t * 8 + j + k)));
            }
          }
        }
      case 'golden':
      case 'beach':
      case 'desert':
        final c = Offset(w * 0.72, h * 0.38);
        canvas.drawCircle(c, w * 0.42, glow..shader = ui.Gradient.radial(c, w * 0.42, [b.withValues(alpha: 0.9), b.withValues(alpha: 0)]));
      case 'royal':
        final f = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = const Color(0xFFE9B949);
        canvas.drawRect(rect.deflate(4), f);
      default:
        final c = Offset(w * 0.5, h * 0.3);
        canvas.drawCircle(c, w * 0.6, glow..shader = ui.Gradient.radial(c, w * 0.6, [b.withValues(alpha: 0.45), b.withValues(alpha: 0)]));
    }
    // Silhouette: head and shoulders, rim-lit.
    final head = Offset(w * 0.5, h * 0.48);
    final hr = w * 0.15;
    final body = Path()
      ..moveTo(w * 0.14, h)
      ..cubicTo(w * 0.16, h * 0.74, w * 0.3, h * 0.66, w * 0.5, h * 0.66)
      ..cubicTo(w * 0.7, h * 0.66, w * 0.84, h * 0.74, w * 0.86, h)
      ..close();
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Color.lerp(b, Colors.white, 0.5)!.withValues(alpha: 0.6 + 0.3 * math.sin(t * math.pi * 2))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    final fill = Paint()..color = const Color(0xE6050807);
    canvas.drawPath(body, fill);
    canvas.drawCircle(head, hr, fill);
    canvas.drawPath(body, rim);
    canvas.drawCircle(head, hr, rim);
  }

  @override
  bool shouldRepaint(_LookPainter old) => old.t != t || old.look.id != look.id;
}


/// A look's card picture: the AI sample when the studio has one (it fades in), otherwise the drawn art.
class LookCover extends StatelessWidget {
  const LookCover({super.key, required this.look});
  final Look look;

  @override
  Widget build(BuildContext context) {
    final url = look.sampleUrl;
    if (url == null) return LookArt(look: look);
    return Stack(fit: StackFit.expand, children: [
      LookArt(look: look),
      Image.network(
        ReelApi().url(url),
        fit: BoxFit.cover,
        alignment: const Alignment(0, -0.3),
        semanticLabel: '${look.name} example',
        frameBuilder: (_, child, frame, sync) => sync
            ? child
            : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: AtMotion.slow, curve: AtMotion.curve, child: child),
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    ]);
  }
}
