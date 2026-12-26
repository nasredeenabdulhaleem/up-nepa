import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../sim_view.dart';
import 'layout.dart';

/// The cat on the far wall. It watches the player, flicks its tail, jumps
/// when the light comes back and ducks behind the wall while the boss is in
/// the yard.
class Cat {
  static const double x = catX, y = -6, z = wallHigh + copeHigh;

  /// The furthest the head turns from straight ahead.
  static const double maxTurn = 1.25;

  static const Color _fur = Color(0xFFE08A3C);
  static const Color _furDark = Color(0xFFB8642A);
  static const Color _white = Color(0xFFF4EEE2);
  static const Color _eye = Color(0xFFB6FF6A);
  static const Color _eyeHalo = Color(0x66B6FF6A);
  static const Color _eyeClear = Color(0x00B6FF6A);
  static const Color _pupil = Color(0xFF10131F);
  static const Color _nose = Color(0xFFE77A86);

  double _turn = 0; // where the head points now
  double _startle = 9; // seconds since the last fright
  double _hide = 0; // 0 sitting on the wall, 1 ducked behind it

  /// How far the head should turn (0 is straight at the camera) to look at
  /// ground point ([px], [py]).
  static double turnTowards(double px, double py) {
    final a = math.atan2(py - y, px - x) - math.pi / 2;
    return a < -maxTurn ? -maxTurn : (a > maxTurn ? maxTurn : a);
  }

  void startle() => _startle = 0;

  void update(double dt, SimView v) {
    final sim = v.sim;
    _startle += dt;
    final boss = sim.bossRules.boss;
    final hiding = boss != null;
    _hide += ((hiding ? 1 : 0) - _hide) * (1 - math.exp(-dt * (hiding ? 9 : 2.5)));
    double want;
    if (boss != null) {
      want = turnTowards(boss.x, boss.y);
    } else if (sim.phase == Phase.ready || sim.phase == Phase.gameOver) {
      // Nobody to watch: look about.
      want = 0.7 * math.sin(v.time * 0.45) + 0.3 * math.sin(v.time * 1.3);
    } else {
      want = turnTowards(sim.px, sim.py);
    }
    _turn += (want - _turn) * (1 - math.exp(-dt * 7));
  }

  void build(Scene3 s, SimView v) {
    final time = v.time;
    final fright = _startle < 1.4 ? 1 - _startle / 1.4 : 0.0;
    final hop = _startle < 0.36 ? 10 * math.sin(math.pi * _startle / 0.36) : 0.0;
    final puff = 1 + 0.28 * fright * fright;
    final shiver = _hide > 0.5 ? math.sin(time * 37) * 0.25 : 0.0;
    final breathe = 1 + 0.025 * math.sin(time * 2.1);

    s.resetMaterial();
    s.lightFrom(x, 14);
    s.glow = 0.1;
    s.push();
    s.translate(x + shiver, y - 13 * _hide, z + hop - 11.5 * _hide);
    // Local +x is the way the cat faces: towards the camera.
    s.rotateZ(math.pi / 2);
    s.scale(puff, puff, puff);

    // Sitting: haunches, chest, front paws.
    s.ball(-2.5, 0, 4.2, 6.5, 6.2, 4.4, _furDark, sides: 6, rings: 3);
    s.ball(0, 0, 7.5 * breathe, 5, 4.8, 7.2, _fur, sides: 6, rings: 4);
    s.ball(3.4, 0, 6.5, 2.6, 3.2, 4.6, _white, sides: 5, rings: 3);
    s.cyl(4, -2, 0, 1.5, 1.3, 6, _white, sides: 4, caps: false);
    s.cyl(4, 2, 0, 1.5, 1.3, 6, _white, sides: 4, caps: false);

    // The tail lies along the wall and its tip twitches; a fright stands it
    // straight up.
    final twitch =
        math.pow(math.max(0, math.sin(time * 0.8)), 6) * math.sin(time * 12) * 3 + math.sin(time * 1.7) * 1.2;
    final up = fright;
    final lift = up * 16;
    s.ribbon(-6, 1, 2.5, -7.5 + up * 2, 7 - up * 5, 2 + lift * 0.4, 2.6 + up * 1.6, _fur);
    s.ribbon(
      -7.5 + up * 2,
      7 - up * 5,
      2 + lift * 0.4,
      -6 + up * 1,
      13 - up * 10,
      2.2 + lift * 0.8,
      2.3 + up * 1.8,
      _fur,
    );
    s.ribbon(
      -6 + up * 1,
      13 - up * 10,
      2.2 + lift * 0.8,
      -3.5 + twitch * (1 - up),
      18 - up * 15,
      3 + lift + twitch.abs() * 0.4,
      2 + up * 2,
      _fur,
      end: _furDark,
    );

    // The head.
    s.push();
    s.translate(2.2, 0, 16.2);
    s.rotateZ(_turn);
    s.rotateY(0.22 - 0.3 * fright);
    s.ball(0, 0, 0, 4.6, 5, 4.3, _fur, sides: 7, rings: 4);
    s.ball(3.6, 0, -1.3, 2, 2.7, 1.7, _white, sides: 5, rings: 3);
    s.twoSided = true;
    final flat = _hide * 2.2;
    s.tri(-0.5, -4.6, 2, 1.2, -1.6, 3.6, -0.2, -3.6 - flat, 8.2 - flat, _furDark);
    s.tri(-0.5, 4.6, 2, 1.2, 1.6, 3.6, -0.2, 3.6 + flat, 8.2 - flat, _furDark);
    s.twoSided = false;
    // The eyes shine by themselves in the dark, and blink now and then.
    final blink = (time * 0.31 + 0.2) % 1.0 < 0.03 ? 0.12 : 1.0;
    final wide = 1 + 0.5 * fright + 0.3 * _hide;
    s.glow = 1;
    s.bias = -5;
    final night = v.dark > 0.5;
    for (var side = -1; side <= 1; side += 2) {
      if (night) s.disc(4.1, side * 2.1, 0.9, 3.2 * wide, _eyeHalo, edge: _eyeClear, sides: 6);
      s.disc(4.1, side * 2.1, 0.9, 1.25 * wide, _eye, sides: 6, squash: blink);
    }
    s.bias = -6;
    if (blink == 1.0) {
      for (var side = -1; side <= 1; side += 2) {
        if (night) {
          s.disc(4.3, side * 2.1, 0.9, 0.7 * wide, _pupil, sides: 5);
        } else {
          s.ribbon(4.3, side * 2.1, 0.9 - 1.1 * wide, 4.3, side * 2.1, 0.9 + 1.1 * wide, 0.6, _pupil);
        }
      }
    }
    s.glow = 0.1;
    s.disc(5.5, 0, -0.9, 0.7, _nose, sides: 3);
    s.bias = 0;
    s.pop();
    s.pop();
    s.resetMaterial();
  }
}
