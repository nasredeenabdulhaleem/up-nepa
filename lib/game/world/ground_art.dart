import 'dart:math' as math;
import 'dart:ui';

import '../balance.dart' as b;
import '../theme.dart';
import 'layout.dart';

/// Everything flat on the ground that never changes: the concrete yard with
/// its slabs, cracks and stains, the street, the gutter and the neighbours'
/// plots. It is drawn once into a [Picture] and replayed every frame through
/// the camera's ground transform.
class GroundArt {
  Picture? _picture;

  void draw(Canvas canvas) => canvas.drawPicture(_picture ??= _record());

  // Outside.
  static const Color earth = Color(0xFF6B5547);
  static const Color _scrub = Color(0xFF4A5E46);
  static const Color _road = Color(0xFF8B553F);
  static const Color _roadDust = Color(0xFF9C6C50);
  static const Color _track = Color(0x3D4A2418);
  static const Color _sand = Color(0xFF8E7458);
  static const Color _grass = Color(0xFF4E7A4C);
  static const Color _grassDark = Color(0xFF3C6444);
  static const Color _gutter = Color(0xFF1F2440);
  static const Color _gutterWater = Color(0xFF34466E);
  static const Color _concrete = Color(0xFF8E8C9C);
  static const Color _concreteDark = Color(0xFF6F6D80);
  static const Color _apron = Color(0xFF857F8E);
  static const Color _yardLeft = Color(0xFF7B6351);
  static const Color _yardRight = Color(0xFF756250);
  static const Color _soil = Color(0xFF4A3836);
  static const Color _shadow = Color(0x38080A20);

  // The yard.
  static const Color _joint = Color(0xFF2A3159);
  static const Color _jointLight = Color(0x2E8E98D8);
  static const Color _step = Color(0xFF4A5488);
  static const Color _stepEdge = Color(0xFF6A75AE);
  static const Color _crack = Color(0xFF232A50);
  static const Color _stain = Color(0x1A10142E);
  static const Color _wet = Color(0x3320284E);
  static const Color _worn = Color(0x0C9AA6E8);
  static const Color _chalk = Color(0x4DE8ECFF);
  static const Color _bed = Color(0xFF3A2C3C);

  final Paint _fill = Paint();
  final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Picture _record() {
    final recorder = PictureRecorder();
    final c = Canvas(recorder);
    final r = math.Random(41);
    _outside(c, r);
    _yard(c, r);
    _home(c, r);
    return recorder.endRecording();
  }

  void _rect(Canvas c, double l, double t, double r, double bottom, Color color) {
    _fill.color = color;
    c.drawRect(Rect.fromLTRB(l, t, r, bottom), _fill);
  }

  void _oval(Canvas c, double x, double y, double rx, double ry, Color color) {
    _fill.color = color;
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), _fill);
  }

  /// A lumpy patch: a stain, a bush seen from above, a shadow of leaves.
  void _blob(Canvas c, math.Random r, double x, double y, double rx, double ry, Color color) {
    final path = Path();
    const n = 9;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      final k = 0.7 + 0.45 * r.nextDouble();
      final px = x + math.cos(a) * rx * k, py = y + math.sin(a) * ry * k;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    _fill.color = color;
    c.drawPath(path, _fill);
  }

  /// A wandering line from (x, y): cracks and paths.
  void _wander(Canvas c, math.Random r, double x, double y, double angle, double step, int steps, double turn) {
    final path = Path()..moveTo(x, y);
    var a = angle;
    for (var i = 0; i < steps; i++) {
      a += (r.nextDouble() - 0.5) * turn;
      x += math.cos(a) * step;
      y += math.sin(a) * step;
      path.lineTo(x, y);
    }
    c.drawPath(path, _line);
  }

  void _stroke(Color color, double width) {
    _line
      ..color = color
      ..strokeWidth = width;
  }

  // ── Outside the walls ─────────────────────────────────────────────────────

  void _outside(Canvas c, math.Random r) {
    const left = -2600.0, right = 3140.0;
    _rect(c, left, -2400, right, 2000, earth);
    // Bush beyond the last houses.
    for (var i = 0; i < 26; i++) {
      _blob(c, r, -1500 + r.nextDouble() * 3500, -1300 + r.nextDouble() * 820, 60 + r.nextDouble() * 80, 40, _scrub);
    }
    // The neighbours' plots at the sides.
    _rect(c, left, -6, -wallThick, 2000, _yardLeft);
    _rect(c, b.worldWidth + wallThick, -6, right, 2000, _yardRight);

    // The street, with a lane leaving it.
    _rect(c, left, roadFar - 36, right, roadFar, _sand);
    _rect(c, left, gutterNear, right, -6, _sand);
    _rect(c, left, roadFar, right, roadNear, _road);
    _rect(c, laneLeft, -1400, laneRight, roadFar, _road);
    for (var i = 0; i < 44; i++) {
      // Dust blown over the edges, so they are not ruler straight.
      final x = -1100 + r.nextDouble() * 2700;
      _blob(
        c,
        r,
        x,
        i.isEven ? roadFar + 2 : roadNear - 3,
        26 + r.nextDouble() * 30,
        5 + r.nextDouble() * 5,
        _roadDust,
      );
    }
    _stroke(_track, 9);
    for (final y in const [-112.0, -80.0]) {
      final path = Path()..moveTo(left, y);
      for (var x = left; x <= right; x += 120) {
        path.lineTo(x, y + math.sin(x * 0.011 + y) * 4);
      }
      c.drawPath(path, _line);
    }
    const holes = [
      [118.0, -96.0, 20.0],
      [338.0, -72.0, 14.0],
      [486.0, -120.0, 17.0],
      [-205.0, -82.0, 22.0],
      [742.0, -102.0, 18.0],
      [960.0, -76.0, 15.0],
      [-520.0, -118.0, 16.0],
    ];
    for (final h in holes) {
      _blob(c, r, h[0], h[1], h[2] * 1.25, h[2] * 0.6, const Color(0xFF6E3F30));
      _blob(c, r, h[0] + 2, h[1], h[2] * 0.85, h[2] * 0.36, _gutterWater);
    }
    for (var i = 0; i < 40; i++) {
      // Stones.
      _oval(c, -1000 + r.nextDouble() * 2500, roadFar + 6 + r.nextDouble() * 80, 2.5, 1.6, const Color(0xFFB08A70));
    }

    // The gutter in front of every wall, with slabs laid over it at gates.
    _rect(c, left, gutterFar - 3, right, gutterNear + 3, _concrete);
    _rect(c, left, gutterFar, right, gutterNear, _gutter);
    _rect(c, left, gutterFar + 9, right, gutterNear - 3, _gutterWater);
    for (final x in const [gateX, -330.0, 790.0, -760.0]) {
      _rect(c, x - 66, gutterFar - 4, x + 66, gutterNear + 4, _concrete);
      _stroke(_concreteDark, 1.6);
      for (var k = -1; k <= 1; k++) {
        c.drawLine(Offset(x + k * 33, gutterFar - 4), Offset(x + k * 33, gutterNear + 4), _line);
      }
    }
    // Grass on the verges.
    for (var i = 0; i < 70; i++) {
      final x = -1100 + r.nextDouble() * 2700;
      final far = r.nextBool();
      final y = far ? roadFar - 6 - r.nextDouble() * 26 : gutterNear + 4 + r.nextDouble() * 14;
      _blob(c, r, x, y, 6 + r.nextDouble() * 9, 3 + r.nextDouble() * 3, r.nextBool() ? _grass : _grassDark);
    }

    // Concrete aprons round the houses, and the shadows they throw.
    for (final h in houses) {
      final x0 = h[0] - h[2] / 2, x1 = h[0] + h[2] / 2, y1 = h[1], y0 = h[1] - h[3];
      _rect(c, x0 - 9, y0 - 9, x1 + 9, y1 + 20, _apron);
      _rect(c, h[0] - 16, y1 + 20, h[0] + 16, y1 + 27, _concreteDark);
      final path = Path()
        ..moveTo(x1, y1)
        ..lineTo(x1 + h[4] * 0.42, y1 - h[4] * 0.3)
        ..lineTo(x1 + h[4] * 0.42, y0 - h[4] * 0.5)
        ..lineTo(x0 + h[4] * 0.3, y0 - h[4] * 0.5)
        ..lineTo(x0, y0)
        ..close();
      _fill.color = _shadow;
      c.drawPath(path, _fill);
    }

    // Left: a vegetable patch, a footpath and swept sand.
    _rect(c, -520, 505, -385, 690, _soil);
    _stroke(_grass, 5);
    for (var y = 520.0; y < 690; y += 22) {
      for (var x = -510.0; x < -392; x += 17) {
        c.drawLine(Offset(x, y), Offset(x + 7, y + 2), _line);
      }
    }
    _stroke(const Color(0x40C9A27E), 15);
    _wander(c, r, -30, 10, math.pi * 0.62, 60, 9, 0.5);
    _wander(c, r, -120, 430, math.pi * 0.5, 55, 9, 0.6);
    // Right: a concrete drive for the car, and a patch of lawn.
    _rect(c, 592, -6, 704, 770, const Color(0xFF7C7A8C));
    _stroke(_concreteDark, 2);
    for (var y = 90.0; y < 770; y += 97) {
      c.drawLine(Offset(592, y), Offset(704, y), _line);
    }
    _blob(c, r, carX + 4, carY + 26, 16, 10, const Color(0x55181828));
    _blob(c, r, 860, 640, 130, 60, const Color(0xFF557A52));
    _stroke(const Color(0x40C9A27E), 15);
    _wander(c, r, 740, 0, math.pi * 0.5, 60, 7, 0.5);

    for (var i = 0; i < 34; i++) {
      // Lighter and darker patches of sand.
      final side = r.nextBool();
      final x = side ? -60 - r.nextDouble() * 900 : 600 + r.nextDouble() * 800;
      _blob(
        c,
        r,
        x,
        r.nextDouble() * 1000,
        40 + r.nextDouble() * 70,
        20 + r.nextDouble() * 30,
        i.isEven ? const Color(0x12F0D0A0) : const Color(0x14201018),
      );
    }
    for (var i = 0; i < 60; i++) {
      // Tufts of grass and weeds anywhere outside.
      final side = r.nextBool();
      final x = side ? -40 - r.nextDouble() * 900 : 720 + r.nextDouble() * 700;
      _blob(c, r, x, r.nextDouble() * 1000, 7 + r.nextDouble() * 10, 4 + r.nextDouble() * 4, _grassDark);
    }
    // Shadows under the trees.
    for (final t in mangoes) {
      _blob(c, r, t[0] + 16, t[1] - 14, t[2] * 1.05, t[2] * 0.8, _shadow);
    }
    for (final t in palms) {
      _blob(c, r, t[0] + 22, t[1] - 20, 30, 22, const Color(0x24080A20));
    }
  }

  // ── Our own house ─────────────────────────────────────────────────────────

  /// The house the player defends is behind the camera. On a long phone the
  /// strip of ground between the kerb and the house can be seen: its paved
  /// verandah, the doormat, slippers left outside and a couple of pots.
  void _home(Canvas c, math.Random r) {
    const w = b.worldWidth, near = b.worldHeight + wallThick;
    _rect(c, -wallThick, near, w + wallThick, near + 330, _apron);
    _rect(c, -wallThick, near, w + wallThick, near + 7, const Color(0x400A0E28));
    _stroke(_concreteDark, 2);
    for (var x = 42.0; x < w; x += 76) {
      c.drawLine(Offset(x, near), Offset(x, near + 330), _line);
    }
    c.drawLine(const Offset(-wallThick, near + 70), const Offset(w + wallThick, near + 70), _line);
    // The step up to the front door, and the mat on it.
    _rect(c, 150, near + 78, 390, near + 330, _concrete);
    _rect(c, 150, near + 78, 390, near + 84, const Color(0xFFB4B2C2));
    _rect(c, 226, near + 26, 314, near + 60, const Color(0xFF8A3A2E));
    _stroke(const Color(0xFFD9A24A), 2.2);
    c.drawRect(const Rect.fromLTRB(232, near + 31, 308, near + 55), _line);
    c.drawLine(const Offset(246, near + 43), const Offset(294, near + 43), _line);
    // Slippers kicked off beside it.
    _oval(c, 336, near + 40, 5, 10, const Color(0xFF2F74B8));
    _oval(c, 350, near + 45, 5, 10, const Color(0xFF2F74B8));
    _oval(c, 186, near + 36, 4.5, 9, const Color(0xFFE56FA0));
    _oval(c, 197, near + 31, 4.5, 9, const Color(0xFFE56FA0));
    // Pots by the pillars, seen from above, and a damp patch under a tap.
    for (final x in const [34.0, 506.0]) {
      _oval(c, x + 5, near + 36, 19, 13, _shadow);
      _oval(c, x, near + 32, 14, 12, const Color(0xFFB5603F));
      _blob(c, r, x, near + 30, 13, 11, _grassDark);
      _blob(c, r, x + 3, near + 27, 8, 7, _grass);
    }
    _blob(c, r, 446, near + 52, 30, 14, const Color(0x3320284E));
    _blob(c, r, 96, near + 58, 24, 10, const Color(0x1A10142E));
  }

  // ── Inside the walls ──────────────────────────────────────────────────────

  void _yard(Canvas c, math.Random r) {
    const w = b.worldWidth, h = b.worldHeight, top = b.hudHeight;
    _rect(c, 0, 0, w, h, floorColor);

    // Cast slabs, each a slightly different grey.
    const cols = 5, rows = 8;
    const sw = w / cols, sh = (h - top) / rows;
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final k = r.nextDouble();
        final tint = k < 0.12
            ? const Color(0x1AB0BAF0) // a newer slab
            : Color.fromRGBO(k < 0.55 ? 0 : 150, k < 0.55 ? 0 : 160, k < 0.55 ? 30 : 230, 0.02 + 0.07 * r.nextDouble());
        _rect(c, i * sw, top + j * sh, (i + 1) * sw, top + (j + 1) * sh, tint);
      }
    }

    // Feet have worn paths from the gate to the house and to the wash corner.
    _stroke(_worn, 78);
    final path = Path()
      ..moveTo(gateX, 20)
      ..cubicTo(gateX - 30, 320, gateX + 50, 620, gateX - 10, h);
    c.drawPath(path, _line);
    _stroke(_worn, 46);
    c.drawPath(
      Path()
        ..moveTo(90, 120)
        ..quadraticBezierTo(190, 330, 262, 560),
      _line,
    );

    // Old stains.
    for (var i = 0; i < 11; i++) {
      _blob(
        c,
        r,
        30 + r.nextDouble() * (w - 60),
        top + 30 + r.nextDouble() * (h - top - 60),
        14 + r.nextDouble() * 34,
        8 + r.nextDouble() * 18,
        _stain,
      );
    }
    // Wash water runs from the corner to the drain.
    _stroke(_wet, 15);
    c.drawPath(
      Path()
        ..moveTo(112, 70)
        ..cubicTo(150, 260, 250, 430, 300, 632),
      _line,
    );
    _blob(c, r, 300, 640, 42, 26, _wet);
    _blob(c, r, 112, 76, 34, 22, _wet);

    // Joints between the slabs: a dark gap with a light edge.
    for (var pass = 0; pass < 2; pass++) {
      _stroke(pass == 0 ? _joint : _jointLight, pass == 0 ? 2.6 : 1);
      final o = pass == 0 ? 0.0 : 1.9;
      for (var i = 1; i < cols; i++) {
        c.drawLine(Offset(i * sw + o, top), Offset(i * sw + o, h), _line);
      }
      for (var j = 1; j < rows; j++) {
        c.drawLine(Offset(0, top + j * sh + o), Offset(w, top + j * sh + o), _line);
      }
    }

    // Cracks, and corners that have broken off.
    _stroke(_crack, 1.7);
    const cracks = [
      [150.0, 300.0, 0.6],
      [420.0, 250.0, 2.2],
      [330.0, 520.0, 1.1],
      [96.0, 640.0, -0.5],
      [450.0, 770.0, 2.8],
      [240.0, 850.0, 0.2],
      [60.0, 420.0, 1.5],
    ];
    for (final k in cracks) {
      _wander(c, r, k[0], k[1], k[2], 13, 7, 1.3);
      _wander(c, r, k[0], k[1], k[2] + math.pi * 0.8, 10, 4, 1.3);
    }
    _fill.color = _crack;
    for (final k in const [
      [2.0, 3.0],
      [4.0, 6.0],
      [1.0, 6.0],
      [3.0, 1.0],
    ]) {
      final x = k[0] * sw, y = top + k[1] * sh;
      c.drawPath(
        Path()
          ..moveTo(x, y)
          ..lineTo(x + 13, y)
          ..lineTo(x, y + 10)
          ..close(),
        _fill,
      );
    }

    // The drain: a grate in a concrete frame.
    _rect(c, 282, 626, 318, 654, _concreteDark);
    _rect(c, 286, 630, 314, 650, const Color(0xFF12152E));
    _stroke(_concrete, 2);
    for (var x = 291.0; x < 314; x += 6) {
      c.drawLine(Offset(x, 631), Offset(x, 649), _line);
    }

    // Children have chalked a hopping game on the floor.
    _stroke(_chalk, 2.2);
    const cx = 428.0, cy = 470.0, q = 26.0;
    for (var i = 0; i < 3; i++) {
      c.drawRect(Rect.fromLTWH(cx - q / 2, cy + i * q, q, q), _line);
    }
    c.drawRect(Rect.fromLTWH(cx - q, cy + 3 * q, q, q), _line);
    c.drawRect(Rect.fromLTWH(cx, cy + 3 * q, q, q), _line);
    c.drawRect(Rect.fromLTWH(cx - q / 2, cy + 4 * q, q, q), _line);
    c.drawArc(Rect.fromLTWH(cx - q, cy - q, q * 2, q * 2), math.pi, math.pi, false, _line);

    // The raised step along the far wall, where nobody walks.
    _rect(c, 0, 0, w, top, _step);
    _stroke(_joint, 1.6);
    for (var x = 45.0; x < w; x += 45) {
      c.drawLine(Offset(x, 0), Offset(x, top - 3), _line);
    }
    c.drawLine(const Offset(0, 42), const Offset(w, 42), _line);
    // The ramp inside the gate.
    _rect(c, gateX - gateHalf - 6, 0, gateX + gateHalf + 6, top, const Color(0xFF545E92));
    _stroke(const Color(0x30101430), 7);
    c.drawLine(const Offset(gateX - 24, 0), Offset(gateX - 26, top), _line);
    c.drawLine(const Offset(gateX + 24, 0), Offset(gateX + 22, top), _line);
    // A flower bed against the wall.
    _rect(c, 128, 2, 208, 25, _concrete);
    _rect(c, 131, 2, 205, 22, _bed);
    _rect(c, 338, 2, 430, 18, _concrete);
    _rect(c, 341, 2, 427, 15, _bed);
    // The front of the step: a light edge and the shadow below it.
    _rect(c, 0, top - 4, w, top, _stepEdge);
    _rect(c, 0, top, w, top + 6, const Color(0x660A0E28));
    _rect(c, 0, top + 6, w, top + 11, const Color(0x2A0A0E28));
    // Oil under the keke, damp under the tank.
    _blob(c, r, 452, 50, 26, 12, const Color(0x55101226));
    _blob(c, r, 60, 46, 40, 26, _wet);

    // Shadows: the wall on the left, and the things that stand in the yard.
    _rect(c, 0, 0, 15, h, const Color(0x400A0E28));
    _rect(c, 15, 0, 24, h, const Color(0x1C0A0E28));
    _oval(c, 62, 34, 30, 20, _shadow);
    _oval(c, 458, 40, 40, 17, _shadow);
    _oval(c, 376, 42, 30, 12, _shadow);
    for (final l in b.smallLights) {
      _oval(c, l[0] + 3, l[1] - 2, 7, 4, _shadow);
    }
  }
}
