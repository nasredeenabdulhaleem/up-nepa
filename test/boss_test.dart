import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/rules/boss_rules.dart';
import 'package:up_nepa/rules/bot.dart';
import 'package:up_nepa/rules/sim.dart';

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

/// A player who reads the warnings: steps out of circles, slips between
/// sparks, keeps away from Shades and stays below the boss with the torch on it.
void carefulThink(GameSim sim, SimInput input) {
  var mx = 0.0, my = 0.0;
  void push(double fromX, double fromY, double reach, double weight) {
    final dx = sim.px - fromX, dy = sim.py - fromY;
    final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
    if (d > reach) return;
    final w = (reach - d) / reach * weight;
    mx += dx / d * w;
    my += dy / d * w;
  }

  for (final t in sim.telegraphs) {
    if (t.active && !t.line) push(t.x, t.y, t.size + 45, 12);
  }
  for (final p in sim.sparks) {
    if (!p.active) continue;
    // Step sideways out of the path of a spark that is coming this way.
    final dx = sim.px - p.x, dy = sim.py - p.y;
    final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
    if (d > 130) continue;
    final sp = math.max(1.0, math.sqrt(p.vx * p.vx + p.vy * p.vy));
    final along = (dx * p.vx + dy * p.vy) / sp;
    if (along < 0) continue;
    final side = (dx * p.vy - dy * p.vx) / sp;
    if (side.abs() > 45) continue;
    final w = (130 - d) / 130 * 8;
    final sgn = side >= 0 ? 1.0 : -1.0;
    mx += p.vy / sp * sgn * w;
    my += -p.vx / sp * sgn * w;
  }
  final boss = sim.bossRules.boss;
  for (final e in sim.enemies) {
    if (!e.active) continue;
    push(e.x, e.y, e.kind == EnemyKind.boss ? e.radius + 120 : 150, 4);
  }
  if (boss != null) {
    final tx = boss.x, ty = boss.y + 230;
    mx += (tx - sim.px) / 200;
    my += (ty - sim.py) / 200;
  } else {
    mx += (b.worldWidth / 2 - sim.px) / b.worldWidth;
    my += (b.worldHeight * 0.6 - sim.py) / b.worldHeight;
  }
  input
    ..moveX = mx
    ..moveY = my
    ..aimAngle = null
    ..pick = sim.offer.isNotEmpty && !sim.picked ? 0 : null;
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
    expect(first, inInclusiveRange(2, 4));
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
        expect(boss.y, inInclusiveRange(b.hudHeight + b.bossRadius, b.worldHeight / 2));
      }
      expect(boss.kx, 0);
      expect(boss.ky, 0);
    }
    expect(sim.phase, Phase.dark);
    expect(slams, greaterThan(5));
    expect(sparks, greaterThan(5));
    expect(summons, greaterThan(2));
  });

  test('a player who reads the warnings beats the boss and its Shades at 3 hearts', () {
    const games = 40;
    var wins = 0, seconds = 0.0, heartsLeft = 0, longest = 0.0, shortest = 1e9;
    for (var seed = 0; seed < games; seed++) {
      final sim = GameSim(seed: 100 + seed)..startRun();
      sim.debugSkipToNight(5);
      sim.fillMeter();
      final input = SimInput();
      var t = 0.0;
      final before = <Enemy>{};
      // Only the boss and the Shades it summons: ordinary spawning during
      // the fight belongs to the enemies and is balanced separately.
      while (sim.phase == Phase.dark && t < 180) {
        carefulThink(sim, input);
        before
          ..clear()
          ..addAll(sim.enemies.where((e) => e.active));
        sim.step(dt, input);
        t += dt;
        final summon = sim.events.contains(SimEvent.bossSummon);
        for (final e in sim.enemies) {
          if (!e.active || e.kind == EnemyKind.boss || before.contains(e)) continue;
          if (!summon) e.active = false;
        }
      }
      if (sim.phase == Phase.silence) {
        wins++;
        seconds += t;
        heartsLeft += sim.hearts;
        longest = math.max(longest, t);
        shortest = math.min(shortest, t);
      }
    }
    // ignore: avoid_print
    print('Careful player, no upgrades, $games boss fights: won $wins, average '
        '${(seconds / math.max(1, wins)).toStringAsFixed(1)}s (shortest ${shortest.toStringAsFixed(1)}s, '
        'longest ${longest.toStringAsFixed(1)}s), average hearts left '
        '${(heartsLeft / math.max(1, wins)).toStringAsFixed(2)}');
    expect(wins, greaterThan(games * 0.8), reason: 'the fight must be clearly winnable');
    expect(seconds / wins, inInclusiveRange(30, 55), reason: 'without upgrades; a few upgrades make it shorter');
  });

  test('test player: runs that reach the boss still end', () {
    var unfinished = 0, won = 0, met = 0;
    for (var seed = 0; seed < 80; seed++) {
      final sim = GameSim(seed: seed)..startRun();
      sim.debugSkipToNight(5);
      // Half the runs play night 5 from its start; half go straight to the boss.
      if (seed.isOdd) sim.fillMeter();
      final input = SimInput();
      var t = 0.0;
      var sawBoss = false;
      while (sim.phase != Phase.gameOver && sim.night == 5 && t < 900) {
        botThink(sim, input);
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
    print('Test player from night 5, 80 runs: $met met the boss, $won beat it, $unfinished hit the 15 minute limit');
    expect(met, greaterThanOrEqualTo(40));
    expect(unfinished, 0, reason: 'a boss fight must always end');
  });
}
