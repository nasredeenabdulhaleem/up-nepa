import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/game/world/cat.dart';
import 'package:up_nepa/game/world/layout.dart' as layout;
import 'package:up_nepa/game/world/mains.dart';
import 'package:up_nepa/rules/sim.dart';

void main() {
  group('mains light', () {
    test('every bulb is off at night and in the hush before the wave', () {
      for (var i = 0; i < layout.bulbCount; i++) {
        expect(Mains.bulbLevel(Phase.dark, 12, 0, 0.5, i, false), 0);
        expect(Mains.bulbLevel(Phase.ready, 1, 0, 0.5, i, false), 0);
        expect(Mains.bulbLevel(Phase.silence, 0.2, 0, 0.5, i, false), 0);
      }
    });

    test('every bulb is on by the end of the wave, and stays on in the light', () {
      for (var i = 0; i < layout.bulbCount; i++) {
        for (final order in [0.0, 0.3, 1.0]) {
          expect(Mains.bulbLevel(Phase.wave, b.waveTime - 0.02, 0, order, i, false), 1);
          expect(Mains.bulbLevel(Phase.wave, b.waveTime - 0.02, 0, order, i, true), 1);
        }
        expect(Mains.bulbLevel(Phase.bright, 1, 1, 0.5, i, false), 1);
      }
      expect(Mains.lastStart + Mains.stutter, lessThan(b.waveTime));
    });

    test('bulbs come on one after another', () {
      // Early in the wave the first bulb has started and the last has not.
      expect(Mains.bulbLevel(Phase.wave, 0.05, 0, 0, 0, false), greaterThan(0));
      expect(Mains.bulbLevel(Phase.wave, 0.05, 0, 1, 0, false), 0);
    });

    test('a bulb stutters as it catches, unless the player asked for calm', () {
      var drops = 0, calmDrops = 0;
      var last = 0.0, calmLast = 0.0;
      for (var t = 0.0; t < b.waveTime; t += 1 / 240) {
        final l = Mains.bulbLevel(Phase.wave, t, 0, 0.2, 5, false);
        final c = Mains.bulbLevel(Phase.wave, t, 0, 0.2, 5, true);
        if (l < last) drops++;
        if (c < calmLast) calmDrops++;
        last = l;
        calmLast = c;
      }
      // One dip and no more: a lamp never flashes faster than three a second.
      expect(drops, 1);
      expect(calmDrops, 0);
    });

    test('a catching bulb dips once, never to black, and is steady inside the stutter time', () {
      for (var i = 0; i < layout.bulbCount; i++) {
        var low = 1.0;
        var seenHigh = false;
        for (var u = 0.0; u < Mains.stutter; u += 1 / 480) {
          final l = Mains.bulbLevel(Phase.wave, 0.04 + u, 0, 0, i, false);
          if (l >= Mains.firstCatch - 1e-9) seenHigh = true;
          if (seenHigh && l < low) low = l;
        }
        expect(low, closeTo(Mains.dipLevel, 1e-9));
        expect(Mains.bulbLevel(Phase.wave, 0.04 + Mains.stutter, 0, 0, i, false), 1);
      }
    });

    test('bulbs die in groups as the light fades, never all at once', () {
      int lit(double power) {
        var n = 0;
        for (var i = 0; i < layout.bulbCount; i++) {
          if (Mains.bulbLevel(Phase.fading, 0.1, power, 0.5, i, false) > 0.5) n++;
        }
        return n;
      }

      var before = lit(1);
      expect(before, layout.bulbCount);
      for (var step = 1; step <= b.fadeSteps; step++) {
        final now = lit(1 - step / b.fadeSteps);
        expect(now, lessThan(before));
        before = now;
      }
      expect(before, 0);
    });

    test('update fills every level and the share that is lit', () {
      final m = Mains(layout.bulbCount);
      m.update(Phase.bright, 1, 1, false);
      expect(m.live, closeTo(1, 1e-6));
      expect(m.cameOn(0), isTrue);
      m.update(Phase.bright, 1.1, 1, false);
      expect(m.cameOn(0), isFalse);
      m.update(Phase.dark, 0, 0, false);
      expect(m.live, 0);
    });
  });

  group('the layout', () {
    test('nothing that throws light is listed twice or out of range', () {
      expect(layout.lamps.length, layout.bulbFestoon);
      expect(layout.bulbCount, layout.bulbHouse + layout.houses.length);
    });

    test('the transformer hangs on its pole, across the street', () {
      expect(layout.poleY, lessThan(layout.roadFar));
      expect(layout.transformerZ + layout.transformerHigh, lessThan(layout.poleHigh));
    });
  });

  group('the cat', () {
    test('looks straight out at somebody right in front of it', () {
      expect(Cat.turnTowards(Cat.x, 500), closeTo(0, 1e-9));
    });

    test('cannot turn its head right round', () {
      for (var x = -200.0; x <= 800; x += 50) {
        for (var y = -100.0; y <= 960; y += 53) {
          expect(Cat.turnTowards(x, y).abs(), lessThanOrEqualTo(Cat.maxTurn));
        }
      }
      // Somebody far to one side turns the head that way.
      expect(Cat.turnTowards(Cat.x + 300, 100) * Cat.turnTowards(Cat.x - 300, 100), lessThan(0));
      expect(math.pi, greaterThan(Cat.maxTurn));
    });
  });
}
