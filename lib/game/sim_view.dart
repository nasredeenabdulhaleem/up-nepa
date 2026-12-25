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
import 'platform.dart';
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

/// Draws the whole game from the state of the [GameSim]. Plain shapes only
/// until phase 5.
///
/// Darkness is one offscreen layer: a dark sheet with holes cut out of it for
/// the torch beam and the small lights. No blurs.
///
/// The strip just below the HUD (y 84 to 150) is laid out like this, and
/// every layer keeps to it:
///  * y 90 to 110, left: the row of owned upgrades (upgrade layer).
///  * y 90 to 110, right: first-time hints about items (item layer).
///  * y 114 to 150, centre: the boss's name and health bar (boss layer), or,
///    when there is no boss, one short line from this class.
class SimView extends Component with HasGameReference<UpNepaGame> {
  GameSim get sim => game.sim;

  /// Drawn in this order. Taps are offered in the reverse order.
  final List<ViewLayer> layers = [ItemLayer(), EnemyLayer(), BossLayer(), UpgradeLayer(), DebugLayer()];

  /// HUD regions. The meter is drawn by this class; the battery gauge by the
  /// item layer.
  static const Rect meterBar = Rect.fromLTWH(16, 50, 390, 22);
  static const Rect batteryBar = Rect.fromLTWH(418, 50, 106, 22);

  /// Where the centre line of the strip below the HUD goes (see above).
  static const double stripLineY = 130;

  static const Rect _area = Rect.fromLTWH(0, 0, b.worldWidth, b.worldHeight);
  static final RRect _meterShape = RRect.fromRectAndRadius(meterBar, const Radius.circular(6));

  static const Color _warnColor = Color(0xFFFF5A3D);
  static const Color _warnFaint = Color(0x33FF5A3D);
  static const Color _warnLine = Color(0x40FF5A3D);
  static const Color _warnFill = Color(0x73FF5A3D);
  static const Color _warnLineFill = Color(0x99FF5A3D);
  static const Color _brightWash = Color(0x1FFFD45A);
  static const Color _dimSheet = Color(0xB30B1030);

  /// One unit, centred on the origin.
  static final Path _unitShape = Path()
    ..moveTo(0, -9)
    ..lineTo(7, 0)
    ..lineTo(0, 9)
    ..lineTo(-7, 0)
    ..close();

  // Fixed places for text, made once.
  static const double _cx = b.worldWidth / 2;
  final Vector2 _nightAt = Vector2(_cx, 26);
  final Vector2 _scoreAt = Vector2(b.worldWidth - 16, 26);
  final Vector2 _stripAt = Vector2(_cx, stripLineY);
  final Vector2 _at = Vector2.zero();
  final Vector2 _zero = Vector2.zero();

  // HUD words, rebuilt only when the number behind them changes.
  int _nightShown = -1, _scoreShown = -1, _survivedShown = -1;
  String _nightLabel = '', _scoreLabel = '', _gameOverScore = '', _survivedLabel = '';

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

  /// For a headline too long for [bigText] ("CLICK OR PRESS SPACE").
  final TextPaint _wideText = TextPaint(
    style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 36, fontWeight: FontWeight.w900),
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
    _drawPlayer(canvas);
    _drawDarkness(canvas);
    for (final l in layers) {
      l.over(canvas, this);
    }
    // Sparks glow: they are drawn on top of the darkness so they can be
    // seen, and dodged, anywhere.
    _drawSparks(canvas);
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
      fill.color = _brightWash;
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
      const c = _warnColor;
      if (t.line) {
        stroke
          ..color = _warnLine
          ..strokeWidth = t.size
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(t.x, t.y), Offset(t.x2, t.y2), stroke);
        stroke.color = _warnLineFill;
        canvas.drawLine(
          Offset(t.x, t.y),
          Offset(t.x + (t.x2 - t.x) * share, t.y + (t.y2 - t.y) * share),
          stroke,
        );
        stroke.strokeCap = StrokeCap.butt;
      } else {
        fill.color = _warnFaint;
        canvas.drawCircle(Offset(t.x, t.y), t.size, fill);
        fill.color = _warnFill;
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
    fill.color = warmYellow;
    for (final u in sim.units) {
      if (!u.active) continue;
      // Blink before vanishing.
      final left = b.unitLifetime - u.age;
      if (left < 3 && (u.age * 8).floor().isOdd) continue;
      final bob = math.sin(time * 6 + u.x) * 2;
      canvas.save();
      canvas.translate(u.x, u.y + bob);
      canvas.drawPath(_unitShape, fill);
      canvas.restore();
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
    if (sim.night != _nightShown) {
      _nightShown = sim.night;
      // After the first boss the run is in overtime, and the HUD says so.
      _nightLabel = sim.overtime ? 'OVERTIME ${sim.night}' : 'NIGHT ${sim.night}';
    }
    if (sim.score != _scoreShown) {
      _scoreShown = sim.score;
      _scoreLabel = '${sim.score}';
      _gameOverScore = 'Score ${sim.score}';
    }
    hudText.render(canvas, _nightLabel, _nightAt, anchor: Anchor.center);
    hudText.render(canvas, _scoreLabel, _scoreAt, anchor: Anchor.centerRight);

    // The prepaid meter.
    const bar = meterBar;
    final r = _meterShape;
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

  void _text(Canvas canvas, TextPaint paint, String text, double x, double y) {
    _at.setValues(x, y);
    paint.render(canvas, text, _at, anchor: Anchor.center);
  }

  void _drawMessages(Canvas canvas) {
    const cx = _cx;
    final paused = game.runPaused && sim.phase != Phase.ready && sim.phase != Phase.gameOver;
    if (paused) {
      // The pause screen stands alone: no title, no cards, no other words
      // underneath it.
      fill.color = _dimSheet;
      canvas.drawRect(_area, fill);
      _text(canvas, bigText, 'PAUSED', cx, 420);
      _text(canvas, smallText, onComputer ? 'Click, or press P, to carry on' : 'Tap to carry on', cx, 480);
      return;
    }
    switch (sim.phase) {
      case Phase.ready:
        _text(canvas, titleText, 'UP NEPA!', cx, 330);
        if (onComputer) {
          _text(canvas, _wideText, 'CLICK OR PRESS SPACE', cx, 520);
          _text(canvas, smallText, 'WASD or arrows to move. Mouse aims.', cx, 580);
        } else {
          _text(canvas, bigText, 'TAP TO PLAY', cx, 520);
          _text(canvas, smallText, 'Drag to move. The torch aims itself.', cx, 580);
        }
        _text(canvas, smallText, 'build $buildLabel', cx, b.worldHeight - 30);
      case Phase.dark:
        // One short line in the strip below the HUD. The boss's name and
        // bar use the same place, so nothing is said while it is here.
        if (sim.bossRules.boss != null) break;
        if (sim.night == 1 && sim.phaseTime < 6) {
          smallText.render(canvas, 'Collect units. Fill the meter.', _stripAt, anchor: Anchor.center);
        } else if (sim.night == b.bossFirstNight + 1 && sim.phaseTime < 4) {
          hudText.render(canvas, 'OVERTIME! How long can you last?', _stripAt, anchor: Anchor.center);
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
          titleText.render(canvas, 'UP NEPA!', _zero, anchor: Anchor.center);
          canvas.restore();
        } else {
          smallText.render(canvas, 'Breathe…', _stripAt, anchor: Anchor.center);
        }
      case Phase.gameOver:
        fill.color = _dimSheet;
        canvas.drawRect(_area, fill);
        if (sim.nightsSurvived != _survivedShown) {
          _survivedShown = sim.nightsSurvived;
          _survivedLabel = sim.nightsSurvived == 1 ? 'Survived 1 night' : 'Survived ${sim.nightsSurvived} nights';
        }
        _text(canvas, bigText, 'THE DARK GOT YOU', cx, 340);
        _text(canvas, hudText, _gameOverScore, cx, 420);
        _text(canvas, hudText, _survivedLabel, cx, 460);
        if (sim.phaseTime > b.gameOverLock) {
          if (onComputer) {
            _text(canvas, _wideText, 'CLICK OR PRESS SPACE', cx, 580);
            _text(canvas, smallText, 'to play again', cx, 626);
          } else {
            _text(canvas, bigText, 'TAP TO PLAY AGAIN', cx, 580);
          }
        }
      default:
        break;
    }
  }
}
