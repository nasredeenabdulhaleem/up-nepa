import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/rules/bot.dart';
import 'package:up_nepa/rules/sim.dart';

const dt = 1 / 60;

void run(GameSim sim, double seconds, [SimInput? input]) {
  final i = input ?? SimInput();
  for (var t = 0.0; t < seconds; t += dt) {
    sim.step(dt, i);
  }
}

Enemy putShadeOnPlayer(GameSim sim) => sim.spawnShade()!
  ..x = sim.px
  ..y = sim.py;

void main() {
  test('nothing happens until the run is started', () {
    final sim = GameSim(seed: 1);
    run(sim, 5);
    expect(sim.phase, Phase.ready);
    expect(sim.activeEnemies, 0);
    sim.step(dt, SimInput()..start = true);
    expect(sim.phase, Phase.dark);
  });

  test('a full meter runs the UP NEPA! cycle and starts a harder night', () {
    final sim = GameSim(seed: 1)
      ..startRun()
      ..invincible = true;
    run(sim, 3);
    for (var i = 0; i < 5; i++) {
      sim.spawnShade();
    }
    expect(sim.activeEnemies, greaterThan(0));
    final target1 = sim.meterTarget;
    sim.fillMeter();
    sim.step(dt, SimInput());
    expect(sim.phase, Phase.silence);

    run(sim, b.silenceTime + dt);
    expect(sim.phase, Phase.wave);
    run(sim, b.waveTime + dt);
    expect(sim.phase, Phase.bright);
    expect(sim.activeEnemies, 0, reason: 'the wave destroys every enemy');
    expect(sim.nightsSurvived, 1);

    run(sim, b.brightTime / 2);
    expect(sim.activeEnemies, 0, reason: 'nothing spawns while it is bright');
    // The bright time waits until an upgrade is picked.
    run(sim, b.brightTime / 2 + dt, SimInput()..pick = 0);
    expect(sim.phase, Phase.fading);
    run(sim, b.fadeTime + dt);
    expect(sim.phase, Phase.dark);
    expect(sim.night, 2);
    expect(sim.meter, 0);
    expect(sim.meterTarget, greaterThan(target1));
  });

  test('a hit costs one heart, then gives a moment of safety', () {
    final sim = GameSim(seed: 2)..startRun();
    putShadeOnPlayer(sim);
    sim.step(dt, SimInput());
    expect(sim.hearts, b.playerHearts - 1);
    expect(sim.events, contains(SimEvent.playerHit));

    putShadeOnPlayer(sim);
    sim.step(dt, SimInput());
    expect(sim.hearts, b.playerHearts - 1, reason: 'still safe');

    sim.safety = 0;
    putShadeOnPlayer(sim);
    sim.step(dt, SimInput());
    expect(sim.hearts, b.playerHearts - 2);
  });

  test('no hearts left ends the run, and one tap starts a fresh one', () {
    final sim = GameSim(seed: 3)..startRun();
    for (var i = 0; i < b.playerHearts; i++) {
      sim.safety = 0;
      putShadeOnPlayer(sim);
      sim.step(dt, SimInput());
    }
    expect(sim.phase, Phase.gameOver);
    run(sim, 1);
    sim.step(dt, SimInput()..start = true);
    expect(sim.phase, Phase.dark);
    expect(sim.hearts, b.playerHearts);
    expect(sim.score, 0);
    expect(sim.night, 1);
    expect(sim.activeEnemies, 0);
  });

  test('killing a Shade scores and drops a unit that fills the meter', () {
    final sim = GameSim(seed: 4)
      ..startRun()
      ..invincible = true;
    final e = sim.spawnShade()!
      ..x = sim.px + 40
      ..y = sim.py;
    sim.damage(e, 999);
    expect(e.active, isFalse);
    expect(sim.score, b.scoreShade);
    expect(sim.units.where((u) => u.active).length, 1);
    run(sim, 0.5);
    expect(sim.meter, 1, reason: 'the unit flies to the player');
    expect(sim.score, b.scoreShade + b.scoreUnit);
  });

  test('surviving a night adds the night bonus', () {
    final sim = GameSim(seed: 5)
      ..startRun()
      ..invincible = true;
    sim.fillMeter();
    run(sim, b.silenceTime + b.waveTime + 0.2);
    expect(sim.score, b.scoreNight);
  });

  test('enemies never go over the cap', () {
    final sim = GameSim(seed: 6)
      ..startRun()
      ..invincible = true;
    for (var i = 0; i < 500; i++) {
      sim.spawnShade();
    }
    expect(sim.activeEnemies, sim.enemyCap);
    sim.night = 99;
    for (var i = 0; i < 500; i++) {
      sim.spawnShade();
    }
    expect(sim.activeEnemies, b.maxEnemies);
  });

  test('movement does not depend on frame rate', () {
    double walk(double step) {
      final sim = GameSim(seed: 7)
        ..startRun()
        ..invincible = true;
      final start = sim.px;
      final input = SimInput()..moveX = 1;
      for (var i = 0; i < (1 / step).round(); i++) {
        sim.step(step, input);
      }
      return sim.px - start;
    }

    expect(walk(1 / 30), closeTo(walk(1 / 120), 0.01));
  });

  test('the same seed gives the same game', () {
    final a = playBotRun(42), c = playBotRun(42);
    expect(a.score, c.score);
    expect(a.seconds, c.seconds);
  });

  test('test player: runs are neither impossible nor endless', () {
    const games = 200;
    var nights = 0, seconds = 0.0, unfinished = 0, best = 0;
    for (var seed = 0; seed < games; seed++) {
      final r = playBotRun(seed);
      nights += r.night;
      seconds += r.seconds;
      if (r.night > best) best = r.night;
      if (!r.finished) unfinished++;
    }
    final avgNight = nights / games;
    // ignore: avoid_print
    print('Test player over $games runs: average night reached '
        '${avgNight.toStringAsFixed(2)}, best $best, average run '
        '${(seconds / games).toStringAsFixed(0)}s, $unfinished hit the 15 minute limit');
    expect(unfinished, 0, reason: 'a run must always end');
    expect(avgNight, greaterThan(1.5), reason: 'night 1 must be beatable');
  });
}
