import 'dart:math' as math;
import 'dart:ui';

import '../../rules/upgrade_rules.dart';

/// The picture of each upgrade, drawn in code: on the cards (large and
/// moving) and in the row of owned upgrades (small and still).
///
/// Every shape is made once. Each picture is drawn in a square from -1 to 1
/// and scaled to the size asked for.
abstract final class UpgradeIcons {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _yellow = Color(0xFFFFD45A);
  static const Color _cream = Color(0xFFFFF6C8);
  static const Color _grey = Color(0xFFAEB4D6);
  static const Color _steel = Color(0xFF6C7396);
  static const Color _green = Color(0xFF3DDC97);
  static const Color _deepGreen = Color(0xFF1FA870);
  static const Color _pink = Color(0xFFFF6FA5);
  static const Color _deepPink = Color(0xFFC93E77);
  static const Color _orange = Color(0xFFFF8A3D);
  static const Color _blue = Color(0xFF5C7CFF);
  static const Color _paleBlue = Color(0xFFB8C0FF);
  static const Color _brown = Color(0xFFA8481C);
  static const Color _roast = Color(0xFFD9772B);
  static const Color _red = Color(0xFFE5392F);

  /// The colour that goes with each upgrade: card trim, sparks, pips.
  static const List<Color> _accents = [
    Color(0xFFFFD45A),
    Color(0xFF3DDC97),
    Color(0xFFFFB43D),
    Color(0xFF7BE0A0),
    Color(0xFFFF6FA5),
    Color(0xFF6FA8FF),
    Color(0xFFFF8A3D),
    Color(0xFFFF6A4D),
  ];

  static Color accent(Upgrade up) => _accents[up.index];

  // ── Shapes, made once ─────────────────────────────────────────────────────
  static final Path _beam = Path()
    ..moveTo(0.1, -0.22)
    ..lineTo(1.05, -0.8)
    ..lineTo(1.05, 0.8)
    ..lineTo(0.1, 0.22)
    ..close();
  static final Path _beamCore = Path()
    ..moveTo(0.1, -0.12)
    ..lineTo(1.05, -0.36)
    ..lineTo(1.05, 0.36)
    ..lineTo(0.1, 0.12)
    ..close();
  static final Path _torchHead = Path()
    ..moveTo(-0.2, -0.2)
    ..lineTo(0.02, -0.42)
    ..lineTo(0.22, -0.42)
    ..lineTo(0.22, 0.42)
    ..lineTo(0.02, 0.42)
    ..lineTo(-0.2, 0.2)
    ..close();
  static final Path _bolt = Path()
    ..moveTo(0.18, -0.56)
    ..lineTo(-0.38, 0.1)
    ..lineTo(-0.02, 0.1)
    ..lineTo(-0.2, 0.62)
    ..lineTo(0.4, -0.08)
    ..lineTo(0.03, -0.08)
    ..close();
  static final Path _shoe = Path()
    ..moveTo(-0.92, 0.34)
    ..lineTo(-0.92, -0.34)
    ..cubicTo(-0.86, -0.52, -0.56, -0.52, -0.46, -0.36)
    ..lineTo(-0.1, -0.02)
    ..cubicTo(0.3, 0.0, 0.86, 0.02, 0.95, 0.34)
    ..close();
  static final Path _shoeToe = Path()
    ..moveTo(0.42, 0.06)
    ..cubicTo(0.7, 0.08, 0.9, 0.16, 0.95, 0.34)
    ..lineTo(0.42, 0.34)
    ..close();
  static final Path _spiral = _makeSpiral();
  static final Path _sole = Path()
    ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-0.36, -0.95, 0.36, 0.95), const Radius.circular(0.36)));
  static final Path _strap = Path()
    ..moveTo(-0.3, -0.05)
    ..lineTo(0, -0.58)
    ..lineTo(0.3, -0.05);
  static final Path _shield = Path()
    ..moveTo(0, -1)
    ..lineTo(0.88, -0.66)
    ..lineTo(0.88, 0.1)
    ..cubicTo(0.86, 0.6, 0.4, 0.9, 0, 1)
    ..cubicTo(-0.4, 0.9, -0.86, 0.6, -0.88, 0.1)
    ..lineTo(-0.88, -0.66)
    ..close();
  static final Path _steam = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.16, -0.12, -0.16, -0.24, 0, -0.36);

  static final RRect _cellBody =
      RRect.fromRectAndRadius(const Rect.fromLTRB(-0.42, -0.62, 0.42, 0.86), const Radius.circular(0.14));
  static final RRect _lampGlass =
      RRect.fromRectAndRadius(const Rect.fromLTRB(-0.42, -0.44, 0.42, 0.6), const Radius.circular(0.26));
  static final RRect _box =
      RRect.fromRectAndRadius(const Rect.fromLTRB(-0.62, -0.38, 0.62, 0.66), const Radius.circular(0.14));
  static final RRect _chunk =
      RRect.fromRectAndRadius(const Rect.fromLTRB(-0.24, -0.26, 0.24, 0.26), const Radius.circular(0.09));
  static final RRect _torchBody =
      RRect.fromRectAndRadius(const Rect.fromLTRB(-0.98, -0.2, -0.16, 0.2), const Radius.circular(0.08));
  static const Rect _handleArc = Rect.fromLTRB(-0.34, -0.98, 0.34, -0.26);

  static const double _spiralEnd = 2.3 * 2 * math.pi;
  static const double _spiralReach = 0.86;

  static Path _makeSpiral() {
    final p = Path();
    const steps = 46;
    for (var i = 0; i <= steps; i++) {
      final f = i / steps;
      final a = f * _spiralEnd;
      final r = 0.1 + (_spiralReach - 0.1) * f;
      final x = math.cos(a) * r, y = math.sin(a) * r;
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    return p;
  }

  /// Draws the picture for [up], [size] across and centred on ([cx], [cy]).
  /// [t] is the time in seconds, for the moving parts; [lively] 0 draws it
  /// still (the small one in the row), 1 lets it move (the cards).
  static void draw(
    Canvas canvas,
    Paint fill,
    Paint stroke,
    Upgrade up,
    double cx,
    double cy,
    double size,
    double t, {
    double lively = 1,
  }) {
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(size / 2);
    final wave = math.sin(t * 5) * lively;
    switch (up) {
      case Upgrade.bigTorch:
        canvas.rotate(-0.5 + 0.07 * wave);
        canvas.translate(-0.05, 0.05);
        canvas.save();
        canvas.scale(1, 1 + 0.1 * math.sin(t * 9) * lively);
        fill.color = const Color(0xB3FFD45A);
        canvas.drawPath(_beam, fill);
        fill.color = const Color(0xE6FFF6C8);
        canvas.drawPath(_beamCore, fill);
        canvas.restore();
        fill.color = _steel;
        canvas.drawRRect(_torchBody, fill);
        fill.color = _grey;
        canvas.drawPath(_torchHead, fill);
        fill.color = _red;
        canvas.drawRect(const Rect.fromLTRB(-0.62, -0.3, -0.4, -0.18), fill);
        fill.color = _cream;
        canvas.drawRect(const Rect.fromLTRB(0.14, -0.42, 0.24, 0.42), fill);
      case Upgrade.freshBatteries:
        // Two cells leaning together; the front one carries the bolt.
        canvas.save();
        canvas.translate(-0.3, 0.02);
        canvas.rotate(-0.24 - 0.04 * wave);
        _cell(canvas, fill, _deepGreen, false);
        canvas.restore();
        canvas.save();
        canvas.translate(0.28, 0.06 - 0.05 * wave);
        canvas.rotate(0.2);
        _cell(canvas, fill, _green, true);
        canvas.restore();
        if (lively > 0) {
          _twinkle(canvas, fill, -0.78, -0.72, 0.2 * (0.5 + 0.5 * math.sin(t * 6)));
          _twinkle(canvas, fill, 0.86, -0.6, 0.17 * (0.5 + 0.5 * math.sin(t * 6 + 2)));
        }
      case Upgrade.rechargeableLamp:
        // Rays that breathe.
        stroke
          ..color = const Color(0xCCFFD45A)
          ..strokeWidth = 0.1
          ..strokeCap = StrokeCap.round;
        canvas.save();
        canvas.translate(0, 0.08);
        canvas.rotate(t * 0.6 * lively);
        for (var i = 0; i < 8; i++) {
          final reach = 0.94 + 0.08 * math.sin(t * 6 + i * 2.4) * lively;
          canvas.drawLine(const Offset(0.74, 0), Offset(reach, 0), stroke);
          canvas.rotate(math.pi / 4);
        }
        canvas.restore();
        stroke.strokeCap = StrokeCap.butt;
        stroke
          ..color = _grey
          ..strokeWidth = 0.11;
        canvas.drawArc(_handleArc, math.pi, math.pi, false, stroke);
        fill.color = _yellow;
        canvas.drawRRect(_lampGlass, fill);
        fill.color = _cream;
        canvas.drawCircle(const Offset(0, 0.1), 0.2 + 0.04 * wave, fill);
        fill.color = _steel;
        canvas.drawRect(const Rect.fromLTRB(-0.38, -0.6, 0.38, -0.42), fill);
        canvas.drawRect(const Rect.fromLTRB(-0.5, 0.56, 0.5, 0.8), fill);
      case Upgrade.mosquitoCoil:
        canvas.save();
        canvas.translate(-0.06, 0.1);
        canvas.scale(0.92);
        stroke
          ..color = _deepGreen
          ..strokeWidth = 0.19
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(_spiral, stroke);
        stroke
          ..color = _green
          ..strokeWidth = 0.07;
        canvas.drawPath(_spiral, stroke);
        // The burning end, and its smoke.
        final ex = math.cos(_spiralEnd) * _spiralReach, ey = math.sin(_spiralEnd) * _spiralReach;
        fill.color = const Color(0x66FF8A3D);
        canvas.drawCircle(Offset(ex, ey), 0.26 + 0.06 * wave, fill);
        fill.color = _orange;
        canvas.drawCircle(Offset(ex, ey), 0.15, fill);
        if (lively > 0) {
          for (var i = 0; i < 3; i++) {
            final p = (t * 0.7 + i / 3) % 1;
            fill.color = Color.fromRGBO(191, 232, 200, 0.75 * (1 - p));
            canvas.drawCircle(
              Offset(ex + math.sin(p * 5 + i) * 0.14 - p * 0.2, ey - 0.2 - p * 0.95),
              0.08 + 0.1 * p,
              fill,
            );
          }
        }
        stroke
          ..strokeCap = StrokeCap.butt
          ..strokeJoin = StrokeJoin.miter;
        canvas.restore();
      case Upgrade.mamasSlippers:
        canvas.save();
        canvas.translate(-0.36, 0.1);
        canvas.rotate(-0.32 + 0.1 * wave);
        _slipper(canvas, fill, stroke);
        canvas.restore();
        canvas.save();
        canvas.translate(0.4, -0.04);
        canvas.rotate(0.42 - 0.1 * wave);
        _slipper(canvas, fill, stroke);
        canvas.restore();
      case Upgrade.inverter:
        // The shield it throws round the player, with the box in front.
        canvas.save();
        canvas.scale(1 + 0.04 * wave);
        fill.color = const Color(0x446FA8FF);
        canvas.drawPath(_shield, fill);
        stroke
          ..color = const Color(0xFF8FBCFF)
          ..strokeWidth = 0.1
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(_shield, stroke);
        stroke.strokeJoin = StrokeJoin.miter;
        canvas.restore();
        fill.color = _blue;
        canvas.drawRRect(_box, fill);
        fill.color = _paleBlue;
        canvas.drawRect(const Rect.fromLTRB(-0.44, -0.52, -0.22, -0.36), fill);
        canvas.drawRect(const Rect.fromLTRB(0.22, -0.52, 0.44, -0.36), fill);
        canvas.save();
        canvas.translate(0, 0.14);
        canvas.scale(0.72 + 0.06 * math.sin(t * 8) * lively);
        fill.color = _yellow;
        canvas.drawPath(_bolt, fill);
        canvas.restore();
      case Upgrade.runningShoes:
        // Speed lines streaming off the heel.
        stroke
          ..color = _paleBlue
          ..strokeWidth = 0.1
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 3; i++) {
          final p = lively > 0 ? (t * 1.6 + i * 0.37) % 1 : 0.4;
          final y = -0.42 + i * 0.36;
          final x = -0.58 - p * 0.5;
          canvas.drawLine(Offset(x, y), Offset(x - 0.3 * (1 - p), y), stroke);
        }
        stroke.strokeCap = StrokeCap.butt;
        canvas.save();
        canvas.translate(0.14, 0.1 - 0.06 * wave.abs());
        canvas.rotate(-0.12 - 0.05 * wave);
        canvas.scale(0.86);
        fill.color = _orange;
        canvas.drawPath(_shoe, fill);
        fill.color = _yellow;
        canvas.drawPath(_shoeToe, fill);
        fill.color = _white;
        canvas.drawRect(const Rect.fromLTRB(-0.96, 0.34, 0.98, 0.56), fill);
        canvas.drawRect(const Rect.fromLTRB(-0.34, -0.24, -0.2, 0.06), fill);
        canvas.drawRect(const Rect.fromLTRB(-0.1, -0.1, 0.04, 0.14), fill);
        canvas.drawRect(const Rect.fromLTRB(0.14, -0.04, 0.28, 0.18), fill);
        canvas.restore();
      case Upgrade.suya:
        if (lively > 0) {
          stroke
            ..color = const Color(0x99FFFFFF)
            ..strokeWidth = 0.08
            ..strokeCap = StrokeCap.round;
          for (var i = 0; i < 2; i++) {
            final p = (t * 0.8 + i * 0.5) % 1;
            canvas.save();
            canvas.translate(-0.5 + i * 0.5, -0.38 - p * 0.3);
            canvas.scale(1, 0.6 + 0.6 * p);
            stroke.color = Color.fromRGBO(255, 255, 255, 0.6 * (1 - p));
            canvas.drawPath(_steam, stroke);
            canvas.restore();
          }
          stroke.strokeCap = StrokeCap.butt;
        }
        canvas.rotate(-math.pi / 4 + 0.05 * wave);
        // The stick, then meat, onion, meat, pepper, meat.
        fill.color = const Color(0xFFE8D5A8);
        canvas.drawRect(const Rect.fromLTRB(-1.3, -0.045, 1.3, 0.045), fill);
        for (var i = 0; i < 3; i++) {
          canvas.save();
          canvas.translate(-0.62 + i * 0.6, 0);
          canvas.rotate(0.3 - i * 0.35);
          fill.color = i == 1 ? _roast : _brown;
          canvas.drawRRect(_chunk, fill);
          fill.color = const Color(0x55FFD45A);
          canvas.drawRect(const Rect.fromLTRB(-0.16, -0.2, 0.02, -0.1), fill);
          canvas.restore();
        }
        fill.color = const Color(0xFFE9C6F2);
        canvas.drawRect(const Rect.fromLTRB(-0.38, -0.2, -0.27, 0.2), fill);
        fill.color = _red;
        canvas.drawRect(const Rect.fromLTRB(0.22, -0.2, 0.33, 0.2), fill);
    }
    canvas.restore();
  }

  static void _cell(Canvas canvas, Paint fill, Color body, bool bolt) {
    fill.color = _grey;
    canvas.drawRect(const Rect.fromLTRB(-0.17, -0.82, 0.17, -0.6), fill);
    fill.color = body;
    canvas.drawRRect(_cellBody, fill);
    fill.color = _yellow;
    canvas.drawRect(const Rect.fromLTRB(-0.42, -0.42, 0.42, -0.2), fill);
    if (bolt) {
      canvas.save();
      canvas.translate(0, 0.32);
      canvas.scale(0.6);
      fill.color = _white;
      canvas.drawPath(_bolt, fill);
      canvas.restore();
    }
  }

  static void _twinkle(Canvas canvas, Paint fill, double x, double y, double r) {
    fill.color = _white;
    canvas.drawRect(Rect.fromLTRB(x - r, y - r * 0.22, x + r, y + r * 0.22), fill);
    canvas.drawRect(Rect.fromLTRB(x - r * 0.22, y - r, x + r * 0.22, y + r), fill);
  }

  static void _slipper(Canvas canvas, Paint fill, Paint stroke) {
    canvas.save();
    canvas.scale(0.82);
    fill.color = _deepPink;
    canvas.save();
    canvas.translate(0.07, 0.07);
    canvas.drawPath(_sole, fill);
    canvas.restore();
    fill.color = _pink;
    canvas.drawPath(_sole, fill);
    stroke
      ..color = _white
      ..strokeWidth = 0.15
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_strap, stroke);
    stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    canvas.restore();
  }

  /// A sunburst of [rays] wedges, radius 1, for behind a picture. Made once.
  static final Path burst = _makeBurst(10);

  static Path _makeBurst(int rays) {
    final p = Path();
    for (var i = 0; i < rays; i++) {
      final a = i * 2 * math.pi / rays, half = math.pi / rays * 0.5;
      p
        ..moveTo(0, 0)
        ..lineTo(math.cos(a - half), math.sin(a - half))
        ..lineTo(math.cos(a + half), math.sin(a + half))
        ..close();
    }
    return p;
  }
}
