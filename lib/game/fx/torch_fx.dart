import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/lights.dart';
import '../../rules/sim.dart';
import '../actors/actor_math.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'fx_math.dart';
import 'light_mesh.dart';

/// The torch as light in the air: a soft cone from the lens down to the
/// ground along the beam, dust drifting in it, a flare at the lens, a wink
/// of light with every shot, and the way it gutters out when the game is
/// lost. All of it is added light, so it never hides anything.
class TorchFx {
  /// Where the lens is: this far in front of the player, this high.
  static const double lensReach = 22 * actorScale, lensHeight = 24 * actorScale;

  /// Slices across the cone.
  static const int _slices = 10;
  static const Color _moteColor = Color(0xC8FFF2C0);

  final math.Random _random = math.Random(5);

  /// Seconds since the game was lost, or below 0.
  double _lost = -1;
  double _muzzle = 0;
  double _moteDebt = 0;

  void event(SimEvent e, SimView v) {
    switch (e) {
      case SimEvent.shoot:
        _muzzle = 1;
      case SimEvent.gameOver:
        _lost = 0;
      case SimEvent.nightStart:
        _lost = -1;
      default:
    }
  }

  /// How much of the torch's light is left (1 except after the game is lost).
  double _alive(SimView v) =>
      v.sim.phase == Phase.gameOver ? gutter(_lost < 0 ? gutterTime : _lost, calm: v.settings.calm) : 1;

  void update(double dt, SimView v) {
    final sim = v.sim;
    _muzzle = math.max(0, _muzzle - dt / 0.09);
    if (_lost >= 0) _lost += dt;
    if (sim.phase != Phase.dark || v.game.runPaused) return;
    // Dust drifting through the beam.
    final len = sim.beamLength, half = sim.beamHalfAngle;
    _moteDebt += dt * 12 * sim.beamBrightness;
    while (_moteDebt >= 1) {
      _moteDebt -= 1;
      final along = 0.14 + 0.8 * _random.nextDouble();
      final a = sim.aim + half * 0.9 * (_random.nextDouble() * 2 - 1);
      final d = along * len;
      v.fx.add(
        sim.px + math.cos(a) * d,
        sim.py + math.sin(a) * d,
        2 + lensHeight * (1 - along) * _random.nextDouble() + 8 * _random.nextDouble(),
        (_random.nextDouble() - 0.5) * 14,
        (_random.nextDouble() - 0.5) * 14,
        2 + _random.nextDouble() * 8,
        _moteColor,
        life: 0.7 + _random.nextDouble() * 0.6,
        size: 1.3 + _random.nextDouble() * 1.1,
        gravity: 0,
        drag: 0,
      );
    }
  }

  /// When the game is lost the beam on the ground gutters out with the cone.
  /// (This layer comes after the player's, so its beam is the one used.)
  void lights(Lights l, SimView v) {
    final sim = v.sim;
    if (sim.phase != Phase.gameOver) return;
    l.beam(sim.px, sim.py, sim.aim, sim.beamLength, sim.beamHalfAngle, sim.beamBrightness * _alive(v));
  }

  // The warm colour the beam gives the ground it falls on. It follows the
  // same curve along the beam as the hole in the dark ([Lights.beamHold]…).
  final Paint _warmPaint = Paint()
    ..blendMode = BlendMode.plus
    ..shader = Gradient.radial(
      Offset.zero,
      1,
      const [Color(0x74FFC466), Color(0x62FFB850), Color(0x3AFFA840), Color(0x00FFA030)],
      const [0, Lights.beamHold, Lights.beamReach, 1],
    );
  final Paint _nearPaint = Paint()
    ..blendMode = BlendMode.plus
    ..shader = Gradient.radial(Offset.zero, 1, const [Color(0x44FFC466), Color(0x00FFA030)]);
  static final List<Color> _strengths = List.generate(33, (i) => Color.fromRGBO(255, 255, 255, i / 32));
  Path _cone = Path();
  double _coneHalf = -1;

  /// Warm light on the ground inside the beam and round the player's feet,
  /// on top of the dark: the yard is blue at night, the torch is yellow.
  void groundGlow(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (sim.phase == Phase.ready) return;
    final night = v.dark / b.darkness;
    if (night <= 0.02) return;
    final half = sim.beamHalfAngle;
    if (half != _coneHalf) {
      _coneHalf = half;
      _cone = Path()
        ..moveTo(0, 0)
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: 1), -half, half * 2, false)
        ..close();
    }
    final strength = clamp01(sim.beamBrightness * _alive(v) * night);
    canvas.save();
    canvas.translate(sim.px, sim.py);
    canvas.save();
    canvas.scale(b.playerGlowRadius);
    _nearPaint.color = _strengths[(night * 32).round().clamp(0, 32)];
    canvas.drawCircle(Offset.zero, 1, _nearPaint);
    canvas.restore();
    canvas.rotate(sim.aim);
    canvas.scale(sim.beamLength);
    _warmPaint.color = _strengths[(strength * 32).round()];
    canvas.drawPath(_cone, _warmPaint);
    canvas.restore();
  }

  void glow(LightMesh m, SimView v) {
    final sim = v.sim;
    if (sim.phase == Phase.ready) return;
    final cam = v.cam;
    final alive = _alive(v);
    final bright = sim.beamBrightness * alive;
    // In the bright time the torch hardly shows.
    final night = 1 - 0.85 * v.power;
    final len = sim.beamLength, half = sim.beamHalfAngle, aim = sim.aim;
    final ca = math.cos(aim), sa = math.sin(aim);
    final lx = sim.px + ca * lensReach, ly = sim.py + sa * lensReach;
    cam.project(lx, ly, lensHeight);
    final sx = cam.sx, sy = cam.sy;
    final unit = cam.scaleAt(lx, ly, lensHeight);

    final strength = 0.2 * bright * night;
    if (strength > 0.004) {
      // The cone: a fan of thin sheets from the lens to where the beam ends
      // on the ground. Each sheet is a little different, which reads as rays.
      var px = 0.0, py = 0.0;
      for (var i = 0; i <= _slices; i++) {
        final a = aim - half + 2 * half * i / _slices;
        cam.project(sim.px + math.cos(a) * len, sim.py + math.sin(a) * len, 0);
        if (i > 0) {
          final across = (i - 0.5) / _slices;
          final soft = math.sin(across * math.pi);
          final ray = 0.75 + 0.25 * math.sin(i * 2.4 + v.time * 1.7);
          m.tri(
            sx,
            sy,
            LightMesh.tint(0xFFF0C0, strength * soft * ray),
            px,
            py,
            0x00FFE9A0,
            cam.sx,
            cam.sy,
            0x00FFE9A0,
          );
        }
        px = cam.sx;
        py = cam.sy;
      }
      // A hotter, shorter cone inside it, close to the torch.
      final core = LightMesh.tint(0xFFF8DC, strength * 1.5);
      cam.project(sim.px + math.cos(aim - half * 0.5) * len * 0.5, sim.py + math.sin(aim - half * 0.5) * len * 0.5, 0);
      final ax = cam.sx, ay = cam.sy;
      cam.project(sim.px + ca * len * 0.58, sim.py + sa * len * 0.58, 0);
      final mx = cam.sx, my = cam.sy;
      cam.project(sim.px + math.cos(aim + half * 0.5) * len * 0.5, sim.py + math.sin(aim + half * 0.5) * len * 0.5, 0);
      m.tri(sx, sy, core, ax, ay, 0x00FFF8DC, mx, my, 0x00FFF8DC);
      m.tri(sx, sy, core, mx, my, 0x00FFF8DC, cam.sx, cam.sy, 0x00FFF8DC);
      // The sides of the cone, from the lens down to the ground under it:
      // these give the light its height.
      cam.project(lx, ly, 0);
      final gx = cam.sx, gy = cam.sy;
      final edge = LightMesh.tint(0xFFE9A0, strength * 0.9), foot = LightMesh.tint(0xFFE9A0, strength * 0.35);
      for (var side = -1; side <= 1; side += 2) {
        final a = aim + side * half;
        cam.project(sim.px + math.cos(a) * len * 0.8, sim.py + math.sin(a) * len * 0.8, 0);
        m.tri(sx, sy, edge, gx, gy, foot, cam.sx, cam.sy, 0x00FFE9A0);
      }
    }

    // The flare at the lens. A weak battery makes it tremble.
    final weak = sim.battery < 0.3 && !v.settings.calm ? 0.8 + 0.2 * math.sin(v.time * 31) : 1.0;
    // The lens only dazzles when it is turned towards the camera; pointing
    // away, a big flare would do nothing but hide the player's head.
    final facing = 0.3 + 0.7 * clamp01(0.5 + 0.6 * sa);
    final flare = bright * weak * (1 - 0.6 * v.power) * facing;
    if (flare > 0.01) {
      final r = (7 + 6 * bright) * unit * (0.55 + 0.45 * facing);
      m.disc(sx, sy, r * 1.9, LightMesh.tint(0xFFE9A0, 0.45 * flare), 0x00FFD45A);
      m.disc(sx, sy, r * 0.7, LightMesh.tint(0xFFFFFF, 0.9 * flare), 0x00FFF3C0, sides: 8);
      m.star(sx, sy, r * 3.2, r * 0.14, LightMesh.tint(0xFFFFFF, 0.7 * flare), 0x00FFF3C0);
    }
    // A wink of light with each shot.
    if (_muzzle > 0 && !v.settings.calm) {
      final r = 15 * unit * (1.3 - 0.3 * _muzzle) * (0.6 + 0.4 * facing);
      m.disc(sx, sy, r, LightMesh.tint(0xFFF6D0, 0.7 * _muzzle), 0x00FFD45A, sides: 8);
      m.star(sx, sy, r * 1.8, r * 0.16, LightMesh.tint(0xFFFFFF, 0.8 * _muzzle), 0x00FFF3C0, 0.785);
    }
  }
}
