import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../balance.dart' as b;
import '../theme.dart';
import 'boss_motion.dart';

/// The boss's name and health bar, in the strip below the HUD (design y 114
/// to 150): a chunky bar with a pale trail where health has just been lost,
/// a jump when it is hit, a notch where it gets angry, and a red-hot look
/// when it overheats.
class BossBar {
  static const double stripTop = 114, stripBottom = 150;
  static const double _nameY = 122.5;
  static const Rect _outer = Rect.fromLTRB(123, 132, 443, 150);
  static const Rect _inner = Rect.fromLTRB(126.5, 135.5, 439.5, 146.5);
  static const Rect _icon = Rect.fromLTRB(98, 131, 118, 150);
  static final RRect _outerR = RRect.fromRectAndRadius(_outer, const Radius.circular(7));
  static final RRect _innerR = RRect.fromRectAndRadius(_inner, const Radius.circular(4));
  static final RRect _iconR = RRect.fromRectAndRadius(_icon.deflate(1), const Radius.circular(4));

  static const Color _frame = Color(0xFF0E1230);
  static const Color _track = Color(0xFF262D5E);
  static const Color _trailColor = Color(0xFFFFF1B8);
  static const Color _hotText = Color(0xFFFF9A3D);
  static const Color _hotLine = Color(0xFFFF7A2A);
  static const Color _white = Color(0xFFFFFFFF);

  static ui.Shader _down(Color top, Color bottom) =>
      ui.Gradient.linear(Offset(0, _inner.top), Offset(0, _inner.bottom), [top, bottom]);

  final ui.Shader _calmFill = _down(const Color(0xFFFF8A98), const Color(0xFFE2334F));
  final ui.Shader _angryFill = _down(const Color(0xFFFFB25A), const Color(0xFFE8502A));
  final ui.Shader _hotFill = _down(const Color(0xFFFFF2A0), const Color(0xFFFF4A1E));

  static const List<Shadow> _drop = [Shadow(color: Color(0xFF0B1030), offset: Offset(0, 2))];
  final TextPaint _name = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: _white, fontSize: 15, letterSpacing: 2.5, shadows: _drop),
  );
  final TextPaint _hotName = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: _hotText, fontSize: 15, letterSpacing: 1.5, shadows: _drop),
  );

  final Paint _fill = Paint();
  final Paint _line = Paint()..style = PaintingStyle.stroke;
  final Vector2 _at = Vector2.zero();
  final BarTrail _trail = BarTrail();

  /// 1 just after a hit, falling to 0.
  double _pulse = 0;
  double _time = 0;

  /// Start again for a new fight.
  void reset() {
    _trail.shown = 0;
    _pulse = 0;
  }

  /// The bar jumps: it was hit.
  void hit() => _pulse = 1;

  void update(double dt, double share) {
    _time += dt;
    _pulse = math.max(0, _pulse - dt * 4.5);
    _trail.update(share, dt);
  }

  /// [share] is the health to show, 0 to 1; [heat] is 0 unless it is
  /// overheating; [grow] slides the bar open from the middle (0 to 1).
  void draw(Canvas canvas, double share, {required bool angry, required double heat, double grow = 1}) {
    final hot = heat > 0;
    final throb = 0.5 + 0.5 * math.sin(_time * 7);
    final cx = _outer.center.dx;

    // The name, or the call to hit it while it is weak.
    _at.setValues(b.worldWidth / 2, _nameY);
    if (hot) {
      canvas.save();
      canvas.translate(_at.x, _at.y);
      canvas.scale(1 + 0.04 * throb);
      _at.setValues(0, 0);
      _hotName.render(canvas, 'OVERHEATING: HIT IT!', _at, anchor: Anchor.center);
      canvas.restore();
    } else {
      _name.render(canvas, 'THE TRANSFORMER', _at, anchor: Anchor.center);
    }

    canvas.save();
    canvas.translate(cx, _outer.center.dy);
    canvas.scale((0.2 + 0.8 * grow) * (1 + 0.035 * _pulse), 1 + 0.05 * _pulse);
    canvas.translate(-cx, -_outer.center.dy);

    _fill
      ..shader = null
      ..color = _frame;
    canvas.drawRRect(_outerR, _fill);
    _fill.color = _track;
    canvas.drawRRect(_innerR, _fill);

    canvas.save();
    canvas.clipRRect(_innerR);
    final w = _inner.width;
    if (_trail.shown > share) {
      _fill.color = _trailColor;
      canvas.drawRect(Rect.fromLTWH(_inner.left, _inner.top, w * _trail.shown, _inner.height), _fill);
    }
    if (share > 0) {
      final right = _inner.left + w * share;
      _fill
        ..color = _white
        ..shader = hot ? _hotFill : (angry ? _angryFill : _calmFill);
      canvas.drawRect(Rect.fromLTRB(_inner.left, _inner.top, right, _inner.bottom), _fill);
      _fill.shader = null;
      // A shine along the top.
      _fill.color = const Color(0x40FFFFFF);
      canvas.drawRect(Rect.fromLTRB(_inner.left, _inner.top, right, _inner.top + 3), _fill);
      if (hot) {
        // Heat running along the bar.
        _line
          ..color = Color.fromRGBO(255, 255, 255, 0.22 + 0.2 * heat)
          ..strokeWidth = 6;
        final shift = (_time * 60) % 44;
        for (var x = _inner.left - 44 + shift; x < right; x += 44) {
          canvas.drawLine(Offset(x, _inner.bottom + 2), Offset(x + 12, _inner.top - 2), _line);
        }
      }
      if (_pulse > 0) {
        _fill.color = Color.fromRGBO(255, 255, 255, 0.45 * _pulse);
        canvas.drawRect(Rect.fromLTRB(_inner.left, _inner.top, right, _inner.bottom), _fill);
      }
      // The bright leading edge.
      _fill.color = const Color(0xCCFFFFFF);
      canvas.drawRect(Rect.fromLTRB(right - 2, _inner.top, right, _inner.bottom), _fill);
    }
    // A tick at every fifth (a battery cell drops at each one).
    _line
      ..color = const Color(0x660E1230)
      ..strokeWidth = 1.5;
    for (var i = 1; i < 5; i++) {
      final x = _inner.left + w * i / 5;
      canvas.drawLine(Offset(x, _inner.top), Offset(x, _inner.bottom), _line);
    }
    canvas.restore();

    // The notch where it gets angry.
    final notch = _inner.left + w * b.bossAngryShare;
    _line
      ..color = paleBlue
      ..strokeWidth = 2.5;
    canvas.drawLine(Offset(notch, _outer.top + 1), Offset(notch, _outer.bottom - 1), _line);

    _line
      ..color = hot ? Color.lerp(_hotLine, warmYellow, throb)! : (_pulse > 0 ? Color.lerp(paleBlue, _white, _pulse)! : paleBlue)
      ..strokeWidth = 2;
    canvas.drawRRect(_outerR.deflate(1), _line);
    canvas.restore();

    _drawIcon(canvas, angry: angry, hot: hot);
  }

  /// A little picture of its face at the head of the bar.
  void _drawIcon(Canvas canvas, {required bool angry, required bool hot}) {
    _fill
      ..shader = null
      ..color = hot ? const Color(0xFFFF6A2A) : (angry ? const Color(0xFFB07478) : const Color(0xFF8E96A3));
    canvas.drawRRect(_iconR, _fill);
    _fill.color = _frame;
    canvas.drawRect(Rect.fromLTRB(_icon.left, _icon.top, _icon.right, _icon.top + 4), _fill);
    final ey = _icon.top + 10.5;
    _fill.color = hot ? _white : (angry ? const Color(0xFFFF5A3D) : warmYellow);
    canvas.drawCircle(Offset(_icon.left + 6, ey), 2.6, _fill);
    canvas.drawCircle(Offset(_icon.right - 6, ey), 2.6, _fill);
    _line
      ..color = _frame
      ..strokeWidth = 2;
    canvas.drawLine(Offset(_icon.left + 2.5, ey - 5), Offset(_icon.left + 9, ey - 2.5), _line);
    canvas.drawLine(Offset(_icon.right - 2.5, ey - 5), Offset(_icon.right - 9, ey - 2.5), _line);
    canvas.drawLine(Offset(_icon.left + 5, _icon.bottom - 4.5), Offset(_icon.right - 5, _icon.bottom - 4.5), _line);
    _line
      ..color = paleBlue
      ..strokeWidth = 1.5;
    canvas.drawRRect(_iconR, _line);
  }
}
