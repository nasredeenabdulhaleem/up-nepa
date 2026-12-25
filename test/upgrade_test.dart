import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/rules/sim.dart';
import 'package:up_nepa/rules/upgrade_rules.dart';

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

/// A tough enemy that stands still at an offset from the player.
Enemy dummy(GameSim sim, double dx, double dy, {double hp = 1000}) => sim.spawn(EnemyKind.shade, sim.px + dx, sim.py + dy, ignoreCap: true)!
  ..radius = b.shadeRadius
  ..hp = hp
  ..maxHp = hp
  ..speed = 0
  ..knockbackScale = 0
  ..touchHurts = false;

/// Points the torch straight up, so nothing placed below is shot.
SimInput aimUp() => SimInput()..aimAngle = -math.pi / 2;

void main() {
  test('the offer is three different upgrades', () {
    for (var seed = 0; seed < 50; seed++) {
      final sim = newSim(seed);
      final offer = sim.upgradeRules.rollOffer(sim);
      expect(offer.length, 3);
      expect(offer.toSet().length, 3);
    }
  });

  test('every upgrade turns up in offers sooner or later', () {
    final sim = newSim(1)..hearts = 1;
    final seen = <Upgrade>{};
    for (var i = 0; i < 200; i++) {
      seen.addAll(sim.upgradeRules.rollOffer(sim));
    }
    expect(seen, Upgrade.values.toSet());
  });

  test('maxed upgrades are never offered, and the offer shrinks when few are left', () {
    final sim = newSim(2)..hearts = 1;
    final u = sim.upgradeRules;
    for (var i = 0; i < b.upgradeMaxLevel; i++) {
      u.apply(sim, Upgrade.bigTorch);
      u.apply(sim, Upgrade.inverter);
    }
    for (var i = 0; i < 100; i++) {
      final offer = u.rollOffer(sim);
      expect(offer.length, 3);
      expect(offer, isNot(contains(Upgrade.bigTorch)));
      expect(offer, isNot(contains(Upgrade.inverter)));
    }
    // Max everything but the coil and the shoes.
    for (final up in Upgrade.values) {
      if (up == Upgrade.mosquitoCoil || up == Upgrade.runningShoes) continue;
      for (var i = 0; i < b.upgradeMaxLevel; i++) {
        u.apply(sim, up);
      }
    }
    expect(u.rollOffer(sim).toSet(), {Upgrade.mosquitoCoil, Upgrade.runningShoes});
    for (var i = 0; i < b.upgradeMaxLevel; i++) {
      u.apply(sim, Upgrade.mosquitoCoil);
      u.apply(sim, Upgrade.runningShoes);
    }
    expect(u.rollOffer(sim), isEmpty);
  });

  test('no upgrade goes past level three', () {
    final sim = newSim(3);
    final u = sim.upgradeRules;
    for (final up in Upgrade.values) {
      for (var i = 0; i < 6; i++) {
        u.apply(sim, up);
      }
      expect(u.level(up), b.upgradeMaxLevel);
    }
    expect(sim.stats.beamLength, closeTo(b.beamLength + 3 * b.bigTorchLength, 1e-9));
    expect(sim.stats.moveSpeed, closeTo(b.playerSpeed + 3 * b.runningShoesSpeed, 1e-9));
    expect(sim.stats.boltDamage, closeTo(b.boltDamage + 3 * b.freshBatteriesDamage, 1e-9));
    expect(u.inverterCharges, 3 * b.inverterChargesPerLevel);
    expect(u.lampCount, 3);
  });

  test('Suya is not offered at full hearts, and restores one heart', () {
    final sim = newSim(4);
    final u = sim.upgradeRules;
    for (var i = 0; i < 100; i++) {
      expect(u.rollOffer(sim), isNot(contains(Upgrade.suya)));
    }
    sim.hearts = 1;
    var offered = false;
    for (var i = 0; i < 100 && !offered; i++) {
      offered = u.rollOffer(sim).contains(Upgrade.suya);
    }
    expect(offered, isTrue);
    u.apply(sim, Upgrade.suya);
    expect(sim.hearts, 2);
    expect(u.level(Upgrade.suya), 1);
  });

  test('the inverter blocks one hit per level each night, then recharges', () {
    for (var level = 1; level <= 3; level++) {
      final sim = GameSim(seed: 5)..startRun();
      final u = sim.upgradeRules;
      for (var i = 0; i < level; i++) {
        u.apply(sim, Upgrade.inverter);
      }
      sim.debugSkipToNight(2);
      expect(u.inverterCharges, level);
      for (var i = 0; i < level; i++) {
        sim.safety = 0;
        expect(sim.hurtPlayer(), isFalse);
        expect(sim.events, contains(SimEvent.hitBlocked));
        expect(sim.hearts, b.playerHearts);
        expect(u.inverterCharges, level - i - 1);
      }
      sim.safety = 0;
      expect(sim.hurtPlayer(), isTrue);
      expect(sim.hearts, b.playerHearts - 1);

      sim.debugSkipToNight(3);
      expect(u.inverterCharges, level, reason: 'recharged for the new night');
      sim.safety = 0;
      expect(sim.hurtPlayer(), isFalse);
      expect(sim.hearts, b.playerHearts - 1);
    }
  });

  test('each stat upgrade changes its own stat', () {
    final sim = newSim(6);
    final u = sim.upgradeRules;
    final st = sim.stats;

    u.apply(sim, Upgrade.bigTorch);
    expect(st.beamLength, greaterThan(b.beamLength));
    expect(st.beamHalfAngle, greaterThan(b.beamHalfAngle));
    expect(sim.beamLength, greaterThan(b.beamLength), reason: 'the beam in play grows');
    expect(st.boltDamage, b.boltDamage);
    expect(st.moveSpeed, b.playerSpeed);
    expect(st.batteryDrain, 1);

    u.apply(sim, Upgrade.freshBatteries);
    expect(st.boltDamage, greaterThan(b.boltDamage));
    expect(st.batteryDrain, lessThan(1));
    expect(st.moveSpeed, b.playerSpeed);

    u.apply(sim, Upgrade.runningShoes);
    expect(st.moveSpeed, greaterThan(b.playerSpeed));
    final x0 = sim.px;
    run(sim, 0.5, SimInput()..moveX = 1);
    expect(sim.px - x0, closeTo((b.playerSpeed + b.runningShoesSpeed) * 0.5, 4));
  });

  test('a lamp burns an enemy it touches, and not one far away', () {
    final sim = newSim(7);
    final u = sim.upgradeRules..apply(sim, Upgrade.rechargeableLamp);
    expect(u.lampCount, 1);
    // On the lamp's circle, below the player; the lamp passes within one turn.
    final near = dummy(sim, 0, b.lampOrbitRadius);
    final far = dummy(sim, 0, b.lampOrbitRadius + 150);
    run(sim, 2 * math.pi / b.lampOrbitSpeed + 0.2, aimUp());
    expect(near.hp, lessThan(1000));
    expect(far.hp, 1000);
    final d = math.sqrt(math.pow(u.lampX[0] - sim.px, 2) + math.pow(u.lampY[0] - sim.py, 2));
    expect(d, closeTo(b.lampOrbitRadius, 0.001));
  });

  test('more lamp levels mean more lamps, evenly spaced', () {
    final sim = newSim(8);
    final u = sim.upgradeRules
      ..apply(sim, Upgrade.rechargeableLamp)
      ..apply(sim, Upgrade.rechargeableLamp);
    sim.step(dt, aimUp());
    expect(u.lampCount, 2);
    expect((u.lampX[0] + u.lampX[1]) / 2, closeTo(sim.px, 0.001));
    expect((u.lampY[0] + u.lampY[1]) / 2, closeTo(sim.py, 0.001));
  });

  test('a lamp lights the ground near it', () {
    final sim = newSim(9);
    final u = sim.upgradeRules;
    // Behind the player, outside the beam and the glow.
    final x = sim.px, y = sim.py + b.lampOrbitRadius;
    sim.step(dt, aimUp());
    expect(sim.isLit(x, y), isFalse);
    u.apply(sim, Upgrade.rechargeableLamp);
    var lit = false;
    for (var i = 0; i < 600 && !lit; i++) {
      sim.step(dt, aimUp());
      lit = sim.isLit(x, y);
    }
    expect(lit, isTrue);
    expect(sim.isLit(u.lampX[0], u.lampY[0]), isTrue);
  });

  test('the coil hurts everything inside its ring and nothing outside', () {
    final sim = newSim(10);
    final u = sim.upgradeRules..apply(sim, Upgrade.mosquitoCoil);
    final a = dummy(sim, 0, 50), c = dummy(sim, -50, 30);
    final far = dummy(sim, 0, u.coilRadius + b.shadeRadius + 30);
    run(sim, 2, aimUp());
    expect(a.hp, lessThan(1000));
    expect(c.hp, a.hp, reason: 'everything in the ring takes the same');
    expect(far.hp, 1000);

    // Stronger and wider with levels.
    final r1 = u.coilRadius, d1 = u.coilDamage;
    u.apply(sim, Upgrade.mosquitoCoil);
    expect(u.coilRadius, greaterThan(r1));
    expect(u.coilDamage, greaterThan(d1));
  });

  test('the coil kills a weak swarm quickly but barely dents a big enemy', () {
    final sim = newSim(11);
    sim.upgradeRules.apply(sim, Upgrade.mosquitoCoil);
    final swarm = [for (var i = 0; i < 6; i++) dummy(sim, 30.0 + i * 5, 40, hp: 1)];
    final big = dummy(sim, -40, 40, hp: 30);
    run(sim, 1.5, aimUp());
    expect(swarm.every((e) => !e.active), isTrue);
    expect(big.active, isTrue);
    expect(big.hp, greaterThan(25));
  });

  test('a slipper hunts an enemy in range, and leaves a far one alone', () {
    final sim = newSim(12);
    final u = sim.upgradeRules..apply(sim, Upgrade.mamasSlippers);
    // The far one is at the top wall, out of range and out of the beam.
    final far = dummy(sim, -200, -(b.slipperRange + 60));
    final near = dummy(sim, 0, 150);
    var flew = false;
    for (var i = 0; i < 120; i++) {
      sim.step(dt, SimInput()..aimAngle = math.pi / 2 - 2);
      flew = flew || u.slippers.any((s) => s.active);
    }
    expect(flew, isTrue);
    expect(near.hp, 1000 - b.slipperDamage);
    expect(far.hp, 1000);
    expect(u.slippers.where((s) => s.active).length, lessThanOrEqualTo(b.maxSlippers));
  });

  test('slippers wait when there is nothing to hunt, and level two throws a pair', () {
    final sim = newSim(13);
    final u = sim.upgradeRules
      ..apply(sim, Upgrade.mamasSlippers)
      ..apply(sim, Upgrade.mamasSlippers);
    for (final e in sim.enemies) {
      e.active = false;
    }
    sim.step(dt, aimUp());
    expect(u.slippers.any((s) => s.active), isFalse);
    final a = dummy(sim, 0, 150), c = dummy(sim, 60, 150);
    run(sim, 1.2, aimUp());
    expect(a.hp, 1000 - b.slipperDamage);
    expect(c.hp, 1000 - b.slipperDamage, reason: 'the pair picks different enemies');
  });

  test('reset clears everything for a new run', () {
    final sim = newSim(14);
    final u = sim.upgradeRules;
    for (final up in Upgrade.values) {
      u.apply(sim, up);
    }
    dummy(sim, 0, 150);
    run(sim, 1, aimUp());
    sim.startRun();
    for (final up in Upgrade.values) {
      expect(u.level(up), 0);
    }
    expect(u.lampCount, 0);
    expect(u.coilRadius, 0);
    expect(u.inverterCharges, 0);
    expect(u.lastPicked, isNull);
    expect(u.slippers.any((s) => s.active), isFalse);
    expect(sim.stats.beamLength, b.beamLength);
    expect(sim.stats.beamHalfAngle, b.beamHalfAngle);
    expect(sim.stats.boltDamage, b.boltDamage);
    expect(sim.stats.moveSpeed, b.playerSpeed);
    expect(sim.stats.batteryDrain, 1);
    expect(sim.isLit(sim.px, sim.py + b.lampOrbitRadius), isFalse);
    sim.safety = 0;
    sim.invincible = false;
    expect(sim.hurtPlayer(), isTrue, reason: 'no inverter any more');
  });

  test('titles and blurbs exist for every upgrade and level', () {
    for (final up in Upgrade.values) {
      expect(UpgradeRules.title(up), isNotEmpty);
      for (var l = 1; l <= b.upgradeMaxLevel; l++) {
        expect(UpgradeRules.blurb(up, l), isNotEmpty);
        expect(UpgradeRules.blurb(up, l).length, lessThanOrEqualTo(34), reason: 'must fit on the card');
      }
    }
  });

  test('the whole choice works through the core', () {
    final sim = newSim(15);
    sim.fillMeter();
    sim.step(dt, SimInput());
    run(sim, b.silenceTime + b.waveTime + 2 * dt);
    expect(sim.phase, Phase.bright);
    expect(sim.offer.length, 3);
    expect(sim.picked, isFalse);

    run(sim, b.brightTime + 3);
    expect(sim.phase, Phase.bright, reason: 'the bright time waits for the choice');

    final choice = sim.offer[1];
    sim.step(dt, SimInput()..pick = 1);
    expect(sim.events, contains(SimEvent.upgradePicked));
    expect(sim.picked, isTrue);
    expect(sim.upgradeRules.level(choice), 1);
    expect(sim.upgradeRules.lastPicked, choice);

    // A second pick does nothing.
    sim.step(dt, SimInput()..pick = 0);
    expect(sim.upgradeRules.levels.values.fold<int>(0, (a, c) => a + c), 1);

    run(sim, b.afterPickTime + b.fadeTime + 0.2);
    expect(sim.phase, Phase.dark);
    expect(sim.night, 2);
    expect(sim.upgradeRules.level(choice), 1, reason: 'upgrades last the whole run');
  });
}
