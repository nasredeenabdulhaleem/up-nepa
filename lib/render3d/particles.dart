import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'scene3.dart';

/// A fixed pool of little flying bits: dust, puffs, sparks of light,
/// confetti. They belong to the drawing only and never affect the rules.
/// When the pool is full the oldest bit is reused.
class Particles {
  static const int max = 520;

  /// A bit bigger than this is a puff (smoke, dust) and is drawn rounder;
  /// smaller ones are sparks and specks, for which a diamond does.
  static const double _puff = 6.5;

  final Float32List _x = Float32List(max), _y = Float32List(max), _z = Float32List(max);
  final Float32List _vx = Float32List(max), _vy = Float32List(max), _vz = Float32List(max);
  final Float32List _life = Float32List(max), _span = Float32List(max);
  final Float32List _size = Float32List(max), _gravity = Float32List(max), _drag = Float32List(max);
  final Float32List _glow = Float32List(max);
  final Float32List _spin = Float32List(max);
  final Int32List _color = Int32List(max);
  int _next = 0;
  final math.Random _random = math.Random(7);

  int get alive {
    var n = 0;
    for (var i = 0; i < max; i++) {
      if (_life[i] > 0) n++;
    }
    return n;
  }

  void clear() {
    for (var i = 0; i < max; i++) {
      _life[i] = 0;
    }
  }

  /// One bit at (x, y, z) moving at (vx, vy, vz). [glow] 1 shines in the
  /// dark, 0 is lit like any model. [gravity] pulls down (negative floats
  /// up); [drag] slows it (per second). With [spin] (turns of a flip per
  /// second, roughly) the bit is a little square that tumbles like confetti.
  void add(
    double x,
    double y,
    double z,
    double vx,
    double vy,
    double vz,
    Color color, {
    double life = 0.6,
    double size = 4,
    double gravity = 300,
    double drag = 1.5,
    double glow = 1,
    double spin = 0,
  }) {
    final i = _next;
    _next = (_next + 1) % max;
    _x[i] = x;
    _y[i] = y;
    _z[i] = z;
    _vx[i] = vx;
    _vy[i] = vy;
    _vz[i] = vz;
    _life[i] = _span[i] = life;
    _size[i] = size;
    _gravity[i] = gravity;
    _drag[i] = drag;
    _glow[i] = glow;
    _spin[i] = spin;
    _color[i] = color.toARGB32();
  }

  /// [count] bits thrown out in every direction from one point. [up] adds
  /// upward speed; [spread] is how far from the point they may start.
  void burst(
    double x,
    double y,
    double z,
    int count,
    Color color, {
    double speed = 120,
    double up = 80,
    double life = 0.6,
    double size = 4,
    double gravity = 300,
    double drag = 1.5,
    double glow = 1,
    double spread = 0,
    double spin = 0,
  }) {
    for (var n = 0; n < count; n++) {
      final a = _random.nextDouble() * math.pi * 2;
      final v = speed * (0.35 + 0.65 * _random.nextDouble());
      final r = spread * _random.nextDouble();
      add(
        x + math.cos(a) * r,
        y + math.sin(a) * r,
        z,
        math.cos(a) * v,
        math.sin(a) * v,
        up * (0.4 + 0.6 * _random.nextDouble()),
        color,
        life: life * (0.6 + 0.4 * _random.nextDouble()),
        size: size * (0.6 + 0.4 * _random.nextDouble()),
        gravity: gravity,
        drag: drag,
        glow: glow,
        spin: spin,
      );
    }
  }

  void update(double dt) {
    for (var i = 0; i < max; i++) {
      if (_life[i] <= 0) continue;
      _life[i] -= dt;
      final keep = math.max(0.0, 1 - _drag[i] * dt);
      _vx[i] *= keep;
      _vy[i] *= keep;
      _vz[i] = _vz[i] * keep - _gravity[i] * dt;
      _x[i] += _vx[i] * dt;
      _y[i] += _vy[i] * dt;
      _z[i] += _vz[i] * dt;
      // Bounce softly on the ground.
      if (_z[i] < 0) {
        _z[i] = 0;
        _vz[i] = -_vz[i] * 0.35;
      }
    }
  }

  void build(Scene3 s) {
    s.resetMaterial();
    for (var i = 0; i < max; i++) {
      final life = _life[i];
      if (life <= 0) continue;
      final share = life / _span[i];
      s.glow = _glow[i];
      // Shrink and fade over the last half of its life.
      s.alpha = share < 0.5 ? share * 2 : 1;
      final spin = _spin[i];
      if (spin != 0) {
        // Confetti: a square seen more or less edge on as it tumbles.
        final flip = math.cos(spin * life * 6.3 + i).abs();
        s.disc(_x[i], _y[i], _z[i], _size[i], Color(_color[i]), sides: 4, squash: 0.18 + 0.82 * flip);
      } else {
        final size = _size[i];
        s.disc(_x[i], _y[i], _z[i], size * (0.5 + 0.5 * share), Color(_color[i]), sides: size > _puff ? 6 : 4);
      }
    }
    s.resetMaterial();
  }
}
