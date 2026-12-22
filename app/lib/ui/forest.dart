import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme.dart';

/// The night forest behind every screen: sky, optional moon and stars, three layers of pines,
/// low mist and a dark ground. Drawn once (it does not move); the [Ambient] layer animates on top.
class ForestBackdrop extends StatelessWidget {
  const ForestBackdrop({super.key, this.moon = false, this.seed = 7});
  final bool moon;
  final int seed;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(painter: _ForestPainter(moon, seed), size: Size.infinite),
      );
}

class _ForestPainter extends CustomPainter {
  _ForestPainter(this.moon, this.seed);
  final bool moon;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Everything is laid out on the 390 x 844 design and scaled to the screen.
    final sx = w / 390, sy = h / 844;
    var s = seed;
    double r() {
      s = (s * 16807) % 2147483647;
      return s / 2147483647;
    }

    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF03070A), Color(0xFF0A1A16), Color(0xFF06100C), Color(0xFF020504)],
            stops: [0, 0.45, 0.8, 1],
          ).createShader(rect));
    if (moon) {
      final c = Offset(300 * sx, 150 * sy);
      canvas.drawCircle(
          c,
          190 * sx,
          Paint()
            ..shader = ui.Gradient.radial(c, 190 * sx, [const Color(0x47AAD2C8), const Color(0x00AAD2C8)]));
      canvas.drawCircle(c, 15 * sx, Paint()..color = const Color(0xD9E1F0E8));
    }
    final star = Paint()..color = const Color(0xFFDDEFE8);
    for (var i = 0; i < 70; i++) {
      star.color = Color.fromRGBO(221, 239, 232, r() * 0.7);
      canvas.drawRect(Rect.fromLTWH(r() * w, r() * 360 * sy, 1.2, 1.2), star);
    }

    void pine(double x, double base, double ph, double pw, Color col) {
      final p = Paint()..color = col;
      canvas.drawRect(Rect.fromLTWH(x - pw * 0.05, base - ph * 0.2, pw * 0.1, ph * 0.2), p);
      final tiers = 6 + (r() * 4).floor();
      for (var k = 0; k < tiers; k++) {
        final f = k / tiers, ty = base - ph * 0.12 - f * ph * 0.88, tw = pw * (1 - f * 0.85) * 0.5;
        canvas.drawPath(
            Path()
              ..moveTo(x - tw, ty)
              ..lineTo(x, ty - ph * 0.22)
              ..lineTo(x + tw, ty)
              ..close(),
            p);
      }
    }

    void layer(int n, double base, double hmin, double hmax, Color col, double fog) {
      for (var i = 0; i < n; i++) {
        final x = (r() * (390 + 80) - 40) * sx, ph = (hmin + r() * (hmax - hmin)) * sy;
        pine(x, (base + r() * 30) * sy, ph, ph * (0.32 + r() * 0.12), col);
      }
      if (fog > 0) {
        final fr = Rect.fromLTWH(0, (base - 120) * sy, w, 150 * sy);
        canvas.drawRect(
            fr,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0x0078A096), Color.fromRGBO(120, 160, 150, fog)],
              ).createShader(fr));
      }
    }

    layer(26, 520, 150, 260, const Color(0xFF12291F), 0.12);
    layer(18, 600, 220, 380, const Color(0xFF0C1E17), 0.08);
    layer(9, 700, 320, 520, const Color(0xFF07130E), 0);
    final ground = Path()
      ..moveTo(0, 720 * sy)
      ..quadraticBezierTo(195 * sx, 680 * sy, w, 720 * sy)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
        ground,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF060D0A), Color(0xFF020403)])
              .createShader(Rect.fromLTWH(0, 690 * sy, w, h - 690 * sy)));
    final trunk = Paint()..color = const Color(0xFF020604);
    canvas.drawRect(Rect.fromLTWH(1 * sx, 0, 26 * sx, h), trunk);
    canvas.drawRect(Rect.fromLTWH(355 * sx, 0, 26 * sx, h), trunk);
  }

  @override
  bool shouldRepaint(_ForestPainter old) => old.moon != moon || old.seed != seed;
}

/// A soft sprite (radial glow) drawn with additive blending.
void glowDot(Canvas c, Offset p, double r, Color color, double alpha, {bool add = true}) {
  if (alpha <= 0 || r <= 0) return;
  c.drawCircle(
      p,
      r,
      Paint()
        ..blendMode = add ? BlendMode.plus : BlendMode.srcOver
        ..shader = ui.Gradient.radial(p, r, [
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * 0.45),
          color.withValues(alpha: 0),
        ], [
          0,
          0.4,
          1
        ]));
}

/// A ticker that repaints a painter every frame and pauses with the app (TickerMode).
mixin FrameClock<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final Ticker _ticker;
  final time = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  double dt = 0;

  void startClock() {
    _ticker = createTicker((elapsed) {
      dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
      _last = elapsed;
      time.value = elapsed.inMicroseconds / 1e6;
    })
      ..start();
  }

  void stopClock() {
    _ticker.dispose();
    time.dispose();
  }
}

/// Fireflies, drifting mist, embers rising from below and a glow at [glowAt] (0..1 of the screen).
/// [teal] tints the glow with the brand colour (screens without a fire); otherwise it is firelight.
class Ambient extends StatefulWidget {
  const Ambient({super.key, this.glowAt = const Offset(0.5, 1.07), this.strength = 1, this.teal = true, this.burstKey});
  final Offset glowAt;
  final double strength;
  final bool teal;

  /// Change the value to set off a burst of sparks from the middle of the screen.
  final ValueNotifier<Offset?>? burstKey;

  @override
  State<Ambient> createState() => _AmbientState();
}

class _AmbientState extends State<Ambient> with SingleTickerProviderStateMixin, FrameClock {
  final _rng = math.Random();
  late final List<_Fly> _flies = List.generate(18, (_) => _Fly(_rng));
  late final List<_Mist> _mist = List.generate(7, (_) => _Mist(_rng));
  final _embers = <_Ember>[];
  bool _reduce = false;

  @override
  void initState() {
    super.initState();
    startClock();
    time.addListener(_step);
    widget.burstKey?.addListener(_onBurst);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.of(context).disableAnimations;
  }

  void _onBurst() {
    final at = widget.burstKey?.value;
    if (at == null) return;
    for (var k = 0; k < 70; k++) {
      final a = _rng.nextDouble() * math.pi * 2, sp = 60 + _rng.nextDouble() * 200;
      _embers.add(_Ember(at.dx, at.dy, math.cos(a) * sp, math.sin(a) * sp - 80, 0.8 + _rng.nextDouble(),
          1.2 + _rng.nextDouble() * 1.6, gravity: true));
    }
  }

  void _step() {
    if (_reduce) return;
    final dt = this.dt;
    for (final f in _flies) {
      f.ph += dt * f.sp;
    }
    for (final m in _mist) {
      m.x += m.v * dt;
      if (m.x < -0.5) m.x = 1.5;
      if (m.x > 1.5) m.x = -0.5;
    }
    if (_rng.nextDouble() < 0.35 * widget.strength) {
      _embers.add(_Ember(widget.glowAt.dx + (_rng.nextDouble() - 0.5) * 0.8, 1.02, (_rng.nextDouble() - 0.5) * 40,
          -(60 + _rng.nextDouble() * 60), 3 + _rng.nextDouble() * 3, 1 + _rng.nextDouble() * 1.4));
    }
    for (final e in _embers) {
      e.life += dt;
    }
    _embers.removeWhere((e) => e.life > e.max);
  }

  @override
  void dispose() {
    widget.burstKey?.removeListener(_onBurst);
    stopClock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _AmbientPainter(this),
          ),
        ),
      );
}

class _Fly {
  _Fly(math.Random r)
      : x = r.nextDouble(),
        y = 0.25 + r.nextDouble() * 0.7,
        ph = r.nextDouble() * 6,
        sp = 0.3 + r.nextDouble() * 0.6;
  final double x, y, sp;
  double ph;
}

class _Mist {
  _Mist(math.Random r)
      : x = r.nextDouble(),
        y = 0.6 + r.nextDouble() * 0.35,
        r = 70 + r.nextDouble() * 60,
        v = (0.01 + r.nextDouble() * 0.02) * (r.nextBool() ? 1 : -1);
  double x;
  final double y, r, v;
}

class _Ember {
  _Ember(this.x, this.y, this.vx, this.vy, this.max, this.r, {this.gravity = false});
  final double x, y, vx, vy, max, r; // x in 0..1 (or px for bursts), y likewise
  final bool gravity;
  double life = 0;
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter(this.s) : super(repaint: s.time);
  final _AmbientState s;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, t = s.time.value;
    final fl = 0.8 + 0.2 * math.sin(t * 9) * math.sin(t * 5.3 + 1) + 0.15 * math.sin(t * 0.8);
    final g = Offset(s.widget.glowAt.dx * w, s.widget.glowAt.dy * h);
    final glowColor = s.widget.teal ? const Color(0xFF14B8A6) : const Color(0xFFFF7823);
    final rad = 420 * s.widget.strength * w / 390;
    canvas.drawCircle(
        g,
        rad,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(g, rad, [
            glowColor.withValues(alpha: (0.42 * fl).clamp(0, 1)),
            glowColor.withValues(alpha: (0.12 * fl).clamp(0, 1)),
            glowColor.withValues(alpha: 0),
          ], [
            0,
            0.4,
            1
          ]));
    for (final m in s._mist) {
      final c = Offset(m.x * w, m.y * h);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1.6, 0.5);
      glowDot(canvas, Offset.zero, m.r * w / 390, const Color(0xFF6E968C), 0.06);
      canvas.restore();
    }
    for (final f in s._flies) {
      final a = math.max(0.0, math.sin(f.ph * 2.1));
      glowDot(canvas, Offset(f.x * w + math.sin(f.ph * 1.3) * 18, f.y * h + math.cos(f.ph) * 12), 6,
          const Color(0xFFC8FFAA), a * 0.7);
    }
    for (final e in s._embers) {
      final k = e.life;
      final double x, y;
      if (e.gravity) {
        x = e.x + e.vx * k;
        y = e.y + e.vy * k + 60 * k * k;
      } else {
        x = e.x * w + e.vx * k + math.sin(t * 2 + e.max) * 22 * k;
        y = e.y * h + e.vy * k;
      }
      glowDot(canvas, Offset(x, y), e.r * 3, AtColors.gold, 1 - k / e.max);
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) => false;
}

/// The standard screen background: forest + ambient life + a soft top/bottom shade for legibility.
class ForestScaffold extends StatelessWidget {
  const ForestScaffold({
    super.key,
    required this.child,
    this.moon = false,
    this.glowAt = const Offset(0.5, 1.07),
    this.glowStrength = 0.9,
    this.burst,
    this.bottomBar,
    this.shade = true,
  });
  final Widget child;
  final bool moon, shade;
  final Offset glowAt;
  final double glowStrength;
  final ValueNotifier<Offset?>? burst;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AtColors.bg,
        extendBody: true,
        bottomNavigationBar: bottomBar,
        body: Stack(fit: StackFit.expand, children: [
          ForestBackdrop(moon: moon),
          Ambient(glowAt: glowAt, strength: glowStrength, burstKey: burst),
          if (shade)
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xB3040907), Color(0x66040907), Color(0x99040907)],
                    stops: [0, 0.4, 1],
                  ),
                ),
              ),
            ),
          child,
        ]),
      );
}
