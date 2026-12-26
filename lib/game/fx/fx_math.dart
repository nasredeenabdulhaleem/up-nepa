import 'dart:math' as math;

import '../balance.dart' as b;

/// Small pure helpers for the effects: easing curves, cheap noise and the
/// timing of the UP NEPA! title. Nothing here draws, so it can be tested.

double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

double mix(double a, double c, double t) => a + (c - a) * t;

/// Slow start, slow end.
double smooth(double x) {
  final t = clamp01(x);
  return t * t * (3 - 2 * t);
}

/// Shoots past 1 and comes back: the "pop" of something landing. [k] is how
/// far it overshoots.
double backOut(double x, [double k = 1.70158]) {
  final p = clamp01(x) - 1;
  return 1 + p * p * ((k + 1) * p + k);
}

/// A steady pseudo-random number from 0 to 1 for any [n].
double hash01(double n) {
  final s = math.sin(n * 12.9898 + 4.1414) * 43758.5453;
  return s - s.floorToDouble();
}

/// Move [value] towards [target] by a share that does not depend on the
/// frame rate. [rate] is per second.
double approach(double value, double target, double rate, double dt) =>
    target + (value - target) * math.exp(-rate * dt);

/// How bright the torch still is [t] seconds after the game is lost: it
/// sputters and dies. With [calm] it only fades.
double gutter(double t, {required bool calm}) {
  if (t < 0) return 1;
  if (t >= gutterTime) return 0;
  final fall = 1 - t / gutterTime;
  if (calm) return fall * fall;
  // Drop-outs that come more often as it dies. With [gutterBeats] a second
  // the light can go down and up again at most two and a half times a
  // second, which keeps it under three flashes a second.
  final beat = hash01((t * gutterBeats).floorToDouble());
  final cut = beat < 0.2 + 0.55 * (t / gutterTime) ? 0.3 : 1.0;
  return fall * cut;
}

const double gutterBeats = 5;

const double gutterTime = 1.5;

/// When each part of the "UP NEPA!" title happens, in seconds since the wave
/// of light began.
class TitleTiming {
  /// Letters drawn (the space is not one).
  static const int letters = 7;

  static const double firstAt = 0.05, gap = 0.055, popTime = 0.36;

  /// The title starts in the middle of the screen and must be out of the
  /// way before the upgrade cards slide in there.
  static const double riseTime = 0.38;
  static const double riseAt = b.waveTime + b.upgradeCardDelay - riseTime;

  /// It leaves by itself after this long (or sooner, when the bright time
  /// ends early).
  static const double leaveAt = 3.3;
  static const double leaveGap = 0.04, leaveTime = 0.3;

  /// When the last letter has gone, in seconds after it starts to leave.
  static const double leaveLength = leaveGap * (letters - 1) + leaveTime;

  /// Size of letter [i] at time [t]: 0 before it appears, over 1 as it pops,
  /// then 1.
  static double pop(double t, int i) {
    final u = (t - firstAt - gap * i) / popTime;
    if (u <= 0) return 0;
    return backOut(u, 3.2);
  }

  /// 0 while the title is big in the middle, 1 once it has moved up.
  static double rise(double t) => smooth((t - riseAt) / riseTime);

  /// Size of letter [i], [since] seconds after the title began to leave:
  /// a small swell, then it shrinks to nothing.
  static double leave(double since, int i) {
    final u = clamp01((since - leaveGap * i) / leaveTime);
    if (u < 0.3) return 1 + 0.14 * (u / 0.3);
    return 1.14 * (1 - smooth((u - 0.3) / 0.7));
  }
}
