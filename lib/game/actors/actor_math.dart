/// Small sums shared by the player's and the enemies' animation.
library;

import 'dart:math' as math;

import '../balance.dart' as b;

/// Height of the compound wall (the same as the world layer draws).
const double wallTop = 64;

/// The player and the enemies are drawn this much bigger than the rules'
/// numbers say, so that they read as little figures on a phone. Only the
/// drawing grows: what counts as a hit is still the rules' own radius.
const double actorScale = 1.2;

/// Turn [from] towards [to] by at most [maxStep], the short way round.
double turnToward(double from, double to, double maxStep) {
  var d = (to - from) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  if (d.abs() <= maxStep) return to;
  return from + (d > 0 ? maxStep : -maxStep);
}

/// Move [value] towards [target], quickly at first and then gently. [rate] is
/// how fast (per second); the result does not depend on the frame rate.
double ease(double value, double target, double rate, double dt) => target + (value - target) * math.exp(-rate * dt);

/// Keep a facing [angle] within [limit] radians of "towards the camera", so
/// a creature's face (and its eyes in the dark) can always be seen.
double faceCamera(double angle, [double limit = 1.1]) {
  var d = (angle - math.pi / 2) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  return math.pi / 2 + d.clamp(-limit, limit);
}

/// How high an actor at ground point ([x], [y]) is carried while it climbs
/// over the fence: up the outside of a side wall, across the top and down the
/// inside, or a small hop over the near kerb. 0 away from the walls.
double wallLift(double x, double y) {
  var lift = 0.0;
  // How far outside the inner face of the nearer side wall (negative: inside).
  final out = x < b.worldWidth / 2 ? -x : x - b.worldWidth;
  if (out > -20) {
    if (out < 0) {
      final t = 1 + out / 20;
      lift = (wallTop + 8) * t * t * (3 - 2 * t);
    } else if (out <= 12) {
      lift = wallTop + 8;
    } else {
      final t = (out - 12) / 34;
      if (t < 1) lift = (wallTop + 8) * (1 - t * t);
    }
  }
  final kerb = (y - (b.worldHeight + 6)).abs();
  if (kerb < 26) {
    final t = kerb / 26;
    lift = math.max(lift, 22 * (1 - t * t));
  }
  return lift;
}

/// A scale that pops in from nothing, overshoots a little and settles at 1,
/// over [time] seconds.
double popIn(double age, [double time = 0.2]) {
  if (age >= time) return 1;
  final t = age / time - 1;
  return 1 + 2.7 * t * t * t + 1.7 * t * t;
}
