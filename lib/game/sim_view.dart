import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../rules/sim.dart';
import 'balance.dart' as b;
import 'up_nepa_game.dart';

const Color nightBlue = Color(0xFF0B1030);
const Color floorColor = Color(0xFF3B4474);
const Color floorLine = Color(0xFF4A548A);
const Color wallColor = Color(0xFF8A6A4A);
const Color warmYellow = Color(0xFFFFD45A);
const Color shadeColor = Color(0xFF1A1033);
const Color shadeEdge = Color(0xFF7B4DFF);
const Color heartColor = Color(0xFFFF5A6E);
const Color paleBlue = Color(0xFFB8C0FF);

/// Draws the whole game from the state of the [GameSim]. Phase 3 uses plain
/// shapes only.
///
/// Darkness is one offscreen layer: a dark sheet with holes cut out of it for
/// the torch beam and the small lights. No blurs.
class SimView extends Component with HasGameReference<UpNepaGame> {
  GameSim get sim => game.sim;

  static const Rect _area = Rect.fromLTWH(0, 0, b.worldWidth, b.worldHeight);

  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  final Paint _layer = Paint();
  final Paint _cut = Paint()..blendMode = BlendMode.dstOut;

  // Shaders are built once, centred on the origin, and moved with the canvas.
  final ui.Shader _beamCut = ui.Gradient.radial(
    Offset.zero,
    b.beamLength,
    const [Color(0xFF000000), Color(0xE6000000), Color(0x00000000)],
    const [0, 0.55, 1],
  );
  final ui.Shader _beamWarm = ui.Gradient.radial(
    Offset.zero,
    b.beamLength,
    [warmYellow.withValues(alpha: 0.22), warmYellow.withValues(alpha: 0)],
  );
  final ui.Shader _unitCut = ui.Gradient.radial(
    Offset.zero,
    1,
    const [Color(0xD9000000), Color(0x00000000)],
  );
  late final Path _beamPath = Path()
    ..moveTo(0, 0)
    ..arcTo(
      Rect.fromCircle(center: Offset.zero, radius: b.beamLength),
      -b.beamHalfAngle,
      b.beamHalfAngle * 2,
      false,
    )
    ..close();

  final TextPaint _hud = TextPaint(
    style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 22, fontWeight: FontWeight.w800),
  );
  final TextPaint _small = TextPaint(
    style: const TextStyle(color: paleBlue, fontSize: 20, fontWeight: FontWeight.w600),
  );
  final TextPaint _title = TextPaint(
    style: const TextStyle(color: warmYellow, fontSize: 76, fontWeight: FontWeight.w900, letterSpacing: 2),
  );
  final TextPaint _big = TextPaint(
    style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 44, fontWeight: FontWeight.w900),
  );

  double _time = 0;

  @override
  void update(double dt) => _time += dt;

  /// How dark the sheet is right now, 0 to 1.
  double get _darkAmount {
    switch (sim.phase) {
      case Phase.bright:
        return 0;
      case Phase.fading:
        // The bulbs die one by one, so the dark comes back in steps.
        final step = (sim.phaseTime / b.fadeTime * b.fadeSteps).floor().clamp(0, b.fadeSteps);
        return b.darkness * step / b.fadeSteps;
      case Phase.silence:
        return math.min(0.98, b.darkness + 0.04);
      default:
        return b.darkness;
    }
  }

  @override
  void render(Canvas canvas) {
    canvas.save();
    final shake = game.shakeOffset;
    canvas.translate(shake.dx, shake.dy);

    _drawFloor(canvas);
    _drawBeamWarmth(canvas);
    _drawEnemies(canvas);
    _drawBolts(canvas);
    _drawPlayer(canvas);
    _drawDarkness(canvas);
    _drawEyes(canvas);
    _drawUnits(canvas);
    _drawWave(canvas);
    canvas.restore();

    _drawHud(canvas);
    _drawMessages(canvas);
  }

  void _drawFloor(Canvas canvas) {
    _fill.color = floorColor;
    canvas.drawRect(_area, _fill);
    _stroke
      ..color = floorLine
      ..strokeWidth = 2;
    for (var x = 60.0; x < b.worldWidth; x += 60) {
      canvas.drawLine(Offset(x, b.hudHeight), Offset(x, b.worldHeight), _stroke);
    }
    for (var y = b.hudHeight; y < b.worldHeight; y += 60) {
      canvas.drawLine(Offset(0, y), Offset(b.worldWidth, y), _stroke);
    }
    // The small lights that are always on.
    _fill.color = warmYellow;
    for (final l in b.smallLights) {
      canvas.drawCircle(Offset(l[0], l[1]), 7, _fill);
    }
    _stroke
      ..color = wallColor
      ..strokeWidth = 10;
    canvas.drawRect(
      const Rect.fromLTRB(5, b.hudHeight + 5, b.worldWidth - 5, b.worldHeight - 5),
      _stroke,
    );
    if (sim.phase == Phase.bright || sim.phase == Phase.fading) {
      _fill.color = warmYellow.withValues(alpha: 0.12);
      canvas.drawRect(_area, _fill);
    }
  }

  void _drawBeamWarmth(Canvas canvas) {
    if (sim.phase == Phase.ready) return;
    canvas.save();
    canvas.translate(sim.px, sim.py);
    canvas.rotate(sim.aim);
    _fill.shader = _beamWarm;
    canvas.drawPath(_beamPath, _fill);
    _fill.shader = null;
    canvas.restore();
  }

  void _drawEnemies(Canvas canvas) {
    for (final e in sim.enemies) {
      if (!e.active) continue;
      _fill.color = e.flash > 0 ? const Color(0xFFFFFFFF) : shadeColor;
      canvas.drawCircle(Offset(e.x, e.y), e.radius, _fill);
      _stroke
        ..color = shadeEdge
        ..strokeWidth = 3;
      canvas.drawCircle(Offset(e.x, e.y), e.radius, _stroke);
    }
  }

  void _drawEyes(Canvas canvas) {
    if (sim.phase == Phase.bright) return;
    _fill.color = const Color(0xB3FFF6C8);
    for (final e in sim.enemies) {
      if (!e.active) continue;
      canvas.drawCircle(Offset(e.x - 5.5, e.y - 2), 2.4, _fill);
      canvas.drawCircle(Offset(e.x + 5.5, e.y - 2), 2.4, _fill);
    }
  }

  void _drawBolts(Canvas canvas) {
    _stroke
      ..color = warmYellow
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (final s in sim.bolts) {
      if (!s.active) continue;
      canvas.drawLine(Offset(s.x, s.y), Offset(s.x - s.vx * 0.025, s.y - s.vy * 0.025), _stroke);
    }
    _stroke.strokeCap = StrokeCap.butt;
  }

  void _drawPlayer(Canvas canvas) {
    if (sim.phase == Phase.ready) return;
    // Blink while safe after a hit.
    if (sim.safety > 0 && (_time * 12).floor().isOdd) return;
    final p = Offset(sim.px, sim.py);
    _fill.color = const Color(0xFF3DDC97);
    canvas.drawCircle(p, b.playerRadius, _fill);
    _fill.color = warmYellow;
    canvas.drawCircle(
      p + Offset(math.cos(sim.aim), math.sin(sim.aim)) * (b.playerRadius - 2),
      6,
      _fill,
    );
  }

  void _drawDarkness(Canvas canvas) {
    final dark = _darkAmount;
    if (dark <= 0) return;
    canvas.saveLayer(_area, _layer);
    _fill.color = nightBlue.withValues(alpha: dark);
    canvas.drawRect(_area, _fill);

    if (sim.phase != Phase.ready) {
      canvas.save();
      canvas.translate(sim.px, sim.py);
      _cut.shader = _unitCut;
      canvas.save();
      canvas.scale(b.playerGlowRadius);
      canvas.drawCircle(Offset.zero, 1, _cut);
      canvas.restore();
      canvas.rotate(sim.aim);
      _cut.shader = _beamCut;
      canvas.drawPath(_beamPath, _cut);
      canvas.restore();
    }

    _cut.shader = _unitCut;
    for (final l in b.smallLights) {
      canvas.save();
      canvas.translate(l[0], l[1]);
      canvas.scale(l[2]);
      canvas.drawCircle(Offset.zero, 1, _cut);
      canvas.restore();
    }
    if (sim.phase == Phase.wave) {
      _cut.shader = null;
      _cut.color = const Color(0xFF000000);
      canvas.drawCircle(const Offset(b.worldWidth / 2, b.worldHeight / 2), sim.waveRadius, _cut);
    }
    _cut.shader = null;
    canvas.restore();
  }

  void _drawUnits(Canvas canvas) {
    for (final u in sim.units) {
      if (!u.active) continue;
      // Blink before vanishing.
      final left = b.unitLifetime - u.age;
      if (left < 3 && (u.age * 8).floor().isOdd) continue;
      final bob = math.sin(_time * 6 + u.x) * 2;
      final path = Path()
        ..moveTo(u.x, u.y - 9 + bob)
        ..lineTo(u.x + 7, u.y + bob)
        ..lineTo(u.x, u.y + 9 + bob)
        ..lineTo(u.x - 7, u.y + bob)
        ..close();
      _fill.color = warmYellow;
      canvas.drawPath(path, _fill);
    }
  }

  void _drawWave(Canvas canvas) {
    if (sim.phase != Phase.wave) return;
    _stroke
      ..color = const Color(0xFFFFF6C8)
      ..strokeWidth = 14;
    canvas.drawCircle(const Offset(b.worldWidth / 2, b.worldHeight / 2), sim.waveRadius, _stroke);
  }

  void _drawHud(Canvas canvas) {
    _fill.color = nightBlue;
    canvas.drawRect(const Rect.fromLTWH(0, 0, b.worldWidth, b.hudHeight), _fill);
    if (sim.phase == Phase.ready) return;

    for (var i = 0; i < b.playerHearts; i++) {
      _fill.color = i < sim.hearts ? heartColor : const Color(0xFF3A3F66);
      canvas.drawCircle(Offset(26 + i * 30, 26), 11, _fill);
    }
    _hud.render(canvas, 'NIGHT ${sim.night}', Vector2(b.worldWidth / 2, 26), anchor: Anchor.center);
    _hud.render(canvas, '${sim.score}', Vector2(b.worldWidth - 16, 26), anchor: Anchor.centerRight);

    // The prepaid meter.
    const bar = Rect.fromLTWH(16, 50, b.worldWidth - 32, 22);
    final r = RRect.fromRectAndRadius(bar, const Radius.circular(6));
    _fill.color = const Color(0xFF1D2452);
    canvas.drawRRect(r, _fill);
    final lit = sim.phase == Phase.wave || sim.phase == Phase.bright || sim.phase == Phase.fading;
    final share = lit ? 1.0 : sim.meter / sim.meterTarget;
    if (share > 0) {
      _fill.color = warmYellow;
      canvas.save();
      canvas.clipRRect(r);
      canvas.drawRect(Rect.fromLTWH(bar.left, bar.top, bar.width * share, bar.height), _fill);
      canvas.restore();
    }
    _stroke
      ..color = paleBlue
      ..strokeWidth = 2;
    canvas.drawRRect(r, _stroke);
  }

  void _drawMessages(Canvas canvas) {
    final cx = b.worldWidth / 2;
    switch (sim.phase) {
      case Phase.ready:
        _title.render(canvas, 'UP NEPA!', Vector2(cx, 330), anchor: Anchor.center);
        _big.render(canvas, 'TAP TO PLAY', Vector2(cx, 520), anchor: Anchor.center);
        _small.render(canvas, 'Drag to move. The torch aims itself.', Vector2(cx, 580), anchor: Anchor.center);
        _small.render(canvas, 'build $buildLabel', Vector2(cx, b.worldHeight - 30), anchor: Anchor.center);
      case Phase.dark:
        if (sim.night == 1 && sim.phaseTime < 6) {
          _small.render(canvas, 'Collect units. Fill the meter.', Vector2(cx, 120), anchor: Anchor.center);
        }
      case Phase.wave:
      case Phase.bright:
        final t = sim.phase == Phase.wave ? sim.phaseTime : b.waveTime + sim.phaseTime;
        if (t < 2.6) {
          // Pops in big, then settles.
          final pop = 1 + 0.5 * math.max(0, 1 - t / 0.25);
          canvas.save();
          canvas.translate(cx, 400);
          canvas.scale(pop);
          _title.render(canvas, 'UP NEPA!', Vector2.zero(), anchor: Anchor.center);
          canvas.restore();
        } else {
          _small.render(canvas, 'Breathe…', Vector2(cx, 120), anchor: Anchor.center);
        }
      case Phase.gameOver:
        _fill.color = nightBlue.withValues(alpha: 0.7);
        canvas.drawRect(_area, _fill);
        _big.render(canvas, 'THE DARK GOT YOU', Vector2(cx, 340), anchor: Anchor.center);
        _hud.render(canvas, 'Score ${sim.score}', Vector2(cx, 420), anchor: Anchor.center);
        _hud.render(
          canvas,
          sim.nightsSurvived == 1 ? 'Survived 1 night' : 'Survived ${sim.nightsSurvived} nights',
          Vector2(cx, 460),
          anchor: Anchor.center,
        );
        if (sim.phaseTime > 0.7) {
          _big.render(canvas, 'TAP TO PLAY AGAIN', Vector2(cx, 580), anchor: Anchor.center);
        }
      default:
        break;
    }
    if (game.runPaused && sim.phase != Phase.ready && sim.phase != Phase.gameOver) {
      _fill.color = nightBlue.withValues(alpha: 0.7);
      canvas.drawRect(_area, _fill);
      _big.render(canvas, 'PAUSED', Vector2(cx, 420), anchor: Anchor.center);
      _small.render(canvas, 'Tap, or press P, to carry on', Vector2(cx, 480), anchor: Anchor.center);
    }
  }
}
