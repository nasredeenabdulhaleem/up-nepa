import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/rules/item_rules.dart';
import 'package:up_nepa/rules/sim.dart';

const dt = 1 / 60;

void run(GameSim sim, double seconds, [SimInput? input]) {
  final i = input ?? SimInput();
  for (var t = 0.0; t < seconds; t += dt) {
    sim.step(dt, i);
  }
}

GameSim newSim(int seed) => GameSim(seed: seed)
  ..startRun()
  ..invincible = true;

double distToGen(double x, double y) => math.sqrt(math.pow(x - b.genX, 2) + math.pow(y - b.genY, 2));

void putPlayerOnGenerator(GameSim sim) {
  sim.px = b.genX;
  sim.py = b.genY;
}

/// Steps until the running generator has [left] seconds of fuel left.
void runUntilGenerator(GameSim sim, double left) {
  while (sim.itemRules.generatorOn && sim.itemRules.generatorTime > left) {
    sim.step(dt, SimInput());
  }
}

void main() {
  group('battery', () {
    test('drains in the dark, and a full one lasts about one night', () {
      final sim = newSim(1);
      expect(sim.battery, 1);
      run(sim, 10);
      expect(sim.battery, closeTo(1 - 10 / b.batteryLife, 0.01));
      expect(b.batteryLife, inInclusiveRange(38, 50));
    });

    test('does not drain while it is bright, and UP NEPA! tops it up a little', () {
      final sim = newSim(2);
      run(sim, 30);
      final before = sim.battery;
      sim.fillMeter();
      run(sim, b.silenceTime + b.waveTime + 0.3);
      expect(sim.phase, Phase.bright);
      expect(sim.battery, closeTo(before + b.batteryUpNepaTopUp, 0.01));
      final inBright = sim.battery;
      run(sim, 2);
      expect(sim.phase, Phase.bright);
      expect(sim.battery, inBright);
      expect(b.batteryUpNepaTopUp, lessThan(0.5), reason: 'a full refill would make cells pointless');
    });

    test('never goes below zero, and the beam never below its floor', () {
      final sim = newSim(3);
      sim.stats.boltDamage = 0; // No kills, so no cells and no UP NEPA!.
      run(sim, b.batteryLife * 1.5);
      expect(sim.phase, Phase.dark);
      expect(sim.battery, 0);
      expect(sim.beamLength, greaterThanOrEqualTo(sim.stats.beamLength * b.batteryMinLength));
      expect(sim.beamBrightness, greaterThanOrEqualTo(b.batteryMinBrightness));
    });

    test('the drain upgrade halves the drain', () {
      final a = newSim(4), c = newSim(4);
      c.stats.batteryDrain = 0.5;
      run(a, 10);
      run(c, 10);
      expect(1 - c.battery, closeTo((1 - a.battery) / 2, 0.001));
    });
  });

  group('pickups', () {
    test('a battery cell restores charge and is used up', () {
      final sim = newSim(5);
      sim.battery = 0.2;
      final p = sim.itemRules.dropBattery(sim, sim.px + 5, sim.py)!;
      sim.step(dt, SimInput());
      expect(p.active, isFalse);
      expect(sim.events, contains(SimEvent.batteryPickup));
      expect(sim.battery, closeTo(0.2 + b.batteryPickupCharge, 0.01));
      sim.battery = 0.9;
      sim.itemRules.dropBattery(sim, sim.px, sim.py);
      sim.step(dt, SimInput());
      expect(sim.battery, 1, reason: 'never over full');
    });

    test('a nearby cell slides to the player; a far one waits, then times out', () {
      final sim = newSim(6);
      sim.battery = 0.3;
      final near = sim.itemRules.dropBattery(sim, sim.px + b.pickupMagnetRadius - 5, sim.py)!;
      final far = sim.itemRules.dropBattery(sim, sim.px, sim.py - 300)!;
      run(sim, 0.5);
      expect(near.active, isFalse);
      expect(far.active, isTrue);
      run(sim, b.batteryPickupLifetime);
      expect(far.active, isFalse);
    });

    test('killed enemies drop cells, more when the battery is low, never too many', () {
      int drops(double battery) {
        final sim = newSim(7);
        var n = 0;
        for (var i = 0; i < 400; i++) {
          sim.battery = battery;
          for (final p in sim.itemRules.pickups) {
            if (p.active) n++;
            p.active = false;
          }
          final e = sim.spawnShade()!
            ..x = 100
            ..y = 200;
          sim.damage(e, 999);
        }
        return n;
      }

      final full = drops(1), flat = drops(0);
      expect(flat, greaterThan(full * 3));
      expect(flat, greaterThan(40));

      final sim = newSim(8)..battery = 0;
      for (var i = 0; i < 400; i++) {
        final e = sim.spawnShade()!
          ..x = 100
          ..y = 200;
        sim.damage(e, 999);
        expect(sim.itemRules.batteryPickupsOnGround, lessThanOrEqualTo(b.maxBatteryPickups));
      }
      expect(sim.itemRules.batteryPickupsOnGround, b.maxBatteryPickups);
      expect(sim.itemRules.dropBattery(sim, 100, 300), isNull);
    });

    test('the wave drops no cells', () {
      final sim = newSim(9)..battery = 0;
      for (var i = 0; i < 200; i++) {
        final e = sim.spawnShade()!;
        sim.kill(e, byWave: true);
      }
      expect(sim.itemRules.batteryPickupsOnGround, 0);
    });

    test('cells are cleared when the next night starts', () {
      final sim = newSim(10);
      sim.itemRules.dropBattery(sim, 60, 200);
      sim.debugSkipToNight(2);
      expect(sim.itemRules.batteryPickupsOnGround, 0);
    });
  });

  group('fuel', () {
    test('no fuel can on night 1', () {
      final sim = newSim(11);
      sim.stats.boltDamage = 0;
      run(sim, b.fuelDelay + 20);
      expect(sim.night, 1);
      expect(sim.itemRules.fuelOnGround, isNull);
      expect(sim.itemRules.carryingFuel, isFalse);
    });

    test('from night 2 one can appears, away from the generator and the player', () {
      for (var seed = 0; seed < 20; seed++) {
        final sim = newSim(seed)..debugSkipToNight(b.fuelFirstNight);
        sim.stats.boltDamage = 0;
        run(sim, b.fuelDelay - 0.5);
        expect(sim.itemRules.fuelOnGround, isNull, reason: 'not straight away');
        final px = sim.px, py = sim.py;
        run(sim, 0.6);
        final can = sim.itemRules.fuelOnGround!;
        expect(distToGen(can.x, can.y), greaterThanOrEqualTo(b.fuelMinFromGenerator - 1));
        expect(math.sqrt(math.pow(can.x - px, 2) + math.pow(can.y - py, 2)), greaterThan(b.fuelMinFromPlayer - 10));
        run(sim, 30);
        expect(sim.itemRules.pickups.where((p) => p.active && p.kind == PickupKind.fuel).length, 1);
        expect(sim.itemRules.placeFuel(sim), isNull, reason: 'only ever one');
      }
    });

    test('picking up the can and taking it to the generator runs it for its time', () {
      final sim = newSim(12)..debugSkipToNight(2);
      sim.stats.boltDamage = 0;
      final it = sim.itemRules;
      final can = it.placeFuel(sim)!;
      sim.px = can.x;
      sim.py = can.y;
      sim.step(dt, SimInput());
      expect(it.carryingFuel, isTrue);
      expect(it.fuelOnGround, isNull);
      expect(sim.events, contains(SimEvent.fuelPickup));
      run(sim, b.fuelDelay + 5);
      expect(it.fuelOnGround, isNull, reason: 'no second can while one is carried');
      expect(it.generatorOn, isFalse);

      putPlayerOnGenerator(sim);
      sim.step(dt, SimInput());
      expect(it.generatorOn, isTrue);
      expect(it.carryingFuel, isFalse);
      expect(sim.events, contains(SimEvent.generatorOn));
      expect(it.generatorTime, closeTo(b.generatorTime, 0.1));
      expect(it.generatorEnding, isFalse);

      run(sim, b.generatorTime - b.generatorWarnTime + 0.5);
      expect(it.generatorOn, isTrue);
      expect(it.generatorEnding, isTrue);

      var sawOff = false;
      for (var t = 0.0; t < b.generatorWarnTime; t += dt) {
        sim.step(dt, SimInput());
        if (sim.events.contains(SimEvent.generatorOff)) sawOff = true;
      }
      expect(sawOff, isTrue);
      expect(it.generatorOn, isFalse);
      expect(it.generatorEnding, isFalse);

      // A new can comes back after a while, not at once.
      run(sim, b.fuelRespawnDelay - 5);
      expect(it.fuelOnGround, isNull);
      run(sim, 6);
      expect(it.fuelOnGround, isNotNull);
    });

    test('a carried can survives UP NEPA! and the next night', () {
      final sim = newSim(13)..debugSkipToNight(2);
      final it = sim.itemRules;
      final can = it.placeFuel(sim)!;
      sim.px = can.x;
      sim.py = can.y;
      sim.step(dt, SimInput());
      expect(it.carryingFuel, isTrue);
      sim.fillMeter();
      // The bright time waits for an upgrade to be picked.
      run(sim, b.silenceTime + b.waveTime + b.brightTime + b.fadeTime + 0.5, SimInput()..pick = 0);
      expect(sim.night, 3);
      expect(it.carryingFuel, isTrue);
    });
  });

  group('generator', () {
    test('its circle is lit only while it runs', () {
      final sim = newSim(14);
      final x = b.genX + b.generatorRadius - 10, y = b.genY;
      expect(sim.isLit(x, y), isFalse);
      sim.itemRules.startGenerator(sim);
      expect(sim.isLit(x, y), isTrue);
      expect(sim.isLit(b.genX + b.generatorRadius + b.generatorLitReach + 20, y), isFalse);
      run(sim, b.generatorTime + 0.1);
      expect(sim.isLit(x, y), isFalse);
    });

    test('an enemy inside is thrown out and burns', () {
      final sim = newSim(15);
      sim.stats.boltDamage = 0;
      putPlayerOnGenerator(sim);
      final e = sim.spawnShade()!
        ..x = b.genX + 40
        ..y = b.genY - 40
        ..hp = 1000;
      sim.itemRules.startGenerator(sim);
      run(sim, 1.5);
      expect(e.hp, lessThan(1000));
      expect(distToGen(e.x, e.y), greaterThanOrEqualTo(b.generatorRadius));
    });

    test('an enemy walking at it does not get in, and burns to death at the edge', () {
      final sim = newSim(16);
      sim.stats.boltDamage = 0;
      putPlayerOnGenerator(sim);
      sim.itemRules.startGenerator(sim);
      final e = sim.spawnShade()!
        ..x = b.genX + 300
        ..y = b.genY - 100;
      final hp = e.hp;
      var closest = double.infinity;
      var killed = false;
      for (var t = 0.0; t < b.generatorTime - 0.5; t += dt) {
        sim.step(dt, SimInput());
        if (e.active) closest = math.min(closest, distToGen(e.x, e.y));
        if (!e.active) killed = true;
        if (killed) break;
      }
      final hold = sim.itemRules.holdDistance(e);
      expect(hold, greaterThanOrEqualTo(b.generatorRadius + e.radius + b.playerRadius),
          reason: 'it is held too far out to touch a player on the rim');
      expect(closest, greaterThan(hold - 2), reason: 'it never gets nearer than that');
      expect(closest, lessThan(hold + 10), reason: 'it did reach the edge');
      expect(killed || e.hp < hp, isTrue);
      expect(killed, isTrue);
      expect(sim.units.any((u) => u.active), isTrue, reason: 'burned enemies drop units as usual');
    });

    test('heavy enemies and ones that cannot be pushed are moved out just as fast', () {
      final sim = newSim(17)..debugSkipToNight(4);
      sim.invincible = false;
      sim.enemyRules.spawnRate = 0;
      sim.stats.boltDamage = 0;
      // The player on the rim, with a crowd already on top of them.
      sim.px = b.genX + b.generatorRadius * 0.7071;
      sim.py = b.genY - b.generatorRadius * 0.7071;
      final crowd = <Enemy>[
        sim.enemyRules.spawnKind(sim, EnemyKind.bigShade, x: sim.px - 50, y: sim.py + 50)!..hp = 1000,
        sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: sim.px - 60, y: sim.py + 20)!..hp = 1000,
        sim.spawnShade()!
          ..x = b.genX + 10
          ..y = b.genY - 10
          ..hp = 1000
          ..knockbackScale = 0,
      ];
      sim.itemRules.startGenerator(sim);
      run(sim, 0.35);
      for (final e in crowd) {
        expect(distToGen(e.x, e.y), greaterThanOrEqualTo(sim.itemRules.holdDistance(e) - 3), reason: '${e.kind} is out');
        expect(e.hp, lessThan(1000), reason: 'and burning');
      }
      expect(sim.hearts, b.playerHearts, reason: 'nobody was touched on the way');
    });

    test('nothing at all can hurt a player inside the drawn circle', () {
      final sim = newSim(24)..debugSkipToNight(4);
      sim.invincible = false;
      sim.enemyRules.spawnRate = 0;
      sim.stats.boltDamage = 0;
      sim.px = b.genX + b.generatorRadius - 1;
      sim.py = b.genY;
      sim.itemRules.startGenerator(sim);
      expect(sim.sheltered, isTrue);
      // Something too heavy for the generator to move (only the boss is),
      // standing right on the player.
      final heavy = sim.spawn(EnemyKind.boss, sim.px, sim.py, ignoreCap: true)!
        ..radius = b.bossRadius
        ..hp = 1e9
        ..knockbackScale = 0;
      // A spark that flies along the outside of the rim, close enough to
      // touch someone standing just inside it.
      sim.addSpark(sim.px + b.sparkRadius + 2, sim.py - 60, 0, 120);
      run(sim, 1.5);
      expect(heavy.x, sim.px, reason: 'it was not moved');
      expect(sim.hurtPlayer(), isFalse);
      expect(sim.hearts, b.playerHearts);
      // One step outside the circle and all of it counts again.
      sim.px = b.genX + b.generatorRadius + 2;
      expect(sim.sheltered, isFalse);
      sim.step(dt, SimInput());
      expect(sim.hearts, b.playerHearts - 1);
    });

    test('standing on the rim through a whole run on night 4, with a crowd: no hits', () {
      var called = 0;
      for (var seed = 0; seed < 12; seed++) {
        final sim = GameSim(seed: 400 + seed)..startRun();
        sim.debugSkipToNight(4);
        sim.stats.boltDamage = 0;
        // On the drawn edge itself, at a different place on it each time.
        final a = -math.pi / 2 + (math.pi / 2) * seed / 11;
        sim.px = b.genX + math.cos(a) * (b.generatorRadius - 0.01);
        sim.py = b.genY + math.sin(a) * (b.generatorRadius - 0.01);
        // A crowd of every kind, inside the circle and just outside it.
        final kinds = [EnemyKind.bigShade, EnemyKind.creeper, EnemyKind.wireSnake, EnemyKind.shade, EnemyKind.smallShade];
        for (var i = 0; i < 10; i++) {
          final ea = a + (i - 4.5) * 0.35, ed = b.generatorRadius + (i.isEven ? -30.0 : 45.0);
          sim.enemyRules.spawnKind(sim, kinds[i % kinds.length],
              x: b.genX + math.cos(ea) * ed, y: b.genY + math.sin(ea) * ed, ignoreCap: true);
        }
        sim.enemyRules.spawnSwarm(sim, x: sim.px + 40, y: sim.py - 40, ignoreCap: true);
        sim.itemRules.startGenerator(sim);
        var stopped = false;
        while (!stopped) {
          sim.step(dt, SimInput());
          stopped = sim.events.contains(SimEvent.generatorOff);
          expect(sim.events, isNot(contains(SimEvent.playerHit)), reason: 'seed $seed');
          expect(sim.events, isNot(contains(SimEvent.hitBlocked)), reason: 'seed $seed');
        }
        called += sim.enemies.where((e) => e.active).length;
        expect(sim.hearts, b.playerHearts);
        expect(sim.phase, Phase.dark);
      }
      expect(called, greaterThan(12), reason: 'there really was a crowd at the edge');
    });

    test('when the fuel runs out, whatever waits at the edge is thrown back', () {
      final sim = newSim(25)..debugSkipToNight(3);
      sim.invincible = false;
      sim.enemyRules.spawnRate = 0;
      sim.stats.boltDamage = 0;
      sim.px = b.genX + b.generatorRadius - 2;
      sim.py = b.genY;
      sim.itemRules.startGenerator(sim);
      runUntilGenerator(sim, 0.5);
      final e = sim.spawnShade()!
        ..x = b.genX + b.generatorRadius + 40
        ..y = b.genY
        ..hp = 1000;
      runUntilGenerator(sim, 0);
      expect(sim.itemRules.generatorOn, isFalse);
      run(sim, 0.25);
      expect(sim.hearts, b.playerHearts, reason: 'the light going out is not an instant hit');
      expect(e.x - sim.px, greaterThan(e.radius + b.playerRadius + 15));
    });

    test('the noise calls nobody while a boss is in the compound', () {
      final sim = newSim(26)..debugSkipToNight(b.bossFirstNight);
      sim.stats.boltDamage = 0;
      sim.fillMeter();
      run(sim, b.bossEnterTime + 0.5);
      expect(sim.bossRules.fightOn, isTrue);
      final before = sim.enemies.where((e) => e.active && e.kind == EnemyKind.smallShade).length;
      sim.itemRules.startGenerator(sim);
      runUntilGenerator(sim, b.generatorQuietTime);
      expect(sim.enemies.where((e) => e.active && e.kind == EnemyKind.smallShade).length, before);
    });

    test('sparks fizzle out in the circle', () {
      final sim = newSim(18);
      sim.itemRules.startGenerator(sim);
      final inside = sim.addSpark(b.genX + 30, b.genY - 30, 0, 0)!;
      final outside = sim.addSpark(b.genX + 300, b.genY - 300, 0, 0)!;
      sim.step(dt, SimInput());
      expect(inside.active, isFalse);
      expect(outside.active, isTrue);
    });

    test('the noise brings extra enemies, but never over the cap', () {
      final quiet = newSim(19), noisy = newSim(19);
      quiet.stats.boltDamage = 0;
      noisy.stats.boltDamage = 0;
      noisy.itemRules.startGenerator(noisy);
      for (var t = 0.0; t < 3; t += dt) {
        quiet.step(dt, SimInput());
        noisy.step(dt, SimInput());
        expect(noisy.activeEnemies, lessThanOrEqualTo(noisy.enemyCap));
      }
      expect(noisy.activeEnemies, greaterThan(quiet.activeEnemies + 2));
      run(noisy, 6);
      expect(noisy.activeEnemies, lessThanOrEqualTo(noisy.enemyCap));
    });

    test('the noise brings small Shades, and stops before the fuel runs out', () {
      final sim = newSim(23);
      sim.enemyRules.spawnRate = 0;
      sim.stats.boltDamage = 0;
      sim.itemRules.startGenerator(sim);
      runUntilGenerator(sim, b.generatorQuietTime);
      final called = sim.enemies.where((e) => e.active).toList();
      expect(called.length, greaterThan(3));
      expect(called.every((e) => e.kind == EnemyKind.smallShade), isTrue);
      // From here it only sputters: nobody new comes.
      final spawned = <Enemy>{...sim.enemies.where((e) => e.active)};
      while (sim.itemRules.generatorOn) {
        sim.step(dt, SimInput());
        for (final e in sim.enemies) {
          if (e.active) expect(spawned.contains(e), isTrue, reason: 'no new enemy in the last seconds');
        }
      }
    });

    test('UP NEPA! switches it off', () {
      final sim = newSim(20);
      sim.itemRules.startGenerator(sim);
      sim.fillMeter();
      var sawOff = false;
      for (var t = 0.0; t < b.silenceTime + b.waveTime; t += dt) {
        sim.step(dt, SimInput());
        if (sim.events.contains(SimEvent.generatorOff)) sawOff = true;
      }
      expect(sawOff, isTrue);
      expect(sim.itemRules.generatorOn, isFalse);
    });

    test('it stays clear of the small lights and inside the walls', () {
      for (final l in b.smallLights) {
        final d = math.sqrt(math.pow(l[0] - b.genX, 2) + math.pow(l[1] - b.genY, 2));
        expect(d, greaterThan(l[2] + b.generatorRadius));
      }
      expect(b.genX, lessThan(b.worldWidth / 3));
      expect(b.genY, greaterThan(b.worldHeight * 2 / 3));
    });
  });

  test('a new run clears everything', () {
    final sim = newSim(21)..debugSkipToNight(3);
    final it = sim.itemRules;
    it.dropBattery(sim, 100, 300);
    final can = it.placeFuel(sim)!;
    sim.px = can.x;
    sim.py = can.y;
    run(sim, 20);
    expect(it.carryingFuel, isTrue);
    it.startGenerator(sim);
    it.carryingFuel = true;
    it.dropBattery(sim, 100, 300);
    expect(sim.battery, lessThan(1));

    sim.startRun();
    expect(sim.battery, 1);
    expect(it.pickups.any((p) => p.active), isFalse);
    expect(it.carryingFuel, isFalse);
    expect(it.generatorOn, isFalse);
    expect(it.generatorTime, 0);
    expect(it.generatorEnding, isFalse);
    expect(sim.isLit(b.genX + 20, b.genY), isFalse);
  });
}
