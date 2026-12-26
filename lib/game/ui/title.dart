import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../theme.dart';
import 'kit.dart';

/// One letter of the logo, with every coat of paint it needs laid out once.
class _Letter {
  _Letter(String ch, this.size, this.tilt) {
    TextPainter make(Paint paint) => TextPainter(
      text: TextSpan(
        text: ch,
        style: TextStyle(fontFamily: gameFont, fontSize: size, foreground: paint),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    Paint flat(Color c) => Paint()..color = c;

    _outline = make(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.15
        ..strokeJoin = StrokeJoin.round
        ..color = inkBlue,
    );
    width = _outline.width;
    final h = _outline.height;
    _lit = make(
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, -h * 0.3),
          Offset(0, h * 0.32),
          const [Color(0xFFFFFBE0), warmYellow, Color(0xFFFFAE2B)],
          const [0, 0.5, 1],
        ),
    );
    _litUnder = make(flat(const Color(0xFFC0620E)));
    _off = make(flat(const Color(0xFF34407F)));
    _offUnder = make(flat(const Color(0xFF1B2352)));
    depth = size * 0.065;
    _at = Offset(-width / 2, -h / 2);
    _atUnder = _at.translate(0, depth);
    _atDeep = _at.translate(0, depth + 4);
    _atShadow = _at.translate(0, depth + 13);
  }

  final double size, tilt;
  late final double width, depth;
  late final TextPainter _outline, _lit, _litUnder, _off, _offUnder;
  late final Offset _at, _atUnder, _atDeep, _atShadow;

  /// Where the middle of the letter goes, set by the row it is in.
  double x = 0, y = 0;

  void draw(Canvas canvas, bool on) {
    // A fat ink outline, pulled downwards to give the letter a thick side.
    _outline.paint(canvas, _atDeep);
    _outline.paint(canvas, _atUnder);
    _outline.paint(canvas, _at);
    (on ? _litUnder : _offUnder).paint(canvas, _atUnder);
    (on ? _lit : _off).paint(canvas, _at);
  }

  void drawShadow(Canvas canvas) => _outline.paint(canvas, _atShadow);
}

/// The "UP NEPA!" logo of the start screen: fat letters that come on like
/// bulbs, one after another, under a hanging bulb that lights first.
class TitleLogo {
  TitleLogo() {
    _row(_up, 232, 172, 440);
    _row(_nepa, 270, 296, 476);
  }

  static const double _upSize = 104, _nepaSize = 152;

  /// When the bulb comes on, the first letter after it, and the gap between
  /// letters, in seconds from the moment the start screen appears.
  static const double _bulbOn = 0.3, _firstOn = 0.75, _gap = 0.12;

  /// Seconds between the little flickers of a letter once all are lit.
  static const double _idleEvery = 5.3;

  static const double _bulbX = 404, _bulbY = 156;

  final List<_Letter> _up = [_Letter('U', _upSize, -0.07), _Letter('P', _upSize, 0.05)];
  final List<_Letter> _nepa = [
    _Letter('N', _nepaSize, -0.05),
    _Letter('E', _nepaSize, 0.03),
    _Letter('P', _nepaSize, -0.03),
    _Letter('A', _nepaSize, 0.04),
    _Letter('!', _nepaSize, 0.1),
  ];
  late final List<_Letter> _all = [..._up, ..._nepa];
  double _upScale = 1, _nepaScale = 1;

  final Paint _glow = Paint()
    ..blendMode = BlendMode.plus
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      const [Color(0x55FFC44A), Color(0x1AFFB030), Color(0x00FFB030)],
      const [0, 0.5, 1],
    );
  final Paint _fill = Paint();
  final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  final Path _glass = Path()
    ..addOval(Rect.fromCircle(center: const Offset(0, 10), radius: 25))
    ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-13, -22, 13, 4), const Radius.circular(5)));
  final Path _filament = Path()
    ..moveTo(-9, -8)
    ..lineTo(-9, 6)
    ..lineTo(-4, 14)
    ..lineTo(0, 5)
    ..lineTo(4, 14)
    ..lineTo(9, 6)
    ..lineTo(9, -8);
  static final RRect _socket = RRect.fromRectAndRadius(
    const Rect.fromLTRB(-14, -42, 14, -18),
    const Radius.circular(5),
  );

  /// Put a row of letters side by side, centred on [cx], no wider than [fit].
  void _row(List<_Letter> row, double cx, double cy, double fit) {
    const overlap = 0.04;
    var total = 0.0;
    for (final l in row) {
      total += l.width - l.size * overlap;
    }
    final scale = math.min(1.0, fit / total);
    if (identical(row, _up)) {
      _upScale = scale;
    } else {
      _nepaScale = scale;
    }
    var x = cx - total * scale / 2;
    for (final l in row) {
      final w = (l.width - l.size * overlap) * scale;
      l
        ..x = x + w / 2
        ..y = cy;
      x += w;
    }
  }

  /// How lit something is that switches on at [start]: it stutters like a
  /// bulb on bad current, then stays on. With [calm] it just comes on.
  static bool lit(double t, double start, {required bool calm}) {
    final u = t - start;
    if (u < 0) return false;
    if (calm) return true;
    if (u < 0.05) return true;
    if (u < 0.11) return false;
    if (u < 0.15) return true;
    if (u < 0.2) return false;
    return true;
  }

  /// When letter [i] (0 is the U) starts to come on.
  static double letterStart(int i) => _firstOn + i * _gap;

  /// Whether the hanging bulb is lit at [t].
  static bool bulbLit(double t, {required bool calm}) => lit(t, _bulbOn, calm: calm);

  /// The share of the letters that are lit at [t], 0 to 1.
  static double lettersLit(double t, {required bool calm}) {
    var n = 0;
    for (var i = 0; i < 7; i++) {
      if (lit(t, letterStart(i), calm: calm)) n++;
    }
    return n / 7;
  }

  /// Where the bulb was last drawn (it sways).
  double bulbAtX = _bulbX, bulbAtY = _bulbY;

  /// When the whole logo is lit and still.
  static double get settled => letterStart(6) + 0.8;

  /// [t] is seconds since the start screen appeared; [top] is the top of the
  /// visible screen, where the bulb's wire comes from.
  void draw(Canvas canvas, double t, double clock, double top, {required bool calm}) {
    // Which letter, if any, is in the middle of an idle flicker.
    var dipped = -1;
    if (!calm && t > settled) {
      final beat = (t - settled) / _idleEvery;
      final phase = beat - beat.floorToDouble();
      if (phase > 0.9 && (phase < 0.915 || (phase > 0.93 && phase < 0.94))) dipped = (beat.floor() * 3) % _all.length;
    }
    final bulbLit = lit(t, _bulbOn, calm: calm);

    // Light first, behind everything.
    for (var i = 0; i < _all.length; i++) {
      final l = _all[i];
      if (i == dipped || !lit(t, letterStart(i), calm: calm)) continue;
      _disc(canvas, l.x, l.y, l.size * 0.78);
    }
    final sway = 0.06 * math.sin(clock * 1.3);
    final length = _bulbY - top;
    final bx = _bulbX + math.sin(sway) * length * 0.25, by = _bulbY;
    bulbAtX = bx;
    bulbAtY = by;
    if (bulbLit) {
      _disc(canvas, bx, by + 8, 150);
      _disc(canvas, bx, by + 8, 60);
    }

    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < _all.length; i++) {
        final l = _all[i];
        final start = letterStart(i);
        final on = i != dipped && lit(t, start, calm: calm);
        // The letter jumps as it catches, then bobs gently for ever.
        final since = t - start - (calm ? 0 : 0.2);
        final jump = since > 0 && since < 1.2 ? spring(since) : 0.0;
        final scale = (i < _up.length ? _upScale : _nepaScale) * (1 + 0.26 * jump);
        final bob = math.sin(clock * 1.8 + i * 0.8) * 2.5 - 14 * jump;
        canvas.save();
        canvas.translate(l.x, l.y + bob);
        canvas.rotate(l.tilt + 0.02 * math.sin(clock * 1.1 + i * 1.7));
        canvas.scale(scale);
        if (pass == 0) {
          l.drawShadow(canvas);
        } else {
          l.draw(canvas, on);
        }
        canvas.restore();
      }
    }
    _bulb(canvas, bx, by, top, sway, bulbLit);
  }

  void _disc(Canvas canvas, double x, double y, double radius) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(radius);
    canvas.drawCircle(Offset.zero, 1, _glow);
    canvas.restore();
  }

  void _bulb(Canvas canvas, double x, double y, double top, double sway, bool on) {
    // The wire, from off the top of the screen.
    _line
      ..color = inkBlue
      ..strokeWidth = 7;
    canvas.drawLine(Offset(_bulbX, top - 4), Offset(x, y - 38), _line);
    _line
      ..color = const Color(0xFF4B5596)
      ..strokeWidth = 3;
    canvas.drawLine(Offset(_bulbX, top - 4), Offset(x, y - 38), _line);

    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(-sway * 1.5);
    _line
      ..color = inkBlue
      ..strokeWidth = 8;
    canvas.drawPath(_glass, _line);
    canvas.drawRRect(_socket, _line);
    _fill.color = on ? cream : const Color(0xFF2A3470);
    canvas.drawPath(_glass, _fill);
    if (on) {
      _fill.color = warmYellow;
      canvas.drawCircle(const Offset(0, 12), 17, _fill);
      _fill.color = cream;
      canvas.drawCircle(const Offset(0, 11), 11, _fill);
    }
    _line
      ..color = on ? deepYellow : const Color(0xFF5E69B0)
      ..strokeWidth = 2.5;
    canvas.drawPath(_filament, _line);
    _fill.color = const Color(0xFF59639F);
    canvas.drawRRect(_socket, _fill);
    _fill.color = const Color(0xFF3B4580);
    canvas.drawRect(const Rect.fromLTRB(-14, -35, 14, -31), _fill);
    canvas.drawRect(const Rect.fromLTRB(-14, -27, 14, -23), _fill);
    _fill.color = on ? const Color(0xE6FFFFFF) : const Color(0x55FFFFFF);
    canvas.drawOval(const Rect.fromLTWH(-17, -6, 9, 14), _fill);
    canvas.restore();
  }
}
