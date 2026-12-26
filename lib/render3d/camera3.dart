import 'dart:math' as math;
import 'dart:typed_data';

/// The camera that looks down into the compound.
///
/// World axes: x runs left to right and y runs from the far wall to the near
/// wall, exactly as in the rules (540 x 960); z is height above the ground.
/// Screen positions are in design units (the 540 x 960 box the HUD uses).
///
/// The camera never rolls or turns sideways, so the ground maps to the screen
/// through one simple matrix ([groundMatrix]) and flat drawings can be put on
/// the ground with an ordinary canvas transform.
class Camera3 {
  /// How steeply the camera looks down, from the horizontal.
  double pitch = 58 * math.pi / 180;

  /// Distance from the camera to the point it looks at. Bigger is flatter
  /// (less perspective).
  double distance = 2000;

  /// The ground point in the middle of the picture.
  double targetX = 270, targetY = 540;

  /// Focal length in design units, before [zoom].
  double focal = 1724;

  /// Where the target lands on the screen.
  double centerX = 270, centerY = 585;

  /// 1 is normal. Effects push this for a moment (the UP NEPA! punch).
  double zoom = 1;

  /// Added to the screen position of everything in the scene: screen shake.
  double shakeX = 0, shakeY = 0;

  // Worked out by [update].
  double _s = 0, _c = 0, _ex = 0, _ey = 0, _ez = 0, _f = 0, _x0 = 0, _y0 = 0;

  /// The last projected point.
  double sx = 0, sy = 0;

  /// The last unprojected point.
  double gx = 0, gy = 0;

  /// Canvas transform that puts ground coordinates (x, y at height 0) on the
  /// screen. Valid after [update].
  final Float64List groundMatrix = Float64List(16);

  Camera3() {
    update();
  }

  double get eyeX => _ex;
  double get eyeY => _ey;
  double get eyeZ => _ez;

  /// Where the target is on the screen and the focal length in use right
  /// now, with shake and zoom. Valid after [update].
  double get screenX => _x0;
  double get screenY => _y0;
  double get focalNow => _f;

  /// Call once a frame after changing any setting.
  void update() {
    _s = math.sin(pitch);
    _c = math.cos(pitch);
    _ex = targetX;
    _ey = targetY + distance * _c;
    _ez = distance * _s;
    _f = focal * zoom;
    _x0 = centerX + shakeX;
    _y0 = centerY + shakeY;
    final a = -_c;
    final k = _c * _ey + _s * _ez;
    final m = groundMatrix;
    m[0] = _f;
    m[1] = 0;
    m[2] = 0;
    m[3] = 0;
    m[4] = _x0 * a;
    m[5] = _y0 * a + _f * _s;
    m[6] = 0;
    m[7] = a;
    m[8] = 0;
    m[9] = 0;
    m[10] = 1;
    m[11] = 0;
    m[12] = _x0 * k - _f * _ex;
    m[13] = _y0 * k - _f * _s * _ey + _f * _ez * _c;
    m[14] = 0;
    m[15] = k;
  }

  /// Put a world point on the screen: sets [sx] and [sy] and returns the
  /// depth (distance along the view; bigger is further away).
  double project(double x, double y, double z) {
    final dy = y - _ey, dz = z - _ez;
    final depth = -_c * dy - _s * dz;
    final up = -_s * dy + _c * dz;
    final inv = _f / depth;
    sx = _x0 + (x - _ex) * inv;
    sy = _y0 - up * inv;
    return depth;
  }

  /// Design units per world unit at a world point: multiply a world size by
  /// this to get its size on the screen.
  double scaleAt(double x, double y, double z) {
    final depth = -_c * (y - _ey) - _s * (z - _ez);
    return _f / depth;
  }

  /// The ground point under a screen position: sets [gx] and [gy].
  void unproject(double screenX, double screenY) {
    final u = (screenX - _x0) / _f;
    final v = (_y0 - screenY) / _f;
    var d = v * _c - _s;
    // Above the horizon there is no ground: use a point far away instead.
    if (d > -0.05) d = -0.05;
    final dy = _ez * (v * _s + _c) / d;
    final depth = -_c * dy + _ez * _s;
    gx = _ex + u * depth;
    gy = _ey + dy;
  }
}
