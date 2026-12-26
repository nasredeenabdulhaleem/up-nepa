import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:up_nepa/game/balance.dart' as b;
import 'package:up_nepa/game/sim_view.dart';
import 'package:up_nepa/game/up_nepa_game.dart';
import 'package:up_nepa/render3d/camera3.dart';
import 'package:up_nepa/render3d/lights.dart';
import 'package:up_nepa/render3d/scene3.dart';
import 'package:up_nepa/rules/sim.dart';

const Color _red = Color(0xFFD9483B);
const Color _blue = Color(0xFF2F74B8);
const Color _clear = Color(0x00FFD45A);

/// A handful of shapes that use every kind of light and material a recorded
/// mesh must keep: per-corner light, light from one spot, fixed light, glow,
/// see-through, two sides, a bias, a turned box, spots and strips.
void _shapes(Scene3 s) {
  s.lightPerVertex();
  s.glow = 0.05;
  s.block(100, 200, 0, 60, 30, 64, _red, top: _blue);
  s.lightFrom(300, 420);
  s.glow = 0.1;
  s.cyl(300, 400, 0, 12, 8, 40, _blue, sides: 7);
  s.ball(320, 430, 20, 10, 12, 9, _red, sides: 6, rings: 3);
  s.push();
  s.translate(200, 600, 10);
  s.rotateZ(0.7);
  s.rotateY(0.2);
  s.box(0, 0, 0, 30, 12, 8, _red, ends: false);
  s.pop();
  s.lightFixed(0.4);
  s.twoSided = true;
  s.alpha = 0.6;
  s.tri(400, 300, 10, 430, 300, 10, 415, 320, 50, _blue);
  s.twoSided = false;
  s.alpha = 1;
  s.bias = -4;
  s.quad(50, 500, 0, 90, 500, 0, 90, 500, 30, 50, 500, 30, _red);
  s.bias = 0;
  s.ribbon(60, 700, 0, 80, 720, 40, 3, _blue, end: _red);
  s.lightPerVertex();
  s.ribbon(260, 800, 5, 420, 820, 5, 2, _red);
  s.disc(150, 760, 20, 9, _blue, sides: 6);
  s.glow = 1;
  s.disc(350, 250, 30, 14, _red, edge: _clear, sides: 8, squash: 0.7);
  s.glow = 0;
}

void _night(Lights l, {double aim = -1.2}) {
  l
    ..clear()
    ..dark = b.darkness
    ..point(120, 220, 120)
    ..point(310, 410, 90, 0.7)
    ..beam(270, 700, aim, 320, 0.5, 0.9);
}

void main() {
  group('a recorded mesh', () {
    late Camera3 cam;
    late Lights lights;
    late Scene3 direct, cached;
    final mesh = Mesh3();

    void expectSame() {
      expect(cached.triangles, direct.triangles);
      expect(direct.triangles, greaterThan(40));
      final dp = direct.debugPositions, cp = cached.debugPositions;
      for (var i = 0; i < dp.length; i++) {
        expect(cp[i], closeTo(dp[i], 0.02), reason: 'position $i');
      }
      final dc = direct.debugColors, cc = cached.debugColors;
      for (var i = 0; i < dc.length; i++) {
        for (var shift = 0; shift < 32; shift += 8) {
          expect(((cc[i] >> shift) & 255) - ((dc[i] >> shift) & 255), inInclusiveRange(-1, 1), reason: 'colour $i');
        }
      }
      final dd = direct.debugDepths, cd = cached.debugDepths;
      for (var i = 0; i < dd.length; i++) {
        expect(cd[i], closeTo(dd[i], 0.01), reason: 'depth $i');
      }
    }

    void both() {
      direct.begin();
      _shapes(direct);
      cached.begin();
      if (!cached.replay(mesh)) {
        cached.record(mesh);
        _shapes(cached);
        cached.endRecord();
        expect(cached.triangles, 0, reason: 'recording adds nothing to the frame');
        expect(cached.replay(mesh), isTrue);
      }
    }

    setUp(() {
      cam = Camera3();
      lights = Lights();
      direct = Scene3(cam, lights);
      cached = Scene3(cam, lights);
      mesh.clear();
    });

    test('replays exactly what building the shapes afresh gives', () {
      _night(lights);
      both();
      expect(mesh.triangles, direct.triangles);
      expectSame();
    });

    test('is lit by the lights of the frame it is replayed in', () {
      _night(lights);
      both();
      // The torch swings round, a lamp goes out, and day breaks.
      _night(lights, aim: 2.4);
      both();
      expectSame();
      lights
        ..clear()
        ..dark = 0.4
        ..wave(270, 480, 260);
      both();
      expectSame();
      lights
        ..clear()
        ..dark = 0;
      both();
      expectSame();
    });

    test('follows screen shake and zoom without being recorded again', () {
      _night(lights);
      both();
      cam
        ..shakeX = 7
        ..shakeY = -4
        ..zoom = 1.06
        ..focal = 1724 * 1.03
        ..update();
      direct.begin();
      _shapes(direct);
      cached.begin();
      expect(cached.replay(mesh), isTrue);
      expectSame();
    });

    test('says no when the camera has moved, and is right again once recorded again', () {
      _night(lights);
      both();
      cam
        ..targetX = 300
        ..pitch = 50 * math.pi / 180
        ..update();
      cached.begin();
      expect(cached.replay(mesh), isFalse);
      expect(cached.triangles, 0);
      both();
      expectSame();
      mesh.clear();
      cached.begin();
      expect(cached.replay(mesh), isFalse);
    });

    test('an empty mesh that was never recorded is refused', () {
      cached.begin();
      expect(cached.replay(Mesh3()), isFalse);
    });

    test('never overflows the frame', () {
      _night(lights);
      both();
      for (var i = 0; i < Scene3.maxTriangles ~/ mesh.triangles + 3; i++) {
        cached.replay(mesh);
      }
      expect(cached.triangles, Scene3.maxTriangles);
      final recorder = PictureRecorder();
      cached.flush(Canvas(recorder));
      recorder.endRecording().dispose();
    });
  });

  group('the side lamp', () {
    test('brightens faces turned towards it and darkens those turned away', () {
      final cam = Camera3();
      final lights = Lights()..dark = b.darkness;
      final s = Scene3(cam, lights);
      int brightness(double spotY) {
        s.begin();
        s
          ..lightFixed(1)
          ..spot = spotY == 0 ? 0 : 0.6
          ..spotX = 0
          ..spotY = spotY
          ..spotZ = 0;
        // One face looking at the camera (towards +y).
        s.quad(0, 100, 0, 0, 100, 40, 40, 100, 40, 40, 100, 0, _blue);
        expect(s.triangles, 2);
        final c = s.debugColors[0];
        return ((c >> 16) & 255) + ((c >> 8) & 255) + (c & 255);
      }

      final plain = brightness(0);
      expect(brightness(1), greaterThan(plain + 40));
      expect(brightness(-1), lessThan(plain));
    });
  });

  group('light', () {
    test('the beam looks as long as the rules count it', () {
      // Still at least 0.6 strong 85% of the way along.
      for (var t = 0.0; t <= 0.85; t += 0.01) {
        expect(Lights.beamAlong(t), greaterThanOrEqualTo(0.6));
      }
      expect(Lights.beamAlong(1), 0);
      // It never gets stronger further out.
      var last = 1.0;
      for (var t = 0.0; t <= 1.0; t += 0.005) {
        expect(Lights.beamAlong(t), lessThanOrEqualTo(last + 1e-9));
        last = Lights.beamAlong(t);
      }
      final l = Lights()
        ..dark = b.darkness
        ..beam(100, 500, 0, 300, 0.5, 1);
      expect(l.at(100 + 300 * 0.85, 500), greaterThanOrEqualTo(0.6));
      expect(l.at(100 + 300 * 0.5, 500), greaterThan(0.9));
      expect(l.at(100 + 301, 500), 0);
      expect(l.at(100 - 20, 500), 0);
    });

    test('the wave of light has a soft rim and no hard edge', () {
      final l = Lights()
        ..dark = b.darkness
        ..wave(270, 480, 400);
      expect(l.at(270 + 400 * Lights.waveFull - 1, 480), 1);
      expect(l.at(270 + 400 * Lights.waveEnd + 1, 480), 0);
      var last = 1.0;
      for (var d = 300.0; d < 440; d += 2) {
        final now = l.at(270 + d, 480);
        expect(now, lessThanOrEqualTo(last + 1e-9));
        // No step bigger than a fifth between points 2 units apart.
        expect(last - now, lessThan(0.2));
        last = now;
      }
      expect(last, 0);
    });

    test('a spot that many lamps light fully is fully lit, and nothing is ever over-lit', () {
      final l = Lights()..dark = b.darkness;
      for (var i = 0; i < 6; i++) {
        l.point(200 + i * 2.0, 300, 150);
      }
      expect(l.at(205, 300), 1);
      expect(l.at(205, 440), inInclusiveRange(0, 1));
      l.dark = 0;
      expect(l.at(-999, -999), 1);
    });
  });

  group('the night as the view sees it', () {
    test('lifts smoothly over the end of the wave, so nothing pops when the light is on', () {
      final game = UpNepaGame();
      final v = game.view..game = game;
      final sim = game.sim..invincible = true;
      sim.startRun();
      for (var i = 0; i < 30; i++) {
        sim.step(b.fixedStep, SimInput());
      }
      expect(v.dark, b.darkness);
      expect(v.power, 0);
      sim.fillMeter();
      var last = 1.0;
      var sawWave = false, steps = 0;
      while (sim.phase != Phase.bright && steps++ < 2000) {
        sim.step(b.fixedStep, SimInput());
        if (sim.phase != Phase.wave) continue;
        sawWave = true;
        final dark = v.dark;
        final left = b.waveTime - sim.phaseTime;
        if (left > SimView.waveDawn) {
          expect(dark, b.darkness);
        } else {
          expect(dark, lessThanOrEqualTo(last + 1e-9));
          // A sixtieth of a second never changes it by more than a tenth.
          if (last <= b.darkness) expect(last - dark, lessThan(0.1));
        }
        expect(v.power, inInclusiveRange(0, 1));
        last = dark;
      }
      expect(sawWave, isTrue);
      expect(sim.phase, Phase.bright);
      // The last moment of the wave is all but as light as the bright time.
      expect(last, lessThan(0.08));
      expect(v.dark, 0);
      expect(v.power, 1);
    });
  });
}
