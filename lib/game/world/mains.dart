import 'dart:typed_data';

import '../../rules/sim.dart';

/// Mains electricity: how bright every bulb in the neighbourhood is right
/// now. Bulbs are off at night, stutter on one after another while the wave
/// of light spreads, burn steadily while the light lasts and die in groups
/// as it fades.
class Mains {
  Mains(this.count) : level = Float32List(count), _was = Float32List(count), _order = Float32List(count);

  final int count;

  /// Brightness of each bulb, 0 to 1.
  final Float32List level;
  final Float32List _was;
  final Float32List _order;

  /// The share of all bulbs that are on, 0 to 1.
  double live = 0;

  /// When bulb [i] comes on within the wave: 0 first, 1 last.
  void setOrder(int i, double order) => _order[i] = order < 0 ? 0 : (order > 1 ? 1 : order);

  void update(Phase phase, double phaseTime, double power, bool calm) {
    var sum = 0.0;
    for (var i = 0; i < count; i++) {
      _was[i] = level[i];
      final l = bulbLevel(phase, phaseTime, power, _order[i], i, calm);
      level[i] = l;
      sum += l;
    }
    live = sum / count;
  }

  /// True in the frame bulb [i] comes on.
  bool cameOn(int i) => _was[i] < 0.5 && level[i] >= 0.5;

  /// The latest moment in the wave at which a bulb starts to come on, and
  /// how long its stutter can last. Together they are shorter than the wave.
  static const double lastStart = 0.6, stutter = 0.25;

  /// How bright a bulb is when it first catches, and in the dip after.
  static const double firstCatch = 0.75, dipLevel = 0.3;

  /// The brightness of one bulb. [power] is the mains light as the view
  /// gives it (0 at night, 1 when the light is on, stepping down as it
  /// fades); [order] is 0 to 1; [index] makes every bulb a little different.
  static double bulbLevel(Phase phase, double phaseTime, double power, double order, int index, bool calm) {
    if (phase == Phase.silence) return 0;
    if (phase == Phase.wave) {
      final u = phaseTime - (0.04 + (lastStart - 0.04) * order);
      if (u < 0) return 0;
      if (calm) return u >= stutter ? 1 : u / stutter;
      // A starter that catches on the second try: up, one dip, on. One dip
      // only, and never to black: a lamp must not flash more than three
      // times a second.
      final seed = (index * 0.618034) % 1.0;
      const rise = 0.05, hold = 0.09, back = 0.04;
      final dip = hold + 0.08 + 0.04 * seed;
      if (u < rise) return firstCatch * u / rise;
      if (u < hold) return firstCatch;
      if (u < dip) return dipLevel;
      if (u < dip + back) return dipLevel + (1 - dipLevel) * (u - dip) / back;
      return 1;
    }
    // Four groups of bulbs: one group dies with every step of the fading.
    final threshold = (index % 4 + 0.5) / 4;
    return power > threshold ? 1 : 0;
  }
}
