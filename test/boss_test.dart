import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/rules/boss_rules.dart';
import 'package:up_nepa/rules/bot.dart';
import 'package:up_nepa/rules/sim.dart';
import 'package:up_nepa/rules/upgrade_rules.dart';

const dt = 1 / 60;

void run(GameSim sim, double seconds, [SimInput? input]) {
  final i = input ?? SimInput();
  for (var t = 0.0; t < seconds; t += dt) {
    sim.step(dt, i);
  }
}

/// Steps until [test] is true. Returns the events of that step, or fails.
void runUntil(GameSim sim, bool Function() test, {double limit = 60, SimInput? input, void Function()? each}) {
  final i = input ?? SimInput();
  for (var t = 0.0; t < limit; t += dt) {
    sim.step(dt, i);
    each?.call();
    if (test()) return;
  }
  fail('did not happen within $limit seconds');
}

void clearOthers(GameSim sim) {
  for (final e in sim.enemies) {
    if (e.kind != EnemyKind.boss) e.active = false;
  }
}

/// A run on [night] with the meter just filled, so the boss has arrived.
GameSim bossFight(int seed, {int night = 5, bool invincible = true}) {
  final sim = GameSim(seed: seed)
    ..startRun()
    ..invincible = invincible;
  sim.debugSkipToNight(night);
  sim.fillMeter();
  sim.step(dt, SimInput());
  return sim;
}

/// Aims straight down, away from the boss, so nothing shoots it.
SimInput lookAway() => SimInput()..aimAngle = math.pi / 2;

/// Puts the player at the bottom, far from the boss, and lets the entrance
/// finish.
void finishEntrance(GameSim sim) {
  sim.py = 800;
  run(sim, b.bossEnterTime + 0.1, lookAway());
}

void main() {
  test('boss nights are 5, 10, 15 and so on', () {
    final r = BossRules();
    for (final n in [1, 2, 3, 4, 6, 7, 9, 11]) {
      expect(r.isBossNight(n), isFalse, reason: 'night $n');
    }
    for (final n in [5, 10, 15, 50]) {
      expect(r.isBossNight(n), isTrue, reason: 'night $n');
    }
  });

  test('the boss arrives on night 5 only when the meter fills, and holds UP NEPA! back', () {
    final sim = GameSim(seed: 1)
      ..startRun()
      ..invincible = true;
    sim.debugSkipToNight(5);
    run(sim, 3, lookAway());
    sim.meter = sim.meterTarget - 1;
    run(sim, 1, lookAway());
    expect(sim.bossRules.fightOn, isFalse, reason: 'the meter is not full yet');
    expect(sim.enemies.any((e) => e.active && e.kind == EnemyKind.boss), isFalse);

    sim.fillMeter();
    sim.step(dt, lookAway());
    expect(sim.events, contains(SimEvent.bossArrives));
    expect(sim.bossRules.fightOn, isTrue);
    expect(sim.enemies.where((e) => e.active && e.kind == EnemyKind.boss).length, 1);
    expect(sim.phase, Phase.dark);

    sim.py = 800;
    run(sim, 20, lookAway());
    expect(sim.phase, Phase.dark, reason: 'UP NEPA! waits for the boss');
    expect(sim.meter, sim.meterTarget, reason: 'the meter stays full');
    expect(sim.enemies.where((e) => e.active && e.kind == EnemyKind.boss).length, 1, reason: 'only ever one boss');
  });

  test('there is no boss on nights 1 to 4 or 6', () {
    for (final night in [1, 2, 3, 4, 6]) {
      final sim = GameSim(seed: night)
        ..startRun()
        ..invincible = true;
      sim.debugSkipToNight(night);
      sim.fillMeter();
      sim.step(dt, SimInput());
      expect(sim.phase, Phase.silence, reason: 'night $night goes straight to UP NEPA!');
      expect(sim.bossRules.fightOn, isFalse);
      expect(sim.hugeUpNepa, isFalse);
      expect(sim.enemies.any((e) => e.active && e.kind == EnemyKind.boss), isFalse);
    }
  });

  test('the entrance comes from the top, cannot hurt and cannot be skipped', () {
    final sim = bossFight(2, invincible: false);
    final boss = sim.bossRules.boss!;
    expect(boss.y, lessThan(b.hudHeight + b.bossRadius), reason: 'starts at the top fence');
    expect(boss.touchHurts, isFalse);
    expect(sim.telegraphs.any((t) => t.active), isTrue, reason: 'the landing spot is marked');
    // Stand right where it is, and hit it very hard.
    sim.px = boss.x;
    sim.py = b.hudHeight + b.wallMargin;
    run(sim, b.bossEnterTime * 0.4);
    clearOthers(sim);
    sim.damage(boss, boss.maxHp * 0.9);
    sim.step(dt, SimInput());
    expect(boss.hp, boss.maxHp, reason: 'no damage sticks during the entrance');
    final scoreBefore = sim.score;
    sim.damage(boss, 99999);
    expect(boss.active, isTrue);
    expect(sim.bossRules.fightOn, isTrue);
    expect(sim.phase, Phase.dark);
    expect(sim.score, scoreBefore, reason: 'no bonus for a kill that did not count');
    expect(sim.hearts, b.playerHearts, reason: 'it cannot hurt on the way in');

    sim.py = 800;
    clearOthers(sim);
    run(sim, b.bossEnterTime, lookAway());
    expect(boss.state, isNot(BossRules.entering));
    expect(boss.touchHurts, isTrue);
    expect(boss.knockbackScale, 0);
    expect(boss.unitDrop, 0);
  });

  test('ground slam: the warning comes first; leaving the circle is safe, staying is not', () {
    for (final stay in [false, true]) {
      final sim = bossFight(3, invincible: false);
      finishEntrance(sim);
      final boss = sim.bossRules.boss!;
      runUntil(sim, () => boss.state == BossRules.slamWind, input: lookAway(), each: () => clearOthers(sim));
      final circles = sim.telegraphs.where((t) => t.active && !t.line).toList();
      expect(circles.length, greaterThanOrEqualTo(b.bossSlamCircles));
      expect(circles.any((t) => t.x == sim.px && t.y == sim.py), isTrue, reason: 'one circle is on the player');
      expect(circles.first.duration, greaterThanOrEqualTo(0.9), reason: 'time to read it');
      expect(sim.hearts, b.playerHearts, reason: 'the warning itself does not hurt');
      if (!stay) {
        // Walk to a spot outside every circle.
        var a = 0.0;
        late double x, y;
        do {
          x = sim.px + math.cos(a) * (b.bossSlamRadius + 20);
          y = sim.py + math.sin(a) * (b.bossSlamRadius + 20);
          a += 0.3;
        } while (circles.any((t) => (t.x - x) * (t.x - x) + (t.y - y) * (t.y - y) <= (t.size + 5) * (t.size + 5)) ||
            y > b.worldHeight - 40 ||
            x < 40 ||
            x > b.worldWidth - 40);
        sim.px = x;
        sim.py = y;
      }
      var slammed = false;
      runUntil(sim, () => slammed, input: lookAway(), each: () {
        clearOthers(sim);
        if (sim.events.contains(SimEvent.bossSlam)) slammed = true;
      });
      expect(sim.hearts, stay ? b.playerHearts - 1 : b.playerHearts, reason: stay ? 'stayed' : 'left');
    }
  });

  test('sparks: a wind-up with a warning, then a ring slow enough to walk between', () {
    final sim = bossFight(4);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    runUntil(sim, () => boss.state == BossRules.sparkWind, input: lookAway(), each: () => clearOthers(sim));
    expect(sim.sparks.any((p) => p.active), isFalse, reason: 'nothing thrown during the wind-up');
    expect(sim.events, contains(SimEvent.warning));
    final x = boss.x, y = boss.y;
    expect(sim.bossRules.windUp, lessThan(0.1));
    run(sim, b.bossSparkWarn * 0.8, lookAway());
    expect(sim.sparks.any((p) => p.active), isFalse);
    expect(sim.bossRules.windUp, greaterThan(0.5));
    expect(boss.x, x, reason: 'it stands still while it winds up');
    expect(boss.y, y);
    var thrown = false;
    runUntil(sim, () => thrown, limit: 1, input: lookAway(), each: () {
      if (sim.events.contains(SimEvent.bossSpark)) thrown = true;
    });
    final sparks = sim.sparks.where((p) => p.active).toList();
    expect(sparks.length, b.bossSparkCount);
    for (final p in sparks) {
      final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
      expect(speed, lessThan(b.playerSpeed * 0.75), reason: 'the player can outwalk a spark');
      expect((p.x - boss.x) * p.vx + (p.y - boss.y) * p.vy, greaterThan(0), reason: 'thrown outwards');
    }
  });

  test('summons come after a wind-up and are capped', () {
    final sim = bossFight(5);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    runUntil(sim, () => boss.state == BossRules.summonWind, input: lookAway(), each: () => clearOthers(sim));
    expect(sim.activeEnemies, 1, reason: 'nobody yet: only the boss');
    var called = false;
    runUntil(sim, () => called, limit: 2, input: lookAway(), each: () {
      if (sim.events.contains(SimEvent.bossSummon)) called = true;
    });
    final first = sim.bossRules.summonedAlive;
    expect(first, inInclusiveRange(b.bossSummonCount, b.bossSummonMax));
    expect(sim.activeEnemies, greaterThanOrEqualTo(1 + first));

    // Never kill them, and let the boss try again and again.
    var most = 0, summons = 0;
    sim.px = 30;
    sim.py = 930;
    for (var t = 0.0; t < 90; t += dt) {
      sim.step(dt, lookAway());
      // Keep the summoned Shades away so the torch never kills one.
      for (final e in sim.enemies) {
        if (e.active && e.kind != EnemyKind.boss) {
          e.x = 500;
          e.y = 120;
        }
      }
      if (sim.events.contains(SimEvent.bossSummon)) summons++;
      most = math.max(most, sim.bossRules.summonedAlive);
    }
    expect(most, b.bossSummonMaxAlive);
    expect(summons, greaterThanOrEqualTo(1));

    // Killing one frees a place.
    final victim = sim.enemies.firstWhere((e) => e.active && e.kind == EnemyKind.shade);
    final before = sim.bossRules.summonedAlive;
    sim.kill(victim, byWave: false);
    expect(sim.bossRules.summonedAlive, lessThanOrEqualTo(before));
  });

  test('below half hit points it gets angry: more sparks, shorter pauses', () {
    final sim = bossFight(6);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    expect(sim.bossRules.angry, isFalse);
    sim.damage(boss, boss.maxHp * 0.6);
    expect(sim.bossRules.angry, isTrue);
    var rings = 0, most = 0;
    for (var t = 0.0; t < 14; t += dt) {
      sim.step(dt, lookAway());
      clearOthers(sim);
      if (sim.events.contains(SimEvent.bossSpark)) rings++;
      most = math.max(most, sim.sparks.where((p) => p.active).length);
    }
    expect(rings, greaterThanOrEqualTo(b.bossSparkVolleysAngry));
    expect(most, greaterThan(b.bossSparkCount));
  });

  test('killing it sets off the huge UP NEPA! and the run carries on to night 6', () {
    final sim = bossFight(7);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    final scoreBefore = sim.score;
    sim.damage(boss, boss.hp - 1);
    expect(sim.phase, Phase.dark);
    sim.damage(boss, 5);
    expect(boss.active, isFalse);
    expect(sim.events, contains(SimEvent.bossDefeated));
    expect(sim.bossRules.fightOn, isFalse);
    expect(sim.phase, Phase.silence);
    expect(sim.hugeUpNepa, isTrue);
    expect(sim.score, scoreBefore + b.bossScore);
    expect(sim.sparks.any((p) => p.active), isFalse);

    run(sim, b.silenceTime + dt);
    expect(sim.phase, Phase.wave);
    expect(sim.hugeUpNepa, isTrue);
    run(sim, b.waveTime + dt);
    expect(sim.phase, Phase.bright);
    expect(sim.nightsSurvived, 5);
    final input = SimInput();
    runUntil(sim, () => sim.phase == Phase.dark, limit: 30, each: () {
      input.pick = sim.offer.isNotEmpty && !sim.picked ? 0 : null;
    }, input: input);
    expect(sim.night, 6);
    expect(sim.hugeUpNepa, isFalse);
    expect(sim.bossRules.fightOn, isFalse);

    // Night 6 has no boss.
    sim.fillMeter();
    sim.step(dt, SimInput());
    expect(sim.phase, Phase.silence);
    expect(sim.hugeUpNepa, isFalse);
  });

  test('it comes back tougher on night 10', () {
    final first = bossFight(8).bossRules;
    final again = bossFight(8, night: 10).bossRules;
    expect(again.fightOn, isTrue);
    expect(again.level, 2);
    expect(again.boss!.maxHp, greaterThan(first.boss!.maxHp));
    expect(again.boss!.score, greaterThan(first.boss!.score));
  });

  test('the boss still arrives when the enemy pool is full', () {
    final sim = GameSim(seed: 9)
      ..startRun()
      ..invincible = true;
    sim.debugSkipToNight(15);
    for (var i = 0; i < 500; i++) {
      sim.enemyRules.spawnShade(sim, ignoreCap: true);
    }
    expect(sim.activeEnemies, b.maxEnemies);
    sim.fillMeter();
    sim.step(dt, SimInput());
    expect(sim.bossRules.fightOn, isTrue);
    expect(sim.activeEnemies, b.maxEnemies);
  });

  test('a new run forgets the boss', () {
    final sim = bossFight(10);
    expect(sim.bossRules.fightOn, isTrue);
    sim.startRun();
    expect(sim.bossRules.fightOn, isFalse);
    expect(sim.activeEnemies, 0);
  });

  test('over a long fight the boss stays in the upper compound', () {
    final sim = bossFight(11);
    final input = SimInput();
    final boss = sim.bossRules.boss!;
    var slams = 0, sparks = 0, summons = 0;
    for (var t = 0.0; t < 300; t += dt) {
      botThink(sim, input);
      // Never shoot it, so the fight goes on.
      input.aimAngle = math.atan2(sim.py - boss.y, sim.px - boss.x);
      sim.step(dt, input);
      boss.hp = boss.maxHp * (t % 60 < 30 ? 1 : 0.3);
      if (sim.events.contains(SimEvent.bossSlam)) slams++;
      if (sim.events.contains(SimEvent.bossSpark)) sparks++;
      if (sim.events.contains(SimEvent.bossSummon)) summons++;
      expect(boss.active, isTrue);
      expect(boss.x, inInclusiveRange(b.bossRadius, b.worldWidth - b.bossRadius));
      if (boss.state == BossRules.entering) {
        expect(boss.y, inInclusiveRange(b.hudHeight - b.bossRadius, b.bossHomeY));
      } else {
        // Low enough that its horns (88 above its middle, 30 more when it
        // lifts for a slam) stay clear of its health bar, which ends at 148.
        expect(boss.y, inInclusiveRange(148 + 88 + 30, b.worldHeight / 2));
      }
      expect(boss.kx, 0);
      expect(boss.ky, 0);
    }
    expect(sim.phase, Phase.dark);
    expect(slams, greaterThan(5));
    expect(sparks, greaterThan(5));
    expect(summons, greaterThan(2));
  });

  test('while it is here, ordinary enemies come far less often and never pile up', () {
    final sim = bossFight(21);
    expect(sim.enemyRules.spawnRate, b.bossFightSpawnRate);
    expect(sim.enemyCap, b.bossFightEnemyCap + 1);
    finishEntrance(sim);
    var most = 0;
    for (var t = 0.0; t < 40; t += dt) {
      sim.step(dt, lookAway());
      // Keep everything away from the torch, so nothing is ever killed.
      for (final e in sim.enemies) {
        if (e.active && e.kind != EnemyKind.boss) {
          e.x = 500;
          e.y = 120;
        }
      }
      most = math.max(most, sim.activeEnemies - 1);
    }
    expect(most, lessThanOrEqualTo(b.bossFightEnemyCap + b.bossSummonMaxAlive));

    // The next night is back to normal.
    sim.debugSkipToNight(6);
    expect(sim.enemyRules.spawnRate, 1);
    expect(sim.enemyCap, greaterThan(b.bossFightEnemyCap + 1));
  });

  test('when it lands, everything else runs for the fence and is gone', () {
    final sim = GameSim(seed: 22)
      ..startRun()
      ..invincible = true;
    sim.debugSkipToNight(5);
    sim.py = 800;
    final crowd = <Enemy>[
      sim.spawnShade()!..x = 200..y = 500,
      sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: 340, y: 520)!,
      sim.enemyRules.spawnKind(sim, EnemyKind.bigShade, x: 270, y: 600)!,
      sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: 150, y: 640)!,
    ];
    sim.fillMeter();
    sim.step(dt, lookAway());
    final boss = sim.bossRules.boss!;
    runUntil(sim, () => boss.state != BossRules.entering, input: lookAway());
    final score = sim.score;
    final fled = sim.enemies.where((e) => e.active && e.flee > 0).toList();
    expect(fled.length, greaterThanOrEqualTo(crowd.length - 1), reason: 'the torch may have had one already');
    for (final e in fled) {
      expect(e.touchHurts, isFalse, reason: 'a fleeing enemy cannot hurt');
    }
    // They cannot be shot for points on the way out.
    final runner = fled.first;
    final hp = runner.hp;
    sim.damage(runner, 999);
    expect(runner.active, isTrue);
    expect(runner.hp, hp);
    final startD = (runner.x - boss.x).abs() + (runner.y - boss.y).abs();
    run(sim, 0.2, lookAway());
    expect(runner.active, isTrue);
    expect((runner.x - boss.x).abs() + (runner.y - boss.y).abs(), greaterThan(startD), reason: 'away from the boss');
    // Each one runs until it is over the wall. None pops out of sight while
    // it is still inside the compound.
    final lastX = {for (final e in fled) e: e.x}, lastY = {for (final e in fled) e: e.y};
    for (var t = 0.0; t < b.bossScareTime; t += dt) {
      sim.step(dt, lookAway());
      for (final e in fled) {
        if (e.active && e.flee > 0) {
          lastX[e] = e.x;
          lastY[e] = e.y;
        }
      }
    }
    for (final e in fled) {
      expect(e.active && e.flee > 0, isFalse, reason: 'gone');
      final x = lastX[e]!, y = lastY[e]!;
      // One step short of where it vanished.
      final slack = b.bossScareSpeed * dt * 2;
      final outside = x < slack || x > b.worldWidth - slack || y < b.hudHeight + slack || y > b.worldHeight - slack;
      expect(outside, isTrue, reason: 'it vanished at ($x, $y), inside the walls');
    }
    expect(sim.score, score, reason: 'no score for the ones that ran');
    expect(sim.units.any((u) => u.active), isFalse, reason: 'and no units');
    expect(sim.telegraphs.any((t) => t.active && t.line), isFalse, reason: 'a fleeing snake leaves no warning line');
  });

  test('the self-aiming torch stays on the boss unless something else is close', () {
    final sim = bossFight(23);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    clearOthers(sim);
    sim.px = boss.x;
    sim.py = boss.y + 220;
    final far = sim.spawnShade()!
      ..x = sim.px
      ..y = sim.py + b.autoAimBossIgnoreRadius + 40;
    expect(sim.nearestEnemy(), same(far), reason: 'the Shade is nearer than the boss');
    expect(sim.autoTarget(), same(boss));
    far.y = sim.py + b.autoAimBossIgnoreRadius - 20;
    expect(sim.autoTarget(), same(far), reason: 'close enough to matter');

    // Out of the beam's reach, the boss is not worth turning to.
    far.y = sim.py + b.autoAimBossIgnoreRadius + 40;
    sim.py = boss.y + sim.beamLength + boss.radius + 60;
    far.y = sim.py + b.autoAimBossIgnoreRadius + 40;
    expect(sim.autoTarget(), same(far));

    // Before the fight starts (the entrance) it is just another target.
    final early = bossFight(24);
    final entering = early.bossRules.boss!;
    expect(early.bossRules.canBeHurt, isFalse);
    final shade = early.spawnShade()!
      ..x = early.px
      ..y = early.py + 300;
    early.py = entering.y + 150;
    shade.y = early.py + 300;
    expect(early.autoTarget(), isNot(same(shade)), reason: 'the nearest is still what it turns to');
    expect(early.autoTarget(), same(early.nearestEnemy()));
  });

  test('aiming by hand is not changed by the boss', () {
    final sim = bossFight(25);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    clearOthers(sim);
    sim.px = boss.x;
    sim.py = boss.y + 220;
    final hp = boss.hp;
    final below = sim.spawnShade()!
      ..x = sim.px
      ..y = sim.py + 200
      ..speed = 0;
    // Aim down by hand, away from the boss: the bolts go to the Shade.
    for (var t = 0.0; t < 1.5 && below.active; t += dt) {
      sim.step(dt, SimInput()..aimAngle = math.pi / 2);
      for (final e in sim.enemies) {
        if (e.active && !identical(e, below) && e.kind != EnemyKind.boss) e.active = false;
      }
    }
    expect(below.active, isFalse, reason: 'the hand-aimed torch shot what it pointed at');
    expect(boss.hp, hp);
  });

  test('a slam never lands on the running generator', () {
    for (var seed = 30; seed < 40; seed++) {
      final sim = bossFight(seed);
      finishEntrance(sim);
      final boss = sim.bossRules.boss!;
      // Stand in the generator's light, a little off its middle.
      sim.itemRules.startGenerator(sim);
      sim.px = b.genX + 20;
      sim.py = b.genY - 30;
      var slams = 0;
      final hold = SimInput()..aimAngle = math.pi / 2;
      for (var t = 0.0; t < 25; t += dt) {
        // Keep the generator running for the whole test.
        sim.itemRules.generatorTime = b.generatorTime;
        sim.step(dt, hold);
        clearOthers(sim);
        for (final c in sim.telegraphs) {
          if (!c.active || c.line) continue;
          final d = math.sqrt((c.x - b.genX) * (c.x - b.genX) + (c.y - b.genY) * (c.y - b.genY));
          expect(d, greaterThanOrEqualTo(b.generatorRadius + c.size - 0.5), reason: 'no warning circle touches the safe circle');
        }
        if (sim.events.contains(SimEvent.bossSlam)) slams++;
      }
      expect(slams, greaterThan(1));
      expect(sim.hearts, b.playerHearts, reason: 'nothing the boss does reaches into the light');
      expect(boss.active, isTrue);
    }
  });

  test('a generator started during the wind-up takes the slam off it', () {
    final sim = bossFight(41, invincible: false);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    sim.px = b.genX + 10;
    sim.py = b.genY - 10;
    runUntil(sim, () => boss.state == BossRules.slamWind, input: lookAway(), each: () => clearOthers(sim));
    expect(sim.telegraphs.any((t) => t.active && !t.line && t.x == sim.px && t.y == sim.py), isTrue);
    sim.itemRules.startGenerator(sim);
    sim.step(dt, lookAway());
    for (final c in sim.telegraphs) {
      if (!c.active || c.line) continue;
      final d = math.sqrt((c.x - b.genX) * (c.x - b.genX) + (c.y - b.genY) * (c.y - b.genY));
      expect(d, greaterThanOrEqualTo(b.generatorRadius + c.size - 0.5));
    }
    var slammed = false;
    runUntil(sim, () => slammed, input: lookAway(), each: () {
      clearOthers(sim);
      if (sim.events.contains(SimEvent.bossSlam)) slammed = true;
    });
    expect(sim.hearts, b.playerHearts);
  });

  test('a fight that drags makes it overheat: hits do more and more', () {
    final sim = bossFight(41);
    finishEntrance(sim);
    final rules = sim.bossRules;
    final boss = rules.boss!;
    expect(rules.overheat, 0);
    expect(boss.damageScale, 1);
    var hp = boss.hp;
    sim.damage(boss, 2);
    expect(hp - boss.hp, closeTo(2, 1e-9));

    // Just before it starts, still nothing.
    run(sim, b.bossOverheatAfter - 1.5, lookAway());
    expect(rules.overheat, 0);
    expect(boss.damageScale, 1);

    run(sim, 6, lookAway());
    expect(rules.overheat, greaterThan(0));
    final early = boss.damageScale;
    expect(early, greaterThan(1.2));
    hp = boss.hp;
    sim.damage(boss, 2);
    expect(hp - boss.hp, closeTo(2 * early, 1e-9));

    run(sim, 10, lookAway());
    expect(boss.damageScale, greaterThan(early), reason: 'hotter still');

    // It stops climbing at the limit, and never drops while the fight lasts.
    run(sim, (b.bossOverheatMax - 1) / b.bossOverheatPerSecond, lookAway());
    expect(boss.damageScale, b.bossOverheatMax);
    expect(rules.overheat, 1);
    expect(sim.phase, Phase.dark, reason: 'overheating alone never ends the fight');
    expect(boss.hp, greaterThan(0));

    // The next boss starts cold.
    sim.debugSkipToNight(10);
    sim.fillMeter();
    sim.step(dt, SimInput());
    expect(sim.bossRules.overheat, 0);
    expect(sim.bossRules.boss!.damageScale, 1);
  });

  test('it sheds a battery cell each time it loses a share of its hit points', () {
    final sim = bossFight(42);
    finishEntrance(sim);
    final boss = sim.bossRules.boss!;
    clearOthers(sim);
    expect(sim.itemRules.batteryPickupsOnGround, 0);
    sim.damage(boss, boss.maxHp * (b.bossCellShare + 0.02));
    sim.step(dt, lookAway());
    expect(sim.itemRules.batteryPickupsOnGround, 1);
    final cell = sim.itemRules.pickups.firstWhere((p) => p.active);
    expect(cell.y, greaterThan(boss.y + boss.radius), reason: 'it lands in front of the boss, not under it');
    // No more until the next share is gone.
    run(sim, 0.5, lookAway());
    expect(sim.itemRules.batteryPickupsOnGround, 1);
  });

  test('debug: UP NEPA! with the boss here defeats it, even during the entrance', () {
    final sim = bossFight(43);
    expect(sim.bossRules.boss!.state, BossRules.entering);
    sim.debugUpNepa();
    expect(sim.bossRules.boss, isNull);
    expect(sim.phase, Phase.silence);
    expect(sim.hugeUpNepa, isTrue);
    expect(sim.events, contains(SimEvent.bossDefeated));

    // On a boss night before the boss, it fills the meter, which brings it.
    final early = GameSim(seed: 44)
      ..startRun()
      ..invincible = true;
    early.debugSkipToNight(5);
    early.debugUpNepa();
    early.step(dt, SimInput());
    expect(early.bossRules.boss, isNotNull);
    expect(early.phase, Phase.dark);
  });

  /// One boss fight played by the test player, starting as the boss arrives.
  /// Returns the seconds it took, or -1 if the player died.
  double botFight(int seed, {required int hearts, List<Upgrade> upgrades = const []}) {
    final sim = GameSim(seed: seed)..startRun();
    for (final u in upgrades) {
      sim.upgradeRules.apply(sim, u);
    }
    sim.debugSkipToNight(5);
    sim.hearts = hearts;
    // About what a player who picks up cells has left by now.
    sim.battery = 0.6;
    sim.fillMeter();
    final bot = Bot();
    final input = SimInput();
    var t = 0.0;
    while (sim.phase == Phase.dark && t < 400) {
      bot.think(sim, input);
      sim.step(dt, input);
      t += dt;
    }
    expect(sim.phase, isNot(Phase.dark), reason: 'a boss fight must always end');
    return sim.phase == Phase.silence ? t : -1;
  }

  test('test player: arriving with two hearts and a few upgrades, it usually wins in under a minute', () {
    const games = 60;
    // Four picks, as a run has by night 5: one for damage, three others.
    const upgrades = [Upgrade.freshBatteries, Upgrade.runningShoes, Upgrade.mosquitoCoil, Upgrade.inverter];
    var wins = 0, seconds = 0.0;
    for (var seed = 0; seed < games; seed++) {
      final t = botFight(700 + seed, hearts: 2, upgrades: upgrades);
      if (t >= 0) {
        wins++;
        seconds += t;
      }
    }
    final average = seconds / math.max(1, wins);
    // ignore: avoid_print
    print('Test player, 2 hearts, four upgrades, $games boss fights: won $wins, average ${average.toStringAsFixed(1)}s');
    expect(wins, greaterThan(games * 0.6), reason: 'with two hearts the fight is usually won');
    expect(average, inInclusiveRange(20, 60));
  });

  test('test player: the boss can be beaten with no upgrades at all', () {
    const games = 40;
    var wins = 0, seconds = 0.0;
    for (var seed = 0; seed < games; seed++) {
      final t = botFight(800 + seed, hearts: b.playerHearts);
      if (t >= 0) {
        wins++;
        seconds += t;
      }
    }
    // ignore: avoid_print
    print('Test player, 3 hearts, no upgrades, $games boss fights: won $wins, average '
        '${(seconds / math.max(1, wins)).toStringAsFixed(1)}s');
    expect(wins, greaterThan(games * 0.3), reason: 'hard and slow, but never impossible');
  });

  test('test player: runs from night 5 meet the boss, some beat it, and every one ends', () {
    var unfinished = 0, won = 0, met = 0;
    const games = 60;
    for (var seed = 0; seed < games; seed++) {
      final sim = GameSim(seed: seed)..startRun();
      // Two picks, so it is not the hardest case; nothing is removed by hand.
      sim.upgradeRules.apply(sim, Upgrade.freshBatteries);
      sim.upgradeRules.apply(sim, Upgrade.mamasSlippers);
      sim.debugSkipToNight(5);
      // Half the runs play night 5 from its start; half go straight to the boss.
      if (seed.isOdd) sim.fillMeter();
      final bot = Bot();
      final input = SimInput();
      var t = 0.0;
      var sawBoss = false;
      while (sim.phase != Phase.gameOver && sim.night == 5 && t < 900) {
        bot.think(sim, input);
        sim.step(dt, input);
        t += dt;
        if (sim.bossRules.fightOn) sawBoss = true;
      }
      if (sawBoss) met++;
      if (sim.night > 5) {
        expect(sawBoss, isTrue, reason: 'night 5 cannot end without the boss');
        won++;
      } else if (sim.phase != Phase.gameOver) {
        unfinished++;
      }
    }
    // ignore: avoid_print
    print('Test player from night 5, $games runs: $met met the boss, $won beat it, $unfinished hit the 15 minute limit');
    expect(met, greaterThanOrEqualTo(games ~/ 2));
    expect(won, greaterThan(games ~/ 5), reason: 'the boss must be beatable');
    expect(unfinished, 0, reason: 'a boss fight must always end');
  });
}
