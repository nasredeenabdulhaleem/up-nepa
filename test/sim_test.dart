import 'dart:math' as math;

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

  test('the small lights count as light', () {
    final sim = GameSim(seed: 8)..startRun();
    final l = b.smallLights.last;
    sim.px = 100;
    sim.py = 300;
    expect(sim.inSmallLight(l[0], l[1]), isTrue);
    expect(sim.isLit(l[0], l[1]), isTrue);
  });

  test('the test player is steady: the same seed, the same choices', () {
    final a = playBotRun(7), c = playBotRun(7);
    expect(a.night, c.night);
    expect(a.heartsLost, c.heartsLost);
    expect(a.bossKillSeconds, c.bossKillSeconds);
  });

  test('the test player waits to read the cards, and does not always take the first', () {
    final sim = GameSim(seed: 9)
      ..startRun()
      ..invincible = true;
    final bot = Bot();
    final input = SimInput();
    final taken = <int>{};
    for (var night = 0; night < 6; night++) {
      sim.fillMeter();
      while (sim.phase != Phase.bright) {
        bot.think(sim, input);
        sim.step(dt, input);
      }
      while (!sim.picked) {
        bot.think(sim, input);
        if (input.pick != null) {
          expect(sim.phaseTime, greaterThanOrEqualTo(b.upgradeCardDelay + botReadTime));
          taken.add(input.pick!);
        }
        sim.step(dt, input);
      }
      while (sim.phase != Phase.dark) {
        bot.think(sim, input);
        sim.step(dt, input);
      }
    }
    expect(taken.length, greaterThan(1), reason: 'it chooses by what is on offer, not by position');
  });

  test('test player: the game is neither impossible nor endless, and the boss can be beaten', () {
    const games = 200;
    var nights = 0, seconds = 0.0, unfinished = 0, best = 0;
    var diedOnNight1 = 0, met = 0, beat = 0, killSeconds = 0.0, fightSeconds = 0.0, lostToBoss = 0;
    const shown = 8;
    final lost = List.filled(shown, 0), reached = List.filled(shown, 0);
    final battery = List.filled(shown, 0.0), ended = List.filled(shown, 0);
    for (var seed = 0; seed < games; seed++) {
      final r = playBotRun(seed);
      nights += r.night;
      seconds += r.seconds;
      if (r.night > best) best = r.night;
      if (!r.finished) unfinished++;
      if (r.night == 1) diedOnNight1++;
      if (r.metBoss) {
        met++;
        lostToBoss += r.heartsLostToBoss;
      }
      if (r.beatBoss) {
        beat++;
        killSeconds += r.bossKillSeconds;
        fightSeconds += r.bossFightSeconds;
      }
      for (var n = 0; n < shown; n++) {
        if (n < r.heartsLost.length) {
          lost[n] += r.heartsLost[n];
          reached[n]++;
        }
        if (n < r.batteryAtNightEnd.length) {
          battery[n] += r.batteryAtNightEnd[n];
          ended[n]++;
        }
      }
    }
    final avgNight = nights / games;
    final beatShare = beat / games;
    final avgKill = killSeconds / math.max(1, beat);
    String row(double Function(int n) value) => [for (var n = 0; n < shown; n++) value(n).toStringAsFixed(2)].join('  ');
    // ignore: avoid_print
    print('Test player over $games runs: average night reached ${avgNight.toStringAsFixed(2)}, best $best, '
        'average run ${(seconds / games).toStringAsFixed(0)}s, $unfinished hit the 15 minute limit\n'
        '  met the night-5 boss: $met, beat it: $beat (${(beatShare * 100).toStringAsFixed(0)}% of runs), '
        'boss falls at ${avgKill.toStringAsFixed(0)}s on average after a '
        '${(fightSeconds / math.max(1, beat)).toStringAsFixed(0)}s fight, '
        'hearts lost to it ${(lostToBoss / math.max(1, met)).toStringAsFixed(2)}\n'
        '  hearts lost on nights 1 to $shown:   ${row((n) => lost[n] / math.max(1, reached[n]))}\n'
        '  battery at the end of each:   ${row((n) => battery[n] / math.max(1, ended[n]))}');
    expect(unfinished, 0, reason: 'a run must always end');
    expect(diedOnNight1, lessThanOrEqualTo(games ~/ 100), reason: 'night 1 is essentially never fatal');
    expect(avgNight, inInclusiveRange(4.5, 8), reason: 'most runs reach the boss night; overtime ends them soon after');
    expect(best, lessThan(16), reason: 'overtime gets hard quickly');
    // The game is tuned for about half of these runs to beat the boss. The
    // band here is wide so that small tuning changes do not break the test.
    expect(beatShare, inInclusiveRange(0.2, 0.9), reason: 'the boss must be beatable, and must not be a formality');
    expect(avgKill, inInclusiveRange(180, 300), reason: 'a full run takes 3 to 5 minutes');
  });
}
