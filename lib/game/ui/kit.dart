import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../theme.dart';

/// The building blocks of the interface: words, chunky buttons, switches,
/// panels and little pictures. Everything is built once and reused, so
/// drawing a frame makes no new shapes.

final Paint _fill = Paint();
final Paint _line = Paint()
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

/// A piece of text that is laid out only when its words change.
class Label {
  Label(this.style, [String text = '']) {
    set(text);
  }

  final TextStyle style;
  final TextPainter _painter = TextPainter(textDirection: TextDirection.ltr);
  String? _text;

  String get text => _text ?? '';
  double get width => _painter.width;
  double get height => _painter.height;

  void set(String text) {
    if (text == _text) return;
    _text = text;
    _painter
      ..text = TextSpan(text: text, style: style)
      ..layout();
  }

  /// Draw with the point ([ax], [ay]) of the text box at ([x], [y]): 0.5, 0.5
  /// is the middle; 1, 0.5 is the middle of the right edge.
  void draw(Canvas canvas, double x, double y, {double ax = 0.5, double ay = 0.5}) {
    _painter.paint(canvas, Offset(x - width * ax, y - height * ay));
  }

  /// Draw centred on ([x], [y]) at [scale].
  void drawScaled(Canvas canvas, double x, double y, double scale) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(scale);
    _painter.paint(canvas, Offset(-width / 2, -height / 2));
    canvas.restore();
  }
}

/// The colours of a button: its face, the lighter band across the top of the
/// face, and the underside that shows below it.
class ButtonLook {
  const ButtonLook(this.face, this.shine, this.under);

  final Color face, shine, under;

  static const ButtonLook yellow = ButtonLook(warmYellow, Color(0xFFFFE68F), deepYellow);
  static const ButtonLook blue = ButtonLook(panelLight, Color(0xFF4254B0), panelDeep);
}

/// A chunky button: a face that sits on a darker underside and sinks into it
/// when pressed.
///
/// Presses arrive as single taps, so the button shows itself pressed for a
/// moment and reports the press ([update] returns true) once it is down.
class UiButton {
  UiButton(this.rect, {this.look = ButtonLook.yellow, double radius = 22, this.depth = 8})
    : _face = RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      _under = RRect.fromRectAndRadius(rect.shift(Offset(0, depth)), Radius.circular(radius)),
      _edge = RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left - 4, rect.top - 4, rect.right + 4, rect.bottom + depth + 4),
        Radius.circular(radius + 4),
      ),
      _shadow = RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left - 2, rect.top + 8, rect.right + 2, rect.bottom + depth + 12),
        Radius.circular(radius + 4),
      ),
      _shine = RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left + 7, rect.top + 6, rect.right - 7, rect.top + rect.height * 0.46),
        Radius.circular(math.max(4, radius - 7)),
      );

  /// How long the face takes to go down and come back, in seconds.
  static const double pressTime = 0.16;

  /// The touch target.
  final Rect rect;
  final ButtonLook look;
  final double depth;
  final RRect _face, _under, _edge, _shadow, _shine;

  /// 1 at the moment of the press, falling to 0.
  double _press = 0;
  bool _waiting = false;

  /// Held down from outside (a button that acts when the finger lifts).
  bool held = false;

  bool hit(double x, double y) => rect.contains(Offset(x, y));

  /// Show the press, and report it from [update] a moment later.
  void press() {
    _press = 1;
    _waiting = true;
  }

  /// Forget a press that has not been reported yet.
  void cancel() {
    _press = 0;
    _waiting = false;
    held = false;
  }

  /// Returns true once, when a press has had time to show.
  bool update(double dt) {
    if (_press > 0) _press = math.max(0, _press - dt / pressTime);
    if (_waiting && _press <= 0.5) {
      _waiting = false;
      return true;
    }
    return false;
  }

  /// How far the face has sunk, 0 to 1.
  double get sink => held ? 1 : math.sin(_press * math.pi);

  /// How far down, in design units, anything drawn on the face must move.
  double get faceShift => sink * (depth - 2);

  double get centreX => rect.center.dx;
  double get centreY => rect.center.dy + faceShift;

  /// Draw the body. The caller draws the words or the picture on top, moved
  /// down by [faceShift].
  void draw(Canvas canvas, {double dim = 0}) {
    _fill.color = const Color(0x59060920);
    canvas.drawRRect(_shadow, _fill);
    _fill.color = inkBlue;
    canvas.drawRRect(_edge, _fill);
    _fill.color = look.under;
    canvas.drawRRect(_under, _fill);
    canvas.save();
    canvas.translate(0, faceShift);
    _fill.color = look.face;
    canvas.drawRRect(_face, _fill);
    _fill.color = look.shine;
    canvas.drawRRect(_shine, _fill);
    if (dim > 0) {
      _fill.color = inkBlue.withValues(alpha: dim);
      canvas.drawRRect(_face, _fill);
    }
    canvas.restore();
  }
}

/// A raised panel that screens put their words on.
class Panel {
  Panel(this.rect, {double radius = 28})
    : _face = RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      _edge = RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left - 5, rect.top - 5, rect.right + 5, rect.bottom + 13),
        Radius.circular(radius + 5),
      ),
      _under = RRect.fromRectAndRadius(rect.shift(const Offset(0, 8)), Radius.circular(radius)),
      _shadow = RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left, rect.top + 14, rect.right, rect.bottom + 26),
        Radius.circular(radius + 5),
      ),
      _rim = RRect.fromRectAndRadius(rect.deflate(5), Radius.circular(radius - 5));

  final Rect rect;
  final RRect _face, _edge, _under, _shadow, _rim;

  void draw(Canvas canvas) {
    _fill.color = const Color(0x66060920);
    canvas.drawRRect(_shadow, _fill);
    _fill.color = inkBlue;
    canvas.drawRRect(_edge, _fill);
    _fill.color = panelDeep;
    canvas.drawRRect(_under, _fill);
    _fill.color = panelBlue;
    canvas.drawRRect(_face, _fill);
    _line
      ..color = const Color(0xFF34449A)
      ..strokeWidth = 3;
    canvas.drawRRect(_rim, _line);
  }
}

/// A chunky on/off switch. The knob slides; [update] moves it.
class UiSwitch {
  UiSwitch(this.rect)
    : _track = RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      _edge = RRect.fromRectAndRadius(rect.inflate(4), Radius.circular(rect.height / 2 + 4)),
      _dip = RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left, rect.top, rect.right, rect.top + rect.height * 0.42),
        Radius.circular(rect.height / 2),
      );

  final Rect rect;
  final RRect _track, _edge, _dip;

  /// Where the knob is: 0 off, 1 on.
  double at = 0;

  /// Put the knob where it belongs without sliding (when the panel opens).
  void snap(bool on) => at = on ? 1 : 0;

  void update(double dt, bool on) {
    final to = on ? 1.0 : 0.0;
    at += (to - at) * math.min(1, dt * 18);
    if ((to - at).abs() < 0.01) at = to;
  }

  void draw(Canvas canvas) {
    _fill.color = inkBlue;
    canvas.drawRRect(_edge, _fill);
    _fill.color = Color.lerp(const Color(0xFF151C4A), warmYellow, at)!;
    canvas.drawRRect(_track, _fill);
    // The top of the track is in shade: the knob sits in a groove.
    _fill.color = Color.lerp(const Color(0xFF0E1438), const Color(0xFFEFB53A), at)!;
    canvas.drawRRect(_dip, _fill);
    final r = rect.height / 2;
    final x = rect.left + r + (rect.width - 2 * r) * at, y = rect.center.dy;
    _fill.color = inkBlue;
    canvas.drawCircle(Offset(x, y + 2), r + 1, _fill);
    _fill.color = Color.lerp(const Color(0xFF7C86C9), const Color(0xFFD9B23C), at)!;
    canvas.drawCircle(Offset(x, y + 1), r - 3, _fill);
    _fill.color = Color.lerp(paleBlue, cream, at)!;
    canvas.drawCircle(Offset(x, y - 2), r - 4, _fill);
    _fill.color = const Color(0x99FFFFFF);
    canvas.drawCircle(Offset(x - r * 0.28, y - r * 0.38), r * 0.2, _fill);
  }
}

// ── Little pictures, all drawn about (0, 0) at size 1 ───────────────────────

/// A heart about one unit across each way from its middle.
final Path heartPath = Path()
  ..moveTo(0, 0.92)
  ..cubicTo(-0.35, 0.62, -1.05, 0.22, -1.05, -0.36)
  ..cubicTo(-1.05, -0.84, -0.68, -1.0, -0.5, -1.0)
  ..cubicTo(-0.22, -1.0, -0.06, -0.82, 0, -0.62)
  ..cubicTo(0.06, -0.82, 0.22, -1.0, 0.5, -1.0)
  ..cubicTo(0.68, -1.0, 1.05, -0.84, 1.05, -0.36)
  ..cubicTo(1.05, 0.22, 0.35, 0.62, 0, 0.92)
  ..close();

/// A lightning bolt.
final Path boltPath = Path()
  ..moveTo(0.25, -1)
  ..lineTo(-0.6, 0.15)
  ..lineTo(-0.05, 0.15)
  ..lineTo(-0.3, 1)
  ..lineTo(0.6, -0.2)
  ..lineTo(0.05, -0.2)
  ..close();

/// A play triangle with soft corners (drawn filled and stroked).
final Path playPath = Path()
  ..moveTo(-0.6, -0.85)
  ..lineTo(0.85, 0)
  ..lineTo(-0.6, 0.85)
  ..close();

/// A five-pointed star.
final Path starPath = _star(5, 1, 0.45);

/// A crescent moon.
final Path moonPath = Path.combine(
  PathOperation.difference,
  Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 1)),
  Path()..addOval(Rect.fromCircle(center: const Offset(0.5, -0.3), radius: 0.85)),
);

/// A gear with a hole in the middle.
final Path gearPath = _gear();

/// Rays for a sunburst, about one unit long.
final Path raysPath = _rays(12);

Path _star(int points, double outer, double inner) {
  final p = Path();
  for (var i = 0; i < points * 2; i++) {
    final r = i.isEven ? outer : inner;
    final a = -math.pi / 2 + i * math.pi / points;
    if (i == 0) {
      p.moveTo(math.cos(a) * r, math.sin(a) * r);
    } else {
      p.lineTo(math.cos(a) * r, math.sin(a) * r);
    }
  }
  return p..close();
}

Path _gear() {
  const teeth = 8;
  final p = Path()..fillType = PathFillType.evenOdd;
  for (var i = 0; i < teeth; i++) {
    final a = i * 2 * math.pi / teeth;
    const half = 0.2, tip = 0.13;
    void to(double angle, double r, bool first) {
      final x = math.cos(angle) * r, y = math.sin(angle) * r;
      first ? p.moveTo(x, y) : p.lineTo(x, y);
    }

    to(a - half, 0.72, i == 0);
    to(a - tip, 1, false);
    to(a + tip, 1, false);
    to(a + half, 0.72, false);
  }
  p.close();
  p.addOval(Rect.fromCircle(center: Offset.zero, radius: 0.32));
  return p;
}

Path _rays(int count) {
  final p = Path();
  for (var i = 0; i < count; i++) {
    final a = i * 2 * math.pi / count;
    const half = 0.11;
    p
      ..moveTo(0, 0)
      ..lineTo(math.cos(a - half), math.sin(a - half))
      ..lineTo(math.cos(a + half), math.sin(a + half))
      ..close();
  }
  return p;
}

/// Draw one of the unit pictures at ([x], [y]), [size] units from its middle
/// to its edge, with an ink outline [outline] design units thick.
void drawIcon(
  Canvas canvas,
  Path path,
  double x,
  double y,
  double size,
  Color color, {
  double outline = 0,
  double turn = 0,
  double squashX = 1,
  Color outlineColor = inkBlue,
}) {
  canvas.save();
  canvas.translate(x, y);
  if (turn != 0) canvas.rotate(turn);
  canvas.scale(size * squashX, size);
  if (outline > 0) {
    _line
      ..color = outlineColor
      ..strokeWidth = outline * 2 / size;
    canvas.drawPath(path, _line);
  }
  _fill.color = color;
  canvas.drawPath(path, _fill);
  canvas.restore();
}

/// A spring that has just been let go: starts at 1, swings through 0 and
/// settles there. [t] is seconds since the release.
double spring(double t, {double speed = 16, double damping = 7}) => math.exp(-damping * t) * math.cos(speed * t);

/// 0 to 1, fast then gentle.
double easeOut(double t) {
  final u = 1 - t.clamp(0.0, 1.0);
  return 1 - u * u * u;
}

/// Grows from 0 past 1 and settles on 1: the way things pop in. [t] is 0 to 1.
double popIn(double t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  const s = 2.2;
  final u = t - 1;
  return 1 + u * u * ((s + 1) * u + s);
}
