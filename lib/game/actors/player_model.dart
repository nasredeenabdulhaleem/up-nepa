/// The player: a young person in bright clothes with a torch, as a low-poly
/// model that walks, runs, breathes, jumps for joy and sits down dizzy.
library;

import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import 'actor_math.dart';

const Color _skin = Color(0xFF8A5A3A);
const Color _hair = Color(0xFF1E1420);
const Color _shirt = Color(0xFF3DDC97);
const Color _shorts = Color(0xFFFF6B4A);
const Color _shoe = Color(0xFFF4F4FF);
const Color _eyeWhite = Color(0xFFFFFFFF);
const Color _eyeDark = Color(0xFF1A1020);
const Color _torchBody = Color(0xFFFFC233);
const Color _torchHead = Color(0xFF30344F);
const Color _lens = Color(0xFFFFF6C8);
const Color _lensGlow = Color(0x88FFD45A);
const Color _lensClear = Color(0x00FFD45A);
const Color _star = Color(0xFFFFE96B);

class PlayerModel {
  /// The player is never darker than this, so they can always be found.
  static const double minLight = 0.62;

  /// World units covered by one full swing of both legs.
  static const double _stride = 62;
  static const double _hopTime = 0.56;
  static const double _sitTime = 0.75;

  double _lastX = 0, _lastY = 0;
  bool _seen = false;

  /// Speed over the ground, smoothed, and how much of a run it is (0 to 1).
  double vx = 0, vy = 0, run = 0;

  /// The leg cycle: an angle that grows with the distance covered.
  double cycle = 0;

  /// Which way the body is turned. It follows the torch.
  double yaw = -math.pi / 2;

  /// 1 falling to 0 after a bolt is fired, and after being hit.
  double kick = 0, recoil = 0;

  /// 0 to 1: celebrating UP NEPA!, and the clock of its jumps.
  double joy = 0, joyTime = 0;

  /// Seconds since the game was lost (0 while playing).
  double downTime = 0;

  /// True once in every half cycle: a foot has just come down.
  bool footfall = false;

  void shot() => kick = 1;
  void hit() => recoil = 1;

  /// 0 standing, 1 sitting on the ground.
  double get sit {
    final t = ((downTime - 0.3) / (_sitTime - 0.3)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// How high the feet are off the ground right now.
  double get air {
    if (joy <= 0.01) return 0;
    final hop = math.sin(joyTime * math.pi / _hopTime).abs();
    return joy * 15 * hop * (1 - 0.6 * run);
  }

  void update(double dt, GameSim sim) {
    footfall = false;
    if (dt <= 0) return;
    final dx = sim.px - _lastX, dy = sim.py - _lastY;
    final moved = math.sqrt(dx * dx + dy * dy);
    // A new run puts the player back in the middle: that is not a step.
    if (_seen && moved < 60) {
      vx = ease(vx, dx / dt, 16, dt);
      vy = ease(vy, dy / dt, 16, dt);
      final before = (cycle / math.pi).floor();
      cycle += moved / _stride * 2 * math.pi;
      footfall = moved > 0 && (cycle / math.pi).floor() != before;
    } else {
      vx = vy = 0;
    }
    _seen = true;
    _lastX = sim.px;
    _lastY = sim.py;
    run = ease(run, (math.sqrt(vx * vx + vy * vy) / 170).clamp(0.0, 1.0), 12, dt);
    yaw = turnToward(yaw, sim.aim, 12 * dt);
    kick = math.max(0, kick - dt * 9);
    recoil = math.max(0, recoil - dt * 3.2);

    final happy = sim.phase == Phase.wave || sim.phase == Phase.bright;
    joy = ease(joy, happy ? 1 : 0, happy ? 14 : 5, dt);
    joyTime = happy || joy > 0.05 ? joyTime + dt : 0;
    downTime = sim.phase == Phase.gameOver ? downTime + dt : 0;
  }

  void draw(Scene3 s, GameSim sim, double time, {required bool calm}) {
    final x = sim.px, y = sim.py;
    final down = sit;
    final up = 1 - down;
    final runNow = run * up;
    s
      ..resetMaterial()
      ..lightFixed(math.max(minLight, s.lights.at(x, y)));
    // Blink while safe after a hit (a steady fade for those who asked for calm).
    if (sim.safety > 0 && sim.phase != Phase.gameOver) {
      s.alpha = calm ? 0.6 : ((time * 12).floor().isOdd ? 0.25 : 1);
    }
    if (recoil > 0.55) s.white = (recoil - 0.55) * (calm ? 1.0 : 2.2);

    final swing = math.sin(cycle) * 0.95 * runNow;
    final bob = (1 - math.cos(cycle * 2)) * 1.1 * runNow;
    final breath = math.sin(time * 2.6) * (1 - runNow);
    // Landing from a jump of joy squashes a little.
    final hop = math.sin(joyTime * math.pi / PlayerModel._hopTime).abs();
    final squat = joy * (1 - hop) * (1 - hop) * 0.16 * up;
    final hipZ = 17 - 1.2 * runNow - 12.2 * down + bob * 0.4;
    final rel = _short(sim.aim - yaw);

    s
      ..push()
      ..translate(x, y, air * up)
      ..scale(actorScale);
    if (runNow > 0.05) {
      // Lean into the run.
      final dir = math.atan2(vy, vx);
      s
        ..rotateZ(dir)
        ..rotateY(0.2 * runNow)
        ..rotateZ(-dir);
    }
    s.rotateZ(yaw);
    if (downTime > 0 && down < 1) {
      // Dizzy: swaying before the knees give way.
      final sway = math.min(1.0, downTime / 0.3) * up;
      s.rotateX(math.sin(downTime * 15) * 0.22 * sway);
    }
    // Thrown back by a hit, nudged by the torch's kick, slumped when sitting.
    s
      ..rotateY(-(0.42 * recoil * recoil + 0.04 * kick + 0.16 * down - 0.06 * joy))
      ..scale(1 + squat * 0.5, 1 + squat * 0.5, 1 - squat);

    // Legs.
    for (var side = -1; side <= 1; side += 2) {
      final thigh = (side * swing - 0.5 * joy * hop) * up + (-1.42 + 0.14 * side) * down;
      final knee = (math.max(0.0, -math.cos(cycle) * side) * 1.25 * runNow + 0.7 * joy * hop) * up + 0.3 * down;
      s
        ..push()
        ..translate(0, side * 4.2, hipZ)
        ..rotateX(-0.2 * side * down)
        ..rotateY(thigh);
      s.box(0, 0, -4, 5.4, 5.4, 8.6, _shorts);
      s
        ..translate(0, 0, -8)
        ..rotateY(knee);
      s.box(0, 0, -3.2, 4.2, 4.2, 7, _skin);
      s.box(1.6, 0, -7.6, 8, 5, 3.2, _shoe);
      s.pop();
    }

    // Shorts and shirt.
    s.cyl(0, 0, hipZ - 2.5, 7.4, 8, 5.5, _shorts, sides: 8, caps: false);
    final chest = 13 + 0.5 * breath;
    s.cyl(0, 0, hipZ + 3, 8, 9.6, chest, _shirt, sides: 8);

    // Head: it bobs with each step and lolls about when dizzy.
    final loll = down * 2.4;
    final hx = 1 + math.cos(time * 3.2) * loll, hy = math.sin(time * 3.2) * loll;
    final hz = hipZ + 3 + chest + 7.4 + bob * 0.6;
    s.ball(hx, hy, hz, 8.6, 8.6, 8.6, _skin);
    s.ball(hx - 1.8, hy, hz + 3.4, 8.9, 9.4, 7, _hair, sides: 8, rings: 4);
    s.bias = -3;
    s.disc(hx + 7.7, hy + 3.2, hz - 0.6, 2.6, _eyeWhite, sides: 5, squash: down > 0.5 ? 0.5 : 1);
    s.disc(hx + 7.7, hy - 3.2, hz - 0.6, 2.6, _eyeWhite, sides: 5, squash: down > 0.5 ? 0.5 : 1);
    s.bias = -3.5;
    s.disc(hx + 8.3, hy + 3.2, hz - 0.7, 1.3, _eyeDark, sides: 4);
    s.disc(hx + 8.3, hy - 3.2, hz - 0.7, 1.3, _eyeDark, sides: 4);
    s.bias = 0;

    // The free arm: swings against the legs, flung up for joy.
    final shoulder = hipZ + chest + 0.5;
    final wave = math.sin(time * 17) * 0.22 * joy;
    s
      ..push()
      ..translate(0, 9.8, shoulder)
      ..rotateX((0.14 - 0.5 * joy) * up + 0.3 * down)
      ..rotateY((-swing * 0.85) * (1 - joy) * up + (math.pi - 0.35 + wave) * joy * up + 0.25 * down);
    s.box(0, 0, -3.8, 3.9, 3.9, 8, _shirt);
    s
      ..translate(0, 0, -7.6)
      ..rotateY(-(0.35 + 0.6 * runNow) * (1 - joy));
    s.box(0, 0, -3.8, 3.3, 3.3, 8, _skin);
    s.pop();

    // The torch arm always points where the torch points.
    final holding = down < 0.5;
    s
      ..push()
      ..translate(0, -9.8, shoulder)
      ..rotateZ(rel * up)
      ..rotateY((0.14 - 0.95 * joy - 0.22 * kick) * up + 1.25 * down)
      ..translate(-2.5 * kick, 0, 0);
    s.box(3.6, 0, 0, 7.6, 3.9, 3.9, _shirt);
    s.box(10.6, 0, 0, 7, 3.3, 3.3, _skin);
    if (holding) _torch(s, 14.5, 0, 0.8);
    s.pop();
    s.pop();

    if (!holding) {
      // The torch lies where it fell, still shining.
      s
        ..push()
        ..translate(x, y, 0)
        ..scale(actorScale)
        ..rotateZ(sim.aim)
        ..translate(13, -15, 2.6);
      _torch(s, 0, 0, 0);
      s.pop();
    }
    if (down > 0.3) {
      // Stars round the head.
      s.glow = 1;
      for (var k = 0; k < 3; k++) {
        final a = time * 5 + k * 2.094;
        s.disc(
          x + math.cos(a) * 13,
          y + math.sin(a) * 13,
          (hz + 13) * actorScale + 2 * math.sin(a * 2),
          3.4,
          _star,
          sides: 4,
        );
      }
    }
    s.resetMaterial();
  }

  /// The torch, pointing along local x from (x, y, z).
  void _torch(Scene3 s, double x, double y, double z) {
    s
      ..push()
      ..translate(x, y, z)
      ..rotateY(math.pi / 2);
    s.cyl(0, 0, -4, 2.2, 2.2, 8.5, _torchBody, sides: 6);
    s.cyl(0, 0, 4.5, 2.4, 4.5, 4.5, _torchHead, sides: 6);
    final glow = s.glow;
    s.glow = 1;
    s.disc(0, 0, 9.2, 3.9 * actorScale, _lens, sides: 8);
    s.disc(0, 0, 9.4, (9 + 4 * kick) * actorScale, _lensGlow, edge: _lensClear, sides: 8);
    s.glow = glow;
    s.pop();
  }

  static double _short(double a) {
    var d = a % (2 * math.pi);
    if (d > math.pi) d -= 2 * math.pi;
    return d;
  }
}
