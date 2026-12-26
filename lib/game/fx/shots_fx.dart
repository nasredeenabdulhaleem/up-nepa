import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'fx_math.dart';
import 'light_mesh.dart';

/// Things that fly: the torch's bolts of light, the units enemies drop, and
/// the sparks enemies throw.
class ShotsFx {
  /// Heights above the ground.
  static const double boltHeight = 22, sparkHeight = 10, unitHeight = 14;

  /// When this layer has put this many triangles in the scene, the rest of
  /// the frame's shapes are drawn in a cheaper way.
  static const int _sceneBudget = 1100;

  static const Color _boltCore = Color(0xFFFFFFFF);
  static const Color _unitFront = Color(0xFFFFE066);
  static const Color _unitBack = Color(0xFFE8751A);
  static const Color _sparkBody = Color(0xFFFF6A22);
  static const Color _sparkCore = Color(0xFFFFF3C0);
  static const Color _sparkArm = Color(0xFFFFD890);
  static const Color _sparkArmEnd = Color(0x00FF8A3D);

  // The pools as they were last frame, to notice what ended and where.
  final Uint8List _boltOn = Uint8List(b.maxBolts);
  final Float32List _boltX = Float32List(b.maxBolts), _boltY = Float32List(b.maxBolts);
  final Float32List _boltVx = Float32List(b.maxBolts), _boltVy = Float32List(b.maxBolts);
  final Uint8List _unitOn = Uint8List(b.maxUnits);
  final Float32List _unitX = Float32List(b.maxUnits), _unitY = Float32List(b.maxUnits);
  final Uint8List _enemyOn = Uint8List(b.maxEnemies);
  final Float32List _enemyX = Float32List(b.maxEnemies), _enemyY = Float32List(b.maxEnemies);
  final Float32List _enemyR = Float32List(b.maxEnemies);

  /// Units picked up since the last frame.
  int _pickups = 0;

  // Small flashes in the world: age (below 0 is free), x, y, kind.
  static const int _maxFlashes = 24;
  static const double _hitFlash = 0.16, _pickFlash = 0.26;

  /// Where a bolt lands it leaves a pool of light on the ground for this
  /// long (the white flash itself is over after [_hitFlash]).
  static const double _hitGlow = 0.34;
  static const double _hitPool = 78, _pickPool = 54;
  final Paint _poolPaint = Paint()
    ..blendMode = BlendMode.plus
    ..shader = Gradient.radial(
      Offset.zero,
      1,
      const [Color(0x70FFE2A0), Color(0x2CFFC860), Color(0x00FFB040)],
      const [0, 0.45, 1],
    );
  static final List<Color> _poolFade = List.generate(17, (i) => Color.fromRGBO(255, 255, 255, i / 16));
  final Float32List _flashAge = Float32List(_maxFlashes)..fillRange(0, _maxFlashes, -1);
  final Float32List _flashX = Float32List(_maxFlashes), _flashY = Float32List(_maxFlashes);
  final Uint8List _flashKind = Uint8List(_maxFlashes);
  int _nextFlash = 0;

  // Streaks of light from a picked-up unit to the meter, on the screen.
  static const int _maxStreaks = 16;
  static const double _streakTime = 0.46;
  final Float32List _streakAge = Float32List(_maxStreaks)..fillRange(0, _maxStreaks, -1);
  final Float32List _streakX = Float32List(_maxStreaks), _streakY = Float32List(_maxStreaks);
  final Float32List _streakBend = Float32List(_maxStreaks);
  int _nextStreak = 0;
  double _meterPulse = 0;

  void event(SimEvent e, SimView v) {
    if (e == SimEvent.unitPickup) _pickups++;
  }

  void _flash(double x, double y, int kind) {
    final i = _nextFlash;
    _nextFlash = (_nextFlash + 1) % _maxFlashes;
    _flashAge[i] = 0;
    _flashX[i] = x;
    _flashY[i] = y;
    _flashKind[i] = kind;
  }

  void update(double dt, SimView v) {
    final sim = v.sim;
    _meterPulse = math.max(0, _meterPulse - dt / 0.22);
    for (var i = 0; i < _maxFlashes; i++) {
      if (_flashAge[i] < 0) continue;
      _flashAge[i] += dt;
      if (_flashAge[i] >= (_flashKind[i] == 0 ? _hitGlow : _pickFlash)) _flashAge[i] = -1;
    }
    for (var i = 0; i < _maxStreaks; i++) {
      if (_streakAge[i] < 0) continue;
      _streakAge[i] += dt;
      if (_streakAge[i] >= _streakTime) {
        _streakAge[i] = -1;
        _meterPulse = 1;
      }
    }

    // A bolt that stopped next to an enemy hit it: a small flash there.
    final live = sim.phase == Phase.dark && sim.phaseTime > 0.1;
    for (var i = 0; i < b.maxBolts; i++) {
      final bolt = sim.bolts[i];
      if (_boltOn[i] == 1 && live) {
        final jumpX = bolt.x - _boltX[i], jumpY = bolt.y - _boltY[i];
        if (!bolt.active || jumpX * jumpX + jumpY * jumpY > 80 * 80) {
          final hx = _boltX[i] + _boltVx[i] * 0.012, hy = _boltY[i] + _boltVy[i] * 0.012;
          for (var k = 0; k < b.maxEnemies; k++) {
            if (_enemyOn[k] == 0) continue;
            final dx = hx - _enemyX[k], dy = hy - _enemyY[k];
            final reach = _enemyR[k] + 26;
            if (dx * dx + dy * dy > reach * reach) continue;
            _flash(hx, hy, 0);
            v.fx.burst(hx, hy, boltHeight, 4, const Color(0xFFFFE9A0), speed: 110, up: 70, life: 0.28, size: 2.6);
            break;
          }
        }
      }
      _boltOn[i] = bolt.active ? 1 : 0;
      _boltX[i] = bolt.x;
      _boltY[i] = bolt.y;
      _boltVx[i] = bolt.vx;
      _boltVy[i] = bolt.vy;
    }
    for (var k = 0; k < b.maxEnemies; k++) {
      final e = sim.enemies[k];
      _enemyOn[k] = e.active ? 1 : 0;
      _enemyX[k] = e.x;
      _enemyY[k] = e.y;
      _enemyR[k] = e.radius;
    }

    // A unit that vanished while one was picked up: a sparkle, and a streak
    // of light that flies up to the meter.
    for (var i = 0; i < b.maxUnits; i++) {
      final u = sim.units[i];
      if (_unitOn[i] == 1 && !u.active && _pickups > 0) {
        _pickups--;
        final x = _unitX[i], y = _unitY[i];
        _flash(x, y, 1);
        v.fx.burst(x, y, unitHeight, 6, const Color(0xFFFFE9A0), speed: 80, up: 150, life: 0.4, size: 3);
        v.cam.project(x, y, unitHeight);
        final s = _nextStreak;
        _nextStreak = (_nextStreak + 1) % _maxStreaks;
        _streakAge[s] = 0;
        _streakX[s] = v.cam.sx;
        _streakY[s] = v.cam.sy;
        _streakBend[s] = (hash01(i * 3.7 + v.time) - 0.5) * 150;
      }
      _unitOn[i] = u.active ? 1 : 0;
      _unitX[i] = u.x;
      _unitY[i] = u.y;
    }
    _pickups = 0;
  }

  /// How strong the pool of light of flash [i] is right now, 0 to 1.
  double _pool(int i) {
    final u = _flashAge[i] / (_flashKind[i] == 0 ? _hitGlow : _pickFlash);
    return (1 - u) * (1 - u);
  }

  /// A bolt that lands (and a unit that is picked up) lights the ground and
  /// whoever stands there for a moment.
  void lights(Lights l, SimView v) {
    if (v.dark <= 0) return;
    final gentle = v.settings.calm ? 0.5 : 1.0;
    for (var i = 0; i < _maxFlashes; i++) {
      if (_flashAge[i] < 0) continue;
      final hit = _flashKind[i] == 0;
      l.point(_flashX[i], _flashY[i], hit ? _hitPool : _pickPool, (hit ? 0.8 : 0.5) * _pool(i) * gentle);
    }
  }

  /// Soft pools of light on the ground under sparks and units, so where
  /// they are is never in doubt.
  void groundGlow(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (v.dark > 0) {
      // The warm stain of light where a bolt has just landed.
      final gentle = v.settings.calm ? 0.5 : 1.0;
      for (var i = 0; i < _maxFlashes; i++) {
        if (_flashAge[i] < 0 || _flashKind[i] != 0) continue;
        _poolPaint.color = _poolFade[(_pool(i) * gentle * 16).round()];
        canvas.save();
        canvas.translate(_flashX[i], _flashY[i]);
        canvas.scale(_hitPool * 0.8);
        canvas.drawCircle(Offset.zero, 1, _poolPaint);
        canvas.restore();
      }
    }
    for (final p in sim.sparks) {
      if (!p.active) continue;
      // A faint pool and a clear ring: exactly where it is on the ground.
      final at = Offset(p.x, p.y);
      v.fill.color = const Color(0x38FF6A22);
      canvas.drawCircle(at, p.radius * 2.2, v.fill);
      v.stroke
        ..color = const Color(0xC0FF9A3D)
        ..strokeWidth = 1.8;
      canvas.drawCircle(at, p.radius * 1.5, v.stroke);
    }
    v.fill.color = const Color(0x30FFD45A);
    for (final u in sim.units) {
      if (!u.active) continue;
      canvas.drawCircle(Offset(u.x, u.y), 11, v.fill);
    }
  }

  void build(Scene3 s, SimView v) {
    final sim = v.sim;
    final calm = v.settings.calm;
    final start = s.triangles;
    s.glow = 1;

    // Units: a little lightning bolt, two flat faces back to back, turning
    // and bobbing.
    s.twoSided = true;
    for (var i = 0; i < b.maxUnits; i++) {
      final u = sim.units[i];
      if (!u.active) continue;
      final left = b.unitLifetime - u.age;
      if (left < 3) {
        // About to vanish: blink (or, when calm, breathe).
        if (calm) {
          s.alpha = 0.6 + 0.4 * math.sin(u.age * 5);
        } else if ((u.age * 8).floor().isOdd) {
          continue;
        }
      }
      // It rocks from side to side, so it never turns edge on to the camera.
      final spin = math.sin(v.time * 2.8 + i * 1.3) * 1.05;
      final grow = backOut(u.age / 0.25) * 1.25;
      final z = unitHeight + math.sin(v.time * 4.2 + i * 0.9) * 3;
      // A glint each time it faces the camera.
      final facing = math.cos(spin);
      final glint = facing * facing * facing * facing;
      s.push();
      s.translate(u.x, u.y, z);
      // Leaning back, to face the camera that looks down on it.
      s.rotateX(0.62);
      s.rotateZ(spin);
      s.scale(grow);
      // The darker back, a little bigger, shows round the edge like a rim.
      s.white = 0;
      _token(s, -1.8, 1.28, _unitBack);
      s.white = 0.75 * glint * glint * glint;
      _token(s, 1.8, 1, _unitFront);
      s.pop();
      s.alpha = 1;
      if (s.triangles - start > _sceneBudget) break;
    }
    s.white = 0;
    s.twoSided = false;

    // Bolts: the bright head (the tail is added light, see [glow]).
    for (final bolt in sim.bolts) {
      if (!bolt.active) continue;
      s.disc(bolt.x, bolt.y, boltHeight, 3.6, _boltCore, sides: 6);
    }

    // Sparks: an angry orange ball with a white-hot core that trembles and
    // two jagged arms that jump about.
    final beat = (v.time * (calm ? 7 : 22)).floorToDouble();
    for (var i = 0; i < b.maxSparks; i++) {
      final p = sim.sparks[i];
      if (!p.active) continue;
      final cheap = s.triangles - start > _sceneBudget;
      final r = p.radius;
      final tremble = calm ? 1.0 : 0.82 + 0.18 * math.sin(v.time * 37 + i * 1.9);
      s.disc(p.x, p.y, sparkHeight, r * 1.05, _sparkBody, sides: cheap ? 5 : 8);
      s.disc(p.x, p.y, sparkHeight, r * 0.58 * tremble, _sparkCore, sides: cheap ? 4 : 6);
      if (cheap) continue;
      for (var arm = 0; arm < 2; arm++) {
        final a = hash01(i * 7.1 + arm * 3.3 + beat) * math.pi * 2;
        final reach = r * (1.7 + 0.7 * hash01(i * 1.3 + arm + beat));
        s.ribbon(
          p.x,
          p.y,
          sparkHeight,
          p.x + math.cos(a) * reach,
          p.y,
          sparkHeight + math.sin(a) * reach,
          3,
          _sparkArm,
          end: _sparkArmEnd,
        );
      }
    }
    s.resetMaterial();
  }

  /// The lightning-bolt shape of a unit, flat, at depth [y].
  void _token(Scene3 s, double y, double k, Color color) {
    s.tri(4.4 * k, y, 10 * k, -5.8 * k, y, -1.6 * k, 2.6 * k, y, -1.6 * k, color);
    s.tri(-2.6 * k, y, 1.6 * k, 5.8 * k, y, 1.6 * k, -4.4 * k, y, -10 * k, color);
  }

  /// Added light over the scene: tails, halos and flashes.
  void glow(LightMesh m, SimView v) {
    final sim = v.sim;
    final cam = v.cam;

    for (final bolt in sim.bolts) {
      if (!bolt.active) continue;
      final speed = math.sqrt(bolt.vx * bolt.vx + bolt.vy * bolt.vy);
      if (speed < 1) continue;
      // The tail never reaches back behind the torch.
      final dx = bolt.x - sim.px, dy = bolt.y - sim.py;
      final room = math.sqrt(dx * dx + dy * dy) - 20;
      final tail = math.max(4.0, math.min(speed * 0.095, room)) / speed;
      cam.project(bolt.x, bolt.y, boltHeight);
      final hx = cam.sx, hy = cam.sy;
      final unit = cam.scaleAt(bolt.x, bolt.y, boltHeight);
      cam.project(bolt.x - bolt.vx * tail, bolt.y - bolt.vy * tail, boltHeight);
      m.streak(hx, hy, cam.sx, cam.sy, 9 * unit, 0xE6FFE9A0, 0x00FFB03A);
      m.streak(hx, hy, hx + (cam.sx - hx) * 0.55, hy + (cam.sy - hy) * 0.55, 4.5 * unit, 0xFFFFFFFF, 0x00FFF3C0);
      m.disc(hx, hy, 10 * unit, 0x88FFE9A0, 0x00FFC94A, sides: 8);
    }

    for (final p in sim.sparks) {
      if (!p.active) continue;
      cam.project(p.x, p.y, sparkHeight);
      final hx = cam.sx, hy = cam.sy;
      final unit = cam.scaleAt(p.x, p.y, sparkHeight);
      cam.project(p.x - p.vx * 0.13, p.y - p.vy * 0.13, sparkHeight);
      m.streak(hx, hy, cam.sx, cam.sy, p.radius * 1.9 * unit, 0xCCFF7A2A, 0x00FF4A1A);
      m.disc(hx, hy, p.radius * 2.7 * unit, 0x70FF8A3D, 0x00FF5A1A, sides: 8);
    }

    final night = 1 - 0.6 * v.power;
    for (var i = 0; i < b.maxUnits; i++) {
      final u = sim.units[i];
      if (!u.active) continue;
      // The halo blinks with the token (see [build]).
      if (!v.settings.calm && b.unitLifetime - u.age < 3 && (u.age * 8).floor().isOdd) continue;
      cam.project(u.x, u.y, unitHeight);
      final r = (20 + 3 * math.sin(v.time * 4.2 + i * 0.9)) * cam.scaleAt(u.x, u.y, unitHeight);
      m.disc(cam.sx, cam.sy, r, LightMesh.tint(0xFFD45A, 0.4 * night), 0x00FFB03A, sides: 8);
    }

    for (var i = 0; i < _maxFlashes; i++) {
      final age = _flashAge[i];
      if (age < 0) continue;
      final hit = _flashKind[i] == 0;
      final u = age / (hit ? _hitFlash : _pickFlash);
      if (u >= 1) continue;
      final z = hit ? boltHeight : unitHeight;
      cam.project(_flashX[i], _flashY[i], z);
      final unit = cam.scaleAt(_flashX[i], _flashY[i], z);
      final fade = (1 - u) * (1 - u);
      if (hit) {
        m.disc(cam.sx, cam.sy, (8 + 14 * u) * unit, LightMesh.tint(0xFFFFFF, 0.9 * fade), 0x00FFD45A, sides: 8);
        m.star(cam.sx, cam.sy, (16 + 18 * u) * unit, 2.2 * unit, LightMesh.tint(0xFFFFFF, fade), 0x00FFE9A0, 0.6);
      } else {
        m.disc(cam.sx, cam.sy, (10 + 26 * u) * unit, LightMesh.tint(0xFFE9A0, 0.7 * fade), 0x00FFC94A);
        m.star(cam.sx, cam.sy, (18 + 22 * u) * unit, 2.4 * unit, LightMesh.tint(0xFFFFFF, fade), 0x00FFE9A0);
      }
    }
  }

  /// Streaks to the meter, drawn over the HUD.
  void overlay(LightMesh m, SimView v) {
    final sim = v.sim;
    const bar = SimView.meterBar;
    final share = clamp01(sim.meter / sim.meterTarget);
    final tx = bar.left + bar.width * share, ty = bar.center.dy;
    for (var i = 0; i < _maxStreaks; i++) {
      final age = _streakAge[i];
      if (age < 0) continue;
      final u = age / _streakTime;
      // Slow to leave, fast to arrive.
      final head = u * u * (0.6 + 0.4 * u);
      final tail = math.max(0.0, head - 0.2);
      final sx = _streakX[i], sy = _streakY[i];
      final cx = sx + _streakBend[i], cy = math.min(sy, ty) + (sy - ty) * 0.35 - 30;
      final hx = _curve(sx, cx, tx, head), hy = _curve(sy, cy, ty, head);
      final qx = _curve(sx, cx, tx, tail), qy = _curve(sy, cy, ty, tail);
      m.streak(hx, hy, qx, qy, 10, 0xF0FFE9A0, 0x00FFB03A);
      m.disc(hx, hy, 9, 0xCCFFF3C0, 0x00FFD45A, sides: 8);
      m.star(hx, hy, 15, 1.8, 0xFFFFFFFF, 0x00FFE9A0);
    }
    if (_meterPulse > 0) {
      m.disc(tx, ty, 14 + 12 * (1 - _meterPulse), LightMesh.tint(0xFFF3C0, 0.8 * _meterPulse), 0x00FFD45A);
      m.star(tx, ty, 30, 2.4, LightMesh.tint(0xFFFFFF, _meterPulse), 0x00FFE9A0);
    }
  }

  static double _curve(double a, double c, double e, double t) =>
      (1 - t) * (1 - t) * a + 2 * t * (1 - t) * c + t * t * e;
}
