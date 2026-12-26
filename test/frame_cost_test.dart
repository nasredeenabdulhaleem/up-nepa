import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/game/layers/enemy_layer.dart';
import 'package:up_nepa/game/layers/view_layer.dart';
import 'package:up_nepa/game/layers/world_layer.dart';
import 'package:up_nepa/game/sim_view.dart';
import 'package:up_nepa/game/up_nepa_game.dart';
import 'package:up_nepa/render3d/scene3.dart';
import 'package:up_nepa/rules/sim.dart';
import 'package:up_nepa/rules/upgrade_rules.dart';

/// How much one frame costs in the worst fight the rules allow: the boss, the
/// pool full of every kind of enemy, every upgrade at its top level and the
/// generator running. The frame is built through the real layers.
///
/// Triangle counts are asserted (they do not depend on the machine). Times
/// are only printed: run this file alone to read them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const kinds = [
    EnemyKind.shade,
    EnemyKind.bigShade,
    EnemyKind.wireSnake,
    EnemyKind.creeper,
    EnemyKind.smallShade,
    EnemyKind.mosquito,
  ];

  /// Fill the pool up again with a fixed mix of kinds, spread over the yard.
  void fill(GameSim sim) {
    var n = 0;
    for (var i = 0; i < b.maxEnemies; i++) {
      if (sim.enemies[i].active) continue;
      final x = 40 + (i * 97 % 460).toDouble(), y = 140 + (i * 181 % 760).toDouble();
      sim.enemyRules.spawnKind(sim, kinds[(i + n++) % kinds.length], x: x, y: y, ignoreCap: true);
    }
  }

  UpNepaGame worstFight() {
    final game = UpNepaGame();
    final v = game.view..game = game;
    final sim = game.sim..invincible = true;
    void step(int frames) {
      for (var i = 0; i < frames; i++) {
        sim.step(b.fixedStep, SimInput());
        for (final e in sim.events) {
          v.event(e);
        }
        v.update(b.fixedStep);
      }
    }

    sim.debugSkipToNight(b.debugBossNight);
    for (final u in Upgrade.values) {
      for (var k = 0; k < b.upgradeMaxLevel; k++) {
        sim.upgradeRules.apply(sim, u);
      }
    }
    sim.fillMeter();
    step(4);
    expect(sim.bossRules.boss, isNotNull);
    // Let the boss land and start attacking, then pack the yard.
    step((b.bossEnterTime / b.fixedStep).ceil() + 90);
    sim.itemRules.startGenerator(sim);
    fill(sim);
    step(20);
    fill(sim);
    step(2);
    expect(sim.phase, Phase.dark);
    expect(sim.activeEnemies, greaterThanOrEqualTo(b.maxEnemies - 2));
    return game;
  }

  /// Lights and models for one frame, as [SimView.render] does it. Returns
  /// the triangles each layer added (the last entry is the loose particles).
  Map<String, int> buildFrame(SimView v, {Canvas? canvas}) {
    final counts = <String, int>{};
    v.cam.update();
    v.lightList.clear();
    v.lightList.dark = v.dark;
    for (final l in v.layers) {
      l.lights(v.lightList, v);
    }
    final s = v.scene;
    s.begin();
    for (final ViewLayer l in v.layers) {
      final before = s.triangles;
      s.resetMaterial();
      l.build(s, v);
      counts[l.runtimeType.toString()] = s.triangles - before;
    }
    final before = s.triangles;
    v.fx.build(s);
    counts['particles'] = s.triangles - before;
    counts['all'] = s.triangles;
    if (canvas != null) s.flush(canvas);
    return counts;
  }

  /// The median time each layer's models take, for the printed report.
  String layerMicros(SimView v, int frames) {
    final times = <String, List<int>>{};
    final watch = Stopwatch();
    for (var i = 0; i < frames; i++) {
      v.time += 1 / 60;
      v.cam.update();
      v.lightList.clear();
      v.lightList.dark = v.dark;
      for (final l in v.layers) {
        l.lights(v.lightList, v);
      }
      final s = v.scene;
      s.begin();
      for (final ViewLayer l in v.layers) {
        s.resetMaterial();
        watch
          ..reset()
          ..start();
        l.build(s, v);
        watch.stop();
        times.putIfAbsent(l.runtimeType.toString(), () => []).add(watch.elapsedMicroseconds);
      }
      watch
        ..reset()
        ..start();
      v.fx.build(s);
      watch.stop();
      times.putIfAbsent('particles', () => []).add(watch.elapsedMicroseconds);
    }
    return [
      for (final e in times.entries)
        if ((e.value..sort())[frames ~/ 2] > 0) '${e.key} ${e.value[frames ~/ 2]}',
    ].join(', ');
  }

  /// The median time of building one frame's scene (lights, models, sorting),
  /// taken as the best of a few batches so that a busy machine or a cold
  /// start does not spoil the number.
  double medianMicros(SimView v, int frames) {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final watch = Stopwatch();
    var best = double.infinity;
    for (var batch = 0; batch < 6; batch++) {
      final times = <int>[];
      for (var i = 0; i < frames; i++) {
        v.time += 1 / 60;
        watch
          ..reset()
          ..start();
        buildFrame(v, canvas: canvas);
        watch.stop();
        times.add(watch.elapsedMicroseconds);
      }
      times.sort();
      final median = times[times.length ~/ 2].toDouble();
      if (median < best) best = median;
    }
    recorder.endRecording().dispose();
    return best;
  }

  test('the worst fight stays inside the triangle budgets', () {
    final game = worstFight();
    final v = game.view;
    final counts = buildFrame(v);
    // ignore: avoid_print
    print('worst fight, triangles: $counts');
    expect(counts['$WorldLayer'], lessThanOrEqualTo(3300));
    expect(counts['$EnemyLayer'], lessThanOrEqualTo(4300));
    expect(counts['BossLayer'], lessThanOrEqualTo(700));
    expect(counts['PlayerLayer'], lessThanOrEqualTo(250));
    expect(counts['ItemLayer']! + counts['UpgradeLayer']!, lessThanOrEqualTo(800));
    expect(counts['FxLayer'], lessThanOrEqualTo(1500));
    expect(counts['all'], lessThan(9000));
    expect(counts['all'], lessThan(Scene3.maxTriangles));

    // Warm up, then time the building of the scene (lights, models, sorting).
    // ignore: avoid_print
    print('worst fight, scene building: ${medianMicros(v, 120).round()} µs median');
    // ignore: avoid_print
    print('worst fight, µs by layer: ${layerMicros(v, 240)}');
  });

  test('the wave of light over a full yard stays inside the budget too', () {
    final game = worstFight();
    final v = game.view;
    final sim = game.sim;
    // Defeat the boss: the huge UP NEPA!, with every mains lamp coming on.
    sim.bossRules.defeatNow(sim);
    var peak = 0;
    var guard = 0;
    while (sim.phase != Phase.bright && guard++ < 600) {
      sim.step(b.fixedStep, SimInput());
      for (final e in sim.events) {
        v.event(e);
      }
      v.update(b.fixedStep);
      if (sim.phase == Phase.wave) {
        final all = buildFrame(v)['all']!;
        if (all > peak) peak = all;
      }
    }
    expect(sim.phase, Phase.bright);
    // ignore: avoid_print
    print('huge wave, most triangles in a frame: $peak');
    expect(peak, lessThan(11000));
    // ignore: avoid_print
    print('bright time, scene building: ${medianMicros(v, 120).round()} µs median');
  });
}
