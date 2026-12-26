import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import '../world/cat.dart';
import '../world/compound.dart';
import '../world/ground_art.dart';
import '../world/layout.dart' as layout;
import '../world/mains.dart';
import '../world/street.dart';
import 'view_layer.dart';

/// The compound and everything around it: the ground, the walls and the
/// gate, the things the family keeps in the yard, the cat on the wall, the
/// street with its houses and its power pole — and the mains light, which
/// brings all of it to life when UP NEPA! comes.
///
/// The parts live in `lib/game/world/`; this class joins them to the frame.
class WorldLayer extends ViewLayer {
  WorldLayer() {
    const cx = b.worldWidth / 2, cy = b.worldHeight / 2;
    // Bulbs come on in order of distance from the middle of the yard, as if
    // the light spread outwards; the coloured strings run from the gate.
    for (var i = 0; i < layout.lamps.length; i++) {
      _mains.setOrder(i, _lampOrder[i]);
    }
    for (var i = 0; i < layout.festoonPerString * 2; i++) {
      _mains.setOrder(layout.bulbFestoon + i, 0.9 * (i % layout.festoonPerString + 0.5) / layout.festoonPerString);
    }
    for (var i = 0; i < layout.houses.length; i++) {
      final h = layout.houses[i];
      _mains.setOrder(layout.bulbHouse + i, _distance(h[0] - cx, h[1] - cy) / 1100);
    }
  }

  static double _distance(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

  /// When each lamp of [layout.lamps] comes on within the wave (0 first, 1
  /// last): roughly from the middle of the yard outwards, but no two at the
  /// same moment, so lamps that stand in a row never blink together.
  static const List<double> _lampOrder = [0.40, 0.55, 0.20, 0.72, 0.30, 0.86, 0.62, 0.79, 0.67, 0.93, 1.0, 0.48];

  // ── Places other layers may want ──────────────────────────────────────────

  /// Where the far wall stands. The strip between it and the play area
  /// (y 0 to [b.hudHeight]) is yard the player cannot walk on: room for props.
  static const double farWallY = 0;
  static const double wallHeight = layout.wallHigh;

  /// The middle of the gate in the far wall, and half the width of its
  /// opening.
  static const double gateX = layout.gateX;
  static const double gateHalfWidth = layout.gateHalf;

  /// The foot of the power pole across the street, and its height.
  static const double poleX = layout.poleX;
  static const double poleY = layout.poleY;
  static const double poleHeight = layout.poleHigh;

  /// The middle of the transformer on that pole. It is not drawn while the
  /// boss is in the yard.
  static const double transformerX = layout.poleX;
  static const double transformerY = layout.poleY + 4 + layout.transformerDeep / 2;
  static const double transformerZ = layout.transformerZ + layout.transformerHigh / 2;

  /// Where the cat sits on the far wall.
  static const double catX = Cat.x;
  static const double catY = Cat.y;

  // ── Parts ─────────────────────────────────────────────────────────────────

  final Mains _mains = Mains(layout.bulbCount);
  final GroundArt _ground = GroundArt();
  final Compound _compound = Compound();
  final Street _street = Street();
  final Cat _cat = Cat();
  final math.Random _random = math.Random(3);

  /// 1 just after the wave of light starts, fading to 0: the washing flaps.
  double _gust = 0;
  double _drip = 0, _leaf = 1;

  /// 0 at night, 1 when the neighbours are out in the street cheering.
  double _joy = 0;

  static const Color _warmWash = Color(0xFFFFDC8A);
  static const Color _water = Color(0xFF9CC8F0);
  static const Color _leafColour = Color(0xFF4E8A4C);
  static const Color _spark = Color(0xFFFFF3C4);

  final Paint _pool = Paint()
    ..blendMode = BlendMode.plus
    ..shader = Gradient.radial(
      Offset.zero,
      1,
      const [Color(0x50FFC66A), Color(0x22FFC66A), Color(0x00FFC66A)],
      const [0, 0.5, 1],
    );
  final Paint _flare = Paint()
    ..blendMode = BlendMode.plus
    ..shader = Gradient.radial(
      Offset.zero,
      1,
      const [Color(0x66FFD98A), Color(0x1EFFC66A), Color(0x00FFC66A)],
      const [0, 0.4, 1],
    );
  @override
  void event(SimEvent e, SimView v) {
    if (e == SimEvent.upNepa) {
      _cat.startle();
      _gust = 1;
    } else if (e == SimEvent.bossArrives) {
      _cat.startle();
    }
  }

  @override
  void update(double dt, SimView v) {
    _cat.update(dt, v);
    _gust *= math.exp(-dt * 2.4);
    // The neighbours come out when the light is on and go in as it fails.
    final sim = v.sim;
    final out =
        sim.phase == Phase.bright ||
        (sim.phase == Phase.wave && sim.phaseTime > 0.3) ||
        (sim.phase == Phase.fading && v.power > 0.4);
    _joy += ((out ? 1 : 0) - _joy) * (1 - math.exp(-dt * (out ? 7 : 4)));
    // The tap under the tank drips.
    _drip -= dt;
    if (_drip <= 0) {
      _drip = 1.1 + _random.nextDouble() * 0.5;
      v.fx.add(
        Compound.tapX,
        Compound.tapY,
        Compound.tapZ - 1,
        0,
        0,
        0,
        _water,
        life: 0.3,
        size: 1.5,
        gravity: 240,
        drag: 0,
        glow: 0.3,
      );
    }
    // Now and then a leaf comes down from the mango tree over the wall.
    _leaf -= dt;
    if (_leaf <= 0) {
      _leaf = 2 + _random.nextDouble() * 3;
      final t = layout.mangoes[0];
      v.fx.add(
        t[0] + 20 + _random.nextDouble() * 30,
        t[1] - 30 + _random.nextDouble() * 60,
        t[3] + 30,
        14 + _random.nextDouble() * 10,
        0,
        -4,
        _leafColour,
        life: 3.2,
        size: 2.6,
        gravity: 9,
        drag: 0.4,
        glow: 0.12,
      );
    }
  }

  @override
  void lights(Lights l, SimView v) {
    final sim = v.sim;
    final m = _mains;
    m.update(sim.phase, sim.phaseTime, v.power, v.settings.calm);

    // The two small lights of the rules: always on, always the same size.
    for (final s in b.smallLights) {
      l.point(s[0], s[1], s[2]);
    }
    // The kiosk keeper's lantern across the street.
    l.point(layout.kioskX + 8, layout.kioskY + 14, 48, 0.55);

    // Mains lamps throw their pools while they are on. (When the light is
    // fully on nothing is dark and these change nothing; they matter while
    // the wave spreads and while the bulbs die.)
    for (var i = 0; i < layout.lamps.length; i++) {
      final level = m.level[i];
      if (level < 0.05) continue;
      final p = layout.lamps[i];
      l.point(p[3], p[4], p[5], level * 0.9);
    }
    for (var k = 0; k < 4; k++) {
      final n = (k >> 1) * layout.festoonPerString + ((k & 1) == 0 ? 3 : 8);
      final level = m.level[layout.bulbFestoon + n];
      if (level < 0.05) continue;
      l.point(_compound.festoon[n * 3], _compound.festoon[n * 3 + 1], 125, level * 0.75);
    }

    // A tiny shower of light where a bulb catches.
    if (sim.phase == Phase.wave && !v.settings.calm) {
      for (var i = 0; i < layout.bulbFestoon + layout.festoonPerString * 2; i++) {
        if (!m.cameOn(i)) continue;
        if (i >= layout.bulbFestoon) {
          final o = (i - layout.bulbFestoon) * 3;
          v.fx.add(
            _compound.festoon[o],
            _compound.festoon[o + 1],
            _compound.festoon[o + 2],
            0,
            0,
            30,
            _spark,
            life: 0.3,
            size: 2.4,
            gravity: 220,
          );
        } else if (i != layout.bulbHome && i != layout.bulbHome + 1) {
          final p = layout.lamps[i];
          v.fx.burst(p[0], p[1], p[2], 3, _spark, speed: 50, up: 40, life: 0.35, size: 2.6);
        }
      }
    }
  }

  @override
  void backdrop(Canvas canvas, SimView v) {
    v.fill.color = GroundArt.earth;
    canvas.drawRect(v.screen, v.fill);
  }

  @override
  void ground(Canvas canvas, SimView v) {
    _ground.draw(canvas);
    // Mains light warms the whole yard.
    final live = _mains.live;
    if (live > 0.01) {
      v.fill.color = _warmWash.withValues(alpha: 0.3 * live);
      canvas.drawRect(const Rect.fromLTRB(0, farWallY, b.worldWidth, b.worldHeight), v.fill);
    }
  }

  // White at every strength, made once: a paint's own colour fades its
  // gradient.
  static final List<Color> _fades = List.generate(33, (i) => Color.fromRGBO(255, 255, 255, i / 32));
  static Color _fade(double level) => _fades[(level * 32).round().clamp(0, 32)];

  void _poolAt(Canvas canvas, double x, double y, double rx, double ry, double level) {
    _pool.color = _fade(level);
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(rx, ry);
    canvas.drawCircle(Offset.zero, 1, _pool);
    canvas.restore();
  }

  /// Warm pools on the ground under everything that is lit, drawn on top of
  /// the dark.
  @override
  void groundGlow(Canvas canvas, SimView v) {
    final m = _mains;
    if (m.live <= 0) return;
    for (var i = 0; i < layout.lamps.length; i++) {
      final level = m.level[i];
      if (level < 0.02 || i == layout.bulbHome || i == layout.bulbHome + 1) continue;
      final p = layout.lamps[i];
      _poolAt(canvas, p[3], p[4], p[5] * 0.8, p[5] * 0.8, level);
    }
    for (var n = 1; n < layout.festoonPerString * 2; n += 3) {
      final level = m.level[layout.bulbFestoon + n];
      if (level < 0.02) continue;
      _poolAt(canvas, _compound.festoon[n * 3], _compound.festoon[n * 3 + 1], 62, 62, level * 0.8);
    }
    for (var n = 0; n < layout.houses.length; n++) {
      final level = m.level[layout.bulbHouse + n];
      if (level < 0.02) continue;
      final h = layout.houses[n];
      _poolAt(canvas, h[0], h[1] + 24, h[2] * 0.55, 40, level * 0.9);
    }
    // The windows of our own house, behind the camera, light the near end.
    for (var i = layout.bulbHome; i < layout.bulbHome + 2; i++) {
      if (m.level[i] > 0.02) _poolAt(canvas, layout.lamps[i][0], b.worldHeight + 10, 105, 135, m.level[i]);
    }
  }

  @override
  void build(Scene3 s, SimView v) {
    _street.build(s, v, _mains, _joy);
    _compound.build(s, v, _mains, _gust);
    _cat.build(s, v);
  }

  void _flareAt(Canvas canvas, SimView v, double x, double y, double z, double radius, double level) {
    final cam = v.cam;
    cam.project(x, y, z);
    final r = radius * cam.scaleAt(x, y, z);
    _flare.color = _fade(level);
    canvas.save();
    canvas.translate(cam.sx, cam.sy);
    canvas.scale(r);
    canvas.drawCircle(Offset.zero, 1, _flare);
    canvas.restore();
  }

  /// Bloom round every lamp that is burning, added on top of the scene.
  @override
  void glow(Canvas canvas, SimView v) {
    for (var n = 0; n < b.smallLights.length; n++) {
      final l = b.smallLights[n];
      _flareAt(
        canvas,
        v,
        l[0] + Compound.smallLampDx(n),
        l[1],
        Compound.smallLampZ(n),
        44 * Compound.flicker(v.time, n),
        0.85,
      );
    }
    final m = _mains;
    if (m.live <= 0) return;
    for (var i = 0; i < layout.lamps.length; i++) {
      final level = m.level[i];
      if (level < 0.02 || i == layout.bulbHome || i == layout.bulbHome + 1) continue;
      final p = layout.lamps[i];
      _flareAt(canvas, v, p[0], p[1], p[2], i >= layout.bulbStreet ? 40 : 58, level);
    }
  }
}
