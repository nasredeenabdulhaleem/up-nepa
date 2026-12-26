import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Light drawn as see-through coloured triangles that ADD to what is under
/// them, so they can only ever brighten the picture (a beam of light in the
/// air never hides an enemy). Positions are screen positions in design
/// units: use the camera to find them. One draw call per [flush]; nothing is
/// allocated per shape.
class LightMesh {
  LightMesh([this.maxTriangles = 1400]) : _pos = Float32List(maxTriangles * 6), _col = Int32List(maxTriangles * 3);

  final int maxTriangles;
  final Float32List _pos;
  final Int32List _col;
  int _n = 0;

  final Paint _paint = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..blendMode = BlendMode.plus;

  // One turn in 24 steps, for round shapes.
  static const int _steps = 24;
  static final Float32List _cos = Float32List.fromList([
    for (var i = 0; i <= _steps; i++) math.cos(i * 2 * math.pi / _steps),
  ]);
  static final Float32List _sin = Float32List.fromList([
    for (var i = 0; i <= _steps; i++) math.sin(i * 2 * math.pi / _steps),
  ]);

  int get triangles => _n;

  void begin() => _n = 0;

  /// A colour (0xRRGGBB) at strength [a], 0 to 1.
  static int tint(int rgb, double a) {
    final alpha = a <= 0 ? 0 : (a >= 1 ? 255 : (a * 255).round());
    return (alpha << 24) | (rgb & 0xFFFFFF);
  }

  void tri(double ax, double ay, int ca, double bx, double by, int cb, double cx, double cy, int cc) {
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
    _n++;
  }

  /// Four corners in order round the shape.
  void quad(
    double ax,
    double ay,
    int ca,
    double bx,
    double by,
    int cb,
    double cx,
    double cy,
    int cc,
    double dx,
    double dy,
    int cd,
  ) {
    tri(ax, ay, ca, bx, by, cb, cx, cy, cc);
    tri(ax, ay, ca, cx, cy, cc, dx, dy, cd);
  }

  /// A soft round glow: [inner] in the middle, [outer] at the rim. [sides]
  /// must divide 24.
  void disc(double x, double y, double r, int inner, int outer, {int sides = 12, double squash = 1}) {
    final step = _steps ~/ sides;
    var px = x + r, py = y;
    for (var i = step; i <= _steps; i += step) {
      final qx = x + _cos[i] * r, qy = y + _sin[i] * r * squash;
      tri(x, y, inner, px, py, outer, qx, qy, outer);
      px = qx;
      py = qy;
    }
  }

  /// A streak that is [width] wide at its head (hx, hy) and tapers to a
  /// point at its tail.
  void streak(double hx, double hy, double tx, double ty, double width, int head, int tail) {
    var nx = -(ty - hy), ny = tx - hx;
    final len = math.sqrt(nx * nx + ny * ny);
    if (len < 1e-4) return;
    nx *= width * 0.5 / len;
    ny *= width * 0.5 / len;
    tri(hx + nx, hy + ny, head, hx - nx, hy - ny, head, tx, ty, tail);
  }

  /// A strip between two points with its own width and colour at each end.
  void strip(double ax, double ay, double wa, int ca, double bx, double by, double wb, int cb) {
    var nx = -(by - ay), ny = bx - ax;
    final len = math.sqrt(nx * nx + ny * ny);
    if (len < 1e-4) return;
    nx /= len * 2;
    ny /= len * 2;
    quad(
      ax + nx * wa,
      ay + ny * wa,
      ca,
      ax - nx * wa,
      ay - ny * wa,
      ca,
      bx - nx * wb,
      by - ny * wb,
      cb,
      bx + nx * wb,
      by + ny * wb,
      cb,
    );
  }

  /// A four-pointed glint: arms [r] long and [thin] thick, turned by [turn].
  void star(double x, double y, double r, double thin, int inner, int outer, [double turn = 0]) {
    final c = math.cos(turn), s = math.sin(turn);
    for (var arm = 0; arm < 4; arm++) {
      // Each arm: the middle, and a long thin triangle on both sides of it.
      final ax = arm.isEven ? (arm == 0 ? r : -r) : 0.0;
      final ay = arm.isOdd ? (arm == 1 ? r : -r) : 0.0;
      final bx = arm.isEven ? 0.0 : thin, by = arm.isEven ? thin : 0.0;
      final tipX = x + ax * c - ay * s, tipY = y + ax * s + ay * c;
      final sideX = bx * c - by * s, sideY = bx * s + by * c;
      tri(x + sideX, y + sideY, inner, x - sideX, y - sideY, inner, tipX, tipY, outer);
    }
  }

  void flush(Canvas canvas) {
    if (_n == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_pos, 0, _n * 6),
      colors: Int32List.sublistView(_col, 0, _n * 3),
    );
    canvas.drawVertices(vertices, BlendMode.dst, _paint);
    vertices.dispose();
    _n = 0;
  }
}
