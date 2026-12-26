import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'camera3.dart';

/// Every light in the compound for one frame.
///
/// The same list does two jobs, so they always agree:
///  * [cutSheet] draws the darkness over the ground with a soft hole for each
///    light (one offscreen layer, no blurs);
///  * [at] tells the 3D scene how lit a spot is, so models standing in a hole
///    are lit and models outside it are nearly black.
class Lights {
  static const int maxPoints = 64;

  static const Color night = Color(0xFF0B1030);

  // Point lights: x, y, radius, strength.
  final Float32List _p = Float32List(maxPoints * 4);
  int _count = 0;

  // The torch beam.
  bool _beamOn = false;
  double _bx = 0, _by = 0, _bAim = 0, _bLen = 1, _bHalf = 0.5, _bBright = 1;
  double _bCos = 1, _bSin = 0;

  // The wave of light.
  bool _waveOn = false;
  double _wx = 0, _wy = 0, _wr = 0;

  /// How dark the night is right now: 0 is full light, about 0.93 is night.
  double dark = 0;

  final Paint _cut = Paint()..blendMode = BlendMode.dstOut;
  final Paint _fill = Paint();
  final Paint _layer = Paint();
  final Shader _pointShader = Gradient.radial(
    Offset.zero,
    1,
    const [Color(0xD9000000), Color(0x00000000)],
  );

  /// The beam along its length: nearly full to [beamHold], still [beamFar]
  /// strong at [beamReach] of the way (the rules count the whole length, so
  /// the light must not look shorter than it is), then a quick fall to the
  /// tip.
  static const double beamHold = 0.55, beamReach = 0.87, beamFar = 0.66;
  final Shader _beamShader = Gradient.radial(
    Offset.zero,
    1,
    const [Color(0xFF000000), Color(0xE6000000), Color(0xA8000000), Color(0x00000000)],
    const [0, beamHold, beamReach, 1],
  );

  /// The wave of light has a soft rim: full light up to [waveFull] of its
  /// radius, none beyond [waveEnd] of it.
  static const double waveFull = 0.9, waveEnd = 1.04;
  final Shader _waveShader = Gradient.radial(
    Offset.zero,
    1,
    const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
    const [0, waveFull / waveEnd, 1],
  );
  Path _beamPath = Path();
  double _beamPathHalf = -1;

  void clear() {
    _count = 0;
    _beamOn = false;
    _waveOn = false;
  }

  /// A round light on the ground at (x, y). [strength] 1 is a normal lamp.
  void point(double x, double y, double radius, [double strength = 1]) {
    if (_count >= maxPoints || radius <= 0 || strength <= 0) return;
    final i = _count++ * 4;
    _p[i] = x;
    _p[i + 1] = y;
    _p[i + 2] = radius;
    _p[i + 3] = strength > 1 ? 1 : strength;
  }

  void beam(double x, double y, double aim, double length, double halfAngle, double brightness) {
    _beamOn = true;
    _bx = x;
    _by = y;
    _bAim = aim;
    _bLen = length;
    _bHalf = halfAngle;
    _bBright = brightness;
    _bCos = math.cos(aim);
    _bSin = math.sin(aim);
  }

  /// Everything well inside this circle is fully lit; its rim is soft.
  void wave(double x, double y, double radius) {
    _waveOn = radius > 0;
    _wx = x;
    _wy = y;
    _wr = radius;
  }

  /// How lit the ground point (x, y) is, 0 to 1.
  double at(double x, double y) {
    if (dark <= 0) return 1;
    var rest = 1.0; // the share of darkness still left
    if (_waveOn) {
      final dx = x - _wx, dy = y - _wy;
      final d2 = dx * dx + dy * dy;
      final full = _wr * waveFull, end = _wr * waveEnd;
      if (d2 < full * full) return 1;
      if (d2 < end * end) rest = (math.sqrt(d2) - full) / (end - full);
    }
    if (_beamOn) {
      final dx = x - _bx, dy = y - _by;
      final d2 = dx * dx + dy * dy;
      if (d2 < _bLen * _bLen) {
        final d = math.sqrt(d2);
        final along = dx * _bCos + dy * _bSin;
        final across = (dx * _bSin - dy * _bCos).abs();
        final angle = math.atan2(across, along);
        if (angle < _bHalf) {
          final t = d / _bLen;
          var a = beamAlong(t);
          // Soften the edge of the cone a little.
          final edge = (_bHalf - angle) / 0.06;
          if (edge < 1) a *= edge;
          rest *= 1 - a * _bBright;
        }
      }
    }
    for (var i = 0; i < _count * 4; i += 4) {
      final dx = x - _p[i], dy = y - _p[i + 1];
      final r = _p[i + 2];
      final d2 = dx * dx + dy * dy;
      if (d2 < r * r) {
        rest *= 1 - 0.85 * _p[i + 3] * (1 - math.sqrt(d2) / r);
        // As good as fully lit: no need to ask the other lamps.
        if (rest < 0.01) return 1;
      }
    }
    return 1 - rest;
  }

  /// How strong the beam is [t] of the way along it (0 at the torch, 1 at
  /// the tip). The same curve as the stops of the beam's hole in the dark.
  static double beamAlong(double t) {
    if (t <= 0) return 1;
    if (t < beamHold) return 1 - 0.1 * t / beamHold;
    if (t < beamReach) return 0.9 - (0.9 - beamFar) * (t - beamHold) / (beamReach - beamHold);
    if (t < 1) return beamFar * (1 - t) / (1 - beamReach);
    return 0;
  }

  /// Draw the darkness over the ground. [screen] is the visible part of the
  /// screen in design units.
  void cutSheet(Canvas canvas, Camera3 cam, Rect screen, [void Function(Canvas canvas)? extraCuts]) {
    if (dark <= 0) return;
    canvas.saveLayer(screen, _layer);
    _fill.color = night.withValues(alpha: dark);
    canvas.drawRect(screen, _fill);
    canvas.transform(cam.groundMatrix);

    if (_beamOn) {
      if (_bHalf != _beamPathHalf) {
        _beamPathHalf = _bHalf;
        _beamPath = Path()
          ..moveTo(0, 0)
          ..arcTo(Rect.fromCircle(center: Offset.zero, radius: 1), -_bHalf, _bHalf * 2, false)
          ..close();
      }
      canvas.save();
      canvas.translate(_bx, _by);
      canvas.rotate(_bAim);
      canvas.scale(_bLen);
      _cut.shader = _beamShader;
      _cut.color = Color.fromRGBO(0, 0, 0, _bBright);
      canvas.drawPath(_beamPath, _cut);
      canvas.restore();
    }
    _cut.shader = _pointShader;
    for (var i = 0; i < _count * 4; i += 4) {
      _cut.color = Color.fromRGBO(0, 0, 0, _p[i + 3]);
      canvas.save();
      canvas.translate(_p[i], _p[i + 1]);
      canvas.scale(_p[i + 2]);
      canvas.drawCircle(Offset.zero, 1, _cut);
      canvas.restore();
    }
    _cut.color = const Color(0xFF000000);
    if (_waveOn) {
      _cut.shader = _waveShader;
      canvas.save();
      canvas.translate(_wx, _wy);
      canvas.scale(_wr * waveEnd);
      canvas.drawCircle(Offset.zero, 1, _cut);
      canvas.restore();
    }
    _cut.shader = null;
    extraCuts?.call(canvas);
    canvas.restore();
  }
}
