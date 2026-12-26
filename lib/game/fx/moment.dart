import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import '../../render3d/lights.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'fx_math.dart';
import 'light_mesh.dart';
import 'title_card.dart';

/// The UP NEPA! moment, directed from start to finish:
///
///  * silence: the camera leans in, motes of light are drawn to the middle
///    of the yard and a small glow gathers there;
///  * the wave: a pillar of light, then a hot ring racing over the ground
///    with a curtain of light standing on it and bits of light thrown up;
///  * the title, confetti, and the warm golden evening of the bright time;
///  * the fade: bulbs buzz at each step and the picture sinks back to night.
class UpNepaMoment {
  static const double _cx = b.worldWidth / 2, _cy = b.worldHeight / 2;

  /// How many slices the curtain of light has round the ring.
  static const int _slices = 60;
  static final Float32List _cos = Float32List.fromList([
    for (var i = 0; i <= _slices; i++) math.cos(i * 2 * math.pi / _slices),
  ]);
  static final Float32List _sin = Float32List.fromList([
    for (var i = 0; i <= _slices; i++) math.sin(i * 2 * math.pi / _slices),
  ]);

  static const List<Color> _confetti = [
    Color(0xFFFFD45A),
    Color(0xFFFFFFFF),
    Color(0xFFFF8A3D),
    Color(0xFF3DDC97),
    Color(0xFFFF6FA5),
    Color(0xFF7AD7FF),
  ];
  static const Color _mote = Color(0xFFFFF0B8);
  static const Color _hot = Color(0xFFFFFFFF);
  static const Color _warm = Color(0xFFFFD45A);
  static const Color _ember = Color(0xFFFFA23D);
  static const Color _dust = Color(0xB0FFE9A8);

  final TitleCard title = TitleCard();
  final math.Random _random = math.Random(11);

  /// Bits of light thrown up by the ring of the wave, per second.
  static const double _bitRate = 170, _hugeBitRate = 120;

  /// Seconds since the wave began, or below 0 when nothing is going on.
  double _clock = -1;

  /// Seconds since the title began to leave, or below 0.
  double _leaving = -1;
  bool _confettiThrown = false;

  /// The warm evening light, 0 to 1: follows the mains power softly.
  double warm = 0;

  // The camera leaning in (silence) and sinking back (the fade).
  double _lean = 0, _sink = 0;
  double? _baseFocal;

  // The fade: which step the bulbs are on, and the buzz when one dies.
  int _fadeStep = 0;
  double _buzz = 0;

  // Things owed: bits are thrown at a steady rate whatever the frame rate.
  double _moteDebt = 0, _bitDebt = 0, _dustDebt = 0;

  // The ring on the ground: clear, then a warm swell, a white-hot lip at
  // 0.9 (which is where the wave is) and a soft spill ahead of it.
  static const double _lip = 0.9;
  final Paint _ringPaint = Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      const [
        Color(0x00FFD45A),
        Color(0x00FFD45A),
        Color(0x99FFC03A),
        Color(0xFFFFFBE0),
        Color(0x88FFB53A),
        Color(0x00FF9A1F),
      ],
      const [0, 0.42, 0.8, _lip, 0.95, 1],
    );
  final Paint _plus = Paint()..blendMode = BlendMode.plus;

  /// Slanting bars of evening light: where each one starts along the top of
  /// the screen and how wide it is, as shares of the screen's width.
  static const List<double> _shaftAt = [0.1, 0.36, 0.52, 0.8, 1.02];
  static const List<double> _shaftWide = [0.07, 0.035, 0.09, 0.05, 0.08];

  bool get titleShowing => _clock >= 0 && (_leaving < 0 || _leaving < TitleTiming.leaveLength);

  void event(SimEvent e, SimView v) {
    switch (e) {
      case SimEvent.upNepa:
        final huge = v.sim.hugeUpNepa;
        v.punchIn(huge ? 1.4 : 1);
        _clock = 0;
        _leaving = -1;
        _confettiThrown = false;
        // The first burst, straight up out of the middle of the yard.
        v.fx.burst(_cx, _cy, 10, huge ? 46 : 30, _hot, speed: 260, up: 420, life: 0.9, size: 5, gravity: 520);
        v.fx.burst(_cx, _cy, 10, huge ? 30 : 20, _warm, speed: 140, up: 560, life: 1.1, size: 6, gravity: 520);
      case SimEvent.nightStart:
        _fadeStep = 0;
        if (_leaving < 0 && _clock >= 0) _leaving = 0;
      default:
    }
  }

  void update(double dt, SimView v) {
    final sim = v.sim;
    final calm = v.settings.calm;
    final cam = v.cam;
    final base = _baseFocal ??= cam.focal;

    // The camera: lean in while everything holds its breath, sink a little
    // with every bulb that dies, and come back to rest in the night.
    final leanTo = sim.phase == Phase.silence ? clamp01(sim.phaseTime / b.silenceTime) : 0.0;
    _lean = leanTo > _lean ? leanTo : approach(_lean, leanTo, 9, dt);
    final sinkTo = sim.phase == Phase.fading ? _fadeStep / b.fadeSteps : 0.0;
    _sink = approach(_sink, sinkTo, sim.phase == Phase.fading ? 7 : 2.5, dt);
    cam.focal = base * (1 + (calm ? 0.015 : 0.035) * smooth(_lean) - 0.022 * _sink);

    warm = approach(warm, v.power, v.power > warm ? 3.5 : 9, dt);
    _buzz = math.max(0, _buzz - dt / 0.28);
    if (v.game.runPaused) return;

    if (_clock >= 0) {
      _clock += dt;
      if (_leaving >= 0) {
        _leaving += dt;
        if (_leaving > TitleTiming.leaveLength && sim.phase != Phase.wave && sim.phase != Phase.bright) _clock = -1;
      } else if (_clock >= TitleTiming.leaveAt || sim.phase == Phase.fading || sim.phase == Phase.dark) {
        _leaving = 0;
      }
      if (sim.phase == Phase.ready || sim.phase == Phase.gameOver) _clock = -1;
    }

    switch (sim.phase) {
      case Phase.silence:
        _gather(dt, v);
      case Phase.wave:
        _throwBits(dt, v);
      case Phase.bright:
        _floatDust(dt, v);
      case Phase.fading:
        final step = (sim.phaseTime / b.fadeTime * b.fadeSteps).floor().clamp(0, b.fadeSteps - 1);
        if (step != _fadeStep) {
          _fadeStep = step;
          _buzz = 1;
        }
        if (_fadeStep < 2) _floatDust(dt * 0.5, v);
      default:
    }
    if (_clock >= 0.2 && !_confettiThrown) {
      _confettiThrown = true;
      _throwConfetti(v);
    }
  }

  /// Silence: motes of light drift in to the middle from all around.
  void _gather(double dt, SimView v) {
    final left = b.silenceTime - v.sim.phaseTime;
    if (left < 0.12) return;
    _moteDebt += dt * 70;
    while (_moteDebt >= 1) {
      _moteDebt -= 1;
      final a = _random.nextDouble() * math.pi * 2;
      final d = 120 + _random.nextDouble() * 220;
      final x = _cx + math.cos(a) * d, y = _cy + math.sin(a) * d;
      final speed = d / left;
      v.fx.add(
        x,
        y,
        8 + _random.nextDouble() * 50,
        -math.cos(a) * speed,
        -math.sin(a) * speed,
        0,
        _mote,
        life: left,
        size: 2.6,
        gravity: 0,
        drag: 0,
      );
    }
  }

  /// The wave: bits of light jump up from the ground where the ring passes.
  void _throwBits(double dt, SimView v) {
    final sim = v.sim;
    final r = sim.waveRadius;
    // The huge one already has the boss's burst and more confetti in the
    // air: fewer bits here, or the pool of particles runs over and the
    // confetti is the first thing to go.
    _bitDebt += dt * (sim.hugeUpNepa ? _hugeBitRate : _bitRate);
    while (_bitDebt >= 1) {
      _bitDebt -= 1;
      final a = _random.nextDouble() * math.pi * 2;
      final x = _cx + math.cos(a) * r, y = _cy + math.sin(a) * r;
      // Only where it can be seen.
      if (x < -160 || x > b.worldWidth + 160 || y < -200 || y > b.worldHeight + 60) continue;
      final out = 60 + _random.nextDouble() * 140;
      final pick = _random.nextInt(3);
      v.fx.add(
        x,
        y,
        2,
        math.cos(a) * out,
        math.sin(a) * out,
        140 + _random.nextDouble() * 220,
        pick == 0 ? _hot : (pick == 1 ? _warm : _ember),
        life: 0.5 + _random.nextDouble() * 0.4,
        size: 3 + _random.nextDouble() * 2.5,
        gravity: 420,
        drag: 1,
      );
    }
  }

  void _throwConfetti(SimView v) {
    final count = v.sim.hugeUpNepa ? 150 : 84;
    for (var n = 0; n < count; n++) {
      v.fx.add(
        20 + _random.nextDouble() * (b.worldWidth - 40),
        160 + _random.nextDouble() * 760,
        150 + _random.nextDouble() * 300,
        (_random.nextDouble() - 0.5) * 70,
        (_random.nextDouble() - 0.5) * 50,
        40 + _random.nextDouble() * 120,
        _confetti[n % _confetti.length],
        life: 1.9 + _random.nextDouble() * 1.1,
        size: 4.5 + _random.nextDouble() * 2.5,
        gravity: 190,
        drag: 1.6,
        spin: 0.5 + _random.nextDouble() * 0.9,
      );
    }
  }

  /// The bright time: dust hanging in the evening light.
  void _floatDust(double dt, SimView v) {
    _dustDebt += dt * 16;
    while (_dustDebt >= 1) {
      _dustDebt -= 1;
      v.fx.add(
        _random.nextDouble() * b.worldWidth,
        120 + _random.nextDouble() * 820,
        20 + _random.nextDouble() * 150,
        -10 + _random.nextDouble() * 6,
        6 + _random.nextDouble() * 6,
        -4 + _random.nextDouble() * 10,
        _dust,
        life: 2.2 + _random.nextDouble(),
        size: 1.8 + _random.nextDouble() * 1.6,
        gravity: 0,
        drag: 0,
      );
    }
  }

  void lights(Lights l, SimView v) {
    if (v.sim.phase == Phase.wave) l.wave(_cx, _cy, v.sim.waveRadius);
  }

  /// How strong the wave's light is: it thins out as it leaves the yard.
  double _waveStrength(SimView v) => 1 - smooth((v.sim.waveRadius / v.sim.waveMaxRadius - 0.78) / 0.22);

  /// The hot ring on the ground.
  void groundGlow(Canvas canvas, SimView v) {
    final sim = v.sim;
    if (sim.phase != Phase.wave) return;
    final strength = _waveStrength(v);
    _ring(canvas, sim.waveRadius, strength);
    if (sim.hugeUpNepa) _ring(canvas, sim.waveRadius - 170, strength * 0.75);
  }

  void _ring(Canvas canvas, double radius, double strength) {
    if (radius <= 4 || strength <= 0) return;
    _ringPaint.color = Color.fromRGBO(255, 255, 255, strength);
    canvas.save();
    canvas.translate(_cx, _cy);
    canvas.scale(radius / _lip);
    canvas.drawCircle(Offset.zero, 1, _ringPaint);
    canvas.restore();
  }

  /// Light in the air, added on top of the 3D scene.
  void glow(Canvas canvas, LightMesh m, SimView v) {
    final sim = v.sim;
    final cam = v.cam;
    final calm = v.settings.calm;
    final huge = sim.hugeUpNepa;

    if (sim.phase == Phase.silence) {
      // A small light gathering in the middle of the yard.
      final u = clamp01(sim.phaseTime / b.silenceTime);
      cam.project(_cx, _cy, 26);
      final k = cam.scaleAt(_cx, _cy, 26);
      final r = (14 + 46 * u * u) * k;
      m.disc(cam.sx, cam.sy, r * 2.2, LightMesh.tint(0xFFD98A, 0.35 * u), 0x00FFB03A);
      m.disc(cam.sx, cam.sy, r * 0.7, LightMesh.tint(0xFFFFFF, 0.8 * u), 0x00FFE9A0);
      m.star(cam.sx, cam.sy, r * 2.6 * u, r * 0.12, LightMesh.tint(0xFFFFFF, 0.8 * u), 0x00FFE9A0, v.time * 0.8);
    }

    if (sim.phase == Phase.wave) {
      final strength = _waveStrength(v);
      final r = sim.waveRadius;
      _spokes(m, v, r, strength);
      _curtain(m, v, r, strength, huge ? 200 : 135);
      if (huge) _curtain(m, v, r - 170, strength * 0.7, 150);
    }

    if (_clock >= 0 && _clock < 0.8) {
      // The pillar of light the wave bursts out of, and one soft bloom.
      final k = 1 - _clock / 0.8;
      final w = (huge ? 44.0 : 28.0) * (0.4 + 0.6 * k);
      cam.project(_cx - w, _cy, 0);
      final ax = cam.sx, ay = cam.sy;
      cam.project(_cx + w, _cy, 0);
      final bx = cam.sx, by = cam.sy;
      cam.project(_cx, _cy, 620);
      final tx = cam.sx, ty = cam.sy;
      // Bright down the middle, fading to nothing at the sides and the top.
      const clear = 0x00FFD45A;
      final mx = (ax + bx) / 2, my = (ay + by) / 2, half = (bx - ax) / 2;
      final foot = LightMesh.tint(0xFFF6D0, 0.85 * k * k), wide = LightMesh.tint(0xFFC860, 0.4 * k * k);
      m.quad(mx - half, ay, clear, mx, my, foot, tx, ty, clear, tx - half * 0.5, ty, clear);
      m.quad(mx, my, foot, mx + half, by, clear, tx + half * 0.5, ty, clear, tx, ty, clear);
      m.quad(mx - half * 3.4, ay, clear, mx, my, wide, tx, ty, clear, tx - half * 2.4, ty, clear);
      m.quad(mx, my, wide, mx + half * 3.4, by, clear, tx + half * 2.4, ty, clear, tx, ty, clear);
      final bloomTime = calm ? 0.8 : 0.5;
      if (_clock < bloomTime) {
        final f = 1 - _clock / bloomTime;
        cam.project(_cx, _cy, 20);
        m.disc(
          cam.sx,
          cam.sy,
          200 + 420 * _clock,
          LightMesh.tint(0xFFE7A8, (calm ? 0.28 : 0.5) * f * f),
          0x00FFB03A,
          sides: 24,
        );
      }
    }

    title.drawGlow(canvas, m, _clock, _leaving, v.time, huge: huge);

    if (warm > 0.01 && (sim.phase == Phase.bright || sim.phase == Phase.fading || sim.phase == Phase.wave)) {
      _evening(canvas, m, v);
    }
  }

  /// Rays lying on the ground from the middle out to the ring.
  void _spokes(LightMesh m, SimView v, double r, double strength) {
    final cam = v.cam;
    cam.project(_cx, _cy, 0);
    final mx = cam.sx, my = cam.sy;
    final rim = LightMesh.tint(0xFFE3A0, 0.2 * strength);
    const count = 14;
    for (var i = 0; i < count; i++) {
      final a = i * 2 * math.pi / count + v.time * 0.5;
      final w = i.isEven ? 0.075 : 0.04;
      cam.project(_cx + math.cos(a - w) * r, _cy + math.sin(a - w) * r, 0);
      final ax = cam.sx, ay = cam.sy;
      cam.project(_cx + math.cos(a + w) * r, _cy + math.sin(a + w) * r, 0);
      m.tri(mx, my, 0x00FFE3A0, ax, ay, rim, cam.sx, cam.sy, rim);
    }
  }

  /// The curtain of light standing on the ring: a soft tall sheet and a hot
  /// low one, with a few slices that shoot up higher.
  void _curtain(LightMesh m, SimView v, double r, double strength, double height) {
    if (r <= 6 || strength <= 0.01) return;
    final cam = v.cam;
    final grow = clamp01(r / 90);
    final low = LightMesh.tint(0xFFD980, 0.6 * strength);
    final hot = LightMesh.tint(0xFFFFFF, 0.8 * strength);
    var px0 = 0.0, py0 = 0.0, px1 = 0.0, py1 = 0.0, px2 = 0.0, py2 = 0.0;
    var have = false;
    for (var i = 0; i <= _slices; i++) {
      final x = _cx + _cos[i] * r, y = _cy + _sin[i] * r;
      // Skip the parts of the ring that are far outside the picture.
      if (x < -420 || x > b.worldWidth + 420 || y < -520 || y > b.worldHeight + 160) {
        have = false;
        continue;
      }
      final n = i % _slices;
      final spike = hash01(n * 1.7);
      final h = height * grow * (0.62 + 0.25 * math.sin(n * 2.1 + v.time * 10) + (spike > 0.8 ? 0.9 : 0));
      cam.project(x, y, 0);
      final x0 = cam.sx, y0 = cam.sy;
      cam.project(x, y, 30);
      final x1 = cam.sx, y1 = cam.sy;
      cam.project(x, y, h);
      final x2 = cam.sx, y2 = cam.sy;
      if (have) {
        m.quad(px0, py0, low, x0, y0, low, x2, y2, 0x00FFD980, px2, py2, 0x00FFD980);
        m.quad(px0, py0, hot, x0, y0, hot, x1, y1, 0x00FFF3C0, px1, py1, 0x00FFF3C0);
      }
      px0 = x0;
      py0 = y0;
      px1 = x1;
      py1 = y1;
      px2 = x2;
      py2 = y2;
      have = true;
    }
  }

  /// The bright time: a golden evening. Slanting shafts of light, a warm
  /// wash, and a soft bloom round each bulb. When a bulb dies in the fade
  /// the blooms buzz for a moment.
  void _evening(Canvas canvas, LightMesh m, SimView v) {
    final calm = v.settings.calm;
    final screen = v.screen;
    // The buzz is kept to the small blooms: the whole screen never flickers.
    final buzz = calm || _buzz <= 0 ? 1.0 : 1 - 0.7 * _buzz * (hash01((v.time * 24).floorToDouble()) > 0.5 ? 1 : 0.2);

    _plus.color = Color.fromRGBO(255, 176, 64, 0.085 * warm);
    canvas.drawRect(screen, _plus);

    // Shafts of light slanting down from the top left, soft at the sides.
    final sway = math.sin(v.time * 0.35) * 0.02;
    final lean = screen.height * 0.36, bottom = screen.top + screen.height * 0.92;
    const clear = 0x00FFC060;
    for (var i = 0; i < _shaftAt.length; i++) {
      final shimmer = 0.75 + 0.25 * math.sin(v.time * 0.8 + i * 1.9);
      final hot = LightMesh.tint(0xFFE4A0, 0.3 * warm * shimmer);
      final x = screen.left + screen.width * (_shaftAt[i] + sway), w = screen.width * _shaftWide[i];
      m.quad(x - w, screen.top, clear, x, screen.top, hot, x - lean, bottom, clear, x - lean - w * 1.6, bottom, clear);
      m.quad(x, screen.top, hot, x + w, screen.top, clear, x - lean + w * 1.6, bottom, clear, x - lean, bottom, clear);
    }

    final cam = v.cam;
    for (final l in b.smallLights) {
      cam.project(l[0], l[1], 30);
      final r = 52 * cam.scaleAt(l[0], l[1], 30) * (0.92 + 0.08 * math.sin(v.time * 2.3 + l[0]));
      m.disc(cam.sx, cam.sy, r, LightMesh.tint(0xFFE2A0, 0.5 * warm * buzz), 0x00FFC060);
      m.star(cam.sx, cam.sy, r * 1.3, r * 0.06, LightMesh.tint(0xFFFFFF, 0.5 * warm * buzz), 0x00FFE2A0);
    }
  }

  /// The letters, drawn last of all.
  void overlay(Canvas canvas, LightMesh glints, SimView v) {
    if (!titleShowing || v.game.runPaused) return;
    title.drawLetters(canvas, glints, _clock, _leaving, v.time, huge: v.sim.hugeUpNepa);
  }
}
