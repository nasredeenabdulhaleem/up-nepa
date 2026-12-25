import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'camera3.dart';
import 'lights.dart';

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

  // Triangles in drawing order.
  final Float32List _outPos = Float32List(maxTriangles * 6);
  final Int32List _outCol = Int32List(maxTriangles * 3);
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

  double _fixedLight = -1;

  /// Light every following shape as if it stood at ground point (x, y). Good
  /// for small things such as enemies: one lookup instead of one per corner.
  void lightFrom(double x, double y) => _fixedLight = lights.at(x, y);

  /// Light every following shape by this amount, 0 to 1.
  void lightFixed(double amount) => _fixedLight = amount;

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
      final bucket = ((_maxDepth - _depth[i]) * k).floor().clamp(0, _buckets - 1);
      _bucketOf[i] = bucket;
      _bucketStart[bucket + 1]++;
    }
    for (var i = 0; i < _buckets; i++) {
      _bucketStart[i + 1] += _bucketStart[i];
    }
    for (var i = 0; i < _n; i++) {
      final at = _bucketStart[_bucketOf[i]]++;
      final from = i * 6, to = at * 6;
      _outPos[to] = _pos[from];
      _outPos[to + 1] = _pos[from + 1];
      _outPos[to + 2] = _pos[from + 2];
      _outPos[to + 3] = _pos[from + 3];
      _outPos[to + 4] = _pos[from + 4];
      _outPos[to + 5] = _pos[from + 5];
      final cf = i * 3, ct = at * 3;
      _outCol[ct] = _col[cf];
      _outCol[ct + 1] = _col[cf + 1];
      _outCol[ct + 2] = _col[cf + 2];
    }
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_outPos, 0, _n * 6),
      colors: Int32List.sublistView(_outCol, 0, _n * 3),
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
    _pl[i] = glow >= 1 ? 1 : (_fixedLight >= 0 ? _fixedLight : lights.at(wx, wy));
    return i;
  }

  int _shade(Color color, double shade, double light) {
    var r = color.r * 255.0, g = color.g * 255.0, b = color.b * 255.0;
    final a = color.a * alpha;
    if (glow < 1) {
      var lr = r * shade, lg = g * shade, lb = b * shade;
      final hidden = lights.dark * (1 - light);
      // Warm torch light on lit things at night.
      final warm = lights.dark * light * 0.16;
      lg *= 1 - warm * 0.35;
      lb *= 1 - warm;
      lr += (11 - lr) * hidden;
      lg += (16 - lg) * hidden;
      lb += (48 - lb) * hidden;
      r = lr + (r - lr) * glow;
      g = lg + (g - lg) * glow;
      b = lb + (b - lb) * glow;
    }
    if (white > 0) {
      r += (255 - r) * white;
      g += (255 - g) * white;
      b += (255 - b) * white;
    }
    return ((a * 255).round().clamp(0, 255) << 24) |
        (r.round().clamp(0, 255) << 16) |
        (g.round().clamp(0, 255) << 8) |
        b.round().clamp(0, 255);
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
    final nl = (nx * _lx + ny * _ly + nz * _lz) / math.sqrt(len2);
    final shade = 1 - shading * (0.24 - 0.24 * nl);
    final o = _n * 6;
    _pos[o] = _px[i];
    _pos[o + 1] = _py[i];
    _pos[o + 2] = _px[j];
    _pos[o + 3] = _py[j];
    _pos[o + 4] = _px[k];
    _pos[o + 5] = _py[k];
    final c = _n * 3;
    _col[c] = _shade(color, shade, _pl[i]);
    _col[c + 1] = _shade(color, shade, _pl[j]);
    _col[c + 2] = _shade(color, shade, _pl[k]);
    final d = (_pd[i] + _pd[j] + _pd[k]) / 3 + bias;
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

  /// A box centred on (cx, cy, cz) with full sizes (sx, sy, sz).
  void box(double cx, double cy, double cz, double sx, double sy, double sz, Color color, {Color? top}) {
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
    _face4(1, 3, 7, 5, color);
    _face4(0, 4, 6, 2, color);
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
    for (var i = 0; i < sides; i++) {
      final a = i * 2 * math.pi / sides;
      final c = math.cos(a), s = math.sin(a);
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
    for (var j = 0; j <= rings; j++) {
      final lat = -math.pi / 2 + math.pi * j / rings;
      final cl = math.cos(lat), sl = math.sin(lat);
      for (var i = 0; i < sides; i++) {
        final a = i * 2 * math.pi / sides;
        _corner(cx + math.cos(a) * cl * rx, cy + math.sin(a) * cl * ry, cz + sl * rz);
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
    final light = _light(wx, wy);
    final inner = _shade(color, 1, light);
    final outer = edge == null ? inner : _shade(edge, 1, light);
    var px = cx + r, py = cy;
    for (var i = 1; i <= sides; i++) {
      final a = i * 2 * math.pi / sides;
      final qx = cx + math.cos(a) * r, qy = cy + math.sin(a) * r * squash;
      _flat(cx, cy, px, py, qx, qy, inner, outer, outer, depth);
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
    final ca = _shade(color, 1, _light(ax, ay));
    final cb = _shade(end ?? color, 1, _light(bx, by));
    final depth = (da + db) / 2;
    _flat(sax + nx * wa, say + ny * wa, sax - nx * wa, say - ny * wa, sbx - nx * wb, sby - ny * wb, ca, ca, cb, depth);
    _flat(sax + nx * wa, say + ny * wa, sbx - nx * wb, sby - ny * wb, sbx + nx * wb, sby + ny * wb, ca, cb, cb, depth);
  }
}
