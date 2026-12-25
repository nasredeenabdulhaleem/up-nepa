import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/rules/enemy_rules.dart';
import 'package:up_nepa/rules/sim.dart';

const dt = 1 / 60;
const up = -math.pi / 2;
const down = math.pi / 2;

void run(GameSim sim, double seconds, [SimInput? input]) {
  final i = input ?? SimInput();
  for (var t = 0.0; t < seconds; t += dt) {
    sim.step(dt, i);
  }
}

/// A run where nothing comes over the fence by itself.
GameSim quietSim(int seed, {int night = 1, bool invincible = true}) {
  final sim = GameSim(seed: seed)..startRun();
  if (night > 1) sim.debugSkipToNight(night);
  sim.invincible = invincible;
  sim.enemyRules.spawnRate = 0;
  return sim;
}

int count(GameSim sim, EnemyKind kind) => sim.enemies.where((e) => e.active && e.kind == kind).length;

/// Steps until [e] has left every small light.
void runUntilOut(GameSim sim, Enemy e, SimInput input) {
  for (var t = 0.0; t < 5 && sim.inSmallLight(e.x, e.y); t += dt) {
    sim.step(dt, input);
  }
  expect(sim.inSmallLight(e.x, e.y), isFalse);
}

/// An enemy that bolts can neither kill nor push, so only its own rules move it.
Enemy tough(Enemy e) => e
  ..hp = 1e9
  ..knockbackScale = 0;

void main() {
  group('Creeper', () {
    test('stands frozen in the torch beam, but still hurts to touch', () {
      final sim = quietSim(1);
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: sim.px, y: sim.py - 150)!);
      run(sim, 3, SimInput()..aimAngle = up);
      expect(e.state, EnemyRules.creeperFrozen);
      expect(e.x, sim.px);
      expect(e.y, closeTo(sim.py - 150, 0.001));
      expect(e.touchHurts, isTrue);
    });

    test('shivers first, then rushes, when the light leaves it', () {
      final sim = quietSim(2);
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: sim.px, y: sim.py - 150)!);
      run(sim, 0.5, SimInput()..aimAngle = up);
      final away = SimInput()..aimAngle = down;

      run(sim, b.creeperTellTime * 0.5, away);
      expect(e.state, EnemyRules.creeperTell);
      expect(e.y, closeTo(sim.py - 150, 0.001), reason: 'the rush is not instant');

      run(sim, b.creeperTellTime * 0.5 + 0.3, away);
      expect(e.state, EnemyRules.creeperRush);
      expect(e.y, greaterThan(sim.py - 140), reason: 'it is coming');

      // The torch comes back: it stops dead.
      run(sim, 0.1, SimInput()..aimAngle = up);
      final y = e.y;
      run(sim, 1, SimInput()..aimAngle = up);
      expect(e.state, EnemyRules.creeperFrozen);
      expect(e.y, closeTo(y, 0.001));
    });

    test('is not stopped by the faint glow round the player', () {
      final sim = quietSim(3, invincible: false);
      tough(sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: sim.px, y: sim.py - 150)!);
      run(sim, 2, SimInput()..aimAngle = down);
      expect(sim.hearts, b.playerHearts - 1, reason: 'with the torch turned away it reaches the player');
    });
  });

  group('Big Shade', () {
    test('splits into small Shades when it is killed', () {
      for (var seed = 0; seed < 20; seed++) {
        final sim = quietSim(seed, night: 3);
        final big = sim.enemyRules.spawnKind(sim, EnemyKind.bigShade, x: 100, y: 300)!;
        expect(big.radius, greaterThan(b.shadeRadius));
        expect(big.knockbackScale, lessThan(1));
        sim.damage(big, 1e9);
        expect(big.active, isFalse);
        sim.step(dt, SimInput());
        expect(sim.events, contains(SimEvent.split));
        final n = count(sim, EnemyKind.smallShade);
        expect(n, inInclusiveRange(b.bigShadeSplitMin, b.bigShadeSplitMax));
        expect(count(sim, EnemyKind.bigShade), 0);
        for (final e in sim.enemies.where((e) => e.active)) {
          expect((e.x - 100).abs() + (e.y - 300).abs(), lessThan(40), reason: 'they appear where it died');
          expect(e.radius, lessThan(b.shadeRadius));
          expect(e.hp, lessThan(b.shadeHp + b.shadeHpPerNight * 2));
        }
      }
    });

    test('small Shades are faster than ordinary ones', () {
      final sim = quietSim(1, night: 3);
      final small = sim.enemyRules.spawnShade(sim, x: 100, y: 300, small: true, ignoreCap: true)!;
      final normal = sim.enemyRules.spawnShade(sim, x: 100, y: 300)!;
      expect(small.kind, EnemyKind.smallShade);
      expect(small.speed, greaterThan(normal.speed));
    });

    test('does not split when UP NEPA! destroys it', () {
      final sim = quietSim(4, night: 3);
      sim.enemyRules.spawnKind(sim, EnemyKind.bigShade, x: 100, y: 300);
      sim.enemyRules.spawnKind(sim, EnemyKind.bigShade, x: 400, y: 800);
      sim.fillMeter();
      final input = SimInput();
      var splits = 0, smalls = 0;
      while (sim.night == 3) {
        sim.step(dt, input..pick = sim.offer.isNotEmpty && !sim.picked ? 0 : null);
        if (sim.events.contains(SimEvent.split)) splits++;
        smalls += count(sim, EnemyKind.smallShade);
      }
      sim.enemyRules.spawnRate = 0;
      run(sim, 1);
      expect(splits, 0);
      expect(smalls + count(sim, EnemyKind.smallShade), 0);
    });
  });

  group('Wire Snake', () {
    test('slides to mid range, then warns with a line before it dashes', () {
      final sim = quietSim(5);
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: sim.px, y: 120)!);
      final input = SimInput()..aimAngle = down;
      var t = 0.0;
      while (e.state == EnemyRules.snakeApproach && t < 30) {
        sim.step(dt, input);
        t += dt;
      }
      expect(e.state, EnemyRules.snakeWarn);
      expect(sim.py - e.y, closeTo(b.snakeStopRange, 3), reason: 'it stops at mid range');
      final line = sim.telegraphs.where((t) => t.active && t.line).toList();
      expect(line.length, 1);
      expect(line.first.x, e.x);
      expect(line.first.y, e.y);

      // It stays put, sparking, for the whole warning.
      final x0 = e.x, y0 = e.y;
      var warned = 0.0;
      while (e.state == EnemyRules.snakeWarn) {
        expect(sim.events, isNot(contains(SimEvent.snakeDash)));
        sim.step(dt, input);
        warned += dt;
      }
      expect(warned, closeTo(b.snakeWarnTime, 2 * dt));
      expect(sim.events, contains(SimEvent.snakeDash));
      expect(e.state, EnemyRules.snakeDash);
      expect(e.x, x0);
      expect(e.y, y0);
    });

    test('dashes along the line it showed, even if the player moves', () {
      final sim = quietSim(6, invincible: false);
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: sim.px, y: sim.py - 200)!);
      sim.step(dt, SimInput()..aimAngle = down);
      expect(e.state, EnemyRules.snakeWarn);
      final line = sim.telegraphs.firstWhere((t) => t.active && t.line);
      final endX = line.x2, endY = line.y2;
      final x0 = e.x, y0 = e.y;
      final dirX = e.vx, dirY = e.vy;
      expect(dirX, closeTo(0, 1e-9));
      expect(dirY, closeTo(1, 1e-9), reason: 'aimed at where the player stood');

      // The player steps sideways once the warning shows.
      final dodge = SimInput()
        ..moveX = 1
        ..aimAngle = down;
      while (e.state != EnemyRules.snakeRest) {
        sim.step(dt, dodge);
        if (e.state == EnemyRules.snakeDash) {
          // Still on the first line: no homing.
          final along = (e.x - x0) * dirX + (e.y - y0) * dirY;
          final off = (e.x - x0) * dirY - (e.y - y0) * dirX;
          expect(off.abs(), lessThan(0.001));
          expect(along, greaterThanOrEqualTo(0));
        }
      }
      expect(e.x, closeTo(endX, 0.01));
      expect(e.y, closeTo(endY, 0.01));
      expect(e.y, greaterThan(sim.py), reason: 'the dash goes past where the player stood');
      expect(sim.hearts, b.playerHearts, reason: 'a sideways step dodges it');

      // After a rest it starts over.
      run(sim, b.snakeRestTime + 2 * dt, SimInput()..aimAngle = down);
      expect(e.state, isNot(EnemyRules.snakeRest));
    });

    test('hits a player who stands in the line', () {
      final sim = quietSim(7, invincible: false);
      tough(sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: sim.px, y: sim.py - 200)!);
      run(sim, b.snakeWarnTime + 1, SimInput()..aimAngle = down);
      expect(sim.hearts, b.playerHearts - 1);
    });

    test('its warning line goes when it is killed while sparking', () {
      final sim = quietSim(8);
      final e = sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: sim.px, y: sim.py - 200)!;
      sim.step(dt, SimInput()..aimAngle = down);
      expect(sim.telegraphs.where((t) => t.active).length, 1);
      sim.damage(e, 1e9);
      expect(sim.telegraphs.where((t) => t.active).length, 0);
    });
  });

  group('Wire Snake and the generator', () {
    /// A snake to the right of the generator, with the player inside the
    /// circle, so its line points straight into the light.
    (GameSim, Enemy) aimedAtCircle(int seed) {
      final sim = quietSim(seed, night: 4, invincible: false);
      sim.px = b.genX + 40;
      sim.py = b.genY - 40;
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: sim.px + 200, y: sim.py - 60)!);
      return (sim, e);
    }

    // An enemy at the edge may walk one step in before it is pushed back out.
    const oneStep = 2.0;

    // Where the generator holds a snake: too far out to touch a player who
    // stands on the rim of the circle.
    const hold = b.generatorRadius + b.snakeRadius + b.playerRadius + b.generatorHoldMargin;

    double fromGenerator(double x, double y) =>
        math.sqrt((x - b.genX) * (x - b.genX) + (y - b.genY) * (y - b.genY));

    test('its dash and its warning line stop at the edge of the running generator', () {
      final (sim, e) = aimedAtCircle(31);
      sim.itemRules.startGenerator(sim);
      final input = SimInput()..aimAngle = up;
      var t = 0.0;
      while (e.state != EnemyRules.snakeWarn && t < 10) {
        sim.itemRules.generatorTime = b.generatorTime;
        sim.step(dt, input);
        t += dt;
      }
      expect(e.state, EnemyRules.snakeWarn);
      final line = sim.telegraphs.firstWhere((t) => t.active && t.line);
      expect(fromGenerator(line.x2, line.y2), greaterThanOrEqualTo(hold - oneStep),
          reason: 'the line ends at the edge of the light');
      expect(fromGenerator(line.x2, line.y2), lessThan(hold + 2));
      // Through the whole dash it never comes into the circle, and the
      // player standing in the light is not touched.
      var dashed = false;
      for (var s = 0.0; s < 3; s += dt) {
        sim.itemRules.generatorTime = b.generatorTime;
        sim.step(dt, input);
        if (e.state == EnemyRules.snakeDash) dashed = true;
        expect(fromGenerator(e.x, e.y), greaterThanOrEqualTo(hold - oneStep));
      }
      expect(dashed, isTrue);
      expect(sim.hearts, b.playerHearts, reason: 'the circle is safe');
    });

    test('without the generator the same dash goes through and hits', () {
      final (sim, e) = aimedAtCircle(31);
      final input = SimInput()..aimAngle = up;
      var t = 0.0;
      while (sim.hearts == b.playerHearts && t < 10) {
        sim.step(dt, input);
        t += dt;
      }
      expect(sim.hearts, b.playerHearts - 1);
      expect(e.active, isTrue);
    });

    test('a generator started while it sparks shortens the line', () {
      final (sim, e) = aimedAtCircle(32);
      final input = SimInput()..aimAngle = up;
      var t = 0.0;
      while (e.state != EnemyRules.snakeWarn && t < 10) {
        sim.step(dt, input);
        t += dt;
      }
      final line = sim.telegraphs.firstWhere((t) => t.active && t.line);
      expect(fromGenerator(line.x2, line.y2), lessThan(b.generatorRadius), reason: 'it was going to dash right through');
      sim.itemRules.startGenerator(sim);
      sim.step(dt, input);
      expect(fromGenerator(line.x2, line.y2), greaterThanOrEqualTo(hold - oneStep));
      for (var s = 0.0; s < 3; s += dt) {
        sim.step(dt, input);
        expect(fromGenerator(e.x, e.y), greaterThanOrEqualTo(hold - oneStep));
      }
      expect(sim.hearts, b.playerHearts);
    });

    test('a generator started in the middle of a dash stops it at the edge', () {
      final (sim, e) = aimedAtCircle(33);
      final input = SimInput()..aimAngle = up;
      var t = 0.0;
      while (e.state != EnemyRules.snakeDash && t < 10) {
        sim.step(dt, input);
        t += dt;
      }
      expect(e.state, EnemyRules.snakeDash);
      sim.itemRules.startGenerator(sim);
      for (var s = 0.0; s < 2; s += dt) {
        sim.step(dt, input);
        expect(fromGenerator(e.x, e.y), greaterThanOrEqualTo(hold - oneStep));
      }
      expect(sim.hearts, b.playerHearts);
    });
  });

  group('Wire Snake pushed aside', () {
    test('a generator started on top of a sparking snake calls its dash off', () {
      final sim = quietSim(36, night: 4, invincible: false);
      sim.px = b.genX + 200;
      sim.py = b.genY - 60;
      final e = sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: b.genX + 60, y: b.genY - 30)!..hp = 1e9;
      final input = SimInput()..aimAngle = up;
      var t = 0.0;
      while (e.state != EnemyRules.snakeWarn && t < 5) {
        sim.step(dt, input);
        t += dt;
      }
      expect(e.state, EnemyRules.snakeWarn);
      expect(sim.telegraphs.any((t) => t.active && t.line), isTrue);
      sim.itemRules.startGenerator(sim);
      run(sim, 0.5, input);
      expect(sim.telegraphs.any((t) => t.active && t.line), isFalse, reason: 'no line for a dash that will not come');
      expect(e.state, isNot(EnemyRules.snakeDash));
      final gx = e.x - b.genX, gy = e.y - b.genY;
      expect(math.sqrt(gx * gx + gy * gy), greaterThanOrEqualTo(b.generatorRadius + b.snakeRadius + b.playerRadius));
      expect(sim.hearts, b.playerHearts);
    });
  });

  group('Small lights', () {
    test('the lights that are always on count as light', () {
      final sim = quietSim(34);
      final l = b.smallLights.first;
      // Far from the player and the torch.
      sim.px = 400;
      sim.py = 800;
      sim.step(dt, SimInput()..aimAngle = down);
      expect(sim.isLit(l[0], l[1]), isTrue);
      expect(sim.isLit(l[0] + l[2] - 2, l[1]), isTrue);
      expect(sim.isLit(l[0] + l[2] + 30, l[1] + l[2] + 30), isFalse);
    });

    test('a Creeper freezes in a small light', () {
      final sim = quietSim(35, night: 3);
      final l = b.smallLights.first;
      sim.px = 400;
      sim.py = 800;
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: l[0] + 10, y: l[1] + 10)!);
      final x = e.x, y = e.y;
      run(sim, 1.5, SimInput()..aimAngle = down);
      expect(e.state, EnemyRules.creeperFrozen);
      expect(e.x, x);
      expect(e.y, y);
    });

    test('but only for a few seconds: then it shivers and rushes on', () {
      final sim = quietSim(37, night: 3);
      final l = b.smallLights.first;
      sim.px = 400;
      sim.py = 800;
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: l[0] + 10, y: l[1] + 10)!);
      final x = e.x, y = e.y;
      final input = SimInput()..aimAngle = down;
      run(sim, b.creeperSmallLightPatience - 0.2, input);
      expect(e.state, EnemyRules.creeperFrozen);
      // The warning first, as always.
      run(sim, 0.3, input);
      expect(e.state, EnemyRules.creeperTell);
      expect(e.x, x);
      expect(e.y, y);
      run(sim, b.creeperTellTime, input);
      expect(e.state, EnemyRules.creeperRush);
      expect(sim.inSmallLight(e.x, e.y), isTrue, reason: 'it runs through the light, not round it');
      expect((e.x - x).abs() + (e.y - y).abs(), greaterThan(10));
      // Out of that light, its patience is back for the next one.
      runUntilOut(sim, e, input);
      sim.step(dt, input);
      expect(e.wobble, 0);
    });

    test('the torch holds a Creeper in a small light for as long as it shines', () {
      final sim = quietSim(38, night: 3);
      final l = b.smallLights.first;
      sim.px = l[0] + 150;
      sim.py = l[1] + 10;
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: l[0] + 10, y: l[1] + 10)!);
      run(sim, b.creeperSmallLightPatience * 3, SimInput()..aimAngle = math.pi);
      expect(e.state, EnemyRules.creeperFrozen);
    });

    test('no small light reaches under the HUD or the strip of words below it', () {
      for (final l in b.smallLights) {
        expect(l[1] - l[2], greaterThanOrEqualTo(b.hudHeight + 30));
        expect(l[0] - l[2], greaterThanOrEqualTo(0));
        expect(l[0] + l[2], lessThanOrEqualTo(b.worldWidth));
      }
    });
  });

  group('Mosquitoes', () {
    test('arrive as a group, and the whole swarm is worth a unit or two', () {
      final sim = quietSim(9, night: 2);
      final n = sim.enemyRules.spawnSwarm(sim);
      expect(n, b.swarmSize);
      final swarm = sim.enemies.where((e) => e.active).toList();
      expect(swarm.length, n);
      expect(swarm.every((e) => e.kind == EnemyKind.mosquito), isTrue);
      for (final e in swarm) {
        expect((e.x - swarm.first.x).abs(), lessThanOrEqualTo(b.swarmSpread));
        expect((e.y - swarm.first.y).abs(), lessThanOrEqualTo(b.swarmSpread));
        expect(e.hp, 1);
        expect(e.radius, lessThan(b.shadeRadius));
        expect(e.speed, greaterThan(b.shadeSpeedMax * 0.9));
      }
      expect(swarm.fold<int>(0, (sum, e) => sum + e.unitDrop), inInclusiveRange(1, 2));
    });

    test('weave from side to side on the way in', () {
      final sim = quietSim(10, night: 2);
      final e = tough(sim.enemyRules.spawnKind(sim, EnemyKind.mosquito, x: sim.px, y: 120)!);
      final input = SimInput()..aimAngle = down;
      final startD = sim.py - e.y;
      var left = 0.0, right = 0.0;
      for (var i = 0; i < 120; i++) {
        sim.step(dt, input);
        left = math.min(left, e.x - sim.px);
        right = math.max(right, e.x - sim.px);
      }
      expect(left, lessThan(-4));
      expect(right, greaterThan(4));
      expect(sim.py - e.y, lessThan(startD - 150), reason: 'and it is fast');
    });

    test('the spawner sends them several at a time', () {
      var swarms = 0;
      for (var seed = 0; seed < 10; seed++) {
        final sim = GameSim(seed: seed)..startRun();
        sim.debugSkipToNight(2);
        sim.invincible = true;
        final input = SimInput()..aimAngle = down;
        var before = 0;
        for (var i = 0; i < 60 * 40; i++) {
          sim.step(dt, input);
          if (sim.phase != Phase.dark) break;
          final now = count(sim, EnemyKind.mosquito);
          if (now > before) {
            expect(now - before, greaterThanOrEqualTo(b.swarmMinRoom));
            swarms++;
          }
          before = now;
        }
      }
      expect(swarms, greaterThan(0));
    });
  });

  group('Which nights', () {
    test('no kind appears before its first night, and all of them do appear', () {
      const first = {
        EnemyKind.shade: 1,
        EnemyKind.mosquito: 2,
        EnemyKind.creeper: 3,
        EnemyKind.bigShade: 3,
        EnemyKind.smallShade: 3,
        EnemyKind.wireSnake: 4,
      };
      final seen = <EnemyKind, int>{};
      for (var seed = 0; seed < 25; seed++) {
        final sim = GameSim(seed: seed)..startRun();
        final input = SimInput();
        for (var night = 1; night <= 6; night++) {
          sim.debugSkipToNight(night);
          sim.invincible = true;
          for (var i = 0; i < 60 * 45 && sim.phase == Phase.dark; i++) {
            sim.step(dt, input);
            for (final e in sim.enemies) {
              if (!e.active) continue;
              expect(e.kind, isNot(EnemyKind.boss));
              expect(night, greaterThanOrEqualTo(first[e.kind]!), reason: '${e.kind} on night $night, seed $seed');
              seen[e.kind] = math.min(seen[e.kind] ?? 99, night);
            }
          }
        }
      }
      for (final k in first.keys) {
        expect(seen[k], first[k], reason: '$k should first show up on night ${first[k]}');
      }
      for (final k in first.keys) {
        expect(GameSim().enemyRules.firstNight(k), first[k]);
      }
    });

    test('night 1 is Shades only', () {
      for (var seed = 0; seed < 10; seed++) {
        final sim = GameSim(seed: seed)
          ..startRun()
          ..invincible = true;
        final input = SimInput();
        for (var i = 0; i < 60 * 60 && sim.night == 1; i++) {
          sim.step(dt, input);
          expect(sim.enemies.every((e) => !e.active || e.kind == EnemyKind.shade), isTrue);
        }
      }
    });

    test('the mix never goes over the cap, even deep into overtime', () {
      for (final start in [4, 9, 30]) {
        final sim = GameSim(seed: start)..startRun();
        sim.debugSkipToNight(start);
        sim.invincible = true;
        final input = SimInput();
        var most = 0;
        for (var i = 0; i < 60 * 240; i++) {
          sim.step(dt, input..pick = sim.offer.isNotEmpty && !sim.picked ? 0 : null);
          // Small Shades come from splits, which are allowed past the cap.
          final normal = sim.activeEnemies - count(sim, EnemyKind.smallShade);
          expect(normal, lessThanOrEqualTo(sim.enemyCap));
          expect(sim.activeEnemies, lessThanOrEqualTo(b.maxEnemies));
          most = math.max(most, normal);
        }
        expect(most, greaterThan(5), reason: 'enemies did come');
      }
    });
  });

  test('the boss is left to its own module', () {
    final sim = quietSim(11);
    expect(sim.enemyRules.spawnKind(sim, EnemyKind.boss), isNull);
    final e = sim.spawn(EnemyKind.boss, 100, 300)!;
    expect(sim.enemyRules.updateEnemy(sim, e, dt), isFalse);
  });
}
