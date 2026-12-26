import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../theme.dart';
import 'fx_math.dart';
import 'light_mesh.dart';

/// The big "UP NEPA!" lettering: chunky gold letters with a dark outline and
/// a thick lower edge, each one popping in after the last, with a glow and
/// slowly turning rays behind.
///
/// It starts large in the middle of the screen and moves up to sit above the
/// upgrade cards before they slide in.
class TitleCard {
  static const String _text = 'UPNEPA!';

  /// The gap after "UP", in font sizes.
  static const double _wordGap = 0.3;
  static const double _fontSize = 84;

  /// Where the middle of the title is: first, and after it has moved up.
  static const double _bigY = 366, _smallY = 284;
  static const double _bigScale = 1.14, _smallScale = 0.84;

  /// How deep the letters' lower edge is, in steps of [_sideStep]. Every
  /// step is one more big letter to draw each frame, so there are only two:
  /// the dark outline hides the join between them.
  static const int _sideSteps = 2;
  static const double _sideStep = 4.4;

  static const Color _outline = Color(0xFF2A0F4A);
  static const Color _side = Color(0xFFE2601C);
  static const Color _shine = Color(0xFFFFFFFF);

  // Built on first use, when the font is sure to be loaded.
  final List<TextPainter> _face = [], _edge = [], _under = [], _light = [];
  final List<double> _x = [];
  final List<Offset> _corner = [];
  final List<List<Offset>> _steps = [];
  double _width = 0;

  // The glow and the rays, in a unit circle.
  final Paint _glowPaint = Paint()
    ..blendMode = ui.BlendMode.plus
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      const [Color(0x99FFE08A), Color(0x44FFB73A), Color(0x00FF9A1F)],
      const [0, 0.5, 1],
    );
  static const Rect _unit = Rect.fromLTRB(-1, -1, 1, 1);

  /// One set of soft-edged rays round (x, y): bright down the middle of each
  /// ray, fading to nothing at its sides and its tip.
  static void _rays(LightMesh m, double x, double y, double reach, int count, double turn, double strength) {
    final hot = LightMesh.tint(0xFFF0B0, 0.5 * strength), mid = LightMesh.tint(0xFFD060, 0.3 * strength);
    const clear = 0x00FFB030;
    for (var i = 0; i < count; i++) {
      final a = turn + i * 2 * math.pi / count;
      final w = i.isEven ? 0.13 : 0.075;
      final len = reach * (i.isEven ? 1.0 : 0.72);
      final ca = math.cos(a), sa = math.sin(a);
      final kx = x + ca * len * 0.45, ky = y + sa * len * 0.45;
      final tx = x + ca * len, ty = y + sa * len;
      final lx = x + math.cos(a - w) * len * 0.55, ly = y + math.sin(a - w) * len * 0.55;
      final rx = x + math.cos(a + w) * len * 0.55, ry = y + math.sin(a + w) * len * 0.55;
      m.tri(x, y, hot, lx, ly, clear, kx, ky, mid);
      m.tri(x, y, hot, kx, ky, mid, rx, ry, clear);
      m.tri(kx, ky, mid, lx, ly, clear, tx, ty, clear);
      m.tri(kx, ky, mid, tx, ty, clear, rx, ry, clear);
    }
  }

  void _prepare() {
    if (_face.isNotEmpty) return;
    const base = TextStyle(fontFamily: gameFont, fontSize: _fontSize, height: 1);
    var x = 0.0;
    for (var i = 0; i < _text.length; i++) {
      TextPainter make(Paint paint) => TextPainter(
        text: TextSpan(
          text: _text[i],
          style: base.copyWith(foreground: paint),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final face = make(
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(0, _fontSize),
            const [Color(0xFFFFF6B8), Color(0xFFFFD84F), Color(0xFFFFA51F)],
            const [0.1, 0.5, 0.95],
          ),
      );
      _face.add(face);
      _edge.add(
        make(
          Paint()
            ..color = _outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = 11
            ..strokeJoin = StrokeJoin.round,
        ),
      );
      _under.add(make(Paint()..color = _side));
      _light.add(
        make(
          Paint()
            ..color = _shine
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeJoin = StrokeJoin.round,
        ),
      );
      if (i == 2) x += _fontSize * _wordGap;
      _x.add(x + face.width / 2);
      _corner.add(Offset(-face.width / 2, -face.height / 2));
      _steps.add([for (var k = 0; k <= _sideSteps; k++) Offset(-face.width / 2, -face.height / 2 + k * _sideStep)]);
      x += face.width + 3;
    }
    _width = x - 3;
    for (var i = 0; i < _x.length; i++) {
      _x[i] -= _width / 2;
    }
  }

  /// The huge one (after the boss) stands clear of the line the boss layer
  /// writes at design y 326: lower at first, higher once it has moved up.
  static const double _hugeBigY = 416, _hugeSmallY = 250;

  /// The middle of the title on the screen at time [t].
  static double centreY(double t, {bool huge = false}) =>
      mix(huge ? _hugeBigY : _bigY, huge ? _hugeSmallY : _smallY, TitleTiming.rise(t));

  static double _scale(double t, bool huge) =>
      mix(huge ? _bigScale * 1.08 : _bigScale, _smallScale, TitleTiming.rise(t));

  /// How strongly the glow and rays show, 0 to 1.
  static double _shineOf(double t, double leaving) {
    final rise = TitleTiming.rise(t);
    final gone = leaving < 0 ? 0.0 : clamp01(leaving / TitleTiming.leaveLength);
    return smooth(t / 0.3) * mix(1, 0.42, rise) * (1 - gone);
  }

  /// The glow and rays behind the letters. Drawn under the HUD and the
  /// cards. [t] is seconds since the wave began; [leaving] is seconds since
  /// the title began to leave, or below 0.
  void drawGlow(Canvas canvas, LightMesh m, double t, double leaving, double time, {required bool huge}) {
    final shine = _shineOf(t, leaving);
    if (shine <= 0.01) return;
    final rise = TitleTiming.rise(t);
    final y = centreY(t, huge: huge);
    final reach = (huge ? 560.0 : 430.0) * mix(1, 0.6, rise);
    _glowPaint.color = Color.fromRGBO(255, 255, 255, shine);
    canvas.save();
    canvas.translate(270, y);
    canvas.scale(reach * 0.74, reach * 0.4);
    canvas.drawRect(_unit, _glowPaint);
    canvas.restore();
    _rays(m, 270, y, reach, 12, time * 0.22, shine);
    // The huge one has a second, finer set turning the other way.
    if (huge) _rays(m, 270, y, reach * 1.3, 9, 0.4 - time * 0.15, shine * 0.8);
  }

  /// The letters themselves, and a few glints around them (added to
  /// [glints], which the caller flushes).
  void drawLetters(Canvas canvas, LightMesh glints, double t, double leaving, double time, {required bool huge}) {
    _prepare();
    final y = centreY(t, huge: huge);
    var scale = _scale(t, huge);
    // Never wider than the design box.
    if (_width * scale > 500) scale = 500 / _width;
    for (var i = 0; i < _face.length; i++) {
      var size = TitleTiming.pop(t, i);
      if (size <= 0) continue;
      if (leaving >= 0) size *= TitleTiming.leave(leaving, i);
      if (size <= 0.02) continue;
      // Squash as it lands: wide and low for a moment.
      final u = clamp01((t - TitleTiming.firstAt - TitleTiming.gap * i) / TitleTiming.popTime);
      final land = math.sin(u * math.pi) * (1 - u);
      final drop = -70 * (1 - u) * (1 - u) * (1 - u);
      final bob = math.sin(time * 2.6 + i * 0.8) * 3.0 * u;
      final lift = leaving < 0 ? 0.0 : -34 * clamp01((leaving - TitleTiming.leaveGap * i) / TitleTiming.leaveTime);
      final tilt =
          (i.isEven ? -0.045 : 0.045) + math.sin(time * 1.9 + i * 1.3) * 0.025 + (1 - u) * (i.isEven ? 0.3 : -0.3);
      // A gentle arch: the middle letters stand a little higher.
      final arch = (_x[i] / (_width / 2)) * (_x[i] / (_width / 2)) * 9;
      canvas.save();
      canvas.translate(270 + _x[i] * scale, y + (arch + drop + bob + lift) * scale);
      canvas.rotate(tilt);
      canvas.scale(scale * size * (1 + 0.22 * land), scale * size * (1 - 0.2 * land));
      final steps = _steps[i];
      // The dark slab, the orange lower edge, then the gold face.
      _edge[i].paint(canvas, steps[_sideSteps]);
      _edge[i].paint(canvas, steps[0]);
      for (var k = _sideSteps; k >= 1; k--) {
        _under[i].paint(canvas, steps[k]);
      }
      _light[i].paint(canvas, _corner[i]);
      _face[i].paint(canvas, _corner[i]);
      canvas.restore();
    }
    // Glints that twinkle one after another around the lettering.
    final shine = _shineOf(t, leaving);
    if (shine > 0.05 && t > 0.5) {
      for (var k = 0; k < 6; k++) {
        final beat = (time * 0.9 + k * 0.37) % 1.0;
        final twinkle = math.sin(beat * math.pi);
        if (twinkle < 0.05) continue;
        final gx = 270 + (hash01(k * 3.1) - 0.5) * _width * scale * 1.1;
        final gy = y + (k.isEven ? -1 : 1) * (38 + 18 * hash01(k * 5.7)) * scale;
        final r = (10 + 12 * hash01(k * 9.3)) * twinkle * scale;
        glints.star(gx, gy, r, r * 0.16, LightMesh.tint(0xFFFFFF, shine * twinkle), 0x00FFE9A0, time * 0.6);
        glints.disc(gx, gy, r * 0.5, LightMesh.tint(0xFFF3C0, 0.5 * shine * twinkle), 0x00FFE9A0, sides: 8);
      }
    }
  }
}
