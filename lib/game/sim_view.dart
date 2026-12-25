import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../rules/sim.dart';
import 'balance.dart' as b;
import 'layers/boss_layer.dart';
import 'layers/debug_layer.dart';
import 'layers/enemy_layer.dart';
import 'layers/item_layer.dart';
import 'layers/upgrade_layer.dart';
import 'layers/view_layer.dart';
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

  /// Drawn in this order. Taps are offered in the reverse order.
  final List<ViewLayer> layers = [ItemLayer(), EnemyLayer(), BossLayer(), UpgradeLayer(), DebugLayer()];

  /// HUD regions. The meter is drawn by this class; the battery gauge by the
  /// item layer.
  static const Rect meterBar = Rect.fromLTWH(16, 50, 390, 22);
  static const Rect batteryBar = Rect.fromLTWH(418, 50, 106, 22);

  static const Rect _area = Rect.fromLTWH(0, 0, b.worldWidth, b.worldHeight);

  final Paint fill = Paint();
  final Paint stroke = Paint()..style = PaintingStyle.stroke;
  final Paint _layer = Paint();
  final Paint cutPaint = Paint()..blendMode = BlendMode.dstOut;

  // Shaders are built once, centred on the origin, and moved with the canvas.
  final ui.Shader _beamCut = ui.Gradient.radial(
    Offset.zero,
    1,
    const [Color(0xFF000000), Color(0xE6000000), Color(0x00000000)],
    const [0, 0.55, 1],
  );
  final ui.Shader _beamWarm = ui.Gradient.radial(
    Offset.zero,
    1,
    [warmYellow.withValues(alpha: 0.22), warmYellow.withValues(alpha: 0)],
  );
  final ui.Shader _unitCut = ui.Gradient.radial(
    Offset.zero,
    1,
    const [Color(0xD9000000), Color(0x00000000)],
  );
  // The beam is drawn at radius 1 and scaled, so it can grow and shrink.
  Path _beamPath = Path();
  double _beamPathAngle = -1;

  Path get _beam {
    final half = sim.beamHalfAngle;
    if (half != _beamPathAngle) {
      _beamPathAngle = half;
      _beamPath = Path()
        ..moveTo(0, 0)
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: 1), -half, half * 2, false)
        ..close();
    }
    return _beamPath;
  }

  /// Open a soft round hole in the darkness. Only valid inside
  /// [ViewLayer.cut].
  void cutLight(Canvas canvas, double x, double y, double radius) {
    cutPaint.shader = _unitCut;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(radius);
    canvas.drawCircle(Offset.zero, 1, cutPaint);
    canvas.restore();
    cutPaint.shader = null;
  }

  final TextPaint hudText = TextPaint(
    style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 22, fontWeight: FontWeight.w800),
  );
  final TextPaint smallText = TextPaint(
    style: const TextStyle(color: paleBlue, fontSize: 20, fontWeight: FontWeight.w600),
  );
  final TextPaint titleText = TextPaint(
    style: const TextStyle(color: warmYellow, fontSize: 76, fontWeight: FontWeight.w900, letterSpacing: 2),
  );
  final TextPaint bigText = TextPaint(
    style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 44, fontWeight: FontWeight.w900),
  );

  double time = 0;

  @override
  void update(double dt) {
    time += dt;
    for (final l in layers) {
      l.update(dt);
    }
  }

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
    for (final l in layers) {
      l.under(canvas, this);
    }
    _drawBolts(canvas);
    _drawSparks(canvas);
    _drawPlayer(canvas);
    _drawDarkness(canvas);
    for (final l in layers) {
      l.over(canvas, this);
    }
    _drawUnits(canvas);
    _drawTelegraphs(canvas);
    _drawWave(canvas);
    canvas.restore();

    _drawHud(canvas);
    for (final l in layers) {
      l.hud(canvas, this);
    }
    _drawMessages(canvas);
    for (final l in layers) {
      l.overlay(canvas, this);
    }
  }

  void _drawFloor(Canvas canvas) {
    fill.color = floorColor;
    canvas.drawRect(_area, fill);
    stroke
      ..color = floorLine
      ..strokeWidth = 2;
    for (var x = 60.0; x < b.worldWidth; x += 60) {
      canvas.drawLine(Offset(x, b.hudHeight), Offset(x, b.worldHeight), stroke);
    }
    for (var y = b.hudHeight; y < b.worldHeight; y += 60) {
      canvas.drawLine(Offset(0, y), Offset(b.worldWidth, y), stroke);
    }
    // The small lights that are always on.
    fill.color = warmYellow;
    for (final l in b.smallLights) {
      canvas.drawCircle(Offset(l[0], l[1]), 7, fill);
    }
    stroke
      ..color = wallColor
      ..strokeWidth = 10;
    canvas.drawRect(
      const Rect.fromLTRB(5, b.hudHeight + 5, b.worldWidth - 5, b.worldHeight - 5),
      stroke,
    );
    if (sim.phase == Phase.bright || sim.phase == Phase.fading) {
      fill.color = warmYellow.withValues(alpha: 0.12);
      canvas.drawRect(_area, fill);
    }
  }

  void _drawBeamWarmth(Canvas canvas) {
    if (sim.phase == Phase.ready) return;
    canvas.save();
    canvas.translate(sim.px, sim.py);
    canvas.rotate(sim.aim);
    canvas.scale(sim.beamLength);
    fill.shader = _beamWarm;
    fill.color = Color.fromRGBO(0, 0, 0, sim.beamBrightness);
    canvas.drawPath(_beam, fill);
    fill.shader = null;
    canvas.restore();
  }

  void _drawSparks(Canvas canvas) {
    for (final p in sim.sparks) {
      if (!p.active) continue;
      fill.color = const Color(0xFFFF8A3D);
      canvas.drawCircle(Offset(p.x, p.y), p.radius, fill);
      fill.color = const Color(0xFFFFF6C8);
      canvas.drawCircle(Offset(p.x, p.y), p.radius * 0.5, fill);
    }
  }

  /// Warnings are drawn on top of the darkness: an attack must never come
  /// out of nowhere. The shape fills up as the attack gets closer.
  void _drawTelegraphs(Canvas canvas) {
    for (final t in sim.telegraphs) {
      if (!t.active) continue;
      final share = (t.age / t.duration).clamp(0.0, 1.0);
      const c = Color(0xFFFF5A3D);
      if (t.line) {
        stroke
          ..color = c.withValues(alpha: 0.25)
          ..strokeWidth = t.size
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(t.x, t.y), Offset(t.x2, t.y2), stroke);
        stroke.color = c.withValues(alpha: 0.6);
        canvas.drawLine(
          Offset(t.x, t.y),
          Offset(t.x + (t.x2 - t.x) * share, t.y + (t.y2 - t.y) * share),
          stroke,
        );
        stroke.strokeCap = StrokeCap.butt;
      } else {
        fill.color = c.withValues(alpha: 0.2);
        canvas.drawCircle(Offset(t.x, t.y), t.size, fill);
        fill.color = c.withValues(alpha: 0.45);
        canvas.drawCircle(Offset(t.x, t.y), t.size * share, fill);
        stroke
          ..color = c
          ..strokeWidth = 3;
        canvas.drawCircle(Offset(t.x, t.y), t.size, stroke);
      }
    }
  }

  void _drawBolts(Canvas canvas) {
    stroke
      ..color = warmYellow
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (final s in sim.bolts) {
      if (!s.active) continue;
      canvas.drawLine(Offset(s.x, s.y), Offset(s.x - s.vx * 0.025, s.y - s.vy * 0.025), stroke);
    }
    stroke.strokeCap = StrokeCap.butt;
  }

  void _drawPlayer(Canvas canvas) {
    if (sim.phase == Phase.ready) return;
    // Blink while safe after a hit.
    if (sim.safety > 0 && (time * 12).floor().isOdd) return;
    final p = Offset(sim.px, sim.py);
    fill.color = const Color(0xFF3DDC97);
    canvas.drawCircle(p, b.playerRadius, fill);
    fill.color = warmYellow;
    canvas.drawCircle(
      p + Offset(math.cos(sim.aim), math.sin(sim.aim)) * (b.playerRadius - 2),
      6,
      fill,
    );
  }

  void _drawDarkness(Canvas canvas) {
    final dark = _darkAmount;
    if (dark <= 0) return;
    canvas.saveLayer(_area, _layer);
    fill.color = nightBlue.withValues(alpha: dark);
    canvas.drawRect(_area, fill);

    if (sim.phase != Phase.ready) {
      canvas.save();
      canvas.translate(sim.px, sim.py);
      cutPaint.shader = _unitCut;
      canvas.save();
      canvas.scale(b.playerGlowRadius);
      canvas.drawCircle(Offset.zero, 1, cutPaint);
      canvas.restore();
      canvas.rotate(sim.aim);
      canvas.scale(sim.beamLength);
      cutPaint.shader = _beamCut;
      cutPaint.color = Color.fromRGBO(0, 0, 0, sim.beamBrightness);
      canvas.drawPath(_beam, cutPaint);
      cutPaint.color = const Color(0xFF000000);
      canvas.restore();
    }
    cutPaint.shader = null;
    for (final l in layers) {
      l.cut(canvas, this);
    }

    cutPaint.shader = _unitCut;
    for (final l in b.smallLights) {
      canvas.save();
      canvas.translate(l[0], l[1]);
      canvas.scale(l[2]);
      canvas.drawCircle(Offset.zero, 1, cutPaint);
      canvas.restore();
    }
    if (sim.phase == Phase.wave) {
      cutPaint.shader = null;
      cutPaint.color = const Color(0xFF000000);
      canvas.drawCircle(const Offset(b.worldWidth / 2, b.worldHeight / 2), sim.waveRadius, cutPaint);
    }
    cutPaint.shader = null;
    canvas.restore();
  }

  void _drawUnits(Canvas canvas) {
    for (final u in sim.units) {
      if (!u.active) continue;
      // Blink before vanishing.
      final left = b.unitLifetime - u.age;
      if (left < 3 && (u.age * 8).floor().isOdd) continue;
      final bob = math.sin(time * 6 + u.x) * 2;
      final path = Path()
        ..moveTo(u.x, u.y - 9 + bob)
        ..lineTo(u.x + 7, u.y + bob)
        ..lineTo(u.x, u.y + 9 + bob)
        ..lineTo(u.x - 7, u.y + bob)
        ..close();
      fill.color = warmYellow;
      canvas.drawPath(path, fill);
    }
  }

  void _drawWave(Canvas canvas) {
    if (sim.phase != Phase.wave) return;
    stroke
      ..color = const Color(0xFFFFF6C8)
      ..strokeWidth = 14;
    canvas.drawCircle(const Offset(b.worldWidth / 2, b.worldHeight / 2), sim.waveRadius, stroke);
  }

  void _drawHud(Canvas canvas) {
    fill.color = nightBlue;
    canvas.drawRect(const Rect.fromLTWH(0, 0, b.worldWidth, b.hudHeight), fill);
    if (sim.phase == Phase.ready) return;

    for (var i = 0; i < b.playerHearts; i++) {
      fill.color = i < sim.hearts ? heartColor : const Color(0xFF3A3F66);
      canvas.drawCircle(Offset(26 + i * 30, 26), 11, fill);
    }
    hudText.render(canvas, 'NIGHT ${sim.night}', Vector2(b.worldWidth / 2, 26), anchor: Anchor.center);
    hudText.render(canvas, '${sim.score}', Vector2(b.worldWidth - 16, 26), anchor: Anchor.centerRight);

    // The prepaid meter.
    const bar = meterBar;
    final r = RRect.fromRectAndRadius(bar, const Radius.circular(6));
    fill.color = const Color(0xFF1D2452);
    canvas.drawRRect(r, fill);
    final lit = sim.phase == Phase.wave || sim.phase == Phase.bright || sim.phase == Phase.fading;
    final share = lit ? 1.0 : sim.meter / sim.meterTarget;
    if (share > 0) {
      fill.color = warmYellow;
      canvas.save();
      canvas.clipRRect(r);
      canvas.drawRect(Rect.fromLTWH(bar.left, bar.top, bar.width * share, bar.height), fill);
      canvas.restore();
    }
    stroke
      ..color = paleBlue
      ..strokeWidth = 2;
    canvas.drawRRect(r, stroke);
  }

  void _drawMessages(Canvas canvas) {
    final cx = b.worldWidth / 2;
    switch (sim.phase) {
      case Phase.ready:
        titleText.render(canvas, 'UP NEPA!', Vector2(cx, 330), anchor: Anchor.center);
        bigText.render(canvas, 'TAP TO PLAY', Vector2(cx, 520), anchor: Anchor.center);
        smallText.render(canvas, 'Drag to move. The torch aims itself.', Vector2(cx, 580), anchor: Anchor.center);
        smallText.render(canvas, 'build $buildLabel', Vector2(cx, b.worldHeight - 30), anchor: Anchor.center);
      case Phase.dark:
        if (sim.night == 1 && sim.phaseTime < 6) {
          smallText.render(canvas, 'Collect units. Fill the meter.', Vector2(cx, 120), anchor: Anchor.center);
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
          titleText.render(canvas, 'UP NEPA!', Vector2.zero(), anchor: Anchor.center);
          canvas.restore();
        } else {
          smallText.render(canvas, 'Breathe…', Vector2(cx, 120), anchor: Anchor.center);
        }
      case Phase.gameOver:
        fill.color = nightBlue.withValues(alpha: 0.7);
        canvas.drawRect(_area, fill);
        bigText.render(canvas, 'THE DARK GOT YOU', Vector2(cx, 340), anchor: Anchor.center);
        hudText.render(canvas, 'Score ${sim.score}', Vector2(cx, 420), anchor: Anchor.center);
        hudText.render(
          canvas,
          sim.nightsSurvived == 1 ? 'Survived 1 night' : 'Survived ${sim.nightsSurvived} nights',
          Vector2(cx, 460),
          anchor: Anchor.center,
        );
        if (sim.phaseTime > 0.7) {
          bigText.render(canvas, 'TAP TO PLAY AGAIN', Vector2(cx, 580), anchor: Anchor.center);
        }
      default:
        break;
    }
    if (game.runPaused && sim.phase != Phase.ready && sim.phase != Phase.gameOver) {
      fill.color = nightBlue.withValues(alpha: 0.7);
      canvas.drawRect(_area, fill);
      bigText.render(canvas, 'PAUSED', Vector2(cx, 420), anchor: Anchor.center);
      smallText.render(canvas, 'Tap, or press P, to carry on', Vector2(cx, 480), anchor: Anchor.center);
    }
  }
}
