import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/rules/sim.dart';

void main() {
  test('a player who stands still is not hit again the instant safety ends', () {
    const dt = 1 / 60;
    for (var seed = 0; seed < 20; seed++) {
      final sim = GameSim(seed: seed)..startRun();
      sim.enemyRules.spawnRate = 0;
      // Torch pointed away, three Shades on top of the player.
      final input = SimInput()..aimAngle = -1.5708;
      for (var i = 0; i < 3; i++) {
        sim.spawnShade()!
          ..x = sim.px + 10 * i
          ..y = sim.py + 20;
      }
      sim.step(dt, input);
      expect(sim.hearts, b.playerHearts - 1);
      var t = 0.0;
      while (sim.hearts == b.playerHearts - 1 && t < 5) {
        sim.step(dt, input);
        t += dt;
      }
      expect(t, greaterThan(b.hitSafetyTime + 0.3), reason: 'seed $seed: second hit came at ${t.toStringAsFixed(2)}s');
    }
  });
}
