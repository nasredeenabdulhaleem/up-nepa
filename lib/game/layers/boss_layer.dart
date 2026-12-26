import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/boss_rules.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../boss/boss_bar.dart';
import '../boss/boss_model.dart';
import '../boss/boss_motion.dart';
import '../fx/fx_math.dart' show TitleTiming;
import '../fx/title_card.dart';
import '../sim_view.dart';
import 'view_layer.dart';

/// The Transformer: the pole-mounted transformer come down into the yard as
/// a huge grumpy monster, and its health bar.
///
/// What the player can read from it:
///  * Entrance: a shadow grows where it will land, it drops out of the sky,
///    squashes, breathes in and roars (just as the other enemies run).
///  * Slam: it crouches, jumps with its arms up and comes down as the
///    warning circles fill. Orange.
///  * Sparks: it stands still, its insulators charge up and sparks circle
///    in, then it spits them out. Yellow.
///  * Summon: it raises both cable arms and the wires crackle. Purple.
///  * Below half health it is redder, shakes and scowls; dents, cracks and
///    smoke show how much health is gone.
///  * Overheating (it now takes more damage): red-hot, steam, a rattling lid.
///  * Defeat: it swells and arcs all over during the hush, then bursts; the
///    lid and the insulators land in the yard and only its boots are left.
class BossLayer extends ViewLayer {
  static const Color _slamColor = Color(0xFFFF7A3A);
  static const Color _sparkColor = Color(0xFFF4DC55);
  static const Color _summonColor = Color(0xFF9B78FF);
  static const Color _angryEye = Color(0xFFFF5A3D);
  static const Color _hotEye = Color(0xFFFFF3C0);
  static const Color _dust = Color(0xFFB9AD98);
  static const Color _smoke = Color(0xFF555866);
  static const Color _steam = Color(0xFFF1F3F8);
  static const Color _bolt = Color(0xFFAAB2C0);
  static const Color _white = Color(0xFFFFFFFF);

  /// Drawing-only timings (seconds) and sizes (world units).
  static const double _roarTime = 0.9, _spitTime = 0.34, _ringTime = 0.42;

  /// How far the ring of dust-light round its feet runs when it lands. It
  /// must not look like a shock wave that hurts across the yard: only the
  /// warning circles hurt (they get their own flash and dust, see
  /// `WarningsFx`), so the ring stays close to the boss.
  static const double _ringReach = 96;
  static const double _lightRadius = 190;

  /// How far it leans back at rest, so its face looks up at the camera.
  static const double _rest = 0.32;
  static const double _lidLand = 0.82, _hornLand = 0.7, _flashTime = 0.5;

  final BossModel _model = BossModel();
  final BossPose _p = BossPose();
  final BossBar _bar = BossBar();
  final Spring _squash = Spring(260, 13);
  final math.Random _rnd = math.Random(11);
  final Vector2 _at = Vector2.zero();

  // Soft round shapes, built once: a shadow, the pools of coloured light it
  // stands in, the flash of the blast.
  static ui.Shader _radial(List<Color> colors, [List<double>? stops]) =>
      ui.Gradient.radial(Offset.zero, 1, colors, stops);
  final Paint _shadowPaint = Paint()
    ..shader = _radial(const [Color(0xB0000008), Color(0x90000008), Color(0x00000008)], const [0, 0.55, 1]);
  final Paint _add = Paint()..blendMode = BlendMode.plus;
  final List<ui.Shader> _auras = [
    _radial(const [Color(0x6648C8FF), Color(0x0048C8FF)]), // eerie blue: idle
    _radial(const [Color(0x70FF4A3A), Color(0x00FF4A3A)]), // angry
    _radial(const [Color(0x80FF7A3A), Color(0x00FF7A3A)]), // slam
    _radial(const [Color(0x80F4DC55), Color(0x00F4DC55)]), // sparks
    _radial(const [Color(0x809B78FF), Color(0x009B78FF)]), // summon
    _radial(const [Color(0x99FF6A1E), Color(0x00FF6A1E)]), // overheating
  ];
  final ui.Shader _flash = _radial(
    const [Color(0xFFFFFFFF), Color(0xCCFFE9A0), Color(0x00FFB040)],
    const [0, 0.35, 1],
  );

  /// The layer's own clock. It stops while the game is paused.
  double _t = 0;

  // The living boss, as last seen.
  bool _alive = false, _drawn = false, _entering = false, _angry = false;
  int _state = BossRules.idle, _damage = 0, _aura = 0;
  double _gx = b.bossHomeX, _gy = b.bossHomeY;
  double _wind = 0, _heat = 0, _share = 0, _prevEnter = 0;
  double _speed = 0, _sway = 0, _step = 0;
  double _roar = 0, _spit = 0, _tint = 0, _tintNext = -1;
  double _shadow = 0, _lightK = 0, _auraK = 0;

  // Smoothed parts of the pose, so one stance flows into the next.
  double _mouth = 0, _armUp = 0, _armOut = 0, _armFwd = 0, _lean = _rest, _charge = 0, _crackle = 0, _anger = 0;
  double _yaw = 0, _tintK = 0;

  // Things that are let out a few times a second.
  double _smokeDue = 0, _steamDue = 0, _sparkDue = 0, _popDue = 0;

  /// The shock ring of a landing: its age, or -1.
  double _ring = -1, _ringX = 0, _ringY = 0;

  /// 0 to 1: how much the player is hidden behind the boss right now. A
  /// marker is drawn over the boss then (see [glow]).
  double _hidden = 0;
  static const Color _markBack = Color(0xB00B1030);
  static const Color _markShirt = Color(0xFF3DDC97);
  static const Color _markSkin = Color(0xFF8A5A3A);
  static const Color _markHair = Color(0xFF1E1420);
  static final Path _markArrow = Path()
    ..moveTo(31, 0)
    ..lineTo(22, -6)
    ..lineTo(22, 6)
    ..close();
  static final RRect _markBody = RRect.fromRectAndRadius(
    const Rect.fromLTRB(-7, -1, 7, 12),
    const Radius.circular(4),
  );

  /// The player's chest, for the marker.
  static const double _markHeight = 30;

  static const Color _captionBack = Color(0xE00E1230);
  RRect? _captionPill;
  static const String _captionWords = 'THE TRANSFORMER DON BLOW!';

  /// Seconds since it was beaten (-1: not beaten), and since it burst (-1:
  /// not yet).
  double _death = -1, _boom = -1;
  bool _lidDown = false;

  void _startFight() {
    _prevEnter = 0;
    _damage = 0;
    _roar = _spit = _tint = 0;
    _tintNext = -1;
    _speed = _sway = 0;
    _mouth = _armUp = _armOut = _armFwd = _charge = _crackle = _anger = _yaw = _tintK = 0;
    _lean = _rest;
    _death = _boom = -1;
    _ring = -1;
    _hidden = 0;
    _squash.reset();
    _bar.reset();
  }

  double _rand(double spread) => (_rnd.nextDouble() - 0.5) * 2 * spread;

  // ── Events ────────────────────────────────────────────────────────────────

  @override
  void event(SimEvent e, SimView v) {
    final rules = v.sim.bossRules;
    switch (e) {
      case SimEvent.bossArrives:
        _startFight();
      case SimEvent.bossSlam:
        _squash.kick(-8.5);
        _impact(v, 0.55, 26);
      case SimEvent.bossSpark:
        // The spit: mouth wide, the body kicks back.
        _spit = _spitTime;
        _squash.kick(-4);
        v.fx.burst(_gx, _gy + 26, 46, 10, _sparkColor, speed: 200, up: 60, life: 0.35, size: 5, gravity: 200);
      case SimEvent.bossSummon:
        _squash.kick(3);
        for (var side = -1; side <= 1; side += 2) {
          v.fx.burst(_gx + side * 64, _gy, 140, 9, _summonColor, speed: 90, up: 260, life: 0.6, size: 6, gravity: 240);
        }
      case SimEvent.bossDefeated:
        _alive = false;
        _death = 0;
        _boom = -1;
        _lidDown = false;
        _gx = rules.lastX;
        _gy = rules.lastY;
        v.punchIn(0.6);
      case SimEvent.upNepa:
        if (_death >= 0 && _boom < 0) _explode(v);
      case SimEvent.nightStart:
        _death = _boom = -1;
      default:
    }
  }

  /// It hits the ground: dust, sparks, a ring, and the picture jumps.
  void _impact(SimView v, double punch, int dust) {
    _ring = 0;
    _ringX = _gx;
    _ringY = _gy;
    v.punchIn(punch);
    v.fx.burst(_gx, _gy + 8, 3, dust, _dust,
        speed: 300, up: 70, life: 0.85, size: 11, gravity: 70, drag: 3.4, glow: 0.3, spread: 34);
    v.fx.burst(_gx, _gy + 8, 6, dust ~/ 2, _sparkColor, speed: 260, up: 220, life: 0.5, size: 4, gravity: 600);
  }

  /// A bit of it comes off: bolts and sparks.
  void _breakBit(SimView v) {
    _squash.kick(2.4);
    v.fx.burst(_gx, _gy + 20, 70, 7, _bolt, speed: 200, up: 260, life: 0.9, size: 4.5, gravity: 700, glow: 0.35);
    v.fx.burst(_gx, _gy + 20, 70, 8, BossModel.arcColor, speed: 240, up: 160, life: 0.4, size: 4, gravity: 300);
  }

  void _explode(SimView v) {
    _boom = 0;
    _lidDown = false;
    final fx = v.fx;
    final x = _gx, y = _gy;
    fx.burst(x, y, 50, 46, warmYellow, speed: 430, up: 400, life: 1.1, size: 7, gravity: 520, drag: 0.9, spread: 20);
    fx.burst(x, y, 60, 24, _white, speed: 300, up: 540, life: 0.9, size: 5, gravity: 560, drag: 0.8);
    fx.burst(x, y, 50, 20, BossModel.arcColor, speed: 540, up: 180, life: 0.55, size: 5, gravity: 200, drag: 1.2);
    fx.burst(x, y, 50, 14, _bolt, speed: 280, up: 440, life: 1.4, size: 5, gravity: 720, drag: 0.6, glow: 0.35);
    fx.burst(x, y, 30, 10, _smoke, speed: 110, up: 120, life: 1.3, size: 17, gravity: -30, drag: 1.6, glow: 0.25, spread: 30);
  }

  // ── The pose ──────────────────────────────────────────────────────────────

  @override
  void update(double dt, SimView v) {
    if (v.game.runPaused) return;
    // The rules drop long gaps (a hidden tab) the same way, so the layer's
    // own clocks keep in step with them.
    _advance(math.min(dt, 0.1), v);
  }

  void _advance(double dt, SimView v) {
    _t += dt;
    _squash.update(dt);
    if (_ring >= 0) {
      _ring += dt;
      if (_ring > _ringTime) _ring = -1;
    }
    final e = v.sim.bossRules.boss;
    if (e != null && e.active) {
      _live(dt, v, e);
    } else {
      _alive = _drawn = false;
      _share = 0;
      _hidden = 0;
      _afterDefeat(dt, v);
    }
    _bar.update(dt, _share);
  }

  void _live(double dt, SimView v, Enemy e) {
    final sim = v.sim;
    final rules = sim.bossRules;
    final calm = v.settings.calm;
    if (!_alive) {
      if (e.state == BossRules.entering && rules.windUp < 0.05) _startFight();
      _gx = e.state == BossRules.entering ? b.bossHomeX : e.x;
      _gy = e.state == BossRules.entering ? b.bossHomeY : e.y;
    }
    _alive = true;
    _death = _boom = -1;
    _state = e.state;
    _wind = rules.windUp;
    _angry = rules.angry;
    _heat = rules.overheat;
    _entering = _state == BossRules.entering;
    final w = _wind;

    // It lands on its mark whatever the rules' own approach does meanwhile.
    final gx = _entering ? b.bossHomeX : e.x, gy = _entering ? b.bossHomeY : e.y;
    if (dt > 0) {
      final dx = gx - _gx, dy = gy - _gy;
      _speed = approach(_speed, math.sqrt(dx * dx + dy * dy) / dt, 8, dt);
      _sway = approach(_sway, (-dx / dt * 0.3).clamp(-16.0, 16.0), 5, dt);
    }
    _gx = gx;
    _gy = gy;
    final stride = (_speed / 30).clamp(0.0, 1.0);
    _step += dt * 8 * stride;

    if (_entering) {
      if (_prevEnter < enterLand && w >= enterLand) {
        _squash.kick(-11);
        _impact(v, 0.8, 34);
      }
      if (_prevEnter < enterRoar && w >= enterRoar) {
        _roar = _roarTime;
        v.punchIn(0.45);
      }
      _prevEnter = w;
      _share = ramp(w, 0.1, 0.95);
    } else {
      _share = rules.hpShare;
      // A hit: a short white flash, a jolt, and the bar jumps. Steady fire
      // gives a slow pulse, never a strobe.
      if (e.flash > 0 && _t >= _tintNext) {
        _tint = b.bossHitTintTime;
        _tintNext = _t + b.bossHitTintGap;
        _squash.kick(1.6);
        _bar.hit();
      }
      final stage = damageStage(_share);
      if (stage > _damage) {
        _damage = stage;
        _breakBit(v);
      }
    }
    if (_tint > 0) _tint -= dt;
    if (_roar > 0) _roar -= dt;
    if (_spit > 0) _spit -= dt;

    // Each stance, as targets the smoothed values chase.
    var lean = _rest, mouth = _angry ? 0.3 : 0.1, armUp = 0.0, armOut = 0.0, armFwd = 0.0;
    var charge = 0.0, crackle = 0.0, tintK = 0.0, shake = 0.0;
    var z = 0.0, sx = 1.0, sz = 1.0, gather = 0.0;
    var arcs = 0, aura = _angry ? 1 : 0;
    var eye = _angry ? _angryEye : warmYellow;
    var tint = _white;

    // Heavy breathing; faster when angry.
    final breath = math.sin(_t * (_angry ? 5.4 : 2.7));
    sz *= 1 + (_angry ? 0.035 : 0.025) * breath;
    sx *= 1 - 0.012 * breath;
    shake = _angry ? 1.3 : 0.45;

    switch (_state) {
      case BossRules.entering:
        z = dropHeight(w);
        if (w < enterLand) {
          // Falling: stretched, arms trailing above it.
          sz *= 1.14;
          sx *= 0.94;
          armUp = 0.85;
          mouth = 0.8;
          lean = _rest - 0.14;
        } else if (w < enterRoar) {
          // A deep breath before the roar.
          final k = ramp(w, enterBreath, enterRoar);
          sz *= 1 - 0.1 * k;
          sx *= 1 + 0.05 * k;
          lean = _rest + 0.16 * k;
          mouth = 0;
        }
        arcs = 1;
      case BossRules.slamWind:
        tint = _slamColor;
        eye = _angryEye;
        aura = 2;
        tintK = 0.4 + 0.6 * w;
        if (w < slamCrouch) {
          // Down first, to spring up.
          final k = w / slamCrouch;
          sz *= 1 - 0.2 * k;
          sx *= 1 + 0.1 * k;
          lean = _rest - 0.1;
          armOut = 0.5 * k;
          mouth = 0;
        } else {
          final u = (w - slamCrouch) / (1 - slamCrouch);
          z = slamHeight(w);
          // Reared back at the top, arms high, then straight down.
          lean = _rest + 0.32 * math.sin(math.pi * math.min(1, u * 1.2));
          armUp = 1;
          mouth = 0.9;
          sz *= 1.1;
          sx *= 0.96;
        }
      case BossRules.sparkWind:
        tint = _sparkColor;
        eye = _sparkColor;
        aura = 3;
        tintK = 0.3 + 0.7 * w;
        charge = w;
        gather = math.max(0.02, w);
        arcs = 2 + (w * 3).floor();
        // Cheeks puffed, mouth clamped shut, trembling more and more.
        sx *= 1 + 0.09 * w;
        sz *= 1 + 0.05 * w;
        mouth = 0;
        lean = _rest + 0.1 * w;
        armOut = 0.3 * w;
        shake += 2.4 * w;
      case BossRules.summonWind:
        tint = _summonColor;
        eye = _summonColor;
        aura = 4;
        tintK = 0.3 + 0.7 * w;
        armUp = math.min(1, w * 2.4);
        crackle = w;
        lean = _rest + 0.16 * w;
        mouth = 0.45 + 0.3 * math.sin(_t * 14);
      default:
        // Now and then an arc crawls between the insulators.
        if (_angry || (_t * 2.2).floor() % 3 == 0) arcs = 1;
    }
    if (_roar > 0) {
      final r = 1 - _roar / _roarTime;
      final k = math.sin(math.pi * math.min(1, r * 1.1)).clamp(0.0, 1.0);
      sz *= 1 + 0.2 * k;
      sx *= 1 - 0.06 * k;
      lean = _rest + 0.24 * k;
      mouth = 1;
      armOut = 1;
      charge = 0.7 * k;
      crackle = 0.5 * k;
      arcs = 3;
      shake += 2.6 * k;
      tint = BossModel.arcColor;
    }
    if (_spit > 0) {
      final k = _spit / _spitTime;
      mouth = 1;
      armFwd = k;
      lean = _rest - 0.12;
      charge = math.max(charge, k);
      tint = _sparkColor;
    }
    if (_heat > 0) {
      aura = 5;
      eye = _hotEye;
      shake += 1.2 * _heat;
      mouth = math.max(mouth, 0.35 + 0.15 * math.sin(_t * 9));
    }

    // Walking: a waddle from boot to boot.
    final swing = math.sin(_step);
    final roll = 0.06 * stride * swing + 0.012 * math.sin(_t * 1.3);
    z += 3 * stride * swing.abs();

    _mouth = approach(_mouth, mouth, 22, dt);
    _armUp = approach(_armUp, armUp, 14, dt);
    _armOut = approach(_armOut, armOut, 14, dt);
    _armFwd = approach(_armFwd, armFwd, 24, dt);
    _lean = approach(_lean, lean, 12, dt);
    _charge = approach(_charge, charge, 16, dt);
    _crackle = approach(_crackle, crackle, 16, dt);
    _tintK = approach(_tintK, tintK, 14, dt);
    _anger = approach(_anger, _angry ? 1 : 0, 3, dt);

    // It turns a little to keep the player in view.
    final px = sim.px - gx, py = sim.py - gy;
    _yaw = approach(_yaw, math.atan2(px, py.abs() + 90).clamp(-0.5, 0.5), 4, dt);

    final squash = _squash.x.clamp(-0.5, 0.4);
    sz *= 1 + squash;
    sx *= 1 - 0.5 * squash;
    // The hum of the thing. Not for players who asked for calm.
    if (calm) shake = 0;

    final p = _p;
    p
      ..x = gx + math.sin(_t * 63) * shake
      ..y = gy + math.cos(_t * 51) * shake * 0.6
      ..z = z
      ..sx = sx
      ..sy = sx
      ..sz = sz
      ..yaw = _yaw
      ..lean = _lean
      ..roll = roll
      ..white = _tint > 0 ? (calm ? 0.3 : 0.6) * (_tint / b.bossHitTintTime).clamp(0.0, 1.0) : 0
      ..mouth = _mouth
      ..armUp = _armUp
      ..armOut = _armOut
      ..armFwd = _armFwd
      ..sway = _sway
      ..charge = _charge
      ..crackle = _crackle
      ..anger = _anger
      ..heat = _heat
      ..damage = _damage
      ..lookX = (px / 220).clamp(-1.0, 1.0)
      ..lookZ = (-py / 320).clamp(-1.0, 0.7)
      ..blink = (_t % 3.4) < 0.12 ? 0.1 : (_angry ? 0.8 : 1)
      ..lidLift = _heat > 0 ? (0.5 + 0.5 * math.sin(_t * 31)) * (2 + 5 * _heat) : 0
      ..lidTilt = (_damage >= 3 ? 0.07 : 0) + (_heat > 0 ? math.sin(_t * 27) * 0.035 * _heat : 0)
      ..step = _step
      ..stride = stride
      ..arcs = arcs
      ..gather = gather
      ..dying = 0
      ..time = _t
      ..arcTick = _t * (calm ? 7 : 18)
      ..tint = tint
      ..tintAmount = _tintK
      ..eye = eye;

    _drawn = !(_entering && w < enterFallStart);
    _aura = aura;

    // Is the player standing behind it, out of sight? It is tall: whatever
    // is just beyond it is covered on the screen.
    var behind = false;
    if (_drawn && sim.py < gy) {
      final cam = v.cam;
      cam.project(sim.px, sim.py, _markHeight);
      final mx = cam.sx, my = cam.sy;
      cam.project(gx, gy, 0);
      final half = 68 * cam.scaleAt(gx, gy, 0), foot = cam.sy;
      if ((mx - cam.sx).abs() < half && my < foot) {
        cam.project(gx, gy, z + BossModel.height * 0.92);
        behind = my > cam.sy;
      }
    }
    _hidden = approach(_hidden, behind ? 1 : 0, behind ? 16 : 10, dt);
    if (_entering && w < enterLand) {
      // Before it lands only its shadow tells: growing, in a nervous light.
      final k = (w / enterFallStart).clamp(0.0, 1.0);
      _shadow = w < enterFallStart ? 0.25 + 0.45 * k : 0.7 + 0.3 * (1 - z / dropFrom);
      _lightK = 0.35 + 0.5 * k;
      _auraK = 0.4 * k;
    } else {
      _shadow = 1 - 0.3 * z / slamJump;
      _lightK = 1;
      _auraK = 0.55 + 0.45 * math.max(_tintK, math.max(_heat, _roar > 0 ? 1 : 0));
    }
    _emit(dt, v, w);
  }

  /// Smoke, steam and loose sparks from the living boss.
  void _emit(double dt, SimView v, double w) {
    final fx = v.fx;
    if (_entering && w < enterFallStart) {
      // Bits of light rain down ahead of it.
      _sparkDue -= dt;
      while (_sparkDue <= 0) {
        _sparkDue += 0.07;
        fx.add(_gx + _rand(46), _gy + _rand(26), 520, 0, 0, -320, BossModel.arcColor,
            life: 1.2, size: 3.5, gravity: 620, drag: 0.2);
      }
      return;
    }
    if (_roar > 0) {
      _sparkDue -= dt;
      while (_sparkDue <= 0) {
        _sparkDue += 0.03;
        final side = _rnd.nextBool() ? -1.0 : 1.0;
        fx.add(_gx + side * 60, _gy - 20, BossModel.height - 6, side * (60 + _rand(160)).abs() + _rand(60), _rand(120),
            160 + _rand(140), BossModel.arcColor,
            life: 0.5, size: 4, gravity: 520);
      }
    }
    if (_damage > 0 && !_entering) {
      _smokeDue -= dt;
      while (_smokeDue <= 0) {
        _smokeDue += 1 / (1.6 * _damage);
        fx.add(_gx + _rand(36), _gy + _rand(18), BossModel.lidHeight + 6 + _p.z, _rand(14), _rand(10), 46,
            _smoke,
            life: 1.2, size: 9 + _damage * 1.5, gravity: -50, drag: 0.8, glow: 0.2);
      }
    }
    if (_heat > 0) {
      // Steam whistles out from under the lid, both sides.
      _steamDue -= dt;
      while (_steamDue <= 0) {
        _steamDue += 1 / (9 + 20 * _heat);
        final side = _rnd.nextBool() ? -1.0 : 1.0;
        fx.add(_gx + side * 62, _gy + _rand(20), BossModel.lidHeight + _p.z, side * (90 + _rand(40)),
            _rand(30), 110 + _rand(40), _steam,
            life: 0.6, size: 8, gravity: -60, drag: 2.4, glow: 0.75);
      }
    }
  }

  /// The break-down. The rules take the boss away the instant it is beaten,
  /// so this plays from what the layer remembers, where it last stood: it
  /// swells through the hush, and bursts as the huge UP NEPA! begins.
  void _afterDefeat(double dt, SimView v) {
    if (_death < 0) return;
    final sim = v.sim;
    final phase = sim.phase;
    if (!sim.hugeUpNepa || phase == Phase.dark || phase == Phase.ready || phase == Phase.gameOver) {
      _death = _boom = -1;
      return;
    }
    _death += dt;
    if (_boom < 0 && phase != Phase.silence) _explode(v);
    if (_boom >= 0) {
      _boom += dt;
      if (!_lidDown && _boom >= _lidLand) {
        _lidDown = true;
        v.fx.burst(_gx + 62, _gy + 74, 3, 10, _dust, speed: 120, up: 40, life: 0.6, size: 8, gravity: 60, drag: 3,
            glow: 0.3);
      }
      // The boots smoke for a while.
      _smokeDue -= dt;
      while (_smokeDue <= 0) {
        _smokeDue += 0.22;
        v.fx.add(_gx + _rand(26), _gy + _rand(8), 20, _rand(10), 0, 40, _smoke,
            life: 1.4, size: 8, gravity: -40, drag: 0.8, glow: 0.2);
      }
      return;
    }

    final calm = v.settings.calm;
    final k = (_death / b.silenceTime).clamp(0.0, 1.0);
    final wobble = calm ? 0.0 : math.sin(_t * 38) * 0.045 * k;
    final swell = 1 + 0.34 * k * k + 0.1 * math.sin(k * math.pi);
    _mouth = approach(_mouth, 1, 20, dt);
    _armOut = approach(_armOut, 1, 20, dt);
    _armUp = approach(_armUp, 0.5 + 0.5 * math.sin(_t * 26), 30, dt);
    _p
      ..x = _gx + (calm ? 0 : math.sin(_t * 90) * 3 * k)
      ..y = _gy
      ..z = 0
      ..sx = swell + wobble
      ..sy = swell + wobble
      ..sz = swell - wobble
      ..roll = calm ? 0 : math.sin(_t * 44) * 0.05 * k
      ..lean = _rest + 0.06
      ..white = (calm ? 0.3 : 0.6) * k * k
      ..mouth = _mouth
      ..armUp = _armUp
      ..armOut = _armOut
      ..armFwd = 0
      ..charge = k
      ..crackle = k
      ..heat = math.max(_heat, 0.4 * k)
      ..lookX = math.cos(_t * 22)
      ..lookZ = math.sin(_t * 22)
      ..blink = 1.25
      ..lidLift = 6 + 16 * k + (calm ? 0 : 4 * math.sin(_t * 47))
      ..lidTilt = calm ? 0.05 : math.sin(_t * 33) * 0.1
      ..stride = 0
      ..arcs = 4
      ..gather = 0
      ..dying = math.max(0.05, k)
      ..time = _t
      ..arcTick = _t * (calm ? 7 : 20)
      ..tint = BossModel.arcColor
      ..tintAmount = 0
      ..eye = _hotEye;
    _shadow = 1.1;
    // Bolts pop off it one after another.
    _popDue -= dt;
    while (_popDue <= 0) {
      _popDue += 0.045;
      v.fx.add(_gx + _rand(44), _gy + 24, 30 + _rnd.nextDouble() * 70, _rand(260), 60 + _rand(180), 200 + _rand(160),
          _rnd.nextBool() ? _bolt : BossModel.arcColor,
          life: 0.8, size: 4.5, gravity: 700, drag: 0.5, glow: _rnd.nextBool() ? 0.4 : 1);
    }
  }

  bool get _swelling => _death >= 0 && _boom < 0;

  /// True while the wreck lies in the yard: from the burst until the dark
  /// comes back.
  bool get _wreck => _boom >= 0 && _death >= 0;

  // ── Drawing ───────────────────────────────────────────────────────────────

  @override
  void lights(Lights l, SimView v) {
    if (_alive) {
      // Its own eerie light: it can always be seen. It flickers like a bad
      // tube unless the player asked for calm.
      final flicker = v.settings.calm
          ? 1 + 0.02 * math.sin(_t * 3)
          : 1 + 0.05 * math.sin(_t * 23) + 0.03 * math.sin(_t * 57);
      var radius = _lightRadius * flicker;
      if (_state == BossRules.sparkWind) radius *= 1 + 0.2 * _wind;
      l.point(_gx, _gy + 10, radius, _lightK);
    } else if (_swelling) {
      l.point(_gx, _gy + 10, _lightRadius * (1 + 1.2 * _p.dying));
    }
  }

  @override
  void ground(Canvas canvas, SimView v) {
    if (_alive || _swelling) {
      // A big soft shadow. It grows as the boss comes down on its mark.
      canvas.save();
      canvas.translate(_gx, _gy + 8);
      canvas.scale(118 * _shadow * _p.sx, 74 * _shadow * _p.sx);
      canvas.drawCircle(Offset.zero, 1, _shadowPaint);
      canvas.restore();
    } else if (_wreck) {
      // Scorched ground, with streaks thrown outwards.
      canvas.save();
      canvas.translate(_gx, _gy + 6);
      canvas.scale(120, 86);
      canvas.drawCircle(Offset.zero, 1, _shadowPaint);
      canvas.restore();
      v.stroke
        ..color = const Color(0x5015151C)
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 9; i++) {
        final a = i * 2 * math.pi / 9 + 0.3, r = 96 + 34.0 * (i % 3);
        canvas.drawLine(
          Offset(_gx + math.cos(a) * 50, _gy + 6 + math.sin(a) * 40),
          Offset(_gx + math.cos(a) * r, _gy + 6 + math.sin(a) * r * 0.8),
          v.stroke,
        );
      }
      v.stroke.strokeCap = StrokeCap.butt;
    }
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (_wreck && sim.phase == Phase.wave) _drawBlast(canvas, v);
    if (_alive || _swelling) {
      // The pool of coloured light it stands in says what it is up to.
      final throb = 0.85 + 0.15 * math.sin(_t * (_angry ? 9 : 4));
      _add
        ..shader = _auras[_swelling ? 3 : _aura]
        ..color = Color.fromRGBO(255, 255, 255, ((_swelling ? 1 : _auraK) * throb).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(_gx, _gy + 8);
      canvas.scale(_swelling ? 150 + 120 * _p.dying : 150);
      canvas.drawCircle(Offset.zero, 1, _add);
      canvas.restore();
      _add.shader = null;
    }
    if (_ring >= 0) {
      // The shock of a landing: a short ring round its feet.
      final t = _ring / _ringTime, out = 1 - (1 - t) * (1 - t);
      final c = Offset(_ringX, _ringY + 8);
      v.stroke
        ..color = Color.fromRGBO(255, 236, 190, 0.85 * (1 - t))
        ..strokeWidth = 12 * (1 - t) + 2;
      canvas.drawCircle(c, 50 + (_ringReach - 50) * out, v.stroke);
      v.stroke
        ..color = Color.fromRGBO(255, 122, 58, 0.7 * (1 - t))
        ..strokeWidth = 5;
      canvas.drawCircle(c, 40 + (_ringReach * 0.8 - 40) * out, v.stroke);
    }
  }

  /// The huge UP NEPA!: hotter rings and streaks of light race out from
  /// where the boss stood.
  void _drawBlast(Canvas canvas, SimView v) {
    final sim = v.sim;
    final t = (sim.phaseTime / b.waveTime).clamp(0.0, 1.0);
    final c = Offset(_gx, _gy);
    v.stroke
      ..color = _slamColor.withValues(alpha: 1 - 0.6 * t)
      ..strokeWidth = 12;
    canvas.drawCircle(c, sim.waveMaxRadius * 1.25 * t, v.stroke);
    v.stroke
      ..color = _sparkColor.withValues(alpha: 1 - 0.7 * t)
      ..strokeWidth = 7;
    canvas.drawCircle(c, sim.waveMaxRadius * 0.7 * t, v.stroke);
    v.stroke
      ..color = BossModel.arcColor.withValues(alpha: 1 - t)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8 + (i.isEven ? 0.12 : -0.08);
      final from = 50 + 540 * t * (i.isEven ? 1 : 0.72);
      final cx = math.cos(a), cy = math.sin(a);
      canvas.drawLine(c + Offset(cx * from, cy * from), c + Offset(cx * (from + 56), cy * (from + 56)), v.stroke);
    }
    v.stroke.strokeCap = StrokeCap.butt;
  }

  @override
  void build(Scene3 s, SimView v) {
    if (_alive) {
      if (!_drawn) return;
      _p.light = math.max(0.84, v.lightList.at(_gx, _gy));
      _model.build(s, _p);
    } else if (_swelling) {
      _p.light = 1;
      _model.build(s, _p);
    } else if (_wreck) {
      _buildWreck(s, v);
    }
  }

  /// What the blast leaves: the boots where it stood, and the lid and the
  /// two insulators, which fly off, land and lie in the yard.
  void _buildWreck(Scene3 s, SimView v) {
    final t = _boom;
    _model.buildBoots(s, _gx, _gy, math.max(0.5, v.lightList.at(_gx, _gy)));

    // The lid goes highest, turning over twice.
    final lt = math.min(t, _lidLand) / _lidLand;
    var z = 6.0, turn = 0.14;
    if (t < _lidLand) {
      z = 96 + 640 * t - 900 * t * t;
      turn = lt * (4 * math.pi + 0.14);
    } else if (t < _lidLand + 0.2) {
      final tb = t - _lidLand;
      z = 8 + 150 * tb - 750 * tb * tb;
    }
    s.push();
    s.translate(_gx + 62 * lt, _gy + 74 * lt, math.max(6, z));
    s.rotateX(turn);
    s.rotateY(0.3 * (1 - lt));
    s.scale(BossModel.size);
    _model.buildLid(s);
    s.pop();

    for (var side = -1.0; side <= 1; side += 2) {
      final ht = math.min(t, _hornLand) / _hornLand;
      final hz = t < _hornLand ? 110 + 460 * t - 880 * t * t : 0.0;
      s.push();
      s.translate(_gx + side * (30 + 82 * ht), _gy + (side < 0 ? 44 : -18) * ht, math.max(7, hz));
      s.rotateZ(side * 0.5);
      s.rotateY(side * ht * 2.5 * math.pi);
      s.scale(BossModel.size);
      _model.buildInsulator(s);
      s.pop();
    }
    s.resetMaterial();
  }

  @override
  void glow(Canvas canvas, SimView v) {
    final cam = v.cam;
    final calm = v.settings.calm;
    if (_wreck && _boom < _flashTime) {
      // One burst of light where it stood, fading once.
      final t = _boom / _flashTime;
      cam.project(_gx, _gy, 50);
      _bloom(canvas, cam.sx, cam.sy, (130 + 420 * t) * cam.scaleAt(_gx, _gy, 50), _flash,
          (1 - t) * (1 - t) * (calm ? 0.45 : 0.9));
    }
    if (_alive && _drawn && _heat > 0) {
      // Heat coming off it.
      final z = _p.z + 60;
      cam.project(_gx, _gy, z);
      _bloom(canvas, cam.sx, cam.sy, 125 * cam.scaleAt(_gx, _gy, z), _auras[5],
          (0.3 + 0.4 * _heat) * (0.8 + 0.2 * math.sin(_t * 5)));
    }
    if (_alive && _drawn && _charge > 0.05) {
      // The charge building in the insulators.
      final z = _p.z + BossModel.height - 20;
      cam.project(_gx, _gy, z);
      _bloom(canvas, cam.sx, cam.sy, (60 + 50 * _charge) * cam.scaleAt(_gx, _gy, z), _auras[3], _charge);
    }
    if (_alive && _hidden > 0.05) _drawMarker(canvas, v);
  }

  /// The player is behind the boss and cannot be seen: a badge over the
  /// boss shows where they are and which way the torch points.
  void _drawMarker(Canvas canvas, SimView v) {
    final sim = v.sim;
    final cam = v.cam;
    cam.project(sim.px, sim.py, _markHeight);
    final beat = v.settings.calm ? 0.0 : math.sin(_t * 7);
    canvas.save();
    canvas.translate(cam.sx, cam.sy);
    canvas.scale(_hidden * (1 + 0.05 * beat));
    v.fill.color = _markBack;
    canvas.drawCircle(Offset.zero, 20, v.fill);
    v.stroke
      ..color = warmYellow
      ..strokeWidth = 3;
    canvas.drawCircle(Offset.zero, 20, v.stroke);
    // A little picture of the player.
    v.fill.color = _markShirt;
    canvas.drawRRect(_markBody, v.fill);
    v.fill.color = _markSkin;
    canvas.drawCircle(const Offset(0, -6), 6, v.fill);
    v.fill.color = _markHair;
    canvas.drawArc(const Rect.fromLTRB(-6.5, -13, 6.5, 0), math.pi, math.pi, true, v.fill);
    // The way the torch points, as it looks on the screen.
    canvas.rotate(math.atan2(math.sin(sim.aim) * 0.85, math.cos(sim.aim)));
    v.fill.color = warmYellow;
    canvas.drawPath(_markArrow, v.fill);
    canvas.restore();
  }

  void _bloom(Canvas canvas, double x, double y, double radius, ui.Shader shader, double strength) {
    _add
      ..shader = shader
      ..color = Color.fromRGBO(255, 255, 255, strength.clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(radius);
    canvas.drawCircle(Offset.zero, 1, _add);
    canvas.restore();
    _add.shader = null;
  }

  @override
  void hud(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (_alive && sim.phase == Phase.dark) {
      // The bar slides open and fills up as the boss makes its entrance.
      _bar.draw(canvas, _share, angry: _angry, heat: _heat, grow: _entering ? ramp(_wind, 0, 0.2) : 1);
    } else if (_swelling) {
      // Empty, with the last of the trail draining away.
      _bar.draw(canvas, 0, angry: true, heat: 0);
    }
  }

  @override
  void overlay(Canvas canvas, SimView v) {
    final sim = v.sim;
    // The pause screen stands alone.
    if (v.game.runPaused) return;
    if (_alive && _entering && sim.phase == Phase.dark) {
      // Say what is happening while it cannot hurt yet. The name pops in.
      final pop = 1 + 0.6 * (1 - ramp(_wind, 0, 0.12));
      canvas.save();
      canvas.translate(b.worldWidth / 2, 560);
      canvas.scale(pop);
      _at.setValues(0, 0);
      v.bigText.render(canvas, 'THE TRANSFORMER!', _at, anchor: Anchor.center);
      canvas.restore();
      _at.setValues(b.worldWidth / 2, 606);
      v.smallText.render(canvas, 'No light until it falls.', _at, anchor: Anchor.center);
    } else if (sim.hugeUpNepa && (sim.phase == Phase.wave || (sim.phase == Phase.bright && sim.phaseTime < 1.7))) {
      // One line under the big title, on a dark pill so that it reads over
      // the rays of light. It waits until the title's letters have landed
      // and follows the title when that moves up.
      final t = sim.phase == Phase.wave ? sim.phaseTime : b.waveTime + sim.phaseTime;
      final show = ramp(t, _captionAt, _captionAt + 0.18);
      if (show <= 0) return;
      final rise = TitleTiming.rise(t);
      final y = TitleCard.centreY(t, huge: true) + 86 - 30 * rise;
      var pill = _captionPill;
      if (pill == null) {
        final half = v.hudText.getLineMetrics(_captionWords).width / 2 + 18;
        pill = _captionPill = RRect.fromRectAndRadius(
          Rect.fromLTRB(-half, -19, half, 19),
          const Radius.circular(19),
        );
      }
      canvas.save();
      canvas.translate(b.worldWidth / 2, y);
      canvas.scale((0.6 + 0.4 * show) * (1 - 0.12 * rise));
      v.fill.color = _captionBack;
      canvas.drawRRect(pill, v.fill);
      v.stroke
        ..color = warmYellow
        ..strokeWidth = 2;
      canvas.drawRRect(pill, v.stroke);
      _at.setValues(0, 0);
      v.hudText.render(canvas, _captionWords, _at, anchor: Anchor.center);
      canvas.restore();
    }
  }

  /// When the line under the huge title appears, in seconds after the wave
  /// began: once the last letter has popped in.
  static const double _captionAt =
      TitleTiming.firstAt + TitleTiming.gap * (TitleTiming.letters - 1) + TitleTiming.popTime * 0.6;
}
