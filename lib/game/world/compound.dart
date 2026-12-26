import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../render3d/scene3.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'kit.dart';
import 'layout.dart';
import 'mains.dart';

/// The models of the compound itself: walls, gate, and everything the family
/// keeps in the yard.
class Compound {
  Compound() {
    for (var k = 0; k < 2; k++) {
      for (var i = 0; i < festoonPerString; i++) {
        final t = (i + 0.5) / festoonPerString;
        final o = (k * festoonPerString + i) * 3;
        festoon[o] = festoonX(k, t);
        festoon[o + 1] = festoonY(t);
        festoon[o + 2] = festoonZ(t) - 3;
      }
    }
  }

  /// Where every coloured bulb hangs: x, y, z for each, the left string
  /// first.
  final Float32List festoon = Float32List(festoonPerString * 2 * 3);

  static double festoonX(int k, double t) => k == 0
      ? gateX - gateHalf - 7 + (-6 - (gateX - gateHalf - 7)) * t
      : gateX + gateHalf + 7 + (b.worldWidth + 6 - (gateX + gateHalf + 7)) * t;
  static double festoonY(double t) => -6 + (festoonEndY + 6) * t;
  static double festoonZ(double t) =>
      gatePillarHigh + 4 + (festoonEndZ - gatePillarHigh - 4) * t - festoonSag * 4 * t * (1 - t);

  // ── Colours ───────────────────────────────────────────────────────────────
  static const Color _plaster = Color(0xFFB98F66);
  static const Color _plasterLight = Color(0xFFC59B70);
  static const Color _dado = Color(0xFF7E5848);
  static const Color _cope = Color(0xFFD6C2A0);
  static const Color _damp = Color(0x4D4A3A40);
  static const Color _moss = Color(0x80456B4A);
  static const Color _blocks = Color(0xFF8C8894);
  static const Color _gate = Color(0xFF2C7D7A);
  static const Color _gateFrame = Color(0xFF1C4F55);
  static const Color _gateTrim = Color(0xFFE0B64A);
  static const Color _steel = Color(0xFF6A5A54);
  static const Color _wood = Color(0xFF6B4C36);
  static const Color _tank = Color(0xFF2F74B8);
  static const Color _tankDark = Color(0xFF245C96);
  static const Color _tankLid = Color(0xFF1B3554);
  static const Color _wire = Color(0xFF454A66);
  static const Color _kekeYellow = Color(0xFFF2B91D);
  static const Color _kekeDark = Color(0xFF22263A);
  static const Color _canopy = Color(0xFF2E3350);
  static const Color _tyre = Color(0xFF1B1D2A);
  static const Color _glass = Color(0xFF7FB6D8);
  static const Color _seat = Color(0xFF7A2F3A);
  static const Color _chairBlue = Color(0xFF3C7BD0);
  static const Color _chairWhite = Color(0xFFE6E8F2);
  static const Color _soil = Color(0xFF3B2B30);
  static const Color _clay = Color(0xFFB5603F);
  static const Color _leaf = Color(0xFF3F8A52);
  static const Color _leafDark = Color(0xFF2C6B45);
  static const Color _leafLight = Color(0xFF7BB661);
  static const Color _poleMetal = Color(0xFF596080);
  static const Color _flame = Color(0xFFFFD45A);
  static const Color _flameHalo = Color(0x70FFC54A);
  static const Color _clearWarm = Color(0x00FFC54A);
  static const Color _moth = Color(0xFFEDE6C8);
  static const Color _bulbOff = Color(0xFF8C93B0);
  static const Color _bulbOn = Color(0xFFFFF3C4);
  static const Color _bulbHalo = Color(0x99FFD45A);

  /// Everything here that never moves, recorded once (see [Mesh3]).
  final Mesh3 _still = Mesh3();

  void build(Scene3 s, SimView v, Mains m, double gust) {
    if (!s.replay(_still)) {
      s.record(_still);
      _walls(s);
      _gateModel(s);
      _tankModel(s);
      _keke(s);
      _seats(s);
      _potsAndBuckets(s);
      s.endRecord();
      s.replay(_still);
    }
    _washing(s, v.time, gust);
    _plants(s, v.time);
    _smallLamps(s, v.time);
    _mainsLamps(s, m, v.time);
    _festoonModel(s, m, v.time, v.settings.calm);
    s.resetMaterial();
  }

  // ── Walls ─────────────────────────────────────────────────────────────────

  static const double _dadoHigh = 16;
  static const double _top = wallHigh + copeHigh;

  void _walls(Scene3 s) {
    const w = b.worldWidth, h = b.worldHeight;
    s.lightPerVertex();
    s.glow = 0.05;

    // The far wall, in short panels so that light falls on it smoothly.
    const panel = (gateX - gateHalf - 7 + 6) / 4;
    for (var i = 0; i < 8; i++) {
      final xa = i < 4 ? -6 + i * panel : gateX + gateHalf + 7 + (i - 4) * panel;
      final xb = xa + panel;
      faceS(s, xa, xb, 0, 0, _dadoHigh, _dado);
      faceS(s, xa, xb, 0, _dadoHigh, wallHigh, _plaster);
      faceS(s, xa, xb, 1.5, wallHigh, _top, _cope);
      faceUp(s, xa, xb, -wallThick - 1.5, 1.5, _top, _cope);
    }
    // The side walls: the camera sees their inner faces.
    const side = h / 10;
    for (var i = 0; i < 10; i++) {
      final ya = i * side, yb = ya + side;
      faceE(s, 0, ya, yb, 0, _dadoHigh, _dado);
      faceE(s, 0, ya, yb, _dadoHigh, wallHigh, _plaster);
      faceUp(s, -wallThick - 1.5, 1.5, ya, yb, _top, _cope);
      faceW(s, w, ya, yb, 0, _dadoHigh, _dado);
      faceW(s, w, ya, yb, _dadoHigh, wallHigh, _plaster);
      faceUp(s, w - 1.5, w + wallThick + 1.5, ya, yb, _top, _cope);
    }
    faceS(s, -wallThick, 0, h, 0, _top, _plaster);
    faceS(s, w, w + wallThick, h, 0, _top, _plaster);

    // Pillars.
    for (final x in const [-6.0, 103.0, 437.0, w + 6]) {
      s.block(x, -6, 0, 16, 16, 71, _plasterLight, top: _cope);
    }
    s.block(gateX - gateHalf - 7, -6, 0, 17, 17, gatePillarHigh, _plasterLight, top: _cope);
    s.block(gateX + gateHalf + 7, -6, 0, 17, 17, gatePillarHigh, _plasterLight, top: _cope);
    for (var y = 160.0; y <= h; y += 160) {
      final cy = y > h - 8 ? h - 8 : y;
      s.block(-6, cy, 0, 16, 16, 71, _plasterLight, top: _cope);
      s.block(w + 6, cy, 0, 16, 16, 71, _plasterLight, top: _cope);
    }

    // The near side is only a kerb, so the yard is never hidden.
    for (var i = 0; i < 4; i++) {
      s.block(w / 8 + i * w / 4, h + 6, 0, w / 4, wallThick, 10, _plaster, top: _cope);
    }

    // Wear: damp streaks under the coping, moss at the foot, a patch where
    // the plaster has fallen off the blocks.
    for (final d in _farWear) {
      s.bias = d[3] <= _dadoHigh ? decalBias(0, _dadoHigh, d[2], d[3]) : decalBias(_dadoHigh, wallHigh, d[2], d[3]);
      faceS(s, d[0], d[1], 0.4, d[2], d[3], d[3] <= _dadoHigh ? _moss : (d[4] > 0 ? _blocks : _damp));
    }
    for (final d in _sideWear) {
      s.bias = d[4] <= _dadoHigh ? decalBias(0, _dadoHigh, d[3], d[4]) : decalBias(_dadoHigh, wallHigh, d[3], d[4]);
      final colour = d[4] <= _dadoHigh ? _moss : (d[5] > 0 ? _blocks : _damp);
      if (d[0] == 0) {
        faceE(s, 0.4, d[1], d[2], d[3], d[4], colour);
      } else {
        faceW(s, w - 0.4, d[1], d[2], d[3], d[4], colour);
      }
    }
    s.bias = 0;
  }

  // Far wall: x0, x1, z0, z1, 1 for bare blocks.
  static const List<List<double>> _farWear = [
    [20, 31, 30, 64, 0],
    [36, 41, 44, 64, 0],
    [118, 172, 0, 9, 0],
    [150, 160, 38, 64, 0],
    [352, 366, 34, 64, 0],
    [455, 486, 28, 50, 1],
    [470, 530, 0, 11, 0],
    [498, 506, 40, 64, 0],
  ];

  // Side walls: 0 left or 1 right, y0, y1, z0, z1, 1 for bare blocks.
  static const List<List<double>> _sideWear = [
    [0, 196, 208, 30, 64, 0],
    [0, 236, 300, 0, 10, 0],
    [0, 520, 556, 26, 52, 1],
    [0, 590, 598, 36, 64, 0],
    [0, 830, 842, 30, 64, 0],
    [1, 110, 122, 34, 64, 0],
    [1, 380, 460, 0, 10, 0],
    [1, 505, 513, 42, 64, 0],
    [1, 700, 742, 24, 48, 1],
    [1, 870, 880, 30, 64, 0],
  ];

  void _gateModel(Scene3 s) {
    litAt(s, gateX, 24);
    const y = -5.0;
    for (var side = -1; side <= 1; side += 2) {
      final xa = side < 0 ? gateX - gateHalf : gateX + 0.6, xb = side < 0 ? gateX - 0.6 : gateX + gateHalf;
      final cx = (xa + xb) / 2;
      // A solid sheet below, bars above so the street shows through.
      faceS(s, xa, xb, y, 2, 42, _gate);
      s.box(cx, y, 43, xb - xa, 2.6, 3, _gateFrame);
      s.box(cx, y, 66, xb - xa, 2.6, 3, _gateFrame);
      for (var k = 0; k < 6; k++) {
        final x = xa + 4 + k * (xb - xa - 8) / 5;
        s.ribbon(x, y, 44, x, y, 65, 1.7, _gateFrame);
        s.ribbon(x, y, 67, x, y, 72, 1.7, _gateTrim, end: _gateFrame);
      }
      // A sun pressed into the sheet.
      s.bias = decalBias(2, 42, 8, 34);
      s.quad(cx - 13, y + 0.5, 21, cx, y + 0.5, 34, cx + 13, y + 0.5, 21, cx, y + 0.5, 8, _gateTrim);
      s.bias = 0;
    }
    s.box(gateX, y + 1.6, 40, 5, 2, 6, _gateFrame);
  }

  // ── Water tank ────────────────────────────────────────────────────────────

  static const double tankX = 48, tankY = 40;

  /// Where the tap drips.
  static const double tapX = 77, tapY = 53, tapZ = 20;

  void _tankModel(Scene3 s) {
    const x = tankX, y = tankY;
    litAt(s, x + 8, y + 26);
    for (var i = 0; i < 4; i++) {
      final lx = x + ((i & 1) == 0 ? -15 : 15), ly = y + ((i & 2) == 0 ? -15 : 15);
      s.ribbon(lx, ly, 0, lx, ly, 46, 3, _steel);
    }
    s.ribbon(x - 15, y + 15, 6, x + 15, y + 15, 40, 1.6, _steel);
    s.ribbon(x + 15, y + 15, 6, x - 15, y + 15, 40, 1.6, _steel);
    s.block(x, y, 46, 40, 40, 3, _wood);
    s.cyl(x, y, 49, 19, 19, 34, _tank, sides: 10, caps: false);
    s.cyl(x, y, 58, 20.2, 20.2, 3, _tankDark, sides: 10, caps: false);
    s.cyl(x, y, 70, 20.2, 20.2, 3, _tankDark, sides: 10, caps: false);
    s.cyl(x, y, 83, 19, 9, 7, _tank, sides: 10, caps: false);
    s.cyl(x, y, 90, 8, 7, 3.5, _tankLid, sides: 8);
    // The pipe down to the tap.
    s.ribbon(x + 16, y + 12, 50, tapX - 6, tapY, 50, 1.8, _poleMetal);
    s.ribbon(tapX - 6, tapY, 50, tapX - 6, tapY, tapZ + 2, 1.8, _poleMetal);
    s.ribbon(tapX - 6, tapY, tapZ + 2, tapX, tapY, tapZ, 2.4, _gateTrim);
  }

  // ── Washing line ──────────────────────────────────────────────────────────

  // The line runs from the far wall to the left wall across the corner by
  // the tank. All of it stays behind the play line (y 84): washing must
  // never hang in front of the place where enemies climb in.
  static const double _lineAx = 2, _lineAy = 76, _lineBx = 206, _lineBy = -4, _lineZ = 71, _lineSag = 8;

  // Each: place along the line 0..1, width, drop, kind (0 wrapper, 1 shirt,
  // 2 shorts, 3 small things), colour, second colour.
  static const List<List<double>> _clothes = [
    [0.12, 28, 30, 0, 0, 1],
    [0.265, 17, 20, 1, 2, 2],
    [0.38, 14, 15, 2, 3, 3],
    [0.52, 30, 31, 0, 4, 5],
    [0.66, 17, 20, 1, 6, 2],
    [0.77, 9, 9, 3, 2, 2],
    [0.88, 20, 24, 0, 7, 2],
  ];
  static const List<Color> _cloth = [
    Color(0xFF2F5FC4),
    Color(0xFFF2C230),
    Color(0xFFEDEFF7),
    Color(0xFFD9483B),
    Color(0xFFE8792B),
    Color(0xFF7B3FA6),
    Color(0xFF2E9E62),
    Color(0xFFE56FA0),
  ];

  void _washing(Scene3 s, double time, double gust) {
    const dx = _lineBx - _lineAx, dy = _lineBy - _lineAy;
    final len = math.sqrt(dx * dx + dy * dy);
    final ux = dx / len, uy = dy / len;
    // Sideways for the clothes: towards the yard.
    final nx = -uy, ny = ux < 0 ? -ux : ux;
    final breeze = math.sin(time * 0.9) * 0.8;

    // Two short sticks hold the line above the walls.
    litAt(s, 60, 60, 0.06);
    s.ribbon(_lineAx, _lineAy, wallHigh, _lineAx, _lineAy, _lineZ + 1, 2, _wood);
    s.ribbon(_lineBx, _lineBy, wallHigh, _lineBx, _lineBy, _lineZ + 1, 2, _wood);
    const parts = 7;
    var px = _lineAx, py = _lineAy, pz = _lineZ;
    for (var i = 1; i <= parts; i++) {
      final t = i / parts;
      final sway = breeze * 4 * t * (1 - t);
      final x = _lineAx + dx * t + nx * sway, y = _lineAy + dy * t + ny * sway;
      final z = _lineZ - _lineSag * 4 * t * (1 - t);
      s.ribbon(px, py, pz, x, y, z, 0.7, _wire);
      px = x;
      py = y;
      pz = z;
    }

    s.twoSided = true;
    for (final c in _clothes) {
      final t = c[0], half = c[1] / 2, drop = c[2];
      final kind = c[3].toInt();
      final colour = _cloth[c[4].toInt()], second = _cloth[c[5].toInt()];
      final bend = breeze * 4 * t * (1 - t);
      final cx = _lineAx + dx * t + nx * bend, cy = _lineAy + dy * t + ny * bend;
      final z = _lineZ - _lineSag * 4 * t * (1 - t) - 0.5;
      // The bottom swings further than the middle. A gust (the wave of
      // light passing) throws everything towards the wall for a moment.
      final swing =
          math.sin(time * 1.5 + t * 11) * (1.6 + drop * 0.07) +
          math.sin(time * 3.1 + t * 5) * 0.5 +
          gust * (7 + math.sin(time * 13 + t * 9) * 3.5);
      final mx = nx * swing * 0.35, my = ny * swing * 0.35;
      final ex = nx * swing, ey = ny * swing;
      litAt(s, cx + 12, cy + 14, 0.08);
      final ax = cx - ux * half, ay = cy - uy * half, bx = cx + ux * half, by = cy + uy * half;
      final zm = z - drop * 0.5, zb = z - drop;
      if (kind == 2) {
        // Shorts: a waist and two legs.
        s.quad(ax, ay, z, bx, by, z, bx + mx, by + my, zm, ax + mx, ay + my, zm, colour);
        final gx = ux * 1.2, gy = uy * 1.2;
        s.quad(
          ax + mx,
          ay + my,
          zm,
          cx - gx + mx,
          cy - gy + my,
          zm,
          cx - gx + ex,
          cy - gy + ey,
          zb,
          ax + ex,
          ay + ey,
          zb,
          colour,
        );
        s.quad(
          cx + gx + mx,
          cy + gy + my,
          zm,
          bx + mx,
          by + my,
          zm,
          bx + ex,
          by + ey,
          zb,
          cx + gx + ex,
          cy + gy + ey,
          zb,
          colour,
        );
        continue;
      }
      s.quad(ax, ay, z, bx, by, z, bx + mx, by + my, zm, ax + mx, ay + my, zm, colour);
      s.quad(
        ax + mx,
        ay + my,
        zm,
        bx + mx,
        by + my,
        zm,
        bx + ex,
        by + ey,
        zb,
        ax + ex,
        ay + ey,
        zb,
        kind == 0 ? second : colour,
      );
      if (kind == 0) {
        // A wrapper: the wide band of its pattern, and a hem.
        final zh = zb + drop * 0.12;
        final hx = mx + (ex - mx) * 0.76, hy = my + (ey - my) * 0.76;
        s.bias = -1.5;
        s.quad(ax + hx, ay + hy, zh, bx + hx, by + hy, zh, bx + ex, by + ey, zb, ax + ex, ay + ey, zb, colour);
        s.bias = 0;
      } else if (kind == 1) {
        // A shirt: two sleeves.
        s.tri(
          ax,
          ay,
          z,
          ax - ux * 6 + mx * 0.4,
          ay - uy * 6 + my * 0.4,
          z - 8,
          ax + mx * 0.3,
          ay + my * 0.3,
          z - 7,
          colour,
        );
        s.tri(
          bx,
          by,
          z,
          bx + ux * 6 + mx * 0.4,
          by + uy * 6 + my * 0.4,
          z - 8,
          bx + mx * 0.3,
          by + my * 0.3,
          z - 7,
          colour,
        );
      }
    }
    s.twoSided = false;
  }

  // ── The keke ──────────────────────────────────────────────────────────────

  static const double kekeX = 456, kekeY = 44;

  void _keke(Scene3 s) {
    litAt(s, kekeX, kekeY + 14);
    s.push();
    s.translate(kekeX, kekeY, 0);
    s.rotateZ(math.pi + 0.1);
    s.ball(22, 0, 6, 6, 2.6, 6, _tyre, sides: 6, rings: 3);
    s.ball(-17, -13.5, 6, 6, 2.6, 6, _tyre, sides: 6, rings: 3);
    s.ball(-17, 13.5, 6, 6, 2.6, 6, _tyre, sides: 6, rings: 3);
    s.box(-9, 0, 13.5, 36, 27, 13, _kekeYellow);
    s.box(15, 0, 12, 14, 15, 10, _kekeYellow);
    s.box(22.5, 0, 12.5, 3, 9, 7, _kekeDark);
    s.ball(24, 0, 17.5, 2, 2.6, 2.6, _bulbOn, sides: 5, rings: 3);
    s.twoSided = true;
    s.quad(21, -7, 17, 21, 7, 17, 12, 11, 38, 12, -11, 38, _glass);
    s.twoSided = false;
    s.box(-16, 0, 26, 4, 23, 12, _seat);
    s.box(4, 0, 21.5, 8, 10, 3, _seat);
    s.box(-26.5, 0, 29, 2, 27, 18, _canopy);
    s.box(-7, 0, 39.5, 41, 29, 3, _kekeYellow, top: _canopy);
    s.ribbon(12, -12, 20, 12, -12, 38, 1.8, _kekeDark);
    s.ribbon(12, 12, 20, 12, 12, 38, 1.8, _kekeDark);
    s.box(-9, -13.8, 15, 34, 0.7, 2.6, _kekeDark);
    s.box(-9, 13.8, 15, 34, 0.7, 2.6, _kekeDark);
    s.pop();
  }

  // ── Chairs and a table ────────────────────────────────────────────────────

  void _chair(Scene3 s, double x, double y, double turn, Color c) {
    s.push();
    s.translate(x, y, 0);
    s.rotateZ(turn);
    s.box(0, 0, 11.5, 12, 12, 1.6, c);
    s.box(-5.6, 0, 19.5, 1.6, 12, 14, c);
    s.box(0, -6.4, 16, 11, 1.4, 1.2, c);
    s.box(0, 6.4, 16, 11, 1.4, 1.2, c);
    for (var i = 0; i < 4; i++) {
      final lx = (i & 1) == 0 ? -5.0 : 5.0, ly = (i & 2) == 0 ? -5.0 : 5.0;
      s.ribbon(lx * 1.15, ly * 1.15, 0, lx, ly, 11, 1.5, c);
    }
    s.pop();
  }

  void _seats(Scene3 s) {
    litAt(s, 376, 56);
    _chair(s, 352, 52, 0.25, _chairBlue);
    _chair(s, 400, 50, math.pi - 0.3, _chairWhite);
    // The table, with a draughts board and two drinks.
    const tx = 376.0, ty = 46.0;
    s.cyl(tx, ty, 13, 10, 10, 1.6, _chairWhite, sides: 8);
    for (var i = 0; i < 3; i++) {
      final a = i * 2.1 + 0.4;
      s.ribbon(
        tx + math.cos(a) * 8,
        ty + math.sin(a) * 8,
        0,
        tx + math.cos(a) * 6,
        ty + math.sin(a) * 6,
        13,
        1.4,
        _chairWhite,
      );
    }
    s.box(tx - 1, ty + 1, 15.1, 9, 9, 1, _wood, top: const Color(0xFFE2D2A8));
    s.cyl(tx + 6.5, ty - 4, 14.6, 1.3, 1, 6, const Color(0xFF3F8A52), sides: 4);
    s.cyl(tx - 7, ty - 3, 14.6, 1.4, 1.6, 3, const Color(0xFFD9483B), sides: 4);
    // Spare chairs stacked against the wall.
    s.box(414, 13, 11.5, 12, 12, 1.6, _chairBlue);
    s.box(414, 13, 14.5, 12, 12, 1.6, _chairBlue);
    s.box(414, 13, 17.5, 12, 12, 1.6, _chairBlue);
    s.box(414, 7.6, 25, 12, 1.6, 15, _chairBlue);
  }

  // ── Pots, buckets, jerrycans ──────────────────────────────────────────────

  // Each: x, y, radius, height, kind of plant (0 broad leaves, 1 upright
  // blades, 2 a bush in flower), colour of the pot.
  static const List<List<double>> _pots = [
    [224, 14, 7, 10, 0, 0],
    [316, 14, 7, 10, 0, 0],
    [146, 12, 6, 8, 1, 1],
    [168, 13, 7, 9, 2, 2],
    [190, 12, 6, 8, 1, 0],
    [356, 9, 6, 8, 2, 1],
    [384, 9, 6, 8, 0, 2],
    [524, 72, 7, 10, 1, 0],
    [522, 18, 7, 10, 2, 1],
  ];
  static const List<Color> _potColours = [_clay, Color(0xFF2F74B8), Color(0xFFD8D2C4)];
  static const List<Color> _flowers = [Color(0xFFE5405A), Color(0xFFFFC53D), Color(0xFFF08BC0)];

  // Each: x, y, radius, height, colour, colour of what is inside.
  static const List<List<double>> _buckets = [
    [tapX, tapY, 7, 11, 0, 3],
    [128, 34, 7, 11, 1, 4],
    [108, 54, 13, 6, 2, 5],
    [300, 70, 6, 9, 0, 4],
  ];
  static const List<Color> _bucketColours = [
    Color(0xFFD9483B),
    Color(0xFF2E9E62),
    Color(0xFF8E9AB8),
    Color(0xFF4FA3D9),
    Color(0xFF1B2440),
    Color(0xFFDCE8F5),
  ];

  /// What grows in the pots: it sways, so it is built every frame.
  void _plants(Scene3 s, double time) {
    for (var n = 0; n < _pots.length; n++) {
      final p = _pots[n];
      final x = p[0], y = p[1], h = p[3];
      litAt(s, x, y + 10);
      final sway = math.sin(time * 1.3 + n * 1.7) * 1.2;
      switch (p[4].toInt()) {
        case 0:
          s.twoSided = true;
          for (var i = 0; i < 5; i++) {
            final a = i * 1.2566 + n;
            final c = math.cos(a), sn = math.sin(a);
            final reach = 11.0 + (i & 1) * 3;
            s.tri(
              x - sn * 2.6,
              y + c * 2.6,
              h + 3,
              x + sn * 2.6,
              y - c * 2.6,
              h + 3,
              x + c * reach + sway,
              y + sn * reach,
              h + 15 + (i & 1) * 5,
              i.isEven ? _leaf : _leafDark,
            );
          }
          s.twoSided = false;
        case 1:
          s.twoSided = true;
          for (var i = 0; i < 5; i++) {
            final a = i * 1.2566 + n;
            final bx = x + math.cos(a) * 2.5, by = y + math.sin(a) * 2.5;
            final tall = 15.0 + (i * 7 % 5) * 2.2;
            s.tri(
              bx - 1.8,
              by,
              h,
              bx + 1.8,
              by,
              h,
              bx + math.cos(a) * 3 + sway * 0.6,
              by + math.sin(a) * 3,
              h + tall,
              i.isEven ? _leafDark : _leafLight,
            );
          }
          s.twoSided = false;
        default:
          s.ball(x + sway * 0.3, y, h + 7, 8.5, 8.5, 7, _leafDark, sides: 6, rings: 3);
          s.bias = -6;
          for (var i = 0; i < 3; i++) {
            final a = i * 2.1 + n;
            s.disc(
              x + math.cos(a) * 5 + sway * 0.3,
              y + 3 + math.sin(a) * 3,
              h + 9 + i * 2.0,
              2.1,
              _flowers[(i + n) % 3],
              sides: 5,
            );
          }
          s.bias = 0;
      }
    }
  }

  void _potsAndBuckets(Scene3 s) {
    for (final p in _pots) {
      litAt(s, p[0], p[1] + 10);
      s.cyl(p[0], p[1], 0, p[2] * 0.72, p[2], p[3], _potColours[p[5].toInt()], sides: 6, top: _soil);
    }
    for (final k in _buckets) {
      litAt(s, k[0], k[1] + 8);
      s.cyl(
        k[0],
        k[1],
        0,
        k[2] * 0.78,
        k[2],
        k[3],
        _bucketColours[k[4].toInt()],
        sides: 7,
        top: _bucketColours[k[5].toInt()],
      );
    }
    // Yellow jerrycans by the tank.
    litAt(s, 84, 26);
    s.box(80, 24, 6, 7, 5.5, 12, _kekeYellow);
    s.box(81.5, 24, 12.8, 2, 2, 1.6, _kekeDark);
    s.box(91, 22, 6, 7, 5.5, 12, _kekeYellow);
    s.box(92.5, 22, 12.8, 2, 2, 1.6, _kekeDark);
  }

  // ── The two small lights that are always on ───────────────────────────────

  /// How big the flame is right now, about 1.
  static double flicker(double time, int n) =>
      1 +
      0.05 * math.sin(time * 11.3 + n * 2.0) +
      0.035 * math.sin(time * 23.7 + n) +
      0.03 * math.sin(time * 5.1 + n * 4.0);

  /// Height of the glowing part of small light [n].
  static double smallLampZ(int n) => n.isEven ? 30 : 37;

  /// Where the glowing part of small light [n] hangs, sideways from its pole.
  static double smallLampDx(int n) => n.isEven ? 8 : 0;

  void _smallLamps(Scene3 s, double time) {
    for (var n = 0; n < b.smallLights.length; n++) {
      final l = b.smallLights[n];
      final x = l[0], y = l[1];
      final f = flicker(time, n);
      s.resetMaterial();
      s.lightFixed(0.8);
      if (n.isEven) {
        // A hurricane lantern hanging from a hooked pole.
        s.cyl(x, y, 0, 1.7, 1.3, 45, _poleMetal, sides: 5, caps: false);
        s.ribbon(x, y, 45, x + 8, y, 43, 1.6, _poleMetal);
        s.push();
        s.translate(x + 8, y, 43);
        s.rotateY(math.sin(time * 1.1 + n) * 0.07);
        s.ribbon(0, 0, 0, 0, 0, -5, 0.8, _poleMetal);
        s.cyl(0, 0, -9, 3.4, 1.6, 4, const Color(0xFF3F6FB0), sides: 6);
        s.cyl(0, 0, -21, 4.4, 3.6, 4.5, const Color(0xFF3F6FB0), sides: 6);
        s.glow = 1;
        s.ball(0, 0, -13, 3.5, 3.5, 4.2, _flame, sides: 6, rings: 4);
        s.pop();
      } else {
        // A rechargeable lamp strapped to a thin pole.
        s.cyl(x, y, 0, 1.7, 1.4, 30, _poleMetal, sides: 5, caps: false);
        s.box(x, y, 31, 9, 6, 3, const Color(0xFF3A3F5C));
        s.box(x, y, 44.5, 9, 6, 2, const Color(0xFF3A3F5C));
        s.ribbon(x - 4, y, 45, x + 4, y, 48.5, 1.2, const Color(0xFF3A3F5C));
        s.glow = 1;
        s.box(x, y, 38, 8, 5, 11, const Color(0xFFFFF1C2));
      }
      final bx = x + smallLampDx(n), bz = smallLampZ(n);
      s.glow = 1;
      s.disc(bx, y, bz, 21 * f, _flameHalo, edge: _clearWarm);
      // Moths cannot leave it alone.
      for (var k = 0; k < 3; k++) {
        final a = time * (2.3 + 0.6 * k) * (k == 1 ? -1 : 1) + k * 2.1 + n;
        final r = 8 + 3.5 * math.sin(time * 1.3 + k * 1.9 + n);
        final flap = 0.35 + 0.65 * math.sin(time * 34 + k * 2.0).abs();
        s.glow = 0.9;
        s.disc(
          bx + math.cos(a) * r,
          y + math.sin(a) * r * 0.8,
          bz + 4 * math.sin(time * 2.7 + k * 1.7),
          1.5,
          _moth,
          sides: 4,
          squash: flap,
        );
      }
    }
    s.resetMaterial();
  }

  // ── Mains lamps ───────────────────────────────────────────────────────────

  void _mainsLamps(Scene3 s, Mains m, double time) {
    // A globe on each gate pillar.
    for (var i = 0; i < 2; i++) {
      final l = lamps[bulbGateLeft + i];
      litAt(s, l[0], 10);
      s.cyl(l[0], l[1], gatePillarHigh, 2.4, 2, 2.5, _gateFrame, sides: 5, caps: false);
      final level = m.level[bulbGateLeft + i];
      bulb(s, l[0], l[1], l[2], 5.2, level, _bulbOn, _bulbOff, _bulbHalo, 26, sides: 8);
      if (level > 0.9) {
        // The moths find the big lamps too.
        s.glow = 0.9;
        for (var k = 0; k < 2; k++) {
          final a = time * (2.6 + k) * (k == 0 ? 1 : -1) + i * 2.0;
          s.disc(
            l[0] + math.cos(a) * 11,
            l[1] + 3 + math.sin(a) * 6,
            l[2] + 3 * math.sin(time * 3.1 + k),
            1.5,
            _moth,
            sides: 4,
            squash: 0.35 + 0.65 * math.sin(time * 34 + k * 2.0).abs(),
          );
        }
      }
    }
    // Security lights on the side walls: a bulb under a tin shade.
    for (var i = 0; i < 4; i++) {
      final l = lamps[bulbWall + i];
      final wallX = l[0] < 100 ? -6.0 : b.worldWidth + 6;
      litAt(s, l[3], l[4]);
      s.ribbon(wallX, l[1], _top, wallX, l[1], l[2] + 8, 1.8, _poleMetal);
      s.ribbon(wallX, l[1], l[2] + 8, l[0], l[1], l[2] + 5, 1.8, _poleMetal);
      s.cyl(l[0], l[1], l[2] + 1.5, 6.5, 1.5, 4, const Color(0xFF3F6A5A), sides: 6, caps: false);
      bulb(s, l[0], l[1], l[2], 3, m.level[bulbWall + i], _bulbOn, _bulbOff, _bulbHalo, 24);
    }
  }

  static const List<Color> _party = [
    Color(0xFFFF5A4D),
    Color(0xFFFFD45A),
    Color(0xFF5BE38B),
    Color(0xFF5AB8FF),
    Color(0xFFFF8AD0),
  ];
  static const List<Color> _partyHalo = [
    Color(0x80FF5A4D),
    Color(0x80FFD45A),
    Color(0x805BE38B),
    Color(0x805AB8FF),
    Color(0x80FF8AD0),
  ];
  static const Color _partyOff = Color(0xFF6A6F8C);

  /// Two strings of coloured bulbs over the yard, from the gate to the side
  /// walls. They hang above head height and are almost unseen at night.
  void _festoonModel(Scene3 s, Mains m, double time, bool calm) {
    for (var k = 0; k < 2; k++) {
      litAt(s, k == 0 ? 100 : 440, 240, 0.04);
      var px = festoonX(k, 0), py = festoonY(0), pz = festoonZ(0);
      const parts = 8;
      for (var i = 1; i <= parts; i++) {
        final t = i / parts;
        final x = festoonX(k, t), y = festoonY(t), z = festoonZ(t);
        s.ribbon(px, py, pz, x, y, z, 0.6, _wire);
        px = x;
        py = y;
        pz = z;
      }
    }
    for (var n = 0; n < festoonPerString * 2; n++) {
      final o = n * 3;
      final sway = math.sin(time * 1.2 + n * 0.9) * 0.8;
      final x = festoon[o] + sway, y = festoon[o + 1], z = festoon[o + 2];
      var level = m.level[bulbFestoon + n].toDouble();
      // Lit bulbs twinkle a little, each in its own time.
      if (!calm && level > 0.9) level = 0.82 + 0.18 * math.sin(time * 4.2 + n * 2.4);
      s.lightFrom(x, y);
      bulb(s, x, y, z, 3.4, level, _party[n % 5], _partyOff, _partyHalo[n % 5], 15, sides: 5, offGlow: 0.02);
    }
  }
}
