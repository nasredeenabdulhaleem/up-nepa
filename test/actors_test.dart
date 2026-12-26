import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/actors/actor_math.dart';
import 'package:up_nepa/game/actors/enemy_models.dart';
import 'package:up_nepa/game/actors/enemy_vis.dart';
import 'package:up_nepa/game/actors/player_model.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/render3d/camera3.dart';
import 'package:up_nepa/render3d/lights.dart';
import 'package:up_nepa/render3d/scene3.dart';
import 'package:up_nepa/rules/enemy_rules.dart';
import 'package:up_nepa/rules/sim.dart';

const double _dt = 1 / 60;

GameSim _night() {
  final sim = GameSim(seed: 3)..startRun();
  // Nothing comes over the fence by itself during these tests.
  sim.enemyRules.spawnRate = 0;
  sim.invincible = true;
  // Past the first moment of the night, when the tracker expects a clear-out.
  for (var i = 0; i < 30; i++) {
    sim.step(b.fixedStep, SimInput());
  }
  return sim;
}

void main() {
  group('actor sums', () {
    test('turnToward goes the short way and stops on the target', () {
      expect(turnToward(3.0, -3.0, 0.1), closeTo(3.1, 1e-9));
      expect(turnToward(0.2, 0.25, 0.1), 0.25);
      expect(turnToward(0, 1, 0.1), closeTo(0.1, 1e-9));
    });

    test('faceCamera keeps a face where the camera can see it', () {
      for (var a = -7.0; a < 7; a += 0.37) {
        final f = faceCamera(a);
        expect((f - math.pi / 2).abs(), lessThanOrEqualTo(1.1 + 1e-9));
      }
      // Facing the camera already: unchanged.
      expect(faceCamera(math.pi / 2 + 0.3), closeTo(math.pi / 2 + 0.3, 1e-9));
    });

    test('wallLift carries an actor over the side walls and nowhere else', () {
      expect(wallLift(270, 500), 0);
      expect(wallLift(40, 500), 0);
      expect(wallLift(-6, 500), greaterThan(wallTop));
      expect(wallLift(b.worldWidth + 6, 500), greaterThan(wallTop));
      expect(wallLift(-b.spawnOutside, 500), greaterThan(30));
      expect(wallLift(270, b.worldHeight + 6), inInclusiveRange(10, 30));
      // No sudden steps on the way in.
      var last = wallLift(-60, 500);
      for (var x = -60.0; x < 60; x += 0.5) {
        final z = wallLift(x, 500);
        expect((z - last).abs(), lessThan(4));
        last = z;
      }
    });

    test('popIn grows from nothing to full size', () {
      expect(popIn(0), closeTo(0, 1e-9));
      expect(popIn(0.2), 1);
      expect(popIn(5), 1);
      expect(popIn(0.15), greaterThan(1));
    });
  });

  group('enemy tracker', () {
    test('notices arrivals, and tells a kill from the wave from running away', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final gone = <Gone>[];
      void onGone(EnemyVis v, Gone how) => gone.add(how);

      final a = sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 100, y: 300, ignoreCap: true)!;
      final c = sim.enemyRules.spawnKind(sim, EnemyKind.creeper, x: 400, y: 300, ignoreCap: true)!;
      tracker.update(sim, _dt, onGone);
      expect(tracker.vis.where((v) => v.active).length, 2);
      expect(gone, isEmpty);

      sim.kill(a, byWave: false);
      tracker.update(sim, _dt, onGone);
      expect(gone, [Gone.killed]);

      sim.scareOff(c, sim.px, sim.py);
      for (var i = 0; i < 400 && c.active; i++) {
        sim.step(b.fixedStep, SimInput());
        tracker.update(sim, b.fixedStep, onGone);
      }
      expect(c.active, isFalse);
      expect(gone, [Gone.killed, Gone.fled]);

      sim.enemyRules.spawnKind(sim, EnemyKind.bigShade, x: 270, y: 480, ignoreCap: true);
      tracker.update(sim, _dt, onGone);
      sim.fillMeter();
      for (var i = 0; i < 400 && sim.phase != Phase.bright; i++) {
        sim.step(b.fixedStep, SimInput());
        tracker.update(sim, b.fixedStep, onGone);
      }
      expect(gone, [Gone.killed, Gone.fled, Gone.byLight]);
      expect(tracker.vis.any((v) => v.active), isFalse);
    });

    test('a new night or a new run never counts leftovers as killed, however late the frame', () {
      final sim = _night();
      final tracker = EnemyTracker();
      for (var i = 0; i < 6; i++) {
        sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 100 + i * 50, y: 400, ignoreCap: true);
      }
      tracker.update(sim, _dt, (v, how) {});
      expect(tracker.vis.where((v) => v.active).length, 6);
      // A skipped night, seen only after a long frame (well past the first
      // tenth of a second of the new night).
      sim.debugSkipToNight(3);
      sim.enemyRules.spawnRate = 0;
      for (var i = 0; i < 30; i++) {
        sim.step(b.fixedStep, SimInput());
      }
      final seen = <Gone>[];
      tracker.update(sim, 0.1, (v, how) => seen.add(how));
      expect(seen, isEmpty);
      expect(tracker.vis.where((v) => v.active), isEmpty);

      // The same for a run that is lost and started again.
      for (var i = 0; i < 6; i++) {
        sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 100 + i * 50, y: 400, ignoreCap: true);
      }
      tracker.update(sim, _dt, (v, how) => seen.add(how));
      tracker.clear();
      tracker.update(sim, _dt, (v, how) => seen.add(how));
      expect(seen, isEmpty);
      expect(tracker.vis.where((v) => v.active).length, 6);
    });

    test('a new run clears the compound without any fuss', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final gone = <Gone>[];
      sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 100, y: 300, ignoreCap: true);
      tracker.update(sim, _dt, (v, how) => gone.add(how));
      sim.startRun();
      tracker.update(sim, _dt, (v, how) => gone.add(how));
      expect(gone, [Gone.cleared]);
    });

    test('a place in the pool that is reused at once is a death and an arrival', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final gone = <Gone>[];
      final a = sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 100, y: 300, ignoreCap: true)!;
      tracker.update(sim, _dt, (v, how) => gone.add(how));
      sim.kill(a, byWave: false);
      final c = sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 400, y: 700, ignoreCap: true)!;
      expect(identical(a, c), isTrue);
      tracker.update(sim, _dt, (v, how) => gone.add(how));
      expect(gone, [Gone.killed]);
      final v = tracker.vis.firstWhere((v) => v.active);
      expect(v.x, 400);
      expect(v.age, lessThan(0.1));
    });

    test('over the far wall it drops in, over a side wall it climbs, and neither hides it for long', () {
      final sim = _night();
      final tracker = EnemyTracker();
      void onGone(EnemyVis v, Gone how) {}
      sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 200, y: b.hudHeight - b.spawnOutside, ignoreCap: true);
      sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: -b.spawnOutside, y: 500, ignoreCap: true);
      sim.enemyRules.spawnKind(sim, EnemyKind.shade, x: 270, y: 300, ignoreCap: true);
      tracker.update(sim, _dt, onGone);
      final top = tracker.vis[0], side = tracker.vis[1], middle = tracker.vis[2];
      expect(top.drop, greaterThan(0.5));
      expect(top.lift, greaterThan(20));
      expect(side.climbing, isTrue);
      expect(side.lift, greaterThan(30));
      expect(side.offY, 0);
      expect(middle.lift, 0);
      expect(middle.offY, 0);
      for (var t = 0.0; t < 0.35; t += _dt) {
        tracker.update(sim, _dt, onGone);
      }
      // The drop is over: it is drawn exactly where the rules have it.
      expect(top.drop, 0);
      expect(top.offY, 0);
      expect(top.lift, 0);
    });

    test('never follows the boss', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final e = sim.spawn(EnemyKind.boss, 270, 300, ignoreCap: true)!;
      e.radius = b.bossRadius;
      tracker.update(sim, _dt, (v, how) {});
      expect(tracker.vis.any((v) => v.active), isFalse);
    });

    test('a hit squashes it and the spring settles again', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final e = sim.enemyRules.spawnKind(sim, EnemyKind.bigShade, x: 270, y: 300, ignoreCap: true)!;
      for (var i = 0; i < 120; i++) {
        tracker.update(sim, _dt, (v, how) {});
      }
      final v = tracker.vis[0];
      expect(v.squash.abs(), lessThan(0.02));
      sim.damage(e, 0.01);
      tracker.update(sim, _dt, (v, how) {});
      tracker.update(sim, _dt, (v, how) {});
      expect(v.squash, lessThan(-0.05));
      e.flash = 0;
      // A very slow frame must not blow the spring up.
      tracker.update(sim, 0.5, (v, how) {});
      expect(v.squash.abs(), lessThanOrEqualTo(0.8));
      for (var i = 0; i < 120; i++) {
        tracker.update(sim, _dt, (v, how) {});
      }
      expect(v.squash.abs(), lessThan(0.02));
    });

    test('a snake drags its joints behind it at a fixed spacing', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final e = sim.enemyRules.spawnKind(sim, EnemyKind.wireSnake, x: 100, y: 300, ignoreCap: true)!;
      for (var i = 0; i < 200; i++) {
        e.x += 1;
        e.y += math.sin(i * 0.1);
        tracker.update(sim, _dt, (v, how) {});
      }
      final t = tracker.vis[0].trail;
      expect(t[0], closeTo(e.x, 1e-3));
      for (var j = 1; j < EnemyTracker.joints; j++) {
        final dx = t[j * 2] - t[j * 2 - 2], dy = t[j * 2 + 1] - t[j * 2 - 1];
        expect(math.sqrt(dx * dx + dy * dy), closeTo(EnemyTracker.jointGap, 1e-3));
        // Behind the head, since it has been moving to the right.
        expect(t[j * 2], lessThan(t[j * 2 - 2]));
      }
    });
  });

  group('triangle budgets', () {
    late Scene3 scene;
    final models = EnemyModels();

    setUp(() {
      scene = Scene3(Camera3(), Lights());
      scene.begin();
    });

    EnemyVis make(GameSim sim, EnemyTracker tracker, EnemyKind kind, double x, double y) {
      final e = sim.enemyRules.spawnKind(sim, kind, x: x, y: y, ignoreCap: true)!;
      tracker.update(sim, _dt, (v, how) {});
      return tracker.vis[sim.enemies.indexOf(e)];
    }

    test('a mosquito is at most 24 triangles', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final v = make(sim, tracker, EnemyKind.mosquito, 200, 400);
      for (var i = 0; i < 30; i++) {
        tracker.update(sim, _dt, (v, how) {});
      }
      for (var f = 0; f < 40; f++) {
        scene.begin();
        models.time = f * 0.013;
        models.draw(scene, v);
        expect(scene.triangles, inInclusiveRange(8, 24));
      }
    });

    test('every kind stays near 90 triangles in its busiest state, so any mix fits', () {
      const most = {
        EnemyKind.shade: 80,
        EnemyKind.smallShade: 70,
        EnemyKind.mosquito: 24,
        EnemyKind.creeper: 86,
        EnemyKind.bigShade: 104,
        EnemyKind.wireSnake: 104,
      };
      for (final kind in most.keys) {
        final sim = _night();
        final tracker = EnemyTracker();
        var worst = 0;
        for (final at in const [
          [100.0, 300.0],
          [270.0, 500.0],
          [450.0, 800.0],
          [270.0, 150.0],
        ]) {
          final v = make(sim, tracker, kind, at[0], at[1]);
          for (var i = 0; i < 30; i++) {
            tracker.update(sim, _dt, (v, how) {});
          }
          // Dazed, caught in the beam, and in each of its states.
          v
            ..stagger = 0.5
            ..suffer = 1;
          for (var state = 0; state < 4; state++) {
            v.state = state;
            for (var f = 0; f < 10; f++) {
              scene.begin();
              models.time = f * 0.37;
              models.draw(scene, v);
              worst = math.max(worst, scene.triangles);
            }
          }
        }
        expect(worst, lessThanOrEqualTo(most[kind]!), reason: '$kind');
        expect(worst, greaterThan(7), reason: '$kind');
      }
      // The most the rules can ever put in the yard: a pool full of Shades
      // with the few big ones the spawn limits allow.
      expect(42 * most[EnemyKind.shade]! + 3 * most[EnemyKind.bigShade]! + 3 * most[EnemyKind.wireSnake]!,
          lessThanOrEqualTo(4300));
    });

    test('an enemy in the torch beam is drawn clearly brighter than one in the dark', () {
      final sim = _night();
      final tracker = EnemyTracker();
      final lights = Lights()..dark = b.darkness;
      final lit = Scene3(Camera3(), lights);
      final v = make(sim, tracker, EnemyKind.shade, 270, 300);
      for (var i = 0; i < 30; i++) {
        tracker.update(sim, _dt, (v, how) {});
      }
      double brightness() {
        var sum = 0;
        final colours = lit.debugColors;
        for (final c in colours) {
          sum += ((c >> 16) & 255) + ((c >> 8) & 255) + (c & 255);
        }
        return sum / colours.length;
      }

      models
        ..torchX = 270
        ..torchY = 600;
      v.suffer = 0;
      lit.begin();
      models.draw(lit, v);
      final unlit = brightness();
      v.suffer = 1;
      lit.begin();
      models.draw(lit, v);
      expect(brightness(), greaterThan(unlit + 90));
    });

    test('a full compound of ordinary enemies stays inside 4,300', () {
      final sim = _night();
      final tracker = EnemyTracker();
      // The busiest mix the spawn limits allow, each in its busiest state.
      final kinds = <EnemyKind>[
        for (var i = 0; i < 3; i++) EnemyKind.bigShade,
        for (var i = 0; i < 3; i++) EnemyKind.wireSnake,
        for (var i = 0; i < 4; i++) EnemyKind.creeper,
        for (var i = 0; i < 9; i++) EnemyKind.mosquito,
        for (var i = 0; i < 8; i++) EnemyKind.smallShade,
        for (var i = 0; i < b.maxEnemies - 27; i++) EnemyKind.shade,
      ];
      expect(kinds.length, b.maxEnemies);
      for (var i = 0; i < kinds.length; i++) {
        make(sim, tracker, kinds[i], 40 + (i % 8) * 60, 200 + (i ~/ 8) * 110);
      }
      for (var i = 0; i < 30; i++) {
        tracker.update(sim, _dt, (v, how) {});
      }
      for (final v in tracker.vis) {
        // Dazed (stars), and the snakes sparking.
        v.stagger = 0.5;
        if (v.kind == EnemyKind.wireSnake) v.state = EnemyRules.snakeWarn;
        if (v.kind == EnemyKind.creeper) v.state = EnemyRules.creeperRush;
      }
      models.time = 1.7;
      for (final v in tracker.vis) {
        if (v.active) models.draw(scene, v);
      }
      expect(scene.triangles, lessThanOrEqualTo(4300));
      expect(scene.triangles, greaterThan(1500));
    });

    test('the player stays inside 250 in every pose', () {
      final sim = _night();
      final player = PlayerModel();
      var most = 0;
      void check() {
        scene.begin();
        player.draw(scene, sim, 1.3, calm: false);
        most = math.max(most, scene.triangles);
        expect(scene.triangles, greaterThan(100));
      }

      for (var a = 0.0; a < 6.3; a += 0.7) {
        sim.aim = a;
        player.yaw = a;
        check();
      }
      // Running.
      final input = SimInput()..moveX = 1;
      for (var i = 0; i < 60; i++) {
        sim.step(b.fixedStep, input);
        player.update(b.fixedStep, sim);
        if (i % 7 == 0) check();
      }
      expect(player.run, greaterThan(0.5));
      // Sitting down, torch dropped, stars round the head.
      player.downTime = 3;
      check();
      expect(most, lessThanOrEqualTo(250));
    });
  });

  group('player animation', () {
    test('legs only move when the player does, and a new run is not a step', () {
      final sim = _night();
      final player = PlayerModel();
      for (var i = 0; i < 30; i++) {
        sim.step(b.fixedStep, SimInput());
        player.update(b.fixedStep, sim);
      }
      expect(player.cycle, 0);
      expect(player.run, closeTo(0, 1e-6));
      final input = SimInput()..moveY = -1;
      for (var i = 0; i < 120; i++) {
        sim.step(b.fixedStep, input);
        player.update(b.fixedStep, sim);
      }
      expect(player.cycle, greaterThan(3));
      expect(player.run, greaterThan(0.9));
      final before = player.cycle;
      sim.startRun();
      player.update(b.fixedStep, sim);
      expect(player.cycle, before);
    });

    test('jumps for joy only while the light is on, and sits down only when the game is lost', () {
      final sim = _night();
      final player = PlayerModel();
      player.update(_dt, sim);
      expect(player.air, 0);
      expect(player.sit, 0);
      sim.fillMeter();
      var jumped = 0.0;
      for (var i = 0; i < 600 && sim.phase != Phase.bright; i++) {
        sim.step(b.fixedStep, SimInput());
        player.update(b.fixedStep, sim);
      }
      for (var i = 0; i < 120; i++) {
        sim.step(b.fixedStep, SimInput());
        player.update(b.fixedStep, sim);
        jumped = math.max(jumped, player.air);
      }
      expect(sim.phase, Phase.bright);
      expect(jumped, greaterThan(8));
      expect(player.sit, 0);
    });

    test('the kick and the recoil fade away by themselves', () {
      final sim = _night();
      final player = PlayerModel()
        ..shot()
        ..hit();
      expect(player.kick, 1);
      expect(player.recoil, 1);
      for (var i = 0; i < 60; i++) {
        player.update(_dt, sim);
      }
      expect(player.kick, 0);
      expect(player.recoil, 0);
    });
  });
}
