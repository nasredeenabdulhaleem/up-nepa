import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/game/fx/fx_math.dart';
import 'package:up_nepa/game/fx/light_mesh.dart';
import 'package:up_nepa/render3d/particles.dart';

void main() {
  group('easing', () {
    test('backOut starts at 0, overshoots and lands on 1', () {
      expect(backOut(0), closeTo(0, 1e-9));
      expect(backOut(1), closeTo(1, 1e-9));
      var peak = 0.0;
      for (var u = 0.0; u <= 1; u += 0.02) {
        if (backOut(u, 3.2) > peak) peak = backOut(u, 3.2);
      }
      expect(peak, greaterThan(1.1));
      // Outside 0 to 1 it holds still.
      expect(backOut(-1), closeTo(0, 1e-9));
      expect(backOut(2), closeTo(1, 1e-9));
    });

    test('smooth and clamp01 stay within 0 to 1', () {
      expect(smooth(-3), 0);
      expect(smooth(0.5), closeTo(0.5, 1e-9));
      expect(smooth(7), 1);
      expect(clamp01(-0.1), 0);
      expect(clamp01(1.1), 1);
    });

    test('hash01 is steady and within 0 to 1', () {
      for (var n = 0.0; n < 200; n += 1.3) {
        final h = hash01(n);
        expect(h, inInclusiveRange(0, 1));
        expect(hash01(n), h);
      }
    });

    test('approach does not depend on the frame rate', () {
      var slow = 0.0, fast = 0.0;
      for (var i = 0; i < 30; i++) {
        slow = approach(slow, 1, 5, 1 / 30);
      }
      for (var i = 0; i < 120; i++) {
        fast = approach(fast, 1, 5, 1 / 120);
      }
      expect(slow, closeTo(fast, 1e-9));
    });
  });

  group('the torch guttering out', () {
    test('is whole before the game is lost and dead after', () {
      expect(gutter(-1, calm: false), 1);
      expect(gutter(gutterTime, calm: false), 0);
      expect(gutter(gutterTime + 5, calm: true), 0);
    });

    test('only fades when calm', () {
      var last = 1.0;
      for (var t = 0.0; t < gutterTime; t += 0.01) {
        final g = gutter(t, calm: true);
        expect(g, lessThanOrEqualTo(last));
        last = g;
      }
    });

    test('never flashes faster than three times a second', () {
      // Take the steady fade out of it: what is left is the stutter, which
      // is either whole or cut. A flash is one cut. Note when each begins.
      final cuts = <double>[];
      var wasCut = false;
      for (var t = 0.0005; t < gutterTime; t += 0.001) {
        final isCut = gutter(t, calm: false) / (1 - t / gutterTime) < 0.9;
        if (isCut && !wasCut) cuts.add(t);
        wasCut = isCut;
      }
      expect(cuts, isNotEmpty);
      for (final start in cuts) {
        expect(cuts.where((c) => c >= start && c < start + 1).length, lessThanOrEqualTo(3));
      }
    });

    test('never gets brighter than a plain fade', () {
      for (var t = 0.0; t < gutterTime; t += 0.01) {
        expect(gutter(t, calm: false), lessThanOrEqualTo(1 - t / gutterTime + 1e-9));
      }
    });
  });

  group('the UP NEPA! title', () {
    test('letters pop in one after another', () {
      const t = TitleTiming.firstAt + TitleTiming.gap * 2.5;
      expect(TitleTiming.pop(t, 0), greaterThan(0));
      expect(TitleTiming.pop(t, 2), greaterThan(0));
      expect(TitleTiming.pop(t, 3), 0);
      expect(TitleTiming.pop(t, TitleTiming.letters - 1), 0);
    });

    test('every letter is full size once it has landed', () {
      const t = TitleTiming.firstAt + TitleTiming.gap * TitleTiming.letters + TitleTiming.popTime;
      for (var i = 0; i < TitleTiming.letters; i++) {
        expect(TitleTiming.pop(t, i), closeTo(1, 1e-9));
      }
    });

    test('is all there before the wave has crossed the yard', () {
      expect(TitleTiming.pop(b.waveTime, TitleTiming.letters - 1), closeTo(1, 1e-9));
    });

    test('has moved up out of the way when the upgrade cards arrive', () {
      expect(TitleTiming.rise(0.5), 0);
      expect(TitleTiming.rise(b.waveTime + b.upgradeCardDelay), closeTo(1, 1e-9));
    });

    test('leaves before the shortest bright time is over', () {
      expect(TitleTiming.leaveAt + TitleTiming.leaveLength, lessThan(b.waveTime + b.brightTime));
      for (var i = 0; i < TitleTiming.letters; i++) {
        expect(TitleTiming.leave(0, i), closeTo(1, 1e-9));
        expect(TitleTiming.leave(TitleTiming.leaveLength, i), closeTo(0, 1e-9));
      }
    });
  });

  group('LightMesh', () {
    test('tint packs strength and colour', () {
      expect(LightMesh.tint(0xFFD45A, 1), 0xFFFFD45A);
      expect(LightMesh.tint(0xFFD45A, 0), 0x00FFD45A);
      expect(LightMesh.tint(0xFFD45A, -2), 0x00FFD45A);
      expect(LightMesh.tint(0x123456, 9) & 0xFFFFFF, 0x123456);
    });

    test('counts triangles and never overflows', () {
      final m = LightMesh(20);
      m.disc(0, 0, 10, 0, 0, sides: 8);
      expect(m.triangles, 8);
      m.streak(0, 0, 10, 0, 4, 0, 0);
      expect(m.triangles, 9);
      m.star(0, 0, 10, 1, 0, 0);
      expect(m.triangles, 13);
      m.strip(0, 0, 2, 0, 10, 0, 2, 0);
      expect(m.triangles, 15);
      m.disc(0, 0, 10, 0, 0, sides: 12);
      expect(m.triangles, 20);
      m.begin();
      expect(m.triangles, 0);
      // A streak with no length is nothing.
      m.streak(5, 5, 5, 5, 4, 0, 0);
      expect(m.triangles, 0);
    });
  });

  test('confetti (spinning particles) lives and dies like any other bit', () {
    final p = Particles();
    p.add(0, 0, 50, 0, 0, 0, const Color(0xFFFFFFFF), life: 0.5, spin: 1);
    p.burst(0, 0, 10, 5, const Color(0xFFFFFFFF), life: 0.5, spin: 0.7);
    expect(p.alive, 6);
    for (var i = 0; i < 40; i++) {
      p.update(1 / 60);
    }
    expect(p.alive, 0);
  });
}
