import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'fx_math.dart';

/// Warnings on the ground before an attack lands. The meaning is the rules':
/// a circle or a band that fills up as the attack gets closer. On top of
/// that: a rim that pulses faster and faster, turning hazard dashes round a
/// circle, chevrons running along a line the way the attack will go, and
/// one flash at the moment it lands.
class WarningsFx {
  static const Color _red = Color(0xFFFF4A2E);
  static const Color _yellow = Color(0xFFFFD45A);
  static const Rect _unit = Rect.fromLTRB(-1, -1, 1, 1);
  static const Rect _markBar = Rect.fromLTRB(-3.2, -15, 3.2, 3);
  static const Rect _markDot = Rect.fromLTRB(-3.2, 7, 3.2, 13.4);

  /// A warning circle at least this big counts as a heavy blow.
  static const double _heavy = 60;
  static const Color _dust = Color(0xFFB9AD98);

  /// How long the flash at the moment of impact lasts.
  static const double _flashTime = 0.24;
  static const int _maxFlashes = 8;

  // Each warning as it was last frame, to notice the moment it ends.
  final Uint8List _was = Uint8List(b.maxTelegraphs);
  final Float32List _age = Float32List(b.maxTelegraphs), _left = Float32List(b.maxTelegraphs);
  final Float32List _geo = Float32List(b.maxTelegraphs * 5);
  final Uint8List _line = Uint8List(b.maxTelegraphs);

  // Flashes: age (below 0 is free), line?, then x, y, x2, y2, size.
  final Float32List _flashAge = Float32List(_maxFlashes)..fillRange(0, _maxFlashes, -1);
  final Uint8List _flashLine = Uint8List(_maxFlashes);
  final Float32List _flashGeo = Float32List(_maxFlashes * 5);
  int _nextFlash = 0;
  final Paint _flashFill = Paint()..blendMode = BlendMode.plus;
  final Paint _flashEdge = Paint()
    ..blendMode = BlendMode.plus
    ..style = PaintingStyle.stroke;

  void update(double dt, SimView v) {
    for (var i = 0; i < _maxFlashes; i++) {
      if (_flashAge[i] < 0) continue;
      _flashAge[i] += dt;
      if (_flashAge[i] >= _flashTime) _flashAge[i] = -1;
    }
    final list = v.sim.telegraphs;
    final dark = v.sim.phase == Phase.dark;
    for (var i = 0; i < list.length; i++) {
      final t = list[i];
      // It ran its full time (it was not called off): the attack landed.
      if (_was[i] == 1 && (!t.active || t.age < _age[i]) && _left[i] < 0.08 && dark) {
        final f = _nextFlash;
        _nextFlash = (_nextFlash + 1) % _maxFlashes;
        _flashAge[f] = 0;
        _flashLine[f] = _line[i];
        for (var k = 0; k < 5; k++) {
          _flashGeo[f * 5 + k] = _geo[i * 5 + k];
        }
        // A big circle is something heavy coming down (the boss's slam):
        // the blow lands here, in this circle and nowhere else, so this is
        // where the dust and the sparks fly.
        final size = _geo[i * 5 + 4];
        if (_line[i] == 0 && size >= _heavy) {
          final x = _geo[i * 5], y = _geo[i * 5 + 1];
          v.fx.burst(x, y, 3, 12, _dust,
              speed: 150, up: 60, life: 0.6, size: 9, gravity: 60, drag: 3.2, glow: 0.3, spread: size * 0.8);
          v.fx.burst(x, y, 5, 8, _yellow, speed: 170, up: 230, life: 0.45, size: 3.6, gravity: 620, spread: size * 0.5);
        }
      }
      _was[i] = t.active ? 1 : 0;
      if (!t.active) continue;
      _age[i] = t.age;
      _left[i] = t.duration - t.age;
      _line[i] = t.line ? 1 : 0;
      final g = i * 5;
      _geo[g] = t.x;
      _geo[g + 1] = t.y;
      _geo[g + 2] = t.x2;
      _geo[g + 3] = t.y2;
      _geo[g + 4] = t.size;
    }
  }

  /// Drawn on the ground, over the darkness.
  void groundGlow(Canvas canvas, SimView v) {
    final calm = v.settings.calm;
    for (final t in v.sim.telegraphs) {
      if (!t.active) continue;
      final share = clamp01(t.age / t.duration);
      // The beat gets quicker as the attack gets closer.
      final pulse = calm ? 0.5 : 0.5 + 0.5 * math.sin(t.age * (7 + 15 * share));
      if (t.line) {
        _lineWarning(canvas, v, t, share, pulse);
      } else {
        _circleWarning(canvas, v, t, share, pulse);
      }
    }
    for (var i = 0; i < _maxFlashes; i++) {
      final age = _flashAge[i];
      if (age < 0) continue;
      final u = age / _flashTime;
      final g = i * 5;
      // Added light, so it glows on the dark ground instead of clouding it.
      final a = (calm ? 0.4 : 0.75) * (1 - u) * (1 - u);
      final size = _flashGeo[g + 4];
      _flashFill.color = Color.fromRGBO(255, 140, 60, a * 0.55);
      _flashEdge.color = Color.fromRGBO(255, 225, 170, a);
      if (_flashLine[i] == 1) {
        final from = Offset(_flashGeo[g], _flashGeo[g + 1]), to = Offset(_flashGeo[g + 2], _flashGeo[g + 3]);
        _flashEdge.strokeWidth = size * (1 + 0.5 * u);
        canvas.drawLine(from, to, _flashEdge);
      } else {
        final at = Offset(_flashGeo[g], _flashGeo[g + 1]);
        canvas.drawCircle(at, size, _flashFill);
        _flashEdge.strokeWidth = 8 * (1 - u) + 1.5;
        // The rim stays on the circle: what it marks is what was hit.
        canvas.drawCircle(at, size * (1 + 0.06 * u), _flashEdge);
      }
    }
  }

  void _circleWarning(Canvas canvas, SimView v, Telegraph t, double share, double pulse) {
    final size = t.size;
    canvas.save();
    canvas.translate(t.x, t.y);
    canvas.save();
    canvas.scale(size);
    v.fill.color = const Color(0x38FF4A2E);
    canvas.drawCircle(Offset.zero, 1, v.fill);
    v.fill.color = const Color(0x8CFF4A2E);
    canvas.drawCircle(Offset.zero, share, v.fill);
    v.stroke
      ..color = const Color(0xD0FFB03A)
      ..strokeWidth = 2.2 / size;
    canvas.drawCircle(Offset.zero, share, v.stroke);
    v.stroke
      ..color = _red.withValues(alpha: 0.75 + 0.25 * pulse)
      ..strokeWidth = (3.5 + 2.5 * pulse) / size;
    canvas.drawCircle(Offset.zero, 1, v.stroke);
    // Hazard dashes turning round the outside.
    final out = 1 + 7 / size;
    canvas.scale(out);
    canvas.rotate(v.time * (v.settings.calm ? 0.5 : 1.3));
    v.stroke
      ..color = _yellow
      ..strokeWidth = 3.6 / (size * out);
    const dashes = 8;
    for (var k = 0; k < dashes; k++) {
      canvas.drawArc(_unit, k * 2 * math.pi / dashes, math.pi / dashes * 0.9, false, v.stroke);
    }
    canvas.restore();
    // An exclamation mark in the middle of the bigger ones.
    if (size >= 24) {
      final k = math.min(1.7, size / 34) * (0.92 + 0.12 * pulse);
      canvas.scale(k);
      v.fill.color = const Color(0xF0FFF0C0);
      canvas.drawRect(_markBar, v.fill);
      canvas.drawRect(_markDot, v.fill);
    }
    canvas.restore();
  }

  void _lineWarning(Canvas canvas, SimView v, Telegraph t, double share, double pulse) {
    final dx = t.x2 - t.x, dy = t.y2 - t.y;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1) return;
    final half = t.size / 2;
    canvas.save();
    canvas.translate(t.x, t.y);
    canvas.rotate(math.atan2(dy, dx));
    final end = Offset(len, 0);
    final lip = Offset(len * share, 0);
    v.stroke
      ..color = const Color(0x40FF4A2E)
      ..strokeWidth = t.size;
    canvas.drawLine(Offset.zero, end, v.stroke);
    v.stroke.color = const Color(0x90FF4A2E);
    canvas.drawLine(Offset.zero, lip, v.stroke);
    // Bright edges down both sides.
    v.stroke
      ..color = _red.withValues(alpha: 0.75 + 0.25 * pulse)
      ..strokeWidth = 2.5 + 1.5 * pulse;
    canvas.drawLine(Offset(0, -half), Offset(len, -half), v.stroke);
    canvas.drawLine(Offset(0, half), Offset(len, half), v.stroke);
    // Chevrons running the way the attack will go.
    final gap = math.max(30.0, len / 16);
    final arm = math.max(half * 0.62, 5.0);
    final back = math.min(arm, 11.0);
    final start = (v.time * (v.settings.calm ? 60 : 150)) % gap;
    v.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    for (var x = start + back; x < len; x += gap) {
      v.stroke.color = x <= len * share ? _yellow : const Color(0x80FFD45A);
      final tip = Offset(x, 0);
      canvas.drawLine(Offset(x - back, -arm), tip, v.stroke);
      canvas.drawLine(Offset(x - back, arm), tip, v.stroke);
    }
    v.stroke.strokeCap = StrokeCap.butt;
    // The front of the filling part.
    v.stroke
      ..color = const Color(0xFFFFE9A0)
      ..strokeWidth = 3;
    canvas.drawLine(Offset(len * share, -half), Offset(len * share, half), v.stroke);
    canvas.restore();
  }
}
