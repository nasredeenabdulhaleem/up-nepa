import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'camera3.dart';
import 'lights.dart';

/// Shapes that never move or change (walls, furniture, houses), kept from one
/// frame to the next so that only their light has to be worked out again.
///
/// Use: `if (!scene.replay(mesh)) { scene.record(mesh); …add shapes…;
/// scene.endRecord(); scene.replay(mesh); }`. A mesh holds where every
/// triangle is on the screen for one place of the camera (zoom and shake may
/// change freely), its colours before lighting, and the ground point each
/// corner takes its light from. When the camera moves, [Scene3.replay] says
/// no and the mesh is recorded again. Call [clear] when the shapes change.
class Mesh3 {
  static final Float32List _noFloats = Float32List(0);
  static final Int32List _noInts = Int32List(0);

  int _n = 0;
  // Per corner: screen position as offsets from the middle of the picture per
  // unit of focal length; colour before lighting; number of its light point.
  Float32List _pos = _noFloats;
  Int32List _col = _noInts, _light = _noInts;
  // Per triangle.
  Float32List _depth = _noFloats, _shade = _noFloats, _glow = _noFloats;
  // Light points: a ground point, or (y is NaN) a fixed amount in x.
  Float32List _lx = _noFloats, _ly = _noFloats;
  double _minDepth = 0, _maxDepth = 0;
  // The camera it was recorded for.
  double _pitch = double.nan, _distance = 0, _targetX = 0, _targetY = 0;

  int get triangles => _n;

  /// Forget what was recorded: the next [Scene3.replay] will say no.
  void clear() => _pitch = double.nan;

  bool _fits(Camera3 cam) =>
      _pitch == cam.pitch && _distance == cam.distance && _targetX == cam.targetX && _targetY == cam.targetY;
}

/// A small 3D renderer drawn with the ordinary canvas, so it runs the same on
/// the web and on Android.
///
/// Each frame: [begin], add shapes (boxes, cylinders, balls…) with the
/// transform and material that are current, then [flush]. Triangles are flat
/// shaded, lit by [Lights], sorted far to near and drawn in one
/// `drawVertices` call. Nothing is allocated per shape.
///
/// Axes: x right, y towards the camera (as in the rules), z up. Angles are in
/// radians. Faces are one sided unless [twoSided] is set.
class Scene3 {
  Scene3(this.cam, this.lights);

  final Camera3 cam;
  final Lights lights;

  /// The most triangles one frame can hold. Extra ones are dropped.
  static const int maxTriangles = 14000;
  static const int _buckets = 2048;
  static const int _maxScratch = 1024;

  // Triangles as added.
  final Float32List _pos = Float32List(maxTriangles * 6);
  final Int32List _col = Int32List(maxTriangles * 3);
  final Float32List _depth = Float32List(maxTriangles);
  int _n = 0;
  double _minDepth = 0, _maxDepth = 0;

  // The corners of the triangles in drawing order. (A corner's number must
  // fit in 16 bits: 3 x [maxTriangles] does.)
  final Uint16List _order = Uint16List(maxTriangles * 3);
  final Int32List _bucketStart = Int32List(_buckets + 1);
  final Int32List _bucketOf = Int32List(maxTriangles);

  final Paint _paint = Paint()..color = const Color(0xFFFFFFFF);

  /// Triangles drawn in the last frame, for the debug display.
  int lastTriangles = 0;

  // ── Transform stack ───────────────────────────────────────────────────────
  static const int _stackDepth = 24;
  final Float64List _m = Float64List(12 * _stackDepth);
  int _top = 0; // offset of the current matrix in _m

  // ── Material ──────────────────────────────────────────────────────────────
  /// 0: lit by the scene's lights and hidden by the dark. 1: shines by
  /// itself (eyes, bulbs, sparks). Values between mix the two.
  double glow = 0;

  /// 1 is solid. Lower lets what is behind show through.
  double alpha = 1;

  /// Mixes every colour towards white: the flash when something is hit.
  double white = 0;

  /// Draw both sides of every face (cloth, leaves, thin sheets).
  bool twoSided = false;

  /// Added to the depth used for sorting. Negative draws later (in front).
  double bias = 0;

  /// 1 is normal. Lower flattens the shading between faces.
  double shading = 1;

  /// A lamp shining on the following shapes from one side: faces turned
  /// towards it are brightened towards warm white by up to [spot] (0 is
  /// off), faces turned away are darkened a little. ([spotX], [spotY],
  /// [spotZ]) points from the shape to the lamp and has length 1. This is
  /// what gives a creature in the torch beam its bright side and its form.
  double spot = 0, spotX = 0, spotY = 0, spotZ = 0;

  double _fixedLight = -1;

  /// Light every following shape as if it stood at ground point (x, y). Good
  /// for small things such as enemies: one lookup instead of one per corner.
  void lightFrom(double x, double y) {
    _fixedLight = lights.at(x, y);
    if (_rec != null) _recFixed = _recPoint(x, y);
  }

  /// Light every following shape by this amount, 0 to 1.
  void lightFixed(double amount) {
    _fixedLight = amount;
    if (_rec != null) _recFixed = _recPoint(amount, double.nan);
  }

  /// Light each corner by where it stands (walls, big props). The default.
  void lightPerVertex() => _fixedLight = -1;

  /// Back to the plain material: lit, solid, one sided, per-corner light.
  void resetMaterial() {
    glow = 0;
    alpha = 1;
    white = 0;
    twoSided = false;
    bias = 0;
    shading = 1;
    spot = 0;
    _fixedLight = -1;
  }

  // Key light: from above, a little from the left and from the camera.
  static const double _lx = -0.33, _ly = 0.42, _lz = 0.85;

  // ── Frame ─────────────────────────────────────────────────────────────────

  void begin() {
    _n = 0;
    _top = 0;
    _minDepth = double.infinity;
    _maxDepth = -double.infinity;
    identity();
    resetMaterial();
  }

  int get triangles => _n;

  /// The frame's triangles as they stand before sorting, for tests: six
  /// screen numbers, three colours and one depth for each.
  Float32List get debugPositions => Float32List.sublistView(_pos, 0, _n * 6);
  Int32List get debugColors => Int32List.sublistView(_col, 0, _n * 3);
  Float32List get debugDepths => Float32List.sublistView(_depth, 0, _n);

  void flush(Canvas canvas) {
    lastTriangles = _n;
    if (_n == 0) return;
    // Counting sort by depth, furthest first.
    final range = math.max(1e-3, _maxDepth - _minDepth);
    final k = (_buckets - 1) / range;
    for (var i = 0; i <= _buckets; i++) {
      _bucketStart[i] = 0;
    }
    for (var i = 0; i < _n; i++) {
      var bucket = ((_maxDepth - _depth[i]) * k).toInt();
      if (bucket < 0) {
        bucket = 0;
      } else if (bucket >= _buckets) {
        bucket = _buckets - 1;
      }
      _bucketOf[i] = bucket;
      _bucketStart[bucket + 1]++;
    }
    for (var i = 0; i < _buckets; i++) {
      _bucketStart[i + 1] += _bucketStart[i];
    }
    // The triangles stay where they were added; only the order in which
    // their corners are named is sorted.
    final order = _order;
    for (var i = 0; i < _n; i++) {
      final at = _bucketStart[_bucketOf[i]]++ * 3, from = i * 3;
      order[at] = from;
      order[at + 1] = from + 1;
      order[at + 2] = from + 2;
    }
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_pos, 0, _n * 6),
      colors: Int32List.sublistView(_col, 0, _n * 3),
      indices: Uint16List.sublistView(order, 0, _n * 3),
    );
    canvas.drawVertices(vertices, BlendMode.dst, _paint);
    vertices.dispose();
  }

  // ── Transform ─────────────────────────────────────────────────────────────

  void identity() {
    final m = _m, t = _top;
    m[t] = 1;
    m[t + 1] = 0;
    m[t + 2] = 0;
    m[t + 3] = 0;
    m[t + 4] = 0;
    m[t + 5] = 1;
    m[t + 6] = 0;
    m[t + 7] = 0;
    m[t + 8] = 0;
    m[t + 9] = 0;
    m[t + 10] = 1;
    m[t + 11] = 0;
  }

  /// Remember the current transform. Every push needs a [pop].
  void push() {
    if (_top + 12 >= _m.length) return;
    for (var i = 0; i < 12; i++) {
      _m[_top + 12 + i] = _m[_top + i];
    }
    _top += 12;
  }

  void pop() {
    if (_top >= 12) _top -= 12;
  }

  void translate(double x, double y, double z) {
    final m = _m, t = _top;
    m[t + 3] += m[t] * x + m[t + 1] * y + m[t + 2] * z;
    m[t + 7] += m[t + 4] * x + m[t + 5] * y + m[t + 6] * z;
    m[t + 11] += m[t + 8] * x + m[t + 9] * y + m[t + 10] * z;
  }

  void scale(double x, [double? y, double? z]) {
    final sy = y ?? x, sz = z ?? x;
    final m = _m, t = _top;
    for (var r = 0; r < 12; r += 4) {
      m[t + r] *= x;
      m[t + r + 1] *= sy;
      m[t + r + 2] *= sz;
    }
  }

  /// Turn about the up axis. Matches the rules' angles: 0 faces +x, and a
  /// quarter turn faces +y (towards the camera).
  void rotateZ(double a) => _rotate(0, 1, a);

  /// Tip about the x axis.
  void rotateX(double a) => _rotate(1, 2, a);

  /// Tip about the y axis.
  void rotateY(double a) => _rotate(2, 0, a);

  void _rotate(int i, int j, double a) {
    final c = math.cos(a), s = math.sin(a);
    final m = _m, t = _top;
    for (var r = 0; r < 12; r += 4) {
      final p = m[t + r + i], q = m[t + r + j];
      m[t + r + i] = p * c + q * s;
      m[t + r + j] = q * c - p * s;
    }
  }

  // ── Scratch corners ───────────────────────────────────────────────────────
  // Corners of the shape being added, in world space, with their screen
  // position and light worked out once and shared between faces.
  final Float64List _wx = Float64List(_maxScratch);
  final Float64List _wy = Float64List(_maxScratch);
  final Float64List _wz = Float64List(_maxScratch);
  final Float64List _px = Float64List(_maxScratch);
  final Float64List _py = Float64List(_maxScratch);
  final Float64List _pd = Float64List(_maxScratch);
  final Float64List _pl = Float64List(_maxScratch);
  final Int32List _pli = Int32List(_maxScratch);
  int _v = 0;

  void _start() => _v = 0;

  int _corner(double x, double y, double z) {
    final m = _m, t = _top;
    final wx = m[t] * x + m[t + 1] * y + m[t + 2] * z + m[t + 3];
    final wy = m[t + 4] * x + m[t + 5] * y + m[t + 6] * z + m[t + 7];
    final wz = m[t + 8] * x + m[t + 9] * y + m[t + 10] * z + m[t + 11];
    final i = _v++;
    _wx[i] = wx;
    _wy[i] = wy;
    _wz[i] = wz;
    _pd[i] = cam.project(wx, wy, wz);
    _px[i] = cam.sx;
    _py[i] = cam.sy;
    if (_rec != null) {
      _pli[i] = glow >= 1 ? 0 : (_fixedLight >= 0 ? _recFixed : _recPoint(wx, wy));
      return i;
    }
    _pl[i] = glow >= 1 ? 1 : (_fixedLight >= 0 ? _fixedLight : lights.at(wx, wy));
    return i;
  }

  int _shade(Color color, double shade, double light) =>
      _lit(color.r * 255.0, color.g * 255.0, color.b * 255.0, color.a * alpha * 255.0, shade, light, glow);

  static int _argb(Color color, double alpha) =>
      (_byte(color.a * alpha * 255.0) << 24) |
      (_byte(color.r * 255.0) << 16) |
      (_byte(color.g * 255.0) << 8) |
      _byte(color.b * 255.0);

  static int _byte(double x) => x <= 0 ? 0 : (x >= 255 ? 255 : (x + 0.5).toInt());

  /// The colour of a corner as drawn: ([r], [g], [b], [a]) from 0 to 255,
  /// shaded by how its face is turned ([shade], 1 is full, above 1 is the
  /// bright side of a [spot]), lit by [light] and shining by [glow].
  int _lit(double r, double g, double b, double a, double shade, double light, double glow) {
    if (glow < 1) {
      double lr, lg, lb;
      if (shade <= 1) {
        lr = r * shade;
        lg = g * shade;
        lb = b * shade;
      } else {
        final w = shade >= 2 ? 1.0 : shade - 1;
        lr = r + (255 - r) * w;
        lg = g + (246 - g) * w;
        lb = b + (214 - b) * w;
      }
      final dark = lights.dark;
      if (dark > 0) {
        final hidden = dark * (1 - light);
        // Warm torch light on lit things at night.
        final warm = dark * light * 0.16;
        lg *= 1 - warm * 0.35;
        lb *= 1 - warm;
        lr += (11 - lr) * hidden;
        lg += (16 - lg) * hidden;
        lb += (48 - lb) * hidden;
      }
      r = lr + (r - lr) * glow;
      g = lg + (g - lg) * glow;
      b = lb + (b - lb) * glow;
    }
    if (white > 0) {
      r += (255 - r) * white;
      g += (255 - g) * white;
      b += (255 - b) * white;
    }
    return (_byte(a) << 24) | (_byte(r) << 16) | (_byte(g) << 8) | _byte(b);
  }

  void _face3(int i, int j, int k, Color color) {
    if (_n >= maxTriangles) return;
    final ax = _wx[i], ay = _wy[i], az = _wz[i];
    final ux = _wx[j] - ax, uy = _wy[j] - ay, uz = _wz[j] - az;
    final vx = _wx[k] - ax, vy = _wy[k] - ay, vz = _wz[k] - az;
    var nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    final len2 = nx * nx + ny * ny + nz * nz;
    if (len2 < 1e-12) return;
    final facing = nx * (ax - cam.eyeX) + ny * (ay - cam.eyeY) + nz * (az - cam.eyeZ);
    if (facing >= 0) {
      if (!twoSided) return;
      nx = -nx;
      ny = -ny;
      nz = -nz;
    }
    final len = math.sqrt(len2);
    final nl = (nx * _lx + ny * _ly + nz * _lz) / len;
    var shade = 1 - shading * (0.24 - 0.24 * nl);
    final d = (_pd[i] + _pd[j] + _pd[k]) / 3 + bias;
    if (_rec != null) {
      final argb = _argb(color, alpha);
      _recTri(_px[i], _py[i], _px[j], _py[j], _px[k], _py[k], argb, argb, argb, _pli[i], _pli[j], _pli[k], shade, d);
      return;
    }
    if (spot > 0) {
      final towards = (nx * spotX + ny * spotY + nz * spotZ) / len;
      shade += spot * (towards > 0 ? towards : 0.45 * towards);
    }
    final o = _n * 6;
    _pos[o] = _px[i];
    _pos[o + 1] = _py[i];
    _pos[o + 2] = _px[j];
    _pos[o + 3] = _py[j];
    _pos[o + 4] = _px[k];
    _pos[o + 5] = _py[k];
    final c = _n * 3;
    final li = _pl[i], lj = _pl[j], lk = _pl[k];
    final ci = _shade(color, shade, li);
    _col[c] = ci;
    // Most shapes take one light for the whole of them: shade once.
    _col[c + 1] = lj == li ? ci : _shade(color, shade, lj);
    _col[c + 2] = lk == li ? ci : _shade(color, shade, lk);
    _depth[_n] = d;
    if (d < _minDepth) _minDepth = d;
    if (d > _maxDepth) _maxDepth = d;
    _n++;
  }

  void _face4(int a, int b, int c, int d, Color color) {
    _face3(a, b, c, color);
    _face3(a, c, d, color);
  }

  // ── Shapes ────────────────────────────────────────────────────────────────

  // Round shapes are built from the same few numbers of sides again and
  // again: the cosines and sines of one turn in n steps, worked out once.
  static const int _maxSides = 32;
  static final List<Float64List?> _turnCos = List.filled(_maxSides + 1, null);
  static final List<Float64List?> _turnSin = List.filled(_maxSides + 1, null);

  static Float64List _cosOf(int sides) {
    final have = _turnCos[sides];
    if (have != null) return have;
    final c = Float64List(sides + 1), s = Float64List(sides + 1);
    for (var i = 0; i <= sides; i++) {
      c[i] = math.cos(i * 2 * math.pi / sides);
      s[i] = math.sin(i * 2 * math.pi / sides);
    }
    _turnSin[sides] = s;
    return _turnCos[sides] = c;
  }

  /// A box centred on (cx, cy, cz) with full sizes (sx, sy, sz). Without
  /// [ends] the two faces across the x axis are left out (a length of pipe
  /// or cable whose ends are hidden).
  void box(
    double cx,
    double cy,
    double cz,
    double sx,
    double sy,
    double sz,
    Color color, {
    Color? top,
    bool ends = true,
  }) {
    _start();
    final hx = sx / 2, hy = sy / 2, hz = sz / 2;
    for (var i = 0; i < 8; i++) {
      _corner(
        cx + ((i & 1) == 0 ? -hx : hx),
        cy + ((i & 2) == 0 ? -hy : hy),
        cz + ((i & 4) == 0 ? -hz : hz),
      );
    }
    _face4(4, 5, 7, 6, top ?? color);
    _face4(0, 2, 3, 1, color);
    if (ends) {
      _face4(1, 3, 7, 5, color);
      _face4(0, 4, 6, 2, color);
    }
    _face4(2, 6, 7, 3, color);
    _face4(0, 1, 5, 4, color);
  }

  /// A box standing on the ground plane of the current transform: its base
  /// is centred on (cx, cy) at height [z0] and it is [h] tall.
  void block(double cx, double cy, double z0, double sx, double sy, double h, Color color, {Color? top}) =>
      box(cx, cy, z0 + h / 2, sx, sy, h, color, top: top);

  /// A cylinder, cone or tapered post along z: radius [r0] at height [z0],
  /// radius [r1] at [z0] + [h].
  void cyl(
    double cx,
    double cy,
    double z0,
    double r0,
    double r1,
    double h,
    Color color, {
    int sides = 8,
    bool caps = true,
    Color? top,
  }) {
    _start();
    if (sides > _maxSides) sides = _maxSides;
    final cos = _cosOf(sides), sin = _turnSin[sides]!;
    for (var i = 0; i < sides; i++) {
      final c = cos[i], s = sin[i];
      _corner(cx + c * r0, cy + s * r0, z0);
      _corner(cx + c * r1, cy + s * r1, z0 + h);
    }
    final bottom = _corner(cx, cy, z0), topCentre = _corner(cx, cy, z0 + h);
    for (var i = 0; i < sides; i++) {
      final j = (i + 1) % sides;
      final b0 = i * 2, t0 = b0 + 1, b1 = j * 2, t1 = b1 + 1;
      if (r1 > 0 && r0 > 0) {
        _face4(b0, b1, t1, t0, color);
      } else if (r1 <= 0) {
        _face3(b0, b1, topCentre, color);
      } else {
        _face3(bottom, t1, t0, color);
      }
      if (caps) {
        if (r1 > 0) _face3(topCentre, t0, t1, top ?? color);
        if (r0 > 0) _face3(bottom, b1, b0, color);
      }
    }
  }

  /// A ball or egg centred on (cx, cy, cz) with radii (rx, ry, rz).
  void ball(
    double cx,
    double cy,
    double cz,
    double rx,
    double ry,
    double rz,
    Color color, {
    int sides = 8,
    int rings = 5,
  }) {
    _start();
    if (sides > _maxSides) sides = _maxSides;
    if (rings > _maxSides ~/ 2) rings = _maxSides ~/ 2;
    final cos = _cosOf(sides), sin = _turnSin[sides]!;
    // From the bottom to the top is half a turn in [rings] steps.
    final half = _cosOf(rings * 2), halfSin = _turnSin[rings * 2]!;
    for (var j = 0; j <= rings; j++) {
      // The latitude runs from -90° to 90°: its cosine is the sine of the
      // angle from the bottom, and its sine is minus that angle's cosine.
      final cl = halfSin[j], sl = -half[j];
      for (var i = 0; i < sides; i++) {
        _corner(cx + cos[i] * cl * rx, cy + sin[i] * cl * ry, cz + sl * rz);
      }
    }
    for (var j = 0; j < rings; j++) {
      for (var i = 0; i < sides; i++) {
        final i1 = (i + 1) % sides;
        final a = j * sides + i, b = j * sides + i1, c = (j + 1) * sides + i1, d = (j + 1) * sides + i;
        if (j == 0) {
          _face3(a, c, d, color);
        } else if (j == rings - 1) {
          _face3(a, b, d, color);
        } else {
          _face4(a, b, c, d, color);
        }
      }
    }
  }

  /// A flat four-cornered face. Corners go anticlockwise as seen from the
  /// side that should show (or set [twoSided]).
  void quad(
    double ax,
    double ay,
    double az,
    double bx,
    double by,
    double bz,
    double cx,
    double cy,
    double cz,
    double dx,
    double dy,
    double dz,
    Color color,
  ) {
    _start();
    _corner(ax, ay, az);
    _corner(bx, by, bz);
    _corner(cx, cy, cz);
    _corner(dx, dy, dz);
    _face4(0, 1, 2, 3, color);
  }

  void tri(
    double ax,
    double ay,
    double az,
    double bx,
    double by,
    double bz,
    double cx,
    double cy,
    double cz,
    Color color,
  ) {
    _start();
    _corner(ax, ay, az);
    _corner(bx, by, bz);
    _corner(cx, cy, cz);
    _face3(0, 1, 2, color);
  }

  // ── Shapes that always face the camera ────────────────────────────────────

  void _flat(double ax, double ay, double bx, double by, double cx, double cy, int ca, int cb, int cc, double depth) {
    if (_n >= maxTriangles) return;
    final o = _n * 6;
    _pos[o] = ax;
    _pos[o + 1] = ay;
    _pos[o + 2] = bx;
    _pos[o + 3] = by;
    _pos[o + 4] = cx;
    _pos[o + 5] = cy;
    final c = _n * 3;
    _col[c] = ca;
    _col[c + 1] = cb;
    _col[c + 2] = cc;
    final d = depth + bias;
    _depth[_n] = d;
    if (d < _minDepth) _minDepth = d;
    if (d > _maxDepth) _maxDepth = d;
    _n++;
  }

  double _light(double wx, double wy) => glow >= 1 ? 1 : (_fixedLight >= 0 ? _fixedLight : lights.at(wx, wy));

  /// A round spot facing the camera at local point (x, y, z), [radius] world
  /// units across the middle. With [edge] it fades from [color] in the middle
  /// to [edge] at the rim: use a clear edge for a soft glow.
  void disc(double x, double y, double z, double radius, Color color, {Color? edge, int sides = 10, double squash = 1}) {
    final m = _m, t = _top;
    final wx = m[t] * x + m[t + 1] * y + m[t + 2] * z + m[t + 3];
    final wy = m[t + 4] * x + m[t + 5] * y + m[t + 6] * z + m[t + 7];
    final wz = m[t + 8] * x + m[t + 9] * y + m[t + 10] * z + m[t + 11];
    final depth = cam.project(wx, wy, wz);
    final cx = cam.sx, cy = cam.sy;
    final r = radius * cam.scaleAt(wx, wy, wz);
    final recording = _rec != null;
    final int inner, outer, point;
    if (recording) {
      point = glow >= 1 ? 0 : (_fixedLight >= 0 ? _recFixed : _recPoint(wx, wy));
      inner = _argb(color, alpha);
      outer = edge == null ? inner : _argb(edge, alpha);
    } else {
      point = 0;
      final light = _light(wx, wy);
      inner = _shade(color, 1, light);
      outer = edge == null ? inner : _shade(edge, 1, light);
    }
    if (sides > _maxSides) sides = _maxSides;
    final cos = _cosOf(sides), sin = _turnSin[sides]!;
    var px = cx + r, py = cy;
    for (var i = 1; i <= sides; i++) {
      final qx = cx + cos[i] * r, qy = cy + sin[i] * r * squash;
      if (recording) {
        _recTri(cx, cy, px, py, qx, qy, inner, outer, outer, point, point, point, 1, depth + bias);
      } else {
        _flat(cx, cy, px, py, qx, qy, inner, outer, outer, depth);
      }
      px = qx;
      py = qy;
    }
  }

  /// A straight strip facing the camera between two local points, [width]
  /// world units wide: bolts of light, wires, ropes, thin legs.
  void ribbon(
    double x1,
    double y1,
    double z1,
    double x2,
    double y2,
    double z2,
    double width,
    Color color, {
    Color? end,
  }) {
    final m = _m, t = _top;
    final ax = m[t] * x1 + m[t + 1] * y1 + m[t + 2] * z1 + m[t + 3];
    final ay = m[t + 4] * x1 + m[t + 5] * y1 + m[t + 6] * z1 + m[t + 7];
    final az = m[t + 8] * x1 + m[t + 9] * y1 + m[t + 10] * z1 + m[t + 11];
    final bx = m[t] * x2 + m[t + 1] * y2 + m[t + 2] * z2 + m[t + 3];
    final by = m[t + 4] * x2 + m[t + 5] * y2 + m[t + 6] * z2 + m[t + 7];
    final bz = m[t + 8] * x2 + m[t + 9] * y2 + m[t + 10] * z2 + m[t + 11];
    final da = cam.project(ax, ay, az);
    final sax = cam.sx, say = cam.sy;
    final wa = width * 0.5 * cam.scaleAt(ax, ay, az);
    final db = cam.project(bx, by, bz);
    final sbx = cam.sx, sby = cam.sy;
    final wb = width * 0.5 * cam.scaleAt(bx, by, bz);
    var nx = -(sby - say), ny = sbx - sax;
    final len = math.sqrt(nx * nx + ny * ny);
    if (len < 1e-6) return;
    nx /= len;
    ny /= len;
    final depth = (da + db) / 2;
    final x1a = sax + nx * wa, y1a = say + ny * wa, x1b = sax - nx * wa, y1b = say - ny * wa;
    final x2a = sbx + nx * wb, y2a = sby + ny * wb, x2b = sbx - nx * wb, y2b = sby - ny * wb;
    if (_rec != null) {
      final fixed = glow >= 1 ? 0 : (_fixedLight >= 0 ? _recFixed : -1);
      final pa = fixed >= 0 ? fixed : _recPoint(ax, ay), pb = fixed >= 0 ? fixed : _recPoint(bx, by);
      final ca = _argb(color, alpha), cb = _argb(end ?? color, alpha);
      _recTri(x1a, y1a, x1b, y1b, x2b, y2b, ca, ca, cb, pa, pa, pb, 1, depth + bias);
      _recTri(x1a, y1a, x2b, y2b, x2a, y2a, ca, cb, cb, pa, pb, pb, 1, depth + bias);
      return;
    }
    final ca = _shade(color, 1, _light(ax, ay));
    final cb = end == null && _fixedLight >= 0 ? ca : _shade(end ?? color, 1, _light(bx, by));
    _flat(x1a, y1a, x1b, y1b, x2b, y2b, ca, ca, cb, depth);
    _flat(x1a, y1a, x2b, y2b, x2a, y2a, ca, cb, cb, depth);
  }

  // ── Shapes that never change: record once, replay every frame ─────────────

  static const int _maxRecord = 4096;
  Mesh3? _rec;
  int _recN = 0, _recPoints = 0, _recFixed = 0;
  Float32List _recPos = Mesh3._noFloats, _recDepth = Mesh3._noFloats;
  Float32List _recShade = Mesh3._noFloats, _recGlow = Mesh3._noFloats;
  Float32List _recLx = Mesh3._noFloats, _recLy = Mesh3._noFloats;
  Int32List _recCol = Mesh3._noInts, _recLight = Mesh3._noInts;
  Float32List _lightNow = Float32List(256);

  /// Start recording into [m]: shapes added until [endRecord] go into the
  /// mesh and not into this frame. Only for shapes that stay put and keep
  /// their colours; [white] and [spot] are not recorded.
  void record(Mesh3 m) {
    if (_recPos.isEmpty) {
      _recPos = Float32List(_maxRecord * 6);
      _recDepth = Float32List(_maxRecord);
      _recShade = Float32List(_maxRecord);
      _recGlow = Float32List(_maxRecord);
      _recCol = Int32List(_maxRecord * 3);
      _recLight = Int32List(_maxRecord * 3);
      _recLx = Float32List(_maxRecord * 3);
      _recLy = Float32List(_maxRecord * 3);
    }
    _rec = m;
    _recN = 0;
    // Light point 0 is "fully lit", for things that shine by themselves.
    _recPoints = 0;
    _recSeen.clear();
    _recFixed = _recPoint(1, double.nan);
    resetMaterial();
  }

  // Ground points already in the recording, so that corners standing on the
  // same spot (the foot and the top of a wall) share one lookup of light.
  final Map<int, int> _recSeen = {};

  int _recPoint(double x, double y) {
    final ground = y == y;
    var key = 0;
    if (ground) {
      // Quarter units are fine enough; the numbers stay well inside what a
      // browser can hold exactly.
      key = ((x * 4).round() + 400000) * 1000000 + (y * 4).round() + 400000;
      final seen = _recSeen[key];
      if (seen != null) return seen;
    }
    if (_recPoints >= _recLx.length) return 0;
    _recLx[_recPoints] = x;
    _recLy[_recPoints] = y;
    if (ground) _recSeen[key] = _recPoints;
    return _recPoints++;
  }

  void _recTri(
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
    int ca,
    int cb,
    int cc,
    int la,
    int lb,
    int lc,
    double shade,
    double depth,
  ) {
    if (_recN >= _maxRecord) return;
    final x0 = cam.screenX, y0 = cam.screenY, f = 1 / cam.focalNow;
    final o = _recN * 6;
    _recPos[o] = (ax - x0) * f;
    _recPos[o + 1] = (ay - y0) * f;
    _recPos[o + 2] = (bx - x0) * f;
    _recPos[o + 3] = (by - y0) * f;
    _recPos[o + 4] = (cx - x0) * f;
    _recPos[o + 5] = (cy - y0) * f;
    final c = _recN * 3;
    _recCol[c] = ca;
    _recCol[c + 1] = cb;
    _recCol[c + 2] = cc;
    _recLight[c] = la;
    _recLight[c + 1] = lb;
    _recLight[c + 2] = lc;
    _recDepth[_recN] = depth;
    _recShade[_recN] = shade;
    _recGlow[_recN] = glow;
    _recN++;
  }

  /// Finish the mesh begun with [record].
  void endRecord() {
    final m = _rec;
    if (m == null) return;
    _rec = null;
    final n = _recN;
    m
      .._n = n
      .._pos = Float32List.fromList(Float32List.sublistView(_recPos, 0, n * 6))
      .._col = Int32List.fromList(Int32List.sublistView(_recCol, 0, n * 3))
      .._light = Int32List.fromList(Int32List.sublistView(_recLight, 0, n * 3))
      .._depth = Float32List.fromList(Float32List.sublistView(_recDepth, 0, n))
      .._shade = Float32List.fromList(Float32List.sublistView(_recShade, 0, n))
      .._glow = Float32List.fromList(Float32List.sublistView(_recGlow, 0, n))
      .._lx = Float32List.fromList(Float32List.sublistView(_recLx, 0, _recPoints))
      .._ly = Float32List.fromList(Float32List.sublistView(_recLy, 0, _recPoints))
      .._pitch = cam.pitch
      .._distance = cam.distance
      .._targetX = cam.targetX
      .._targetY = cam.targetY;
    var low = double.infinity, high = -double.infinity;
    for (var i = 0; i < n; i++) {
      final d = _recDepth[i];
      if (d < low) low = d;
      if (d > high) high = d;
    }
    m
      .._minDepth = low
      .._maxDepth = high;
    _recSeen.clear();
    resetMaterial();
  }

  /// Add a recorded mesh to this frame, lit by this frame's lights. Returns
  /// false, adding nothing, when the mesh is empty of a recording or was
  /// recorded for another place of the camera: record it again.
  bool replay(Mesh3 m) {
    if (!m._fits(cam)) return false;
    final points = m._lx.length;
    if (_lightNow.length < points) _lightNow = Float32List(points);
    final now = _lightNow, lx = m._lx, ly = m._ly;
    final lit = lights.dark <= 0;
    for (var i = 0; i < points; i++) {
      final y = ly[i];
      now[i] = y != y ? lx[i] : (lit ? 1 : lights.at(lx[i], y));
    }
    final x0 = cam.screenX, y0 = cam.screenY, f = cam.focalNow;
    final pos = m._pos, col = m._col, light = m._light, depth = m._depth, shade = m._shade, glows = m._glow;
    var count = m._n;
    if (_n + count > maxTriangles) count = maxTriangles - _n;
    if (count <= 0) return true;
    for (var t = 0; t < count; t++) {
      final o = _n * 6, q = t * 6;
      _pos[o] = x0 + pos[q] * f;
      _pos[o + 1] = y0 + pos[q + 1] * f;
      _pos[o + 2] = x0 + pos[q + 2] * f;
      _pos[o + 3] = y0 + pos[q + 3] * f;
      _pos[o + 4] = x0 + pos[q + 4] * f;
      _pos[o + 5] = y0 + pos[q + 5] * f;
      final c = _n * 3, k = t * 3;
      final sh = shade[t], g = glows[t];
      final ca = col[k], cb = col[k + 1], cc = col[k + 2];
      final la = now[light[k]], lb = now[light[k + 1]], lc = now[light[k + 2]];
      final first = _litArgb(ca, sh, la, g);
      _col[c] = first;
      _col[c + 1] = cb == ca && lb == la ? first : _litArgb(cb, sh, lb, g);
      _col[c + 2] = cc == ca && lc == la ? first : _litArgb(cc, sh, lc, g);
      _depth[_n] = depth[t];
      _n++;
    }
    if (m._minDepth < _minDepth) _minDepth = m._minDepth;
    if (m._maxDepth > _maxDepth) _maxDepth = m._maxDepth;
    return true;
  }

  int _litArgb(int argb, double shade, double light, double glow) => _lit(
    ((argb >> 16) & 255).toDouble(),
    ((argb >> 8) & 255).toDouble(),
    (argb & 255).toDouble(),
    ((argb >> 24) & 255).toDouble(),
    shade,
    light,
    glow,
  );
}
