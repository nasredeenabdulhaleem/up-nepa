import '../../rules/sim.dart';

/// The four things a new player is told, one at a time.
enum TeachStep { move, torch, collect, fill, done }

/// The first-run teaching: which line shows now, and when to move on. Each
/// line stays until the player has done the thing (and for long enough to be
/// read). It has no drawing in it, so it can be tested.
class Teaching {
  /// The shortest time any line is shown, in seconds.
  static const double minShow = 1.8;

  /// The torch line teaches by watching, so it stays a little longer.
  static const double torchShow = 3.2;

  /// How far the player must walk before "move" counts as learnt.
  static const double moveNeeded = 90;

  TeachStep step = TeachStep.move;

  /// Seconds the current line has been on the screen.
  double shown = 0;

  double _moved = 0;
  bool _fired = false, _collected = false;

  bool get done => step == TeachStep.done;

  /// Start again from the first line (a new run by a player who has not
  /// finished the teaching yet).
  void reset() {
    step = TeachStep.move;
    shown = 0;
    _moved = 0;
    _fired = _collected = false;
  }

  /// Call while the line is on the screen. [moved] is how far the player
  /// walked since the last call.
  void update(double dt, double moved) {
    if (done) return;
    shown += dt;
    _moved += moved;
    final bool met;
    switch (step) {
      case TeachStep.move:
        met = _moved >= moveNeeded;
      case TeachStep.torch:
        met = _fired && shown >= torchShow;
      case TeachStep.collect:
        met = _collected;
      // Only a full meter ends the last line.
      case TeachStep.fill:
      case TeachStep.done:
        met = false;
    }
    if (met && shown >= minShow) _go(TeachStep.values[step.index + 1]);
  }

  /// Things the player does count even if the line about them is not up yet.
  void event(SimEvent e) {
    switch (e) {
      case SimEvent.shoot:
      case SimEvent.enemyKilled:
        _fired = true;
      case SimEvent.unitPickup:
        _collected = true;
      case SimEvent.meterFull:
        // The light came back: nothing is left to teach.
        _go(TeachStep.done);
      default:
    }
  }

  void _go(TeachStep next) {
    step = next;
    shown = 0;
  }

  /// The words for a step. A computer player has keys and a mouse.
  static String words(TeachStep step, {required bool computer}) {
    switch (step) {
      case TeachStep.move:
        return computer ? 'Move with WASD or the arrow keys' : 'Drag anywhere to move';
      case TeachStep.torch:
        return computer ? 'The torch fires by itself. The mouse aims' : 'The torch aims and fires by itself';
      case TeachStep.collect:
        return 'Pick up the glowing units';
      case TeachStep.fill:
        return 'Fill the meter to bring back the light!';
      case TeachStep.done:
        return '';
    }
  }
}
