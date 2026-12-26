import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/boss/boss_model.dart';
import 'package:up_nepa/game/boss/boss_motion.dart';
import 'package:up_nepa/render3d/camera3.dart';
import 'package:up_nepa/render3d/lights.dart';
import 'package:up_nepa/render3d/scene3.dart';

void main() {
  group('boss motion', () {
    test('the entrance starts out of sight, only ever falls, and ends on the ground', () {
      expect(dropHeight(0), dropFrom);
      expect(dropHeight(enterFallStart), dropFrom);
      var last = dropFrom;
      for (var p = enterFallStart; p <= 1.0001; p += 0.01) {
        final h = dropHeight(p);
        expect(h, lessThanOrEqualTo(last));
        expect(h, greaterThanOrEqualTo(0));
        last = h;
      }
      expect(dropHeight(enterLand), 0);
      expect(dropHeight(1), 0);
    });

    test('the slam jump stays down for the crouch, peaks once, and lands as the wind-up ends', () {
      expect(slamHeight(0), 0);
      expect(slamHeight(slamCrouch), 0);
      expect(slamHeight(1), 0);
      var peak = 0.0, turns = 0, rising = true, last = 0.0;
      for (var w = slamCrouch; w <= 1; w += 0.005) {
        final h = slamHeight(w);
        expect(h, greaterThanOrEqualTo(0));
        if (rising && h < last - 1e-9) {
          rising = false;
          turns++;
        } else if (!rising && h > last + 1e-9) {
          rising = true;
          turns++;
        }
        if (h > peak) peak = h;
        last = h;
      }
      expect(peak, closeTo(slamJump, 1));
      expect(turns, 1);
      // Nearly down just before the end: no jump cut to the ground.
      expect(slamHeight(0.995), lessThan(slamJump * 0.05));
    });

    test('a kicked spring wobbles and comes to rest, at any frame rate', () {
      for (final dt in [1 / 120, 1 / 60, 1 / 20, 0.25]) {
        final s = Spring(260, 13)..kick(-11);
        var lowest = 0.0;
        for (var t = 0.0; t < 3; t += dt) {
          s.update(dt);
          if (s.x < lowest) lowest = s.x;
          expect(s.x.abs(), lessThan(1));
        }
        expect(lowest, lessThan(-0.2));
        expect(s.x.abs(), lessThan(0.01));
      }
    });

    test('approach gets the same distance in one long frame as in many short ones', () {
      final once = approach(0, 1, 10, 0.1);
      var many = 0.0;
      for (var i = 0; i < 10; i++) {
        many = approach(many, 1, 10, 0.01);
      }
      expect(many, closeTo(once, 1e-9));
    });

    test('the damage trail lags behind the health, never below it, and catches up', () {
      final t = BarTrail()..update(1, 0.016);
      expect(t.shown, 1);
      t.update(0.6, 0.016);
      expect(t.shown, greaterThan(0.9));
      for (var i = 0; i < 600; i++) {
        t.update(0.6, 0.016);
        expect(t.shown, greaterThanOrEqualTo(0.6));
      }
      expect(t.shown, 0.6);
      // Health going up (a new fight) is followed at once.
      t.update(1, 0.016);
      expect(t.shown, 1);
    });

    test('damage shows in four stages', () {
      expect(damageStage(1), 0);
      expect(damageStage(0.81), 0);
      expect(damageStage(0.79), 1);
      expect(damageStage(0.5), 2);
      expect(damageStage(0.1), 4);
      expect(damageStage(0), 4);
    });
  });

  group('boss model', () {
    test('stays inside its budget of 700 triangles in its busiest poses', () {
      final scene = Scene3(Camera3(), Lights());
      final model = BossModel();
      int count(void Function(BossPose p) set) {
        final p = BossPose()
          ..x = 270
          ..y = 300;
        set(p);
        scene.begin();
        model.build(scene, p);
        return scene.triangles;
      }

      final idle = count((p) => p.arcs = 1);
      final sparks = count((p) {
        p
          ..arcs = 5
          ..gather = 1
          ..charge = 1
          ..damage = 4
          ..heat = 1
          ..anger = 1;
      });
      final summon = count((p) {
        p
          ..armUp = 1
          ..crackle = 1
          ..damage = 4
          ..anger = 1;
      });
      final dying = count((p) {
        p
          ..dying = 1
          ..arcs = 4
          ..crackle = 1
          ..charge = 1
          ..armOut = 1
          ..damage = 4
          ..yaw = 0.5;
      });
      expect(idle, greaterThan(150));
      for (final n in [idle, sparks, summon, dying]) {
        expect(n, lessThanOrEqualTo(700));
      }
    });
  });
}
