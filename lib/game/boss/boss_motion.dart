/// The sums behind the way The Transformer moves. Nothing here draws, so it
/// can all be tested without a screen.
library;

import 'dart:math' as math;

/// The entrance, as shares of the rules' entrance time. First only its
/// shadow grows; at [enterFallStart] it comes into view, falling; at
/// [enterLand] it hits the ground; at [enterRoar] it starts to roar, so the
/// roar peaks just as the rules send the ordinary enemies running.
const double enterFallStart = 0.52, enterLand = 0.70, enterBreath = 0.80, enterRoar = 0.93;

/// How high above the yard the fall starts: well out of the picture.
const double dropFrom = 1100;

/// Height above the ground at share [p] of the entrance. It speeds up all
/// the way down.
double dropHeight(double p) {
  if (p >= enterLand) return 0;
  if (p <= enterFallStart) return dropFrom;
  final u = (p - enterFallStart) / (enterLand - enterFallStart);
  return dropFrom * (1 - u * u);
}

/// The slam's wind-up: it crouches for the first [slamCrouch] of it, then
/// jumps, and is back on the ground exactly as the wind-up ends.
const double slamCrouch = 0.24, slamApex = 0.42, slamJump = 118;

/// Height above the ground at share [w] of the slam's wind-up: quick up, a
/// moment of hanging, then down faster and faster.
double slamHeight(double w) {
  if (w <= slamCrouch || w >= 1) return 0;
  final u = (w - slamCrouch) / (1 - slamCrouch);
  if (u < slamApex) {
    final k = 1 - u / slamApex;
    return slamJump * (1 - k * k);
  }
  final k = (u - slamApex) / (1 - slamApex);
  return slamJump * (1 - k * k);
}

/// Smooth step from 0 to 1 as [x] goes from [from] to [to].
double ramp(double x, double from, double to) {
  final t = ((x - from) / (to - from)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Moves [now] towards [target]; a bigger [rate] is quicker. The result is
/// the same whatever the frame rate.
double approach(double now, double target, double rate, double dt) => now + (target - now) * (1 - math.exp(-rate * dt));

/// A weight on a spring: kick it and it wobbles back to rest. Used for the
/// squash after a landing, a slam, a hit.
class Spring {
  Spring(this.stiffness, this.damping);

  final double stiffness, damping;
  double x = 0, v = 0;

  void kick(double speed) => v += speed;

  void reset() => x = v = 0;

  void update(double dt) {
    // Small fixed steps, so a slow frame cannot make it fly apart.
    var left = dt.clamp(0.0, 0.1);
    while (left > 0) {
      final h = math.min(left, 1 / 120);
      v += (-stiffness * x - damping * v) * h;
      x += v * h;
      left -= h;
    }
  }
}

/// The pale "damage" part of the health bar: it trails behind the real
/// share, catching up faster the further behind it is.
class BarTrail {
  double shown = 0;

  void update(double share, double dt) {
    if (shown <= share) {
      shown = share;
      return;
    }
    shown = math.max(share, shown - (0.10 + 1.6 * (shown - share)) * dt);
  }
}

/// How many of the four stages of damage show at [hpShare] hit points left.
int damageStage(double hpShare) => ((1 - hpShare) * 5).floor().clamp(0, 4);
