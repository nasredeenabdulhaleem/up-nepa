import 'dart:math' as math;
import 'dart:ui';

import '../../render3d/scene3.dart';
import '../sim_view.dart';
import 'kit.dart';
import 'layout.dart';
import 'mains.dart';

/// Everything outside the walls: the neighbours' houses, the kiosk, the
/// power pole with its transformer and dead wires, trees, a parked car.
/// All cheap models: most of this is only seen on a wide screen, and at
/// night it is little more than shapes against the dark.
class Street {
  // How much light of their own far things keep at night, so the eye can
  // still make out roofs and trees.
  static const double _moon = 0.09;

  static const List<Color> _wallColours = [
    Color(0xFFE2CFA4),
    Color(0xFFE6C36E),
    Color(0xFFD99A7A),
    Color(0xFFA9C7A0),
    Color(0xFF9DBBD6),
  ];
  static const List<Color> _roofColours = [
    Color(0xFF9A4F3C),
    Color(0xFF8E9DB5),
    Color(0xFF3F8068),
    Color(0xFF7D3038),
    Color(0xFF4468B0),
  ];
  static const List<Color> _roofShade = [
    Color(0xFF7E3F31),
    Color(0xFF74829A),
    Color(0xFF326A56),
    Color(0xFF65262D),
    Color(0xFF365594),
  ];
  static const Color _windowOff = Color(0xFF1C2244);
  static const Color _windowOn = Color(0xFFFFE08A);
  static const Color _candle = Color(0xFFFF9A3D);
  static const Color _door = Color(0xFF5A3A2C);
  static const Color _doorOpen = Color(0xFFFFC56A);
  static const Color _houseHalo = Color(0x55FFD45A);
  static const Color _clear = Color(0x00FFD45A);
  static const Color _wood = Color(0xFF5B4636);
  static const Color _woodLight = Color(0xFF7A5E46);
  static const Color _ceramic = Color(0xFFD8D4C8);
  static const Color _metal = Color(0xFF6C7390);
  static const Color _wire = Color(0xFF1E2030);
  static const Color _trafo = Color(0xFF74868C);
  static const Color _trafoDark = Color(0xFF55666E);
  static const Color _warning = Color(0xFFF2C230);
  static const Color _bulbOff = Color(0xFF8C93B0);
  static const Color _bulbOn = Color(0xFFFFF3C4);
  static const Color _bulbHalo = Color(0x99FFD45A);
  static const Color _kiosk = Color(0xFF2F8F8A);
  static const Color _rust = Color(0xFF9A5A44);
  static const Color _trunk = Color(0xFF5A4334);
  static const Color _palmTrunk = Color(0xFF7A6650);
  static const List<Color> _greens = [Color(0xFF2F6B45), Color(0xFF3A7D4F), Color(0xFF285A3D)];
  static const Color _frond = Color(0xFF3F8A52);
  static const Color _frondDark = Color(0xFF2E6E48);
  static const Color _firefly = Color(0xFFD8FF7A);
  static const Color _car = Color(0xFFB9C2D6);
  static const Color _carGlass = Color(0xFF2A3350);
  static const Color _tyre = Color(0xFF1B1D2A);

  /// What never moves or changes, recorded once (see [Mesh3]): the street
  /// walls, the poles, tree trunks and the car; and the transformer, which
  /// is away from its pole while the boss is in the yard.
  final Mesh3 _still = Mesh3(), _trafoStill = Mesh3();

  /// One recording for each house. It is made again when the house's light
  /// changes: [_houseKey] is what it was recorded for.
  final List<Mesh3> _houseStill = List.generate(houses.length, (_) => Mesh3());
  final List<double> _houseKey = List.filled(houses.length, -1);

  void build(Scene3 s, SimView v, Mains m, double joy) {
    final time = v.time;
    final night = v.dark > 0.5;
    for (var n = 0; n < houses.length; n++) {
      final level = m.level[bulbHouse + n].toDouble();
      final candle = night && houses[n][8] > 0 && level <= 0.5;
      final key = level + (candle ? 10 : 0);
      final mesh = _houseStill[n];
      if (key != _houseKey[n]) {
        _houseKey[n] = key;
        mesh.clear();
      }
      if (!s.replay(mesh)) {
        s.record(mesh);
        _house(s, n, level, candle);
        s.endRecord();
        s.replay(mesh);
      }
      if (candle) _candleWindow(s, n, time);
    }
    if (!s.replay(_still)) {
      s.record(_still);
      _streetWalls(s);
      _pole(s, poleX, bulbStreet);
      for (var i = 0; i < otherPoles.length; i++) {
        _pole(s, otherPoles[i], bulbStreet + 1 + i);
      }
      for (final t in mangoes) {
        litAt(s, t[0], t[1] + 20, _moon);
        s.cyl(t[0], t[1], 0, 6, 4, t[3] + t[2] * 0.2, _trunk, sides: 5, caps: false);
      }
      _carModel(s);
      s.endRecord();
      s.replay(_still);
    }
    _kioskModel(s, m.level[bulbKiosk], time);
    final boss = v.sim.bossRules.boss != null;
    if (boss) {
      _brokenMount(s, time);
    } else if (!s.replay(_trafoStill)) {
      s.record(_trafoStill);
      _transformer(s);
      s.endRecord();
      s.replay(_trafoStill);
    }
    _streetBulb(s, poleX, m.level[bulbStreet], bulbStreet);
    for (var i = 0; i < otherPoles.length; i++) {
      _streetBulb(s, otherPoles[i], m.level[bulbStreet + 1 + i], bulbStreet + 1 + i);
    }
    _wires(s, time);
    for (var n = 0; n < mangoes.length; n++) {
      _mango(s, mangoes[n], n, time);
    }
    for (var n = 0; n < palms.length; n++) {
      _palm(s, palms[n], n, time);
    }
    if (joy > 0.03) _people(s, time, joy);
    if (night && m.live < 0.3) _fireflies(s, time);
    s.resetMaterial();
  }

  // ── Houses ────────────────────────────────────────────────────────────────

  void _window(
    Scene3 s,
    double x0,
    double x1,
    double y,
    double z0,
    double z1,
    double level,
    double candle,
    double base,
    double wallZ0,
    double wallZ1,
  ) {
    s.bias = decalBias(wallZ0, wallZ1, z0, z1);
    if (level > 0.5) {
      s.glow = level;
      faceS(s, x0, x1, y, z0, z1, _windowOn);
    } else if (candle > 0) {
      s.glow = candle;
      faceS(s, x0, x1, y, z0, z1, _candle);
    } else {
      s.glow = base + level;
      faceS(s, x0, x1, y, z0, z1, _windowOff);
    }
    s.glow = base;
    s.bias = 0;
  }

  /// The window that holds a candle at night: its flame flickers, so it is
  /// drawn every frame, on top of the recorded house.
  void _candleWindow(Scene3 s, int n, double time) {
    final h = houses[n];
    final cx = h[0], y1 = h[1], w = h[2], ht = h[4];
    final floor = ht > 70 ? ht / 2 : ht;
    final candle = 0.5 + 0.12 * math.sin(time * 9 + n) * math.sin(time * 3.7 + n * 2.0);
    s.lightFrom(cx, y1 + 26);
    _window(s, cx - w * 0.32 - 11, cx - w * 0.32 + 11, y1 + 0.5, 15, 31, 0, candle, _moon, 0, floor);
    s.glow = 0;
  }

  /// One house. With [candle] the window that holds the candle is left out
  /// (see [_candleWindow]).
  void _house(Scene3 s, int n, double level, bool candle) {
    final h = houses[n];
    final cx = h[0], y1 = h[1], w = h[2], ht = h[4], rh = h[5];
    final x0 = cx - w / 2, x1 = cx + w / 2, y0 = y1 - h[3];
    final wall = _wallColours[h[6].toInt()], roof = _roofColours[h[7].toInt()], shade = _roofShade[h[7].toInt()];
    // A lit house shows its colours even while the ground is still dark.
    final base = _moon + 0.45 * level;
    s.lightFrom(cx, y1 + 26);
    s.glow = base;
    final leftOfCamera = cx < 270;
    // A house of two floors gets its front in two parts, which keeps the
    // sorting of doors and windows simple.
    final floor = ht > 70 ? ht / 2 : ht;
    faceS(s, x0, x1, y1, 0, floor, wall);
    if (floor < ht) faceS(s, x0, x1, y1, floor, ht, wall);
    if (leftOfCamera) {
      faceE(s, x1, y0, y1, 0, ht, wall);
    } else {
      faceW(s, x0, y0, y1, 0, ht, wall);
    }

    // The roof: corrugated sheets with a wide overhang.
    const o = 7.0;
    final eaves = ht - 3, ridge = ht + rh;
    s.twoSided = true;
    s.glow = _moon + 0.25 * level;
    if (h[9] == 0) {
      final yc = (y0 + y1) / 2;
      s.quad(x0 - o, y1 + o, eaves, x1 + o, y1 + o, eaves, x1 + o, yc, ridge, x0 - o, yc, ridge, roof);
      s.quad(x0 - o, y0 - o, eaves, x1 + o, y0 - o, eaves, x1 + o, yc, ridge, x0 - o, yc, ridge, shade);
      final gx = leftOfCamera ? x1 : x0;
      s.glow = base;
      s.tri(gx, y0, ht, gx, y1, ht, gx, yc, ridge, wall);
    } else {
      s.quad(x0 - o, y0 - o, eaves, x0 - o, y1 + o, eaves, cx, y1 + o, ridge, cx, y0 - o, ridge, roof);
      s.quad(x1 + o, y0 - o, eaves, x1 + o, y1 + o, eaves, cx, y1 + o, ridge, cx, y0 - o, ridge, shade);
      s.glow = base;
      s.tri(x0, y1, ht, x1, y1, ht, cx, y1, ridge - 1, wall);
    }
    s.twoSided = false;

    // Door and windows.
    final yf = y1 + 0.5;
    final off = (n % 3 - 1) * w * 0.06;
    s.bias = decalBias(0, floor, 0, 26);
    if (level > 0.5 && n.isEven) {
      // Somebody has thrown the door open.
      s.glow = level * 0.9;
      faceS(s, cx + off - 7, cx + off + 7, yf, 0, 26, _doorOpen);
      s.glow = base;
    } else {
      faceS(s, cx + off - 7, cx + off + 7, yf, 0, 26, _door);
    }
    if (!candle) _window(s, cx - w * 0.32 - 11, cx - w * 0.32 + 11, yf, 15, 31, level, 0, base, 0, floor);
    _window(s, cx + w * 0.32 - 11, cx + w * 0.32 + 11, yf, 15, 31, level, 0, base, 0, floor);
    if (floor < ht) {
      for (var k = -1; k <= 1; k++) {
        _window(s, cx + k * w * 0.3 - 10, cx + k * w * 0.3 + 10, yf, ht - 29, ht - 13, level, 0, base, floor, ht);
      }
    }
    // A window in the side wall that the camera can see.
    final ys = (y0 + y1) / 2;
    s.bias = decalBias(0, ht, ht - 31, ht - 15);
    s.glow = level > 0.5 ? level : base;
    if (leftOfCamera) {
      faceE(s, x1 + 0.5, ys - 10, ys + 10, ht - 31, ht - 15, level > 0.5 ? _windowOn : _windowOff);
    } else {
      faceW(s, x0 - 0.5, ys - 10, ys + 10, ht - 31, ht - 15, level > 0.5 ? _windowOn : _windowOff);
    }
    s.bias = 0;

    // The houses on the street have a verandah.
    if (n < 7 && h[9] == 0) {
      s.glow = _moon + 0.25 * level;
      s.twoSided = true;
      s.quad(
        cx - 36,
        y1,
        floor - 6,
        cx + 36,
        y1,
        floor - 6,
        cx + 36,
        y1 + 22,
        floor - 14,
        cx - 36,
        y1 + 22,
        floor - 14,
        roof,
      );
      s.twoSided = false;
      s.glow = base;
      s.ribbon(cx - 33, y1 + 20, 0, cx - 33, y1 + 20, floor - 14, 2, _woodLight);
      s.ribbon(cx + 33, y1 + 20, 0, cx + 33, y1 + 20, floor - 14, 2, _woodLight);
    }
    if (level > 0.02) {
      s.glow = 1;
      s.alpha = level;
      s.bias = -8;
      s.disc(cx, y1 + 4, 22, w * 0.36, _houseHalo, edge: _clear, sides: 6, squash: 0.62);
      s.alpha = 1;
      s.bias = 0;
    }
    s.glow = 0;
  }

  // The neighbours' walls along the street: x0, x1, height, colour.
  static const List<List<double>> _walls = [
    [-1100, -800, 50, 0],
    [-720, -540, 50, 0],
    [-540, -372, 56, 1],
    [-288, -14, 56, 1],
    [554, 748, 54, 2],
    [832, 1110, 54, 2],
    [1110, 1500, 48, 3],
  ];
  static const List<Color> _streetWallColours = [
    Color(0xFF8E8A96),
    Color(0xFFCDB58A),
    Color(0xFFB9A0A0),
    Color(0xFF9CB0A4),
  ];

  void _streetWalls(Scene3 s) {
    for (final w in _walls) {
      final cx = (w[0] + w[1]) / 2;
      litAt(s, cx, 20, _moon);
      final c = _streetWallColours[w[3].toInt()];
      // Only the top and the face towards the neighbour's yard can be seen.
      faceS(s, w[0], w[1], -1, 0, w[2], c);
      faceUp(s, w[0], w[1], -11, -1, w[2], c);
    }
    // Their gates.
    litAt(s, -330, 20, _moon);
    faceS(s, -372, -288, -5, 0, 50, const Color(0xFF7D3038));
    litAt(s, 790, 20, _moon);
    faceS(s, 748, 832, -5, 0, 50, const Color(0xFF34507E));
    litAt(s, -760, 20, _moon);
    faceS(s, -800, -720, -5, 0, 46, const Color(0xFF3F6A5A));
  }

  // ── Kiosk ─────────────────────────────────────────────────────────────────

  void _kioskModel(Scene3 s, double level, double time) {
    const x = kioskX, y = kioskY;
    final base = _moon + 0.3 * level;
    // The lantern inside lights the front a little; the roof stays dark.
    s.lightFixed(0.3);
    s.glow = base;
    faceS(s, x - 22, x + 22, y, 0, 30, _kiosk);
    s.lightFixed(0.12);
    faceE(s, x + 22, y - 30, y, 0, 30, _kiosk);
    faceUp(s, x - 24, x + 24, y - 32, y + 2, 30.5, _rust);
    s.twoSided = true;
    s.quad(x - 25, y, 31, x + 25, y, 31, x + 25, y + 19, 24, x - 25, y + 19, 24, _rust);
    s.twoSided = false;
    s.lightFixed(0.3);
    s.ribbon(x - 24, y + 18, 0, x - 24, y + 18, 24, 1.6, _woodLight);
    s.ribbon(x + 24, y + 18, 0, x + 24, y + 18, 24, 1.6, _woodLight);
    s.box(x + 42, y + 12, 6, 24, 6, 1.6, _woodLight);
    // The hatch. The keeper's little lantern burns all night.
    final lantern = 0.5 + 0.08 * math.sin(time * 8.3) * math.sin(time * 3.1);
    s.glow = math.max(lantern, level);
    s.bias = decalBias(0, 30, 12, 26);
    faceS(s, x - 16, x + 16, y + 0.4, 12, 26, level > 0.5 ? const Color(0xFFFFE9A8) : const Color(0xFF8A5A30));
    s.bias = decalBias(0, 30, 12, 26) - 3;
    for (var i = 0; i < 4; i++) {
      // Things for sale on the shelf.
      faceS(s, x - 14 + i * 7.5, x - 9 + i * 7.5, y + 0.8, 13, 18 + (i & 1) * 2, _goods[i]);
    }
    s.glow = 1;
    s.bias = decalBias(0, 30, 12, 26) - 6;
    s.disc(
      x + 12,
      y + 1,
      21,
      6.5 + math.sin(time * 9) * 0.5,
      const Color(0x70FF9A3D),
      edge: const Color(0x00FF9A3D),
      sides: 6,
    );
    s.disc(x + 12, y + 1, 21, 1.5, const Color(0xFFFFD45A), sides: 5);
    s.bias = 0;
    final l = lamps[bulbKiosk];
    bulb(s, l[0], l[1], l[2], 2.6, level, _bulbOn, _bulbOff, _bulbHalo, 13);
  }

  static const List<Color> _goods = [Color(0xFFD9483B), Color(0xFFF2C230), Color(0xFF2E9E62), Color(0xFF4FA3D9)];

  // ── Power poles ───────────────────────────────────────────────────────────

  void _streetBulb(Scene3 s, double x, double level, int lampIndex) {
    final l = lamps[lampIndex];
    litAt(s, x, poleY + 30, _moon);
    bulb(s, l[0], l[1], l[2], 3.4, level, _bulbOn, _bulbOff, _bulbHalo, 22);
  }

  void _pole(Scene3 s, double x, int lampIndex) {
    litAt(s, x, poleY + 30, _moon);
    s.cyl(x, poleY, 0, 4, 3, poleHigh, _wood, sides: 6, caps: false);
    s.box(x, poleY, poleHigh - 8, 3.5, 58, 3.5, _wood);
    for (var k = -1; k <= 1; k++) {
      final top = k == 0 ? poleHigh + 5 : poleHigh - 1;
      s.ribbon(x, poleY + k * 25, top - 6, x, poleY + k * 25, top, 3, _ceramic);
    }
    // The street lamp, on an arm over the road.
    final l = lamps[lampIndex];
    s.ribbon(x, poleY, 108, l[0] - 4, l[1], 122, 1.8, _metal);
    s.box(l[0], l[1], 122, 12, 7, 2.5, _metal);
  }

  static const double _trafoY = poleY + 4 + transformerDeep / 2;

  void _transformer(Scene3 s) {
    const x = poleX, y = _trafoY, z = transformerZ;
    litAt(s, x, y + 30, _moon + 0.03);
    s.box(x, y, z - 1.5, 34, 22, 3, _woodLight);
    s.ribbon(x - 15, y + 9, z - 2, x, poleY + 3, z - 24, 2, _woodLight);
    s.ribbon(x + 15, y + 9, z - 2, x, poleY + 3, z - 24, 2, _woodLight);
    s.box(x, y, z + transformerHigh / 2, transformerWide, transformerDeep, transformerHigh, _trafo);
    // Cooling fins on both sides and ribs down the front.
    s.box(x - transformerWide / 2 - 2.5, y, z + 17, 5, 13, 26, _trafoDark);
    s.box(x + transformerWide / 2 + 2.5, y, z + 17, 5, 13, 26, _trafoDark);
    s.bias = decalBias(z, z + transformerHigh, z + 4, z + 28);
    const front = y + transformerDeep / 2 + 0.4;
    faceS(s, x - 11.5, x - 7, front, z + 4, z + 31, _trafoDark);
    faceS(s, x + 7, x + 11.5, front, z + 4, z + 31, _trafoDark);
    faceS(s, x - 4, x + 4, front, z + 13, z + 22, _warning);
    s.bias = 0;
    s.box(x, y, z + transformerHigh + 1, transformerWide + 2, transformerDeep + 2, 2, _trafoDark);
    for (var k = -1; k <= 1; k++) {
      s.cyl(x + k * 8, y, z + transformerHigh + 2, 2, 1.3, 7, _ceramic, sides: 5, caps: false);
      s.ribbon(x + k * 8, y, z + transformerHigh + 9, x, poleY + k * 25, poleHigh - 4, 0.8, _wire);
    }
  }

  /// What is left on the pole while the transformer is down in the yard:
  /// an empty platform and three loose leads swinging.
  void _brokenMount(Scene3 s, double time) {
    const x = poleX, y = _trafoY, z = transformerZ;
    litAt(s, x, y + 30, _moon + 0.03);
    s.push();
    s.translate(x, y, z - 1.5);
    s.rotateY(0.22);
    s.box(0, 0, 0, 30, 20, 3, _woodLight);
    s.pop();
    for (var k = -1; k <= 1; k++) {
      final swing = math.sin(time * 2.2 + k * 1.4) * 5;
      s.ribbon(x, poleY + k * 25, poleHigh - 4, x + k * 5 + swing * 0.4, poleY + k * 18 + 6, poleHigh - 26, 0.9, _wire);
      s.ribbon(
        x + k * 5 + swing * 0.4,
        poleY + k * 18 + 6,
        poleHigh - 26,
        x + k * 7 + swing,
        poleY + k * 14 + 9,
        poleHigh - 46,
        0.9,
        _wire,
      );
    }
  }

  void _span(
    Scene3 s,
    double xa,
    double ya,
    double za,
    double xb,
    double yb,
    double zb,
    double sag,
    double sway,
    int parts,
  ) {
    var px = xa, py = ya, pz = za;
    for (var i = 1; i <= parts; i++) {
      final t = i / parts;
      final belly = 4 * t * (1 - t);
      final x = xa + (xb - xa) * t, y = ya + (yb - ya) * t + sway * belly, z = za + (zb - za) * t - sag * belly;
      s.ribbon(px, py, pz, x, y, z, 0.9, _wire);
      px = x;
      py = y;
      pz = z;
    }
  }

  /// The dead wires: three along the street from pole to pole, and thin
  /// drops to the houses. They swing a little in the night air.
  void _wires(Scene3 s, double time) {
    const spacing = 660.0;
    for (var i = -2; i < 2; i++) {
      final xa = poleX + i * spacing, xb = xa + spacing;
      final outer = i == -2 || i == 1;
      litAt(s, (xa + xb) / 2, poleY + 40, _moon);
      for (var k = -1; k <= 1; k++) {
        if (outer && k == 0) continue;
        final z = k == 0 ? poleHigh + 5 : poleHigh - 1;
        _span(
          s,
          xa,
          poleY + k * 25,
          z,
          xb,
          poleY + k * 25,
          z,
          15 + k * 2.0,
          math.sin(time * 0.7 + i * 1.3 + k) * 3,
          outer ? 2 : 4,
        );
      }
    }
    final sway = math.sin(time * 0.9) * 2;
    litAt(s, 420, -60, _moon);
    _span(s, poleX, poleY + 25, poleHigh - 3, 437, -6, 79, 9, sway, 3);
    s.ribbon(437, -6, 71, 437, -6, 79.5, 1.6, _metal);
    _span(s, poleX, poleY - 25, poleHigh - 3, 318, -196, 50, 7, -sway, 2);
    _span(s, poleX, poleY - 25, poleHigh - 3, 500, -192, 46, 7, sway, 2);
  }

  // ── Trees ─────────────────────────────────────────────────────────────────

  void _mango(Scene3 s, List<double> t, int n, double time) {
    final x = t[0], y = t[1], r = t[2], h = t[3];
    litAt(s, x, y + 20, _moon);
    // Three lumps of leaves that lean with the wind.
    final sway = math.sin(time * 0.8 + n * 1.9) * 2.2, sway2 = math.sin(time * 1.1 + n) * 1.6;
    s.ball(x + sway, y, h + r * 0.5, r, r * 0.92, r * 0.6, _greens[n % 3], sides: 7, rings: 3);
    s.ball(
      x + r * 0.5 + sway2,
      y - r * 0.28,
      h + r * 0.82,
      r * 0.62,
      r * 0.6,
      r * 0.46,
      _greens[(n + 1) % 3],
      sides: 5,
      rings: 3,
    );
    s.ball(
      x - r * 0.48 + sway2,
      y + r * 0.36,
      h + r * 0.36,
      r * 0.66,
      r * 0.6,
      r * 0.44,
      _greens[(n + 2) % 3],
      sides: 5,
      rings: 3,
    );
  }

  void _palm(Scene3 s, List<double> t, int n, double time) {
    final h = t[2];
    litAt(s, t[0], t[1] + 20, _moon);
    s.push();
    s.translate(t[0], t[1], 0);
    s.rotateY(t[3] + math.sin(time * 0.6 + n * 2.3) * 0.012);
    s.cyl(0, 0, 0, 4, 2.6, h, _palmTrunk, sides: 5, caps: false);
    s.twoSided = true;
    const count = 7;
    for (var i = 0; i < count; i++) {
      final a = i * 2 * math.pi / count + n * 0.7;
      final c = math.cos(a), sn = math.sin(a);
      // Each frond rises, then droops; the tips nod.
      final reach = 34.0 + (i * 5 % 3) * 5;
      final nod = math.sin(time * 1.3 + i * 1.7 + n) * 2.5;
      final mx = c * reach * 0.55, my = sn * reach * 0.55, mz = h + 9;
      final colour = i.isEven ? _frond : _frondDark;
      s.tri(0, 0, h, mx - sn * 5, my + c * 5, mz, mx + sn * 5, my - c * 5, mz, colour);
      s.tri(mx - sn * 5, my + c * 5, mz, mx + sn * 5, my - c * 5, mz, c * reach, sn * reach, h - 8 + nod, colour);
    }
    s.twoSided = false;
    s.pop();
  }

  // ── A parked car ──────────────────────────────────────────────────────────

  void _carModel(Scene3 s) {
    litAt(s, carX, carY + 20, _moon);
    s.push();
    s.translate(carX, carY, 0);
    s.rotateZ(-math.pi / 2 + 0.06);
    for (var i = 0; i < 4; i++) {
      s.ball((i & 1) == 0 ? -14 : 14, (i & 2) == 0 ? -9.5 : 9.5, 4.6, 4.6, 2.2, 4.6, _tyre, sides: 5, rings: 3);
    }
    s.box(0, 0, 8.5, 46, 19, 8, _car);
    s.box(-3, 0, 15.5, 24, 17, 6, _carGlass);
    s.box(-3, 0, 19, 22, 17.4, 1.4, _car);
    s.pop();
  }

  // ── Neighbours ────────────────────────────────────────────────────────────

  static const List<Color> _shirts = [
    Color(0xFFE5405A),
    Color(0xFF3C7BD0),
    Color(0xFFF2C230),
    Color(0xFF2E9E62),
    Color(0xFFE8792B),
  ];
  static const Color _skin = Color(0xFF7A4E33);

  /// When the light comes back the neighbours come out of their doors and
  /// jump for joy with their arms in the air. [joy] is 0 to 1.
  void _people(Scene3 s, double time, double joy) {
    for (var n = 0; n < neighbours.length; n++) {
      final p = neighbours[n];
      final size = p[3] * joy;
      final beat = time * (6.5 + n % 3) + n * 1.9;
      final hop = math.sin(beat).abs() * 7 * joy;
      // Squash on landing, stretch in the air.
      final stretch = 0.9 + 0.2 * math.sin(beat).abs();
      s.lightFrom(p[0], p[1]);
      s.glow = 0.35 * joy;
      s.push();
      s.translate(p[0], p[1], hop);
      s.scale(size * (2 - stretch), size * (2 - stretch), size * stretch);
      s.cyl(0, 0, 0, 5, 6.5, 24, _shirts[p[2].toInt()], sides: 5, caps: false);
      s.ball(0, 0, 30, 6.5, 6.5, 6.5, _skin, sides: 5, rings: 3);
      final wave = math.sin(beat * 1.7) * 3;
      s.ribbon(-6, 0, 20, -10 + wave, 0, 34, 2.6, _skin);
      s.ribbon(6, 0, 20, 10 + wave, 0, 34, 2.6, _skin);
      s.pop();
    }
    s.glow = 0;
  }

  // ── Fireflies ─────────────────────────────────────────────────────────────

  static const List<List<double>> _flies = [
    [-90, 250],
    [-60, 520],
    [-130, 690],
    [-240, 620],
    [610, 130],
    [700, 240],
    [620, 820],
    [590, 480],
    [120, -152],
    [520, -150],
    [-40, -20],
    [585, -20],
  ];

  void _fireflies(Scene3 s, double time) {
    s.glow = 1;
    for (var i = 0; i < _flies.length; i++) {
      final f = _flies[i];
      final blink = math.sin(time * 1.4 + i * 2.4);
      if (blink <= 0) continue;
      s.alpha = blink * blink;
      final x = f[0] + math.sin(time * 0.5 + i * 1.3) * 16, y = f[1] + math.cos(time * 0.37 + i * 2.1) * 12;
      s.disc(
        x,
        y,
        16 + 8 * math.sin(time * 0.9 + i),
        4.5,
        const Color(0x55D8FF7A),
        edge: const Color(0x00D8FF7A),
        sides: 4,
      );
      s.disc(x, y, 16 + 8 * math.sin(time * 0.9 + i), 1.4, _firefly, sides: 3);
    }
    s.alpha = 1;
    s.glow = 0;
  }
}
