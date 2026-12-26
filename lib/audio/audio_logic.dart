/// The decisions behind the sound, with no player in sight: which music
/// layers play how loudly, how often a sound may repeat, how pickups climb.
/// Plain numbers in, plain numbers out, so all of it can be tested.
library;

import 'dart:math' as math;

import '../rules/sim.dart' show Phase;
import 'sound_bank.dart';

/// Stops a sound repeating faster than its [Sfx.gap].
class RateLimiter {
  final List<double> _last = List.filled(Sfx.values.length, double.negativeInfinity);

  /// True if [sound] may play at time [now] (seconds); if so the time is
  /// remembered. [stretch] makes the gap longer for a while.
  bool allow(Sfx sound, double now, {double stretch = 1}) {
    if (now - _last[sound.index] < sound.gap * stretch) return false;
    _last[sound.index] = now;
    return true;
  }

  void reset() => _last.fillRange(0, _last.length, double.negativeInfinity);
}

/// Counts up while things happen in quick succession and starts again after
/// a pause: the pitch of pickups (and of pops) climbs with a streak.
class Ladder {
  Ladder(this.steps, this.window);

  /// How many steps there are; the count stays on the top one.
  final int steps;

  /// The longest pause, in seconds, that still counts as "in a row".
  final double window;

  int _step = -1;
  double _last = double.negativeInfinity;

  int next(double now) {
    _step = now - _last <= window ? math.min(_step + 1, steps - 1) : 0;
    _last = now;
    return _step;
  }
}

/// Picks one of [count] things at random, never the same twice running.
class Shuffle {
  Shuffle(this.count, this._rng);

  final int count;
  final math.Random _rng;
  int _last = -1;

  int next() {
    if (count <= 1) return 0;
    var pick = _rng.nextInt(count - 1);
    if (pick >= _last && _last >= 0) pick += 1;
    return _last = pick;
  }
}

/// Turns the state of the game into a wanted loudness (0 to 1) for every
/// loop. This is where the music grows.
class MusicDirector {
  final List<double> target = List.filled(Loop.values.length, 0);

  /// The last night of the story; after its boss comes overtime.
  static const int storyNights = 5;

  /// The overtime night by which the music has given all it has.
  static const int hottestNight = 11;

  /// How far the night has built up, 0 to 1. Each night starts a little
  /// higher than the one before, and filling the meter does the rest. The
  /// steps are small enough that every night up to the boss starts with
  /// more than the last, and overtime nights start with everything in.
  static double intensity(int night, double meter) =>
      (math.min(0.13 * (night - 1), 0.8) + 0.5 * meter.clamp(0.0, 1.0)).clamp(0.0, 1.0);

  /// How far into overtime the run is, 0 (the story nights) to 1
  /// ([hottestNight] and after). Overtime keeps turning the music up: the
  /// boss's tense layer creeps in under the guitar and the crickets go.
  static double heat(int night) => _ramp(night.toDouble(), storyNights.toDouble(), hottestNight.toDouble());

  static double _ramp(double x, double from, double to) => ((x - from) / (to - from)).clamp(0.0, 1.0);

  /// [meter] is how full the meter is, 0 to 1. [phaseTime] is seconds since
  /// the phase began.
  void aim({
    required Phase phase,
    required double phaseTime,
    required int night,
    required double meter,
    required bool boss,
    required bool generator,
    required int mosquitoes,
  }) {
    target.fillRange(0, target.length, 0);
    switch (phase) {
      case Phase.ready:
        target[Loop.bed.index] = 0.7;
        target[Loop.crickets.index] = 0.9;
      case Phase.dark:
        if (boss) {
          // The boss has its own sound: drums, bass and the tense layer.
          target[Loop.bed.index] = 0.55;
          target[Loop.perc.index] = 1;
          target[Loop.bass.index] = 1;
          target[Loop.boss.index] = 1;
          target[Loop.crickets.index] = 0.3;
        } else {
          final i = intensity(night, meter);
          target[Loop.bed.index] = 1 - 0.25 * i;
          target[Loop.perc.index] = _ramp(i, 0.10, 0.28);
          target[Loop.bass.index] = _ramp(i, 0.30, 0.48);
          target[Loop.guitar.index] = _ramp(i, 0.55, 0.78);
          final h = heat(night);
          // Overtime: the tense layer comes in, more each night, and swells
          // with the meter like everything else.
          target[Loop.boss.index] = h * (0.3 + 0.35 * meter.clamp(0.0, 1.0));
          target[Loop.bed.index] -= 0.15 * h;
          target[Loop.crickets.index] = (0.8 - 0.4 * i) * (1 - 0.8 * h);
        }
        target[Loop.hum.index] = generator ? 1 : 0;
        target[Loop.mosquito.index] = math.min(1, mosquitoes / 4);
      case Phase.silence:
        // Truly nothing: the breath before UP NEPA!.
        break;
      case Phase.wave:
      case Phase.bright:
        target[Loop.bright.index] = 1;
      case Phase.fading:
        // The bright music dies with the bulbs; the night creeps back.
        target[Loop.bed.index] = 0.7;
        target[Loop.crickets.index] = 0.6;
      case Phase.gameOver:
        // Leave room for the game-over tune first.
        if (phaseTime > 1.6) {
          target[Loop.bed.index] = 0.55;
          target[Loop.crickets.index] = 0.8;
        }
    }
  }
}

/// Moves the real loudness of each loop towards its target, a little each
/// frame, so nothing ever jumps (except where a jump is wanted).
class Fader {
  final List<double> level = List.filled(Loop.values.length, 0);

  /// Loudness gained or lost per second.
  static double _up(Loop l) => switch (l) {
        Loop.bright => 30,
        Loop.hum => 3,
        Loop.mosquito => 2,
        Loop.crickets => 0.8,
        _ => 0.9,
      };

  static double _down(Loop l) => switch (l) {
        Loop.bright => 0.6,
        Loop.hum => 6,
        Loop.mosquito || Loop.crickets => 3,
        _ => 1.4,
      };

  void step(double dt, List<double> target) {
    for (final l in Loop.values) {
      final i = l.index;
      final want = target[i], now = level[i];
      if (want > now) {
        level[i] = math.min(want, now + _up(l) * dt);
      } else if (want < now) {
        level[i] = math.max(want, now - _down(l) * dt);
      }
    }
  }

  void silence() => level.fillRange(0, level.length, 0);
}

/// Pulls the music down under a big sound (the shout, the boss landing) and
/// lets it come back afterwards.
class Duck {
  double _depth = 1, _hold = 0;

  /// What to multiply the music by right now: 1 is untouched.
  double amount = 1;

  /// Drop the music to [depth] (0 to 1) and keep it there [seconds]. It
  /// glides down quickly; with [snap] it is there at once.
  void push(double depth, double seconds, {bool snap = false}) {
    _depth = math.min(depth, _hold > 0 ? _depth : 1);
    _hold = math.max(_hold, seconds);
    if (snap) amount = math.min(amount, _depth);
  }

  void step(double dt) {
    if (_hold > 0) {
      _hold -= dt;
      amount = math.max(_depth, amount - 6 * dt);
    } else {
      _depth = 1;
      amount = math.min(1, amount + 0.9 * dt);
    }
  }

  void clear() {
    _depth = 1;
    _hold = 0;
    amount = 1;
  }
}
