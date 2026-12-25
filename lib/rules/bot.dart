/// A simple automatic player, used by tests to play many runs quickly and
/// catch impossible or endless games.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;
import 'sim.dart';

class BotResult {
  BotResult(this.night, this.score, this.seconds, this.finished);
  final int night;
  final int score;
  final double seconds;

  /// False when the run hit the time limit instead of ending.
  final bool finished;
}

/// Fills [input] with what the bot wants to do: keep away from enemies, walk
/// to units, drift to the middle. The torch aims by itself.
void botThink(GameSim sim, SimInput input) {
  var mx = 0.0, my = 0.0;
  for (final e in sim.enemies) {
    if (!e.active) continue;
    final dx = sim.px - e.x, dy = sim.py - e.y;
    final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
    if (d > 170) continue;
    final w = (170 - d) / 170 * 3;
    mx += dx / d * w;
    my += dy / d * w;
  }
  Unit? nearest;
  var best = double.infinity;
  for (final u in sim.units) {
    if (!u.active) continue;
    final d = (u.x - sim.px) * (u.x - sim.px) + (u.y - sim.py) * (u.y - sim.py);
    if (d < best) {
      best = d;
      nearest = u;
    }
  }
  if (nearest != null) {
    final dx = nearest.x - sim.px, dy = nearest.y - sim.py;
    final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
    mx += dx / d;
    my += dy / d;
  }
  mx += (b.worldWidth / 2 - sim.px) / b.worldWidth * 0.8;
  my += (b.worldHeight / 2 - sim.py) / b.worldHeight * 0.8;
  input
    ..moveX = mx
    ..moveY = my
    ..aimAngle = null
    ..pick = sim.offer.isNotEmpty && !sim.picked ? 0 : null;
}

BotResult playBotRun(int seed, {double limitSeconds = 900, double dt = 1 / 60}) {
  final sim = GameSim(seed: seed)..startRun();
  final input = SimInput();
  var t = 0.0;
  while (sim.phase != Phase.gameOver && t < limitSeconds) {
    botThink(sim, input);
    sim.step(dt, input);
    t += dt;
  }
  return BotResult(sim.night, sim.score, t, sim.phase == Phase.gameOver);
}
