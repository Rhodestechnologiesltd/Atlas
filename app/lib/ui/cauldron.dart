import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'forest.dart';

/// Loads any image as a dart:ui Image for painting on a canvas.
Future<ui.Image> loadUiImage(ImageProvider provider) {
  final done = Completer<ui.Image>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late ImageStreamListener l;
  l = ImageStreamListener((info, _) {
    if (!done.isCompleted) done.complete(info.image);
    stream.removeListener(l);
  }, onError: (e, st) {
    if (!done.isCompleted) done.completeError(e, st);
    stream.removeListener(l);
  });
  stream.addListener(l);
  return done.future;
}

/// Drives a [Cauldron]: throw photos in, make refined ones rise out of the steam, flare the fire.
class CauldronController {
  _CauldronState? _s;

  /// A photo flies in along an arc and splashes into the pot (the fire flares).
  void throwIn(ImageProvider image) => _s?._throwIn(image);

  /// A refined picture rises out of the steam and fades.
  void emerge(ImageProvider image) => _s?._emerge(image);

  void flare([double amount = 1.2]) => _s?._flare = math.max(_s!._flare, amount);

  /// 0..1.6: how high the fire is right now (for sound and light).
  double get intensity => _s?._intensity ?? 0.5;
}

/// The brewing cauldron: an iron pot on a tripod over a log fire, with flames that surge, flare
/// and lick around the pot, embers, bubbling potion, steam, and photos thrown in.
///
/// Drawn in a 390 x 620 box (the design's units) and scaled to the width it is given.
class Cauldron extends StatefulWidget {
  const Cauldron({super.key, this.controller, this.autoFlare = true, this.potion = AtColors.teal, this.sound = false});
  final CauldronController? controller;
  final bool autoFlare;
  final Color potion;
  final bool sound;

  static const designSize = Size(390, 620);

  @override
  State<Cauldron> createState() => _CauldronState();
}

class _P {
  _P(this.x, this.y, this.vx, this.vy, this.max, this.r);
  double x, y, vx, vy, life = 0;
  final double max, r;
}

class _Throw {
  _Throw(this.image, this.fromLeft, this.tx);
  final ui.Image image;
  final bool fromLeft;
  final double tx;
  double life = 0;
}

class _Rise {
  _Rise(this.image, this.x);
  final ui.Image image;
  final double x;
  double life = -0.4;
}

class _Tongue {
  _Tongue(this.off, this.w, this.ph, this.sp, this.k);
  final double off, w, sp, k;
  double ph;
}

class _CauldronState extends State<Cauldron> with SingleTickerProviderStateMixin, FrameClock {
  static const x0 = 195.0, surf = 278.0, rx = 101.0, ry = 10.0, fb = 524.0;
  final _rng = math.Random();
  ui.Image? _pot;
  final _fire = <_P>[], _embers = <_P>[], _steam = <_P>[], _bubbles = <_P>[], _rings = <_P>[];
  final _throws = <_Throw>[];
  final _rises = <_Rise>[];
  late final List<_Tongue> _tongues;
  double _flare = 0, _nextFlare = 3, _intensity = 0.5, _t = 0;
  bool _reduce = false;
  _FireSound? _sound;

  @override
  void initState() {
    super.initState();
    widget.controller?._s = this;
    _tongues = List.generate(17, (i) {
      final f = i / 16 - 0.5;
      return _Tongue(f * 230, 16 + (1 - f.abs() * 2) * 16 + _rng.nextDouble() * 6, _rng.nextDouble() * 9,
          0.8 + _rng.nextDouble() * 0.8, 1 - f.abs() * 1.1);
    });
    loadUiImage(const AssetImage('assets/images/cauldron.webp')).then((img) {
      if (mounted) setState(() => _pot = img);
    });
    startClock();
    time.addListener(_step);
    if (widget.sound) _sound = _FireSound()..start();
  }

  @override
  void didUpdateWidget(Cauldron old) {
    super.didUpdateWidget(old);
    widget.controller?._s = this;
    if (widget.sound != old.sound) {
      if (widget.sound) {
        _sound ??= _FireSound()..start();
      } else {
        _sound?.stop();
        _sound = null;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.of(context).disableAnimations;
  }

  @override
  void dispose() {
    _sound?.stop();
    stopClock();
    super.dispose();
  }

  void _throwIn(ImageProvider p) async {
    try {
      final img = await loadUiImage(ResizeImage(p, width: 160));
      if (!mounted) return;
      _throws.add(_Throw(img, _throws.length.isEven ^ _rng.nextBool(), x0 + (_rng.nextDouble() - 0.5) * 80));
    } catch (_) {}
  }

  void _emerge(ImageProvider p) async {
    try {
      final img = await loadUiImage(ResizeImage(p, width: 280));
      if (!mounted) return;
      _rises.add(_Rise(img, x0 + (_rng.nextDouble() - 0.5) * 60));
    } catch (_) {}
  }

  double _r(double a, double b) => a + _rng.nextDouble() * (b - a);

  void _step() {
    final dt = _reduce ? 0.0 : this.dt;
    _t += dt;
    final t = _t;
    if (widget.autoFlare) {
      _nextFlare -= dt;
      if (_nextFlare <= 0) {
        _flare = math.max(_flare, 0.7 + _rng.nextDouble() * 0.5);
        _nextFlare = 2 + _rng.nextDouble() * 4;
      }
    }
    _flare = math.max(0, _flare - dt * 0.7);
    final surge = 0.5 + 0.22 * math.sin(t * 0.9) + 0.14 * math.sin(t * 2.3 + 1) + 0.1 * math.sin(t * 5.1 + 2);
    _intensity = (surge + _flare * 0.9).clamp(0.15, 1.6);
    final i = _intensity;
    _sound?.intensity = i;
    for (final q in _tongues) {
      q.ph += dt * q.sp * (1 + i);
    }

    final pn = (2 + i * 5).round();
    for (var k = 0; k < pn && dt > 0; k++) {
      final sx = x0 + _r(-1, 1) * _r(0, 120 + i * 30);
      _fire.add(_P(sx, fb + _r(-30, 0), _r(-10, 10) + (sx - x0) * 0.5 * i, -_r(90, 160) * (0.6 + i * 0.9),
          _r(0.35, 0.8) * (1 - (sx - x0).abs() / 260) * (0.7 + i * 0.5), _r(12, 24) * (0.8 + i * 0.4)));
    }
    if (dt > 0 && _rng.nextDouble() < 0.3 + i * 0.5) {
      for (var k = 0; k < (_flare > 0.5 ? 3 : 1); k++) {
        _embers.add(_P(x0 + _r(-100, 100), _r(420, 520), _r(-40, 40) * (0.6 + i), -_r(70, 160) * (0.6 + i * 0.8),
            _r(1.4, 3), _r(1, 2.4)));
      }
    }
    if (dt > 0 && _rng.nextDouble() < 0.22) {
      _steam.add(_P(x0 + _r(-80, 80), surf - 6, _r(-6, 10), -46, _r(3, 5), _r(16, 30)));
    }
    if (dt > 0 && _rng.nextDouble() < 0.6) {
      final a = _r(0, math.pi * 2), d = math.sqrt(_rng.nextDouble()) * 0.85;
      _bubbles.add(_P(x0 + math.cos(a) * rx * d, surf + math.sin(a) * ry * 0.8 * d, 0, 0, _r(0.3, 0.7), _r(2, 6)));
    }

    void move(List<_P> l, {bool fire = false}) {
      for (final p in l) {
        p.life += dt;
        if (fire && p.y < 400 && (p.x - x0).abs() < 110) p.vx += (p.x < x0 ? -320 : 320) * dt;
        p.x += p.vx * dt;
        p.y += p.vy * dt;
      }
      l.removeWhere((p) => p.life > p.max);
    }

    move(_fire, fire: true);
    move(_embers);
    move(_steam);
    for (final b in _bubbles) {
      b.life += dt;
      if (b.life > b.max) _rings.add(_P(b.x, b.y - 3, 0, 0, 0.35, b.r));
    }
    _bubbles.removeWhere((b) => b.life > b.max);
    for (final r in _rings) {
      r.life += dt;
    }
    _rings.removeWhere((r) => r.life > r.max);

    for (final th in _throws) {
      th.life += dt;
      if (th.life >= 1.3) {
        _flare = 1.2;
        for (var k = 0; k < 14; k++) {
          _bubbles.add(_P(th.tx + _r(-30, 30), surf + _r(-3, 3), 0, 0, _r(0.2, 0.6), _r(3, 7)));
        }
        for (var k = 0; k < 3; k++) {
          _rings.add(_P(th.tx, surf, 0, 0, 0.35, 8)..life = -k * 0.08);
        }
        for (var k = 0; k < 6; k++) {
          _steam.add(_P(th.tx + _r(-20, 20), surf - 10, _r(-10, 10), -46, _r(2, 3), _r(22, 36)));
        }
      }
    }
    _throws.removeWhere((th) => th.life >= 1.3);
    for (final r in _rises) {
      r.life += dt;
    }
    _rises.removeWhere((r) => r.life >= 3);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final k = c.maxWidth / Cauldron.designSize.width;
      return SizedBox(
        width: c.maxWidth,
        height: Cauldron.designSize.height * k,
        child: Stack(clipBehavior: Clip.none, children: [
          // Tall flames burn behind the pot (soft), then the pot, then everything in front.
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
              child: CustomPaint(painter: _BackPainter(this, k)),
            ),
          ),
          Positioned.fill(child: CustomPaint(painter: _PotPainter(this, k))),
          Positioned.fill(child: CustomPaint(painter: _FrontPainter(this, k))),
        ]),
      );
    });
  }
}

void _tongue(Canvas c, double x, double base, double w, double h, double sway, double a) {
  // The base fades in (no hard edge where many tongues overlap), hot core, orange body, dark tip.
  final shader = ui.Gradient.linear(Offset(0, base), Offset(0, base - h), [
    Color.fromRGBO(255, 140, 40, 0),
    Color.fromRGBO(255, 225, 160, a * 0.75),
    Color.fromRGBO(255, 180, 70, a * 0.8),
    Color.fromRGBO(255, 100, 25, a * 0.6),
    const Color.fromRGBO(190, 30, 10, 0),
  ], [
    0,
    0.14,
    0.3,
    0.65,
    1
  ]);
  final path = Path()
    ..moveTo(x - w, base)
    ..cubicTo(x - w * 1.1, base - h * 0.45, x + sway * 0.4 - w * 0.5, base - h * 0.7, x + sway, base - h)
    ..cubicTo(x + sway * 0.4 + w * 0.5, base - h * 0.7, x + w * 1.1, base - h * 0.45, x + w, base)
    ..close();
  c.drawPath(path, Paint()..shader = shader);
}

class _BackPainter extends CustomPainter {
  _BackPainter(this.s, this.k) : super(repaint: s.time);
  final _CauldronState s;
  final double k;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(k);
    final i = s._intensity, t = s._t;
    final fl = (0.6 + 0.4 * i) * (0.85 + 0.15 * math.sin(t * 13) * math.sin(t * 7.7));
    const g = Offset(_CauldronState.x0, 460);
    final r = 260 + 160 * i;
    canvas.drawCircle(
        g,
        r,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(g, r, [
            Color.fromRGBO(255, 110, 30, (0.22 * fl).clamp(0, 1)),
            Color.fromRGBO(255, 80, 20, (0.07 * fl).clamp(0, 1)),
            const Color.fromRGBO(255, 90, 25, 0),
          ], [
            0,
            0.45,
            1
          ]));
    for (final q in s._tongues) {
      final n = 0.55 + 0.25 * math.sin(q.ph * 2.1) + 0.2 * math.sin(q.ph * 4.7 + q.off);
      final h = (40 + 150 * math.max(0.1, q.k)) * n * (0.45 + i * 0.95);
      final sway = q.off * (0.15 + i * 0.35) + math.sin(q.ph * 3.3) * (10 + i * 18);
      final al = math.min(0.5, 0.2 + i * 0.22);
      _tongue(canvas, _CauldronState.x0 + q.off * (1 + i * 0.15), _CauldronState.fb + 14, q.w * (0.7 + i * 0.35) * 1.15,
          h * 1.15, sway * 1.2, al);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _PotPainter extends CustomPainter {
  _PotPainter(this.s, this.k) : super(repaint: s.time);
  final _CauldronState s;
  final double k;

  @override
  void paint(Canvas canvas, Size size) {
    final img = s._pot;
    if (img == null) return;
    canvas.scale(k);
    // The cut-out (tripod, chain, pot, logs) sits at x -66, width 560 in the design.
    final dst = Rect.fromLTWH(-66, 0, 560, 560 * img.height / img.width);
    canvas.drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()), dst,
        Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _FrontPainter extends CustomPainter {
  _FrontPainter(this.s, this.k) : super(repaint: s.time);
  final _CauldronState s;
  final double k;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(k);
    final i = s._intensity, t = s._t;
    const x0 = _CauldronState.x0, surf = _CauldronState.surf, rx = _CauldronState.rx, ry = _CauldronState.ry;
    // Short flames in front of the logs.
    for (final q in s._tongues) {
      final n = 0.55 + 0.25 * math.sin(q.ph * 2.1) + 0.2 * math.sin(q.ph * 4.7 + q.off);
      final h = (40 + 150 * math.max(0.1, q.k)) * n * (0.45 + i * 0.95);
      final sway = q.off * (0.15 + i * 0.35) + math.sin(q.ph * 3.3) * (10 + i * 18);
      final al = math.min(0.5, 0.2 + i * 0.22) * 0.5;
      _tongue(canvas, x0 + q.off * (1 + i * 0.15), _CauldronState.fb + 10, q.w * (0.7 + i * 0.35) * 0.7,
          math.min(h, 60 + i * 30), sway * 0.5, al);
    }
    for (final p in s._fire) {
      final a = p.life / p.max, rr = p.r * (1 - a * 0.6);
      final col = a < 0.15
          ? const Color(0xFFFFF0C8)
          : a < 0.4
              ? const Color(0xFFFFBE5A)
              : a < 0.7
                  ? const Color(0xFFFF7828)
                  : const Color(0xFFA02814);
      glowDot(canvas, Offset(p.x, p.y), rr, col, (1 - a) * (0.1 + i * 0.08));
    }
    for (final p in s._embers) {
      glowDot(canvas, Offset(p.x + math.sin(t * 4 + p.r * 9) * 16 * p.life, p.y), p.r * 3, const Color(0xFFFFB450),
          1 - p.life / p.max);
    }

    // Potion surface, bubbles and ripples.
    final pot = s.widget.potion;
    final surface = Rect.fromCenter(center: const Offset(x0, surf + 1), width: (rx - 3) * 2, height: (ry - 1 + math.sin(t * 6) * 0.8) * 2);
    canvas.drawOval(
        surface,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(x0 - 20, surf - 2), rx,
              [Color.lerp(pot, Colors.white, 0.75)!, pot, Color.lerp(pot, Colors.black, 0.7)!], [0, 0.45, 1]));
    canvas.drawOval(Rect.fromCenter(center: const Offset(x0, surf), width: rx * 2, height: (ry + 1) * 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF1B1715));
    final bubbleFill = Paint()..color = Color.lerp(pot, Colors.white, 0.7)!.withValues(alpha: 0.5);
    final bubbleLine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.9);
    for (final b in s._bubbles) {
      final a = b.life / b.max, rr = b.r * math.min(1, a * 2.5), yy = b.y - a * 5;
      final r = Rect.fromCircle(center: Offset(b.x, yy), radius: rr);
      canvas.drawArc(r, math.pi, math.pi, true, bubbleFill);
      canvas.drawArc(r, math.pi, math.pi, false, bubbleLine);
    }
    for (final r in s._rings) {
      if (r.life < 0) continue;
      canvas.drawOval(
          Rect.fromCenter(center: Offset(r.x, r.y), width: r.r * (1 + r.life * 7) * 2, height: r.r * (0.25 + r.life * 1.6) * 2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = Colors.white.withValues(alpha: (0.85 * (1 - r.life / 0.35)).clamp(0, 1)));
    }
    // Iron handle, lit by the fire on one side.
    final handle = Rect.fromCenter(center: const Offset(x0 - 3, 262), width: 220, height: 198);
    canvas.drawArc(handle, math.pi * 1.03, math.pi * 0.94, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = const Color(0xFF141211));
    canvas.drawArc(handle.translate(0, 1), math.pi * 1.08, math.pi * 0.32, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Color.fromRGBO(255, 170, 90, (0.35 * (0.6 + 0.4 * i)).clamp(0, 1)));
    // Steam.
    for (final p in s._steam) {
      final a = p.life / p.max, rr = p.r * (1 + a * 2.6);
      glowDot(canvas, Offset(p.x + math.sin(t * 0.8 + p.r) * 6, p.y), rr, const Color(0xFFB4CCC8),
          math.min(1, p.life * 1.5) * (1 - a) * 0.09, add: false);
    }
    // Photos flying in.
    for (final th in s._throws) {
      final a = math.min(1.0, th.life / 1.3);
      final sx = th.fromLeft ? -50.0 : 440.0, sy = 120.0, cx = th.fromLeft ? 60.0 : 330.0, cy = -10.0;
      final x = (1 - a) * (1 - a) * sx + 2 * (1 - a) * a * cx + a * a * th.tx;
      final y = (1 - a) * (1 - a) * sy + 2 * (1 - a) * a * cy + a * a * (surf - 4);
      final sc = 1 - a * 0.55, w = 46 * sc, h = 64 * sc;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate((th.fromLeft ? 1 : -1) * a * 4.2);
      final alpha = a > 0.92 ? (1 - a) / 0.08 : 1.0;
      final card = Rect.fromCenter(center: Offset.zero, width: w + 4, height: h + 4);
      canvas.drawRect(card, Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6));
      _drawCover(canvas, th.image, Rect.fromCenter(center: Offset.zero, width: w, height: h), alpha);
      canvas.restore();
    }
    // Refined pictures rising out of the steam.
    for (final r in s._rises) {
      if (r.life < 0) continue;
      final a = r.life / 3, e = 1 - math.pow(1 - a, 3).toDouble();
      final y = 260 - e * 300, sc = 0.35 + e * 0.75, w = 92 * sc, h = 128 * sc;
      final alpha = math.min(1.0, a * 5) * (a > 0.75 ? (1 - a) / 0.25 : 1);
      canvas.save();
      canvas.translate(r.x + math.sin(a * 5) * 10, y);
      canvas.rotate(math.sin(a * 4) * 0.06);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: w + 6, height: h + 6),
          Paint()
            ..color = AtColors.aqua.withValues(alpha: alpha)
            ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 14));
      _drawCover(canvas, r.image, Rect.fromCenter(center: Offset.zero, width: w, height: h), alpha);
      canvas.restore();
    }
  }

  void _drawCover(Canvas canvas, ui.Image img, Rect dst, double alpha) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final r = math.max(dst.width / iw, dst.height / ih);
    final cw = dst.width / r, ch = dst.height / r;
    canvas.drawImageRect(img, Rect.fromLTWH((iw - cw) / 2, (ih - ch) / 2, cw, ch), dst,
        Paint()..color = Colors.white.withValues(alpha: alpha.clamp(0, 1)));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Wood crackle and bubbling, louder when the fire is high. Both loops are synthesised
/// (tool/make_sounds.py), so there is nothing to license.
class _FireSound {
  final _fire = AudioPlayer();
  final _bubbles = AudioPlayer();
  double intensity = 0.5;
  Timer? _timer;

  Future<void> start() async {
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig(respectSilence: true).build());
      for (final p in [_fire, _bubbles]) {
        await p.setReleaseMode(ReleaseMode.loop);
      }
      await _fire.setVolume(0.5);
      await _bubbles.setVolume(0.35);
      await _fire.play(AssetSource('sounds/fire.wav'));
      await _bubbles.play(AssetSource('sounds/bubbles.wav'));
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        _fire.setVolume((0.3 + 0.45 * intensity).clamp(0, 1));
      });
    } catch (_) {
      // Sound is a nicety: never fail the screen because of it.
    }
  }

  void stop() {
    _timer?.cancel();
    _fire.dispose();
    _bubbles.dispose();
  }
}
