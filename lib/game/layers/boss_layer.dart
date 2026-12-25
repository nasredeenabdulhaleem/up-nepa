import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../rules/boss_rules.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

/// Draws The Transformer and its health bar.
///
/// The boss is a big grey box with cooling fins down its sides and two
/// insulator horns on top. Each wind-up has its own pose and colour:
/// orange and lifted off the ground for the slam, yellow with arcs between
/// the horns for the sparks, purple with the horns spread for the summon.
class BossLayer extends ViewLayer {
  static const Color _grey = Color(0xFF8E96A3);
  static const Color _angryGrey = Color(0xFFB98484);
  static const Color _dark = Color(0xFF2C3240);
  static const Color _fin = Color(0xFF5D6676);
  static const Color _slamColor = Color(0xFFE8703A);
  static const Color _sparkColor = Color(0xFFF4DC55);
  static const Color _summonColor = Color(0xFF8E6BE8);
  static const Color _ceramic = Color(0xFFEDE4CF);
  static const Color _arcColor = Color(0xFFC8F2FF);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _hot = Color(0xFFE0452B);
  static const Color _hotText = Color(0xFFFF9A3D);

  /// The top of the drawing above the boss's middle (the horn tips), and how
  /// high a slam lifts it.
  static const double _reach = 88, _slamLift = 30;

  /// The name and the health bar sit in the lower part of the strip below
  /// the HUD (see [SimView]), clear of the row of owned upgrades above them.
  static const double _barBottom = 148;
  static const Rect _bar = Rect.fromLTRB(120, 134, 420, _barBottom);
  static const double _nameY = 122;

  static const Rect _box = Rect.fromLTRB(-42, -44, 42, 52);
  static final RRect _boxR = RRect.fromRectAndRadius(_box, const Radius.circular(8));
  static final RRect _barR = RRect.fromRectAndRadius(_bar, const Radius.circular(5));
  static const double _feetY = 58;
  static const double _hornX = 24, _hornY = -50, _hornTop = -32;

  final Path _path = Path();
  final Vector2 _at = Vector2.zero();
  final TextPaint _name = TextPaint(
    style: const TextStyle(color: _white, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 2),
  );
  final TextPaint _hotName = TextPaint(
    style: const TextStyle(color: _hotText, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 2),
  );

  // The pose for this frame, worked out once and used by every pass.
  bool _visible = false, _dying = false, _angry = false, _flash = false, _hit = false;

  /// View times for the hit tint: when the current one ends, and when the
  /// next may start.
  double _tintUntil = -1, _tintNext = -1;

  /// How hot it is running, 0 to 1 (see [BossRules.overheat]).
  double _heat = 0;
  int _state = BossRules.idle;
  double _x = 0, _y = 0, _groundX = 0, _groundY = 0, _lift = 0, _sx = 1, _sy = 1, _wind = 0;

  void _pose(SimView v) {
    final sim = v.sim;
    final rules = sim.bossRules;
    final e = rules.boss;
    _visible = _dying = _flash = _hit = false;
    _heat = 0;
    _lift = 0;
    _sx = _sy = 1;
    if (e != null && e.active) {
      _visible = true;
      _state = e.state;
      _wind = rules.windUp;
      _angry = rules.angry;
      _heat = rules.overheat;
      // A hit tints the outline for a moment. Steady fire shows as a slow
      // pulse, never a strobe.
      if (e.flash > 0 && v.time >= _tintNext) {
        _tintUntil = v.time + b.bossHitTintTime;
        _tintNext = v.time + b.bossHitTintGap;
      }
      _hit = v.time < _tintUntil;
      _groundX = _x = e.x;
      _groundY = _y = e.y;
      if (_state == BossRules.slamWind) {
        // It heaves itself off the ground, then drops.
        _lift = _slamLift * _wind * (2 - _wind);
        _y -= _lift;
      }
      if (e.wobble > 0) {
        final k = (e.wobble / b.bossSlamSquashTime).clamp(0.0, 1.0);
        _sx = 1 + 0.16 * k;
        _sy = 1 - 0.22 * k;
      }
      if (_angry) {
        _x += math.sin(v.time * 61) * 1.6;
        _y += math.cos(v.time * 53) * 1.2;
      }
    } else if (sim.hugeUpNepa && sim.phase == Phase.silence) {
      // The hush before the blast: it swells and goes white.
      final k = (sim.phaseTime / b.silenceTime).clamp(0.0, 1.0);
      _visible = _dying = true;
      _state = BossRules.idle;
      _wind = k;
      _angry = true;
      _flash = k > 0.55;
      _groundX = rules.lastX;
      _groundY = rules.lastY;
      _x = rules.lastX + math.sin(v.time * 90) * 3;
      _y = rules.lastY;
      _sx = _sy = 1 + 0.3 * k;
    }
  }

  /// Moves the canvas so the boss can be drawn around the origin. Squashes
  /// from the feet.
  void _enter(Canvas canvas) {
    canvas.save();
    canvas.translate(_x, _y + _feetY);
    canvas.scale(_sx, _sy);
    canvas.translate(0, -_feetY);
  }

  Color? get _tint {
    switch (_state) {
      case BossRules.slamWind:
        return _slamColor;
      case BossRules.sparkWind:
        return _sparkColor;
      case BossRules.summonWind:
        return _summonColor;
      default:
        return null;
    }
  }

  @override
  void ground(Canvas canvas, SimView v) {
    _pose(v);
    final sim = v.sim;
    if (!_visible) {
      if (sim.hugeUpNepa && (sim.phase == Phase.wave || sim.phase == Phase.bright || sim.phase == Phase.fading)) {
        _drawWreck(canvas, v);
      }
      return;
    }
    // Shadow on the ground: smaller while it is in the air.
    final shadow = 1 - _lift / 90;
    v.fill.color = const Color(0x66000000);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(_groundX, _groundY + _feetY - 2), width: 104 * shadow, height: 22 * shadow),
      v.fill,
    );

    _enter(canvas);
    final tint = _tint;
    Color body;
    if (_flash) {
      body = _white;
    } else if (tint != null) {
      body = Color.lerp(_grey, tint, 0.35 + 0.65 * _wind)!;
    } else if (_angry) {
      body = Color.lerp(_grey, _angryGrey, 0.5 + 0.5 * math.sin(v.time * 9))!;
    } else {
      body = _grey;
    }
    // Overheating: the whole box goes red, more and more.
    if (_heat > 0 && !_flash) body = Color.lerp(body, _hot, 0.25 + 0.55 * _heat)!;

    // Feet.
    v.fill.color = _dark;
    canvas.drawRect(const Rect.fromLTRB(-32, 50, -16, _feetY), v.fill);
    canvas.drawRect(const Rect.fromLTRB(16, 50, 32, _feetY), v.fill);

    // Cooling fins down both sides.
    v.fill.color = _flash ? _white : _fin;
    canvas.drawRect(const Rect.fromLTRB(-54, -28, -40, 42), v.fill);
    canvas.drawRect(const Rect.fromLTRB(40, -28, 54, 42), v.fill);
    v.stroke
      ..color = _dark
      ..strokeWidth = 3;
    for (var y = -20.0; y <= 36; y += 11) {
      canvas.drawLine(Offset(-54, y), Offset(-42, y), v.stroke);
      canvas.drawLine(Offset(42, y), Offset(54, y), v.stroke);
    }

    // The two insulator horns. They spread wide when it calls for help.
    final spread = _state == BossRules.summonWind ? 0.5 * _wind : (_angry ? 0.12 : 0.0);
    _drawHorn(canvas, v, -1, spread);
    _drawHorn(canvas, v, 1, spread);

    // The box and its lid.
    v.fill.color = body;
    canvas.drawRRect(_boxR, v.fill);
    v.stroke
      ..color = _hit ? _white : _dark
      ..strokeWidth = 4;
    canvas.drawRRect(_boxR, v.stroke);
    v.stroke.color = _dark;
    v.fill.color = _dark;
    canvas.drawRect(const Rect.fromLTRB(-47, -52, 47, -42), v.fill);

    // Angry face: eye sockets, brows, and a jagged mouth that opens wider
    // as it winds up.
    canvas.drawCircle(const Offset(-17, -12), 10, v.fill);
    canvas.drawCircle(const Offset(17, -12), 10, v.fill);
    v.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final brow = _angry ? -34.0 : -31.0;
    canvas.drawLine(Offset(-32, brow), const Offset(-7, -21), v.stroke);
    canvas.drawLine(Offset(32, brow), const Offset(7, -21), v.stroke);
    final open = 4 + 7 * (_state == BossRules.idle || _state == BossRules.entering ? (_angry ? 0.6 : 0.0) : _wind);
    _path.reset();
    _path.moveTo(-26, 20);
    for (var i = 1; i <= 8; i++) {
      _path.lineTo(-26 + i * 6.5, i.isOdd ? 20 + open : 20);
    }
    v.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_path, v.stroke);
    v.stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;

    // The danger plate.
    v.fill.color = _sparkColor;
    canvas.drawRect(const Rect.fromLTRB(-11, 34, 11, 47), v.fill);
    _path.reset();
    _path
      ..moveTo(3, 35)
      ..lineTo(-4, 41.5)
      ..lineTo(1, 41.5)
      ..lineTo(-3, 46)
      ..lineTo(5, 39.5)
      ..lineTo(0, 39.5)
      ..close();
    v.fill.color = _dark;
    canvas.drawPath(_path, v.fill);
    canvas.restore();
  }

  void _drawHorn(Canvas canvas, SimView v, double side, double spread) {
    canvas.save();
    canvas.translate(_hornX * side, _hornY);
    canvas.rotate((0.22 + spread) * side);
    v.stroke
      ..color = _dark
      ..strokeWidth = 5;
    canvas.drawLine(Offset.zero, const Offset(0, _hornTop), v.stroke);
    v.fill.color = _flash ? _white : _ceramic;
    for (var i = 0; i < 3; i++) {
      canvas.drawOval(Rect.fromCenter(center: Offset(0, -7.0 - i * 8), width: 20.0 - i * 3, height: 7), v.fill);
    }
    v.fill.color = _dark;
    canvas.drawCircle(const Offset(0, _hornTop), 4, v.fill);
    canvas.restore();
  }

  /// What is left after the final blast: a scorch mark and a few bits.
  void _drawWreck(Canvas canvas, SimView v) {
    final r = v.sim.bossRules;
    v.fill.color = const Color(0x8C15151C);
    canvas.drawOval(Rect.fromCenter(center: Offset(r.lastX, r.lastY + 20), width: 150, height: 96), v.fill);
    v.fill.color = _fin;
    canvas.drawRect(Rect.fromLTWH(r.lastX - 40, r.lastY + 26, 34, 12), v.fill);
    canvas.drawRect(Rect.fromLTWH(r.lastX + 12, r.lastY + 2, 22, 16), v.fill);
    v.fill.color = _ceramic;
    canvas.drawOval(Rect.fromCenter(center: Offset(r.lastX + 44, r.lastY + 40), width: 18, height: 8), v.fill);
    canvas.drawOval(Rect.fromCenter(center: Offset(r.lastX - 52, r.lastY + 4), width: 16, height: 7), v.fill);
  }

  @override
  void cut(Canvas canvas, SimView v) {
    if (!_visible) return;
    // It crackles with its own light, so it can be seen in the dark.
    var radius = b.bossLightRadius * (1 + 0.05 * math.sin(v.time * 23) + 0.03 * math.sin(v.time * 57));
    if (_dying) radius *= 1 + 1.2 * _wind;
    if (_state == BossRules.sparkWind) radius *= 1 + 0.2 * _wind;
    v.cutLight(canvas, _x, _y, radius);
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (sim.hugeUpNepa && sim.phase == Phase.wave) _drawBlast(canvas, v);
    if (!_visible) return;
    _enter(canvas);

    // Glowing eyes that follow the player.
    final Color eye;
    if (_state == BossRules.summonWind) {
      eye = _summonColor;
    } else if (_state == BossRules.slamWind || _angry) {
      eye = const Color(0xFFFF5A3D);
    } else {
      eye = warmYellow;
    }
    // Smoke pours off the lid when it overheats, thicker the hotter it is.
    if (_heat > 0 && !_dying) {
      final puffs = 3 + (_heat * 3).round();
      for (var i = 0; i < puffs; i++) {
        final p = (v.time * 0.8 + i / puffs) % 1;
        v.fill.color = Color.fromRGBO(210, 205, 200, (1 - p) * (0.35 + 0.35 * _heat));
        // It stays below the top of the horns, so it never covers the bar.
        canvas.drawCircle(Offset(-30.0 + (i * 23) % 60 + math.sin(v.time * 2 + i) * 4, -56 - p * 22), 4 + p * 6, v.fill);
      }
    }

    final dx = sim.px - _x, dy = sim.py - _y;
    final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
    final lookX = dx / d * 3, lookY = dy / d * 3;
    v.fill.color = eye;
    canvas.drawCircle(const Offset(-17, -12), 7, v.fill);
    canvas.drawCircle(const Offset(17, -12), 7, v.fill);
    v.fill.color = _dark;
    canvas.drawCircle(Offset(-17 + lookX, -12 + lookY), 2.8, v.fill);
    canvas.drawCircle(Offset(17 + lookX, -12 + lookY), 2.8, v.fill);

    // Electric arcs. A lazy crackle between the horns when idle; a storm
    // while it winds up.
    v.stroke
      ..color = _arcColor
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round;
    const tipY = _hornY + _hornTop;
    switch (_state) {
      case BossRules.sparkWind:
        final n = 2 + (_wind * 4).floor();
        for (var i = 0; i < n; i++) {
          _arc(canvas, v, -_hornX - 6, tipY, _hornX + 6, tipY, 9 + 5.0 * i, i * 1.7);
        }
        // Sparks gathering round it, about to fly.
        v.fill.color = _sparkColor;
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4 + v.time * 3;
          final r = 78 - 24 * _wind;
          canvas.drawCircle(Offset(math.cos(a) * r, math.sin(a) * r), 3 + 2 * _wind, v.fill);
        }
      case BossRules.slamWind:
        // Arcs down to the ground it is about to hit.
        _arc(canvas, v, -44, 40, -58, _feetY + _lift, 7, 0.3);
        _arc(canvas, v, 44, 40, 58, _feetY + _lift, 7, 2.1);
      case BossRules.summonWind:
        // Dark wisps rise from the horns: a call over the fence.
        v.fill.color = _summonColor;
        for (var i = 0; i < 6; i++) {
          final side = i.isEven ? -1.0 : 1.0;
          final t = (v.time * 1.4 + i * 0.37) % 1;
          canvas.drawCircle(
            Offset(side * (_hornX + 14 + 26 * _wind) + math.sin(v.time * 5 + i) * 5, tipY - 4 - t * 44),
            5 * (1 - t) + 1,
            v.fill,
          );
        }
      default:
        if (_dying) {
          for (var i = 0; i < 6; i++) {
            final a = i * math.pi / 3 + v.time * 2;
            _arc(canvas, v, 0, 0, math.cos(a) * 86, math.sin(a) * 86, 12, i * 2.3);
          }
        } else if (_state == BossRules.entering || _angry || (v.time * 2.5).floor() % 3 == 0) {
          _arc(canvas, v, -_hornX - 6, tipY, _hornX + 6, tipY, _angry ? 10 : 6, 0);
        }
    }
    v.stroke.strokeJoin = StrokeJoin.miter;
    canvas.restore();
  }

  /// A jagged line that jumps about, drawn with the stroke paint as set.
  void _arc(Canvas canvas, SimView v, double x1, double y1, double x2, double y2, double jitter, double seed) {
    const parts = 6;
    final dx = x2 - x1, dy = y2 - y1;
    final len = math.max(1.0, math.sqrt(dx * dx + dy * dy));
    final nx = -dy / len, ny = dx / len;
    // The shape changes a fixed number of times a second, not every frame.
    final tick = (v.time * 18).floor() * 7.31 + seed * 13.7;
    _path.reset();
    _path.moveTo(x1, y1);
    for (var i = 1; i < parts; i++) {
      final t = i / parts;
      final off = math.sin(tick + i * 12.9898) * jitter;
      _path.lineTo(x1 + dx * t + nx * off, y1 + dy * t + ny * off);
    }
    _path.lineTo(x2, y2);
    canvas.drawPath(_path, v.stroke);
  }

  /// The huge UP NEPA!: a second, hotter ring and a burst of sparks from
  /// where the boss stood.
  void _drawBlast(Canvas canvas, SimView v) {
    final sim = v.sim;
    final r = sim.bossRules;
    final t = (sim.phaseTime / b.waveTime).clamp(0.0, 1.0);
    final c = Offset(r.lastX, r.lastY);
    v.stroke
      ..color = _slamColor.withValues(alpha: 1 - 0.6 * t)
      ..strokeWidth = 10;
    canvas.drawCircle(c, sim.waveMaxRadius * 1.25 * t, v.stroke);
    v.stroke
      ..color = _sparkColor.withValues(alpha: 1 - 0.7 * t)
      ..strokeWidth = 6;
    canvas.drawCircle(c, sim.waveMaxRadius * 0.7 * t, v.stroke);
    v.stroke
      ..color = _arcColor.withValues(alpha: 1 - t)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8 + (i.isEven ? 0.12 : -0.08);
      final from = 40 + 520 * t * (i.isEven ? 1 : 0.72);
      final cx = math.cos(a), cy = math.sin(a);
      canvas.drawLine(c + Offset(cx * from, cy * from), c + Offset(cx * (from + 46), cy * (from + 46)), v.stroke);
    }
    v.stroke.strokeCap = StrokeCap.butt;
  }

  @override
  void hud(Canvas canvas, SimView v) {
    final sim = v.sim;
    final rules = sim.bossRules;
    final e = rules.boss;
    if (e == null || sim.phase != Phase.dark) return;
    // On its way in, the boss passes behind this strip. The name and the bar
    // wait until its horns are clear of them, then the bar fills up as it
    // comes the rest of the way down.
    const clearY = _barBottom + _reach;
    var share = rules.hpShare;
    if (e.state == BossRules.entering) {
      if (e.y <= clearY) return;
      share = ((e.y - clearY) / (b.bossHomeY - clearY)).clamp(0.0, 1.0);
    }
    _at.setValues(b.worldWidth / 2, _nameY);
    if (rules.overheat > 0) {
      _hotName.render(canvas, 'OVERHEATING: HIT IT!', _at, anchor: Anchor.center);
    } else {
      _name.render(canvas, 'THE TRANSFORMER', _at, anchor: Anchor.center);
    }

    v.fill.color = const Color(0xFF1D2452);
    canvas.drawRRect(_barR, v.fill);
    if (share > 0) {
      v.fill.color = rules.angry ? _slamColor : heartColor;
      canvas.save();
      canvas.clipRRect(_barR);
      canvas.drawRect(Rect.fromLTWH(_bar.left, _bar.top, _bar.width * share, _bar.height), v.fill);
      canvas.restore();
    }
    v.stroke
      ..color = paleBlue
      ..strokeWidth = 2;
    canvas.drawRRect(_barR, v.stroke);
    // A notch at the point where it gets angry.
    final notch = _bar.left + _bar.width * b.bossAngryShare;
    canvas.drawLine(Offset(notch, _bar.top), Offset(notch, _bar.bottom), v.stroke);
  }

  @override
  void overlay(Canvas canvas, SimView v) {
    final sim = v.sim;
    final e = sim.bossRules.boss;
    // The pause screen stands alone.
    if (v.game.runPaused) return;
    if (e != null && e.state == BossRules.entering && sim.phase == Phase.dark) {
      // Say what is happening while it cannot hurt yet.
      _at.setValues(b.worldWidth / 2, 500);
      v.bigText.render(canvas, 'THE TRANSFORMER!', _at, anchor: Anchor.center);
      _at.setValues(b.worldWidth / 2, 548);
      v.smallText.render(canvas, 'No light until it falls.', _at, anchor: Anchor.center);
    } else if (sim.hugeUpNepa && (sim.phase == Phase.wave || (sim.phase == Phase.bright && sim.phaseTime < 1.7))) {
      _at.setValues(b.worldWidth / 2, 326);
      v.hudText.render(canvas, 'THE TRANSFORMER DON BLOW!', _at, anchor: Anchor.center);
    }
  }
}
