import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextStyle;

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/item_rules.dart';
import '../../rules/sim.dart';
import '../actors/actor_math.dart';
import '../balance.dart' as b;
import '../items/card_moves.dart';
import '../items/item_models.dart';
import '../sim_view.dart';
import 'view_layer.dart';

const Color _cellGreen = ItemModels.cellGreen;
const Color _lowOrange = Color(0xFFFF9A3D);
const Color _lowRed = Color(0xFFFF4D4D);
const Color _canRed = ItemModels.canRed;
const Color _canDark = Color(0xFF7A1712);
const Color _white = Color(0xFFFFFFFF);
const Color _shell = Color(0xFF1D2452);

/// Draws the battery gauge, the things to pick up and the generator.
class ItemLayer extends ViewLayer {
  static const double _gx = b.genX, _gy = b.genY, _radius = b.generatorRadius;

  // ── Drawing-only numbers ──────────────────────────────────────────────────
  /// How far the generator's light reaches on the ground, as a share of the
  /// safe circle: the circle itself is bright and the light spills past it.
  static const double _lightReach = 1.7;

  /// Seconds the generator hops for when it starts.
  static const double _kickTime = 0.4;

  /// Seconds the ring of the backfire is seen for.
  static const double _coughTime = 0.45;

  /// Puffs of exhaust each second.
  static const double _smokeRate = 15;

  /// How big the pickups are drawn (the models are small).
  static const double _cellScale = 1.4, _canScale = 1.4, _genScale = 1.25;

  /// How high the carried fuel can rides: just above the player's head.
  static const double _carryHeight = 52 * actorScale;

  /// Where the smoke leaves the exhaust, in the world.
  static const double _exhaustX = _gx + ItemModels.exhaustX * _genScale;
  static const double _exhaustY = _gy + ItemModels.exhaustY * _genScale;
  static const double _exhaustZ = ItemModels.exhaustZ * _genScale;

  /// Seconds a first-time hint stays up.
  static const double _hintTime = 5;

  /// Seconds the gauge jumps for when a cell is picked up.
  static const double _bumpTime = 0.35;

  static const Color _safeFloor = Color(0x30FFD45A);
  static const Color _safeGlow = Color(0x14FFD45A);
  static const Color _shadow = Color(0x66000010);
  static const Color _smokeLight = Color(0xB0C8CDDC);
  static const Color _smokeDark = Color(0xC0565B70);
  static const Color _workHalo = Color(0x99FFF3C4);
  static const Color _workHaloEdge = Color(0x00FFF3C4);
  static const Color _cellHalo = Color(0x703DDC97);
  static const Color _cellHaloEdge = Color(0x003DDC97);
  static const Color _canHalo = Color(0x70FF6A55);
  static const Color _canHaloEdge = Color(0x00FF6A55);

  /// The part of the safe circle's edge that lies inside the compound (the
  /// rest is beyond the side wall and the kerb). The countdown runs along it.
  static final double _arcFrom = -math.acos((-_gx / _radius).clamp(-1.0, 1.0));
  static final double _arcTo = math.asin(((b.worldHeight - _gy) / _radius).clamp(-1.0, 1.0));
  static const Rect _yard = Rect.fromLTRB(0, 0, b.worldWidth, b.worldHeight);
  static const Rect _ringRect = Rect.fromLTRB(_gx - _radius, _gy - _radius, _gx + _radius, _gy + _radius);
  static const Offset _genAt = Offset(_gx, _gy);
  static const Rect _genShadow = Rect.fromLTRB(_gx - 44, _gy - 17, _gx + 46, _gy + 29);

  // ── Flat shapes for the HUD, made once ────────────────────────────────────
  /// A jerrycan about 22 wide and 28 tall, centred on the origin.
  static final Path _can = Path()
    ..moveTo(-11, -8)
    ..lineTo(-5, -14)
    ..lineTo(7, -14)
    ..lineTo(11, -10)
    ..lineTo(11, 14)
    ..lineTo(-11, 14)
    ..close();
  static final RRect _cellShape = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-8, -12, 16, 25),
    const Radius.circular(4),
  );
  static final Path _bolt = Path()
    ..moveTo(2, -7)
    ..lineTo(-5, 1.2)
    ..lineTo(-0.6, 1.2)
    ..lineTo(-2.4, 7)
    ..lineTo(5, -1.2)
    ..lineTo(0.6, -1.2)
    ..close();

  static final Rect _gaugeBody = Rect.fromLTWH(
    SimView.batteryBar.left,
    SimView.batteryBar.top,
    SimView.batteryBar.width - 8,
    SimView.batteryBar.height,
  );
  static final RRect _gaugeShape = RRect.fromRectAndRadius(_gaugeBody, const Radius.circular(7));
  static final Rect _gaugeInner = _gaugeBody.deflate(4.5);
  static final RRect _gaugeNub = RRect.fromRectAndCorners(
    Rect.fromLTWH(_gaugeBody.right - 1, SimView.batteryBar.top + 5.5, 8, SimView.batteryBar.height - 11),
    topRight: const Radius.circular(3),
    bottomRight: const Radius.circular(3),
  );
  static const int _gaugeCells = 5;
  static final List<Rect> _gaugeGaps = [
    for (var i = 1; i < _gaugeCells; i++)
      Rect.fromLTWH(
        _gaugeInner.left + _gaugeInner.width * i / _gaugeCells - 1,
        _gaugeInner.top,
        2,
        _gaugeInner.height,
      ),
  ];
  static final RRect _fuelBack = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-31, -7, 62, 14),
    const Radius.circular(7),
  );
  static final RRect _fuelTrack = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-27, -3.5, 54, 7),
    const Radius.circular(3.5),
  );

  // ── First-time teaching. Each hint is shown once per session. ─────────────
  bool _lowHintShown = false;
  bool _fuelHintShown = false;
  double _lowHintUntil = -1;
  double _fuelHintUntil = -1;

  /// Hints go at the right of the top row of the strip below the HUD, beside
  /// the owned upgrades (see [SimView]).
  static const double _hintY = CardMoves.rowMid;
  static const String _lowWords = 'Low battery: find a cell';
  static const String _fuelWords = 'Fuel! Carry it to the generator';
  final Vector2 _hintAt = Vector2(SimView.batteryBar.right - 8, _hintY);
  final TextPaint _hintText = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: paleBlue, fontSize: 15.5),
  );
  final TextPaint _hintLow = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: _lowOrange, fontSize: 15.5),
  );
  RRect? _lowPill, _fuelPill;

  /// The least room between the row of owned upgrades and the hint, and how
  /// far down the hint moves when there is less (below the strip that holds
  /// the boss's bar or the interface's line, see [SimView]).
  static const double _hintGap = 10, _hintLower = 64;
  static const Rect _hintWindow = Rect.fromLTRB(0, _hintY - 16, b.worldWidth, _hintY + 16);
  static const Color _pillBack = Color(0xD00B1030);

  // ── Moving parts ──────────────────────────────────────────────────────────
  final math.Random _random = math.Random(11);
  double _smoke = 0;

  /// Seconds since the generator started, and since it backfired.
  double _kick = 9, _cough = 9;

  /// The fuel that was left the last time the generator was seen running.
  double _lastFuel = b.generatorTime;

  /// How bright the work light is, 0 to 1. It eases on and off.
  double _light = 0;

  /// Seconds since a cell was picked up.
  double _bump = 9;

  static bool _playing(GameSim s) => s.phase != Phase.ready && s.phase != Phase.gameOver;

  /// How bright the generator's light is, from 0 to 1. In its last seconds
  /// it dims and comes back, slowly and smoothly: a warning, never a blink.
  double _genGlow(ItemRules it) {
    if (!it.generatorEnding) return 1;
    final turns = (b.generatorWarnTime - it.generatorTime) * b.generatorWarnPulse;
    return 0.5 + 0.5 * math.cos(turns * 2 * math.pi);
  }

  /// True while the engine's noise is bringing more of them over the fence.
  static bool _calling(GameSim s) =>
      s.itemRules.generatorOn && s.itemRules.generatorTime > b.generatorQuietTime && !s.bossRules.fightOn;

  /// A cell in its last seconds blinks; with calm asked for it only fades.
  static double _cellShow(Pickup p, bool calm) {
    if (p.kind != PickupKind.battery) return 1;
    final left = b.batteryPickupLifetime - p.age;
    if (left >= b.pickupBlinkTime) return 1;
    if (calm) return 0.55 + 0.45 * math.cos(p.age * 5);
    return (p.age * 8).floor().isOdd ? 0 : 1;
  }

  @override
  void update(double dt, SimView v) {
    final s = v.sim;
    final it = s.itemRules;
    _kick += dt;
    _cough += dt;
    _bump += dt;
    final want = it.generatorOn ? 1.0 : 0.0;
    _light += (want - _light) * math.min(1.0, dt * (want > _light ? 12 : 7));
    if (!it.generatorOn || v.game.runPaused) return;
    _lastFuel = it.generatorTime;

    // Exhaust. It thins and darkens as the fuel runs out.
    final strength = _genGlow(it);
    _smoke += dt * _smokeRate * (0.35 + 0.65 * strength);
    while (_smoke >= 1) {
      _smoke -= 1;
      final r = _random;
      v.fx.add(
        _exhaustX + (r.nextDouble() - 0.5) * 4,
        _exhaustY,
        _exhaustZ,
        8 + r.nextDouble() * 20,
        -14 + r.nextDouble() * 10,
        46 + r.nextDouble() * 34,
        it.generatorEnding ? _smokeDark : _smokeLight,
        life: 0.8 + r.nextDouble() * 0.5,
        size: 6 + r.nextDouble() * 5,
        gravity: -34,
        drag: 1.3,
        glow: 0.25,
      );
    }
  }

  @override
  void event(SimEvent e, SimView v) {
    final s = v.sim;
    switch (e) {
      case SimEvent.batteryPickup:
        _bump = 0;
        v.fx.burst(s.px, s.py, 22, 12, _cellGreen, speed: 150, up: 190, life: 0.55, size: 4.5, gravity: 420);
        v.fx.burst(s.px, s.py, 30, 6, _white, speed: 70, up: 240, life: 0.45, size: 3, gravity: 300);
      case SimEvent.fuelPickup:
        v.fx.burst(s.px, s.py, 24, 12, _canRed, speed: 150, up: 190, life: 0.55, size: 4.5, gravity: 420);
        v.fx.burst(s.px, s.py, 34, 7, warmYellow, speed: 80, up: 250, life: 0.5, size: 3.5, gravity: 300);
      case SimEvent.generatorOn:
        _kick = 0;
        _lastFuel = b.generatorTime;
        // It coughs a black cloud and catches.
        v.fx.burst(
          _exhaustX,
          _exhaustY,
          _exhaustZ,
          12,
          _smokeDark,
          speed: 60,
          up: 110,
          life: 0.9,
          size: 10,
          gravity: -30,
          glow: 0.25,
        );
        v.fx.burst(_gx, _gy + 16, 14, 16, warmYellow, speed: 230, up: 170, life: 0.5, size: 4, gravity: 500);
      case SimEvent.generatorOff:
        // Out of fuel (not switched off by the mains coming back): the last
        // cough of the engine, which is what throws them back.
        if (_lastFuel < 0.5 && s.phase == Phase.dark) {
          _cough = 0;
          v.fx.burst(
            _gx + ItemModels.exhaustX,
            _gy + ItemModels.exhaustY,
            ItemModels.exhaustZ,
            14,
            _smokeDark,
            speed: 90,
            up: 150,
            life: 1.1,
            size: 12,
            gravity: -24,
            glow: 0.3,
          );
          v.fx.burst(_exhaustX, _exhaustY, _exhaustZ, 12, _lowOrange,
              speed: 260, up: 220, life: 0.45, size: 4, gravity: 600);
        }
        _lastFuel = b.generatorTime;
      default:
    }
  }

  @override
  void lights(Lights l, SimView v) {
    final s = v.sim;
    final it = s.itemRules;
    if (_light > 0.02) {
      // Three lamps in one place make the whole safe circle bright, with a
      // soft spill beyond it. The last one breathes when the fuel is low.
      final reach = _radius * _lightReach;
      l.point(_gx, _gy, reach, _light);
      l.point(_gx, _gy, reach, _light);
      l.point(_gx, _gy, reach, _light * (0.25 + 0.75 * _genGlow(it)));
    }
    if (!_playing(s)) return;
    for (final p in it.pickups) {
      if (p.active) l.point(p.x, p.y, p.kind == PickupKind.fuel ? 46 : 38, 0.85);
    }
    // The generator calls for the fuel that is being carried.
    if (it.carryingFuel && !it.generatorOn) {
      l.point(_gx, _gy, 84, 0.62 + 0.2 * math.sin(v.time * 5));
    }
  }

  @override
  void ground(Canvas canvas, SimView v) {
    final s = v.sim;
    final it = s.itemRules;
    if (it.generatorOn) {
      // The safe floor.
      v.fill.color = _safeFloor;
      canvas.drawCircle(_genAt, _radius, v.fill);
    }
    v.fill.color = _shadow;
    canvas.drawOval(_genShadow, v.fill);
    if (!_playing(s)) return;
    for (final p in it.pickups) {
      if (!p.active) continue;
      canvas.drawOval(Rect.fromLTRB(p.x - 11, p.y - 5, p.x + 11, p.y + 7), v.fill);
    }
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    final s = v.sim;
    final it = s.itemRules;
    final t = v.time;

    if (it.generatorOn) _drawSafeCircle(canvas, v, it);

    if (_cough < _coughTime) {
      // The backfire: one ring that runs out to where it threw them.
      final p = _cough / _coughTime;
      canvas.save();
      canvas.clipRect(_yard);
      v.stroke
        ..color = _lowOrange.withValues(alpha: (1 - p) * 0.9)
        ..strokeWidth = 10 * (1 - p) + 2;
      canvas.drawCircle(_genAt, _radius + (b.generatorStopReach + 30) * CardMoves.smooth(p), v.stroke);
      canvas.restore();
    }

    if (!_playing(s)) return;

    // Rings round the pickups, on top of the darkness: finding them is the
    // point.
    for (final p in it.pickups) {
      if (!p.active) continue;
      final show = _cellShow(p, v.settings.calm);
      if (show <= 0) continue;
      final pulse = 0.5 + 0.5 * math.sin(t * 6 + p.y);
      final at = Offset(p.x, p.y);
      if (p.kind == PickupKind.battery) {
        v.stroke
          ..color = _cellGreen.withValues(alpha: (0.3 + 0.4 * pulse) * show)
          ..strokeWidth = 2.5;
        canvas.drawCircle(at, 18 + pulse * 4, v.stroke);
      } else {
        v.stroke
          ..color = _canRed.withValues(alpha: 0.45 + 0.45 * pulse)
          ..strokeWidth = 3.5;
        canvas.drawCircle(at, 23 + pulse * 6, v.stroke);
        // A slow ping, so the can is found from across the yard.
        final ping = (t * 0.8 + p.x * 0.01) % 1;
        v.stroke
          ..color = warmYellow.withValues(alpha: (1 - ping) * 0.7)
          ..strokeWidth = 3;
        canvas.drawCircle(at, 26 + ping * 46, v.stroke);
      }
    }

    if (it.carryingFuel && !it.generatorOn) {
      // "Bring it here": the ring is how close the can must come.
      final pulse = (t * 1.2) % 1;
      canvas.save();
      canvas.clipRect(_yard);
      v.stroke
        ..color = warmYellow.withValues(alpha: 1 - pulse)
        ..strokeWidth = 5;
      canvas.drawCircle(_genAt, b.generatorUseRadius + pulse * 44, v.stroke);
      v.stroke
        ..color = warmYellow
        ..strokeWidth = 4;
      canvas.drawCircle(_genAt, b.generatorUseRadius, v.stroke);
      canvas.restore();
    }
  }

  /// The safe circle: a warm floor, a clear edge, and the bright part of the
  /// edge that runs down as the fuel burns.
  void _drawSafeCircle(Canvas canvas, SimView v, ItemRules it) {
    final ending = it.generatorEnding;
    final glow = 0.4 + 0.6 * _genGlow(it);
    final share = (it.generatorTime / b.generatorTime).clamp(0.0, 1.0);
    final Color c = ending ? _lowRed : warmYellow;
    canvas.save();
    canvas.clipRect(_yard);
    v.fill.color = _safeGlow;
    canvas.drawCircle(_genAt, _radius, v.fill);

    // The whole edge, faint, with a dark line outside it so it shows on a
    // lit floor too.
    v.stroke
      ..color = const Color(0x66000010)
      ..strokeWidth = 3;
    canvas.drawCircle(_genAt, _radius + 5, v.stroke);
    v.stroke
      ..color = c.withValues(alpha: 0.45)
      ..strokeWidth = 4;
    canvas.drawCircle(_genAt, _radius, v.stroke);

    // Short marks just inside the edge, turning slowly: a guard rail of light.
    canvas.save();
    canvas.translate(_gx, _gy);
    canvas.rotate(v.time * 0.25);
    v.stroke
      ..color = c.withValues(alpha: 0.5 * glow)
      ..strokeWidth = 3;
    for (var i = 0; i < 20; i++) {
      canvas.drawLine(const Offset(_radius - 13, 0), const Offset(_radius - 6, 0), v.stroke);
      canvas.rotate(math.pi / 10);
    }
    canvas.restore();

    // The fuel left.
    final sweep = (_arcTo - _arcFrom) * share;
    v.stroke
      ..color = c.withValues(alpha: glow)
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(_ringRect, _arcFrom, sweep, false, v.stroke);
    v.stroke.strokeCap = StrokeCap.butt;
    final a = _arcFrom + sweep;
    v.fill.color = _white.withValues(alpha: glow);
    canvas.drawCircle(Offset(_gx + math.cos(a) * _radius, _gy + math.sin(a) * _radius), 7, v.fill);
    canvas.restore();
  }

  @override
  void build(Scene3 s, SimView v) {
    final sim = v.sim;
    final it = sim.itemRules;
    final t = v.time;
    final calm = v.settings.calm;
    final playing = _playing(sim);
    final wantsFuel = playing && it.carryingFuel && !it.generatorOn;

    // ── The generator ───────────────────────────────────────────────────────
    final on = it.generatorOn;
    final shake = on ? (calm ? 0.45 : 1.0) : 0.0;
    var hop = 0.0, squash = 1.0, cord = 0.0;
    if (_kick < _kickTime) {
      final k = _kick / _kickTime;
      hop = math.sin(k * math.pi) * 9;
      squash = 1 + 0.16 * math.sin(k * math.pi * 2);
      cord = -9 * (1 - k);
    } else if (on) {
      cord = math.sin(t * 18) * 2.5;
    }
    if (_cough < 0.3) hop += math.sin(_cough / 0.3 * math.pi) * 5;
    s.push();
    s.translate(
      _gx + math.sin(t * 61) * 1.2 * shake,
      _gy + math.cos(t * 47) * 0.9 * shake,
      hop + (math.sin(t * 38) + 1) * 0.5 * shake,
    );
    s.rotateZ(math.sin(t * 33) * 0.028 * shake);
    s.scale(_genScale / math.sqrt(squash), _genScale / math.sqrt(squash), _genScale * squash);
    // Off, it is a faint shape in its corner; it is never quite lost.
    s.lightFixed(math.max(0.2, v.lightList.at(_gx, _gy)));
    ItemModels.generator(s, on: on, light: _light, cord: cord, breath: math.sin(t * 40) * shake);
    if (_light > 0.02) {
      s.glow = 1;
      s.bias = -30;
      s.disc(ItemModels.workLightX, ItemModels.workLightY, ItemModels.workLightZ, 30 * _light, _workHalo,
          edge: _workHaloEdge);
      s.bias = 0;
      s.glow = 0;
    }
    s.pop();

    if (wantsFuel) {
      // A fat arrow bouncing over it.
      s.push();
      s.translate(_gx, _gy, 82 + (math.sin(t * 7) + 1) * 6);
      s.rotateZ(t * 2.4);
      s.glow = 1;
      ItemModels.arrow(s, warmYellow, _white);
      s.glow = 0;
      s.pop();
    }
    s.lightPerVertex();
    if (!playing) return;

    // ── Pickups: they spin, bob and shine, so they are found in the dark ────
    for (final p in it.pickups) {
      if (!p.active) continue;
      final show = _cellShow(p, calm);
      if (show <= 0) continue;
      final fuel = p.kind == PickupKind.fuel;
      // Drops in with a bounce.
      final pop = CardMoves.bounce(p.age / 0.45);
      final bob = math.sin(t * 4 + p.x) * 3;
      final z = (fuel ? 5 : 17) + bob + (1 - math.min(1.0, p.age / 0.3)) * 26;
      s.alpha = show;
      s.glow = 1;
      s.bias = 14;
      s.disc(p.x, p.y, z + (fuel ? 14 : 0), fuel ? 30 : 25, fuel ? _canHalo : _cellHalo,
          edge: fuel ? _canHaloEdge : _cellHaloEdge, sides: 8);
      s.bias = 0;
      s.glow = 0;
      s.lightFixed(1);
      s.push();
      s.translate(p.x, p.y, z);
      s.rotateZ(t * (fuel ? 1.7 : 3.1) + p.y);
      if (fuel) {
        s.rotateX(math.sin(t * 2.3) * 0.16);
        s.scale(_canScale * pop);
        ItemModels.fuelCan(s);
      } else {
        s.rotateX(1.05);
        s.scale(_cellScale * pop);
        ItemModels.cell(s);
      }
      s.pop();
    }
    s.alpha = 1;

    if (it.carryingFuel) {
      // The can rides above the player's head, swaying as they run.
      s.lightFixed(math.max(0.75, v.lightList.at(sim.px, sim.py)));
      s.push();
      s.translate(sim.px, sim.py, _carryHeight + math.sin(t * 6) * 2);
      s.rotateZ(math.sin(t * 2.6) * 0.5);
      s.rotateX(math.sin(t * 6) * 0.12);
      ItemModels.fuelCan(s);
      s.pop();
    }
    s.lightPerVertex();
  }

  @override
  void glow(Canvas canvas, SimView v) {
    final s = v.sim;
    final it = s.itemRules;
    if (!it.generatorOn) return;
    final t = v.time;

    // A fuel bar over the generator as well, for when the ring is crowded.
    final ending = it.generatorEnding;
    final glow = 0.4 + 0.6 * _genGlow(it);
    v.cam.project(_gx, _gy, 132);
    canvas.save();
    canvas.translate(v.cam.sx, v.cam.sy);
    v.fill.color = const Color(0xE60B1030);
    canvas.drawRRect(_fuelBack, v.fill);
    v.fill.color = _shell;
    canvas.drawRRect(_fuelTrack, v.fill);
    v.fill.color = (ending ? _lowRed : warmYellow).withValues(alpha: glow);
    final share = (it.generatorTime / b.generatorTime).clamp(0.0, 1.0);
    canvas.save();
    canvas.clipRRect(_fuelTrack);
    canvas.drawRect(Rect.fromLTWH(-27, -3.5, 54 * share, 7), v.fill);
    canvas.restore();
    canvas.restore();

    if (_calling(s)) {
      // Its noise carries over the fence: little arcs of sound.
      v.cam.project(_gx + 46, _gy + 6, 14);
      final x = v.cam.sx, y = v.cam.sy;
      v.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 3; i++) {
        final p = (t * 1.5 + i / 3) % 1;
        v.stroke.color = paleBlue.withValues(alpha: (1 - p) * 0.85);
        canvas.drawArc(Rect.fromCircle(center: Offset(x - 16, y), radius: 16 + p * 30), -0.6, 1.2, false, v.stroke);
      }
      v.stroke.strokeCap = StrokeCap.butt;
    }
  }

  // ── HUD ───────────────────────────────────────────────────────────────────

  /// A battery cell about 16 wide and 28 tall, centred on the origin.
  void _drawCell(Canvas canvas, SimView v) {
    v.fill.color = _white;
    canvas.drawRect(const Rect.fromLTWH(-3.5, -15, 7, 4), v.fill);
    v.fill.color = _cellGreen;
    canvas.drawRRect(_cellShape, v.fill);
    v.fill.color = warmYellow;
    canvas.drawRect(const Rect.fromLTWH(-8, -8, 16, 5), v.fill);
    v.fill.color = _white;
    canvas.drawRect(const Rect.fromLTWH(-4.5, 3, 9, 3), v.fill);
    canvas.drawRect(const Rect.fromLTWH(-1.5, 0, 3, 9), v.fill);
  }

  void _drawCan(Canvas canvas, SimView v) {
    v.fill.color = _canRed;
    canvas.drawPath(_can, v.fill);
    v.stroke
      ..color = _canDark
      ..strokeWidth = 2;
    canvas.drawPath(_can, v.stroke);
    // Spout, handle and the cross pressed into the side.
    v.fill.color = warmYellow;
    canvas.drawRect(const Rect.fromLTWH(4, -18, 5, 5), v.fill);
    v.stroke.strokeWidth = 2.5;
    canvas.drawLine(const Offset(-8, -4), const Offset(-2, -10), v.stroke);
    canvas.drawLine(const Offset(-6, 0), const Offset(6, 10), v.stroke);
    canvas.drawLine(const Offset(6, 0), const Offset(-6, 10), v.stroke);
  }

  @override
  void hud(Canvas canvas, SimView v) {
    final s = v.sim;
    if (s.phase == Phase.ready) return;
    final it = s.itemRules;
    final t = v.time;
    final calm = v.settings.calm;
    final level = s.battery.clamp(0.0, 1.0);
    final low = level < b.batteryLowLevel;

    _drawGauge(canvas, v, level, low);

    if (it.carryingFuel) {
      canvas.save();
      canvas.translate(392, 26 + math.sin(t * 5) * 1.5);
      canvas.rotate(math.sin(t * 2.5) * 0.12);
      canvas.scale(0.7);
      _drawCan(canvas, v);
      canvas.restore();
    }

    if (!_playing(s)) return;

    // First-time teaching, one hint at a time. Nothing is taught during a
    // boss fight: there is enough to read, and the hint keeps for later.
    if (s.bossRules.boss != null || s.phase != Phase.dark) return;
    if (!_lowHintShown && low) {
      _lowHintShown = true;
      _lowHintUntil = t + _hintTime;
    }
    if (!_fuelHintShown && it.fuelOnGround != null) {
      _fuelHintShown = true;
      _fuelHintUntil = t + _hintTime;
    }
    if (t < _lowHintUntil && low) {
      _drawHint(canvas, v, _lowWords, _hintLow, _lowHintUntil - t, false, calm);
    } else if (t < _fuelHintUntil && !it.generatorOn) {
      _drawHint(canvas, v, _fuelWords, _hintText, _fuelHintUntil - t, true, calm);
    }
  }

  /// The gauge: a chunky battery lying on its side with the nub on the
  /// right. It drains from the right, goes orange and then red, and beats
  /// when it is low.
  void _drawGauge(Canvas canvas, SimView v, double level, bool low) {
    final t = v.time;
    final calm = v.settings.calm;
    final Color c = level > 0.6 ? _cellGreen : (low ? _lowRed : _lowOrange);
    final beat = low ? 0.5 + 0.5 * math.sin(t * (calm ? 3 : 6.5)) : 0.0;
    final bump = _bump < _bumpTime ? 1 - _bump / _bumpTime : 0.0;
    final grow = 1 + 0.16 * bump * bump + (calm ? 0 : 0.045 * beat);
    final centre = _gaugeBody.center;

    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(grow);
    canvas.translate(-centre.dx, -centre.dy);

    final Color edge = low ? Color.lerp(paleBlue, _lowRed, beat)! : paleBlue;
    v.fill.color = edge;
    canvas.drawRRect(_gaugeNub, v.fill);
    v.fill.color = _shell;
    canvas.drawRRect(_gaugeShape, v.fill);

    // Nearly empty: the last sliver fades in and out. It is never drawn
    // empty, because the torch never goes out.
    final nearlyEmpty = level < 0.15;
    final alpha = nearlyEmpty ? 0.6 + 0.4 * math.sin(t * (calm ? 3.5 : 7)) : 1.0;
    final inner = _gaugeInner;
    final width = math.max(6.0, inner.width * level);
    v.fill.color = c.withValues(alpha: alpha);
    canvas.drawRect(Rect.fromLTWH(inner.left, inner.top, width, inner.height), v.fill);
    // A shine along the top, and the gaps between the cells.
    v.fill.color = const Color(0x55FFFFFF);
    canvas.drawRect(Rect.fromLTWH(inner.left, inner.top, width, 3.5), v.fill);
    v.fill.color = _shell;
    for (final gap in _gaugeGaps) {
      canvas.drawRect(gap, v.fill);
    }
    // The bolt in the middle.
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(1.15);
    v.fill.color = _shell;
    canvas.drawPath(_bolt, v.fill);
    canvas.scale(0.72);
    v.fill.color = low ? Color.lerp(_white, _lowRed, beat * 0.6)! : _white;
    canvas.drawPath(_bolt, v.fill);
    canvas.restore();

    if (bump > 0) {
      // A cell went in: one soft flash.
      v.fill.color = _white.withValues(alpha: 0.7 * bump);
      canvas.drawRRect(_gaugeShape, v.fill);
    }
    v.stroke
      ..color = edge
      ..strokeWidth = 2.5;
    canvas.drawRRect(_gaugeShape, v.stroke);
    canvas.restore();
  }

  /// One line of teaching on a dark pill, with a small picture of the thing.
  /// It slides in from the right and slides out again.
  void _drawHint(Canvas canvas, SimView v, String words, TextPaint paint, double left, bool fuel, bool calm) {
    var pill = fuel ? _fuelPill : _lowPill;
    if (pill == null) {
      final width = paint.getLineMetrics(words).width;
      pill = RRect.fromRectAndRadius(
        Rect.fromLTRB(_hintAt.x - width - 30, _hintY - 10, SimView.batteryBar.right, _hintY + 10),
        const Radius.circular(10),
      );
      if (fuel) {
        _fuelPill = pill;
      } else {
        _lowPill = pill;
      }
    }
    final age = _hintTime - left;
    final slide = 1 - CardMoves.smooth(math.min(age, left) / 0.3);
    // Late in a run the row of owned upgrades reaches under the hint: then
    // the hint goes one line lower, clear of the row and of the strip.
    final row = CardMoves.rowLeft + CardMoves.rowWidth(v.sim.upgradeRules.level);
    final lower = row + _hintGap > pill.left ? _hintLower : 0.0;
    canvas.save();
    canvas.translate(0, lower);
    // It slides in from the edge of the play column, not from the edge of a
    // wide screen, where it would cross the scenery.
    canvas.clipRect(_hintWindow);
    canvas.translate(slide * (pill.width + 30), 0);
    v.fill.color = _pillBack;
    canvas.drawRRect(pill, v.fill);
    paint.render(canvas, words, _hintAt, anchor: Anchor.centerRight);
    canvas.save();
    canvas.translate(pill.left + 13, _hintY + (calm ? 0 : math.sin(v.time * 6) * 1.2));
    canvas.scale(0.5);
    if (fuel) {
      _drawCan(canvas, v);
    } else {
      _drawCell(canvas, v);
    }
    canvas.restore();
    canvas.restore();
  }
}
