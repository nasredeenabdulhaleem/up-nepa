import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../theme.dart';

/// What makes the compound look alive behind the title: the light the title
/// bulb and the lit letters throw into the yard, fireflies, moths at the
/// bulb, and a few of the dark's creatures peeping over the wall, waiting.
///
/// Everything here is drawing only and belongs to the start screen; it
/// leaves with [amount] when a run begins.
class StartLife {
  // ── Drawing-only numbers ──────────────────────────────────────────────────
  /// The pool of light under the title bulb: middle, reach and strength.
  static const double bulbX = 300, bulbY = 270, bulbReach = 430, bulbStrength = 0.9;

  /// The glow the lit letters throw further down the yard.
  static const double lettersX = 270, lettersY = 650, lettersReach = 390, lettersStrength = 0.72;

  /// Where creatures peep over the walls: x, y, and which way they face.
  /// (The side walls stand at x = 0 and x = 540, the far wall at y = 0.)
  static const List<List<double>> peekSpots = [
    [-3, 500, 0.35],
    [543, 640, math.pi - 0.3],
    [-3, 800, 0.1],
    [150, -3, 1.2],
    [543, 330, math.pi - 0.6],
  ];
  static const double _wallTop = 66, _peeperSize = 1.25;

  /// One round of a peeper: so long hidden, then so long up, in seconds.
  static const double peekEvery = 9.5, peekStay = 5.2;

  static const int _flies = 10;
  static const Color _body = Color(0xFF2B1960), _bodyDark = Color(0xFF1D1147);
  static const Color _clear = Color(0x00FFE9A0);

  /// How far up peeper [i] is at time [clock], 0 (hidden) to 1 (up), a bit
  /// over 1 for a moment as it pops up. Each keeps its own time.
  static double peek(double clock, int i) {
    final u = (clock + i * 3.7 + (i.isOdd ? 1.9 : 0)) % peekEvery;
    if (u >= peekStay) return 0;
    if (u < 0.5) {
      // Up with a little bounce.
      final k = u / 0.5;
      return 1 - math.exp(-6 * k) * math.cos(9 * k) * (1 - k);
    }
    final left = peekStay - u;
    return left < 0.18 ? left / 0.18 : 1;
  }

  /// How open a peeper's eyes are, 0 to 1: a quick blink now and then.
  static double eyesOpen(double clock, int i) {
    final u = (clock * 0.9 + i * 1.3) % 2.7;
    return u < 0.12 ? (u - 0.06).abs() / 0.06 : 1;
  }

  /// How bright firefly [i] is, 0 to 1. Slow, and never all at once.
  static double twinkle(double clock, int i) {
    final s = math.sin(clock * (0.9 + 0.13 * (i % 4)) + i * 2.4);
    return s <= 0 ? 0 : s * s;
  }

  final Paint _warm = Paint()
    ..blendMode = BlendMode.plus
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      const [Color(0x5CFFB648), Color(0x2BFF9A30), Color(0x00FF9A30)],
      const [0, 0.55, 1],
    );
  final Paint _fill = Paint();

  // Firefly glows of a few strengths, so no colour is made while drawing.
  static final List<Color> _halo = [for (var k = 0; k < 6; k++) Color.fromARGB(30 + k * 28, 255, 233, 160)];
  static final List<Color> _spark = [for (var k = 0; k < 6; k++) Color.fromARGB(105 + k * 30, 255, 246, 200)];

  /// How steady the bulb burns: a slight waver, none when [calm].
  static double waver(double clock, {required bool calm}) =>
      calm ? 1 : 0.95 + 0.05 * math.sin(clock * 5.3) * math.sin(clock * 1.7);

  /// The light of the start screen. [bulb] and [letters] are 0 to 1: how
  /// much of each is lit; [amount] fades everything as a run begins.
  void lights(Lights l, double bulb, double letters, double clock, double amount, {required bool calm}) {
    final w = waver(clock, calm: calm) * amount;
    l.point(bulbX, bulbY, bulbReach, bulbStrength * bulb * w);
    l.point(lettersX, lettersY, lettersReach, lettersStrength * letters * w);
  }

  /// Warm colour on the ground where the bulb shines (world x, y).
  void groundGlow(Canvas canvas, double bulb, double letters, double amount) {
    _pool(canvas, bulbX, bulbY, bulbReach * 0.9, bulb * amount);
    _pool(canvas, lettersX, lettersY, lettersReach * 0.8, letters * amount * 0.7);
  }

  void _pool(Canvas canvas, double x, double y, double radius, double strength) {
    if (strength <= 0.02) return;
    _warm.color = Color.fromRGBO(0, 0, 0, strength > 1 ? 1 : strength);
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(radius);
    canvas.drawCircle(Offset.zero, 1, _warm);
    canvas.restore();
  }

  /// Peepers on the walls and fireflies over the yard.
  void build(Scene3 s, double clock, double amount) {
    if (amount <= 0.02) return;
    for (var i = 0; i < peekSpots.length; i++) {
      final up = peek(clock, i) * amount;
      if (up <= 0.02) continue;
      final spot = peekSpots[i];
      _peeper(s, spot[0], spot[1], spot[2], up, clock, i);
    }

    s.resetMaterial();
    s.glow = 1;
    for (var i = 0; i < _flies; i++) {
      final t = twinkle(clock, i) * amount;
      if (t <= 0.03) continue;
      // Each wanders a slow loop of its own about its place in the yard.
      final x = 70 + (i * 173 % 400) + 46 * math.sin(clock * 0.31 + i * 2.1);
      final y = 150 + (i * 311 % 690) + 34 * math.sin(clock * 0.23 + i * 1.3);
      final z = 26 + 12 * math.sin(clock * 0.7 + i * 1.7);
      final k = (t * 5.999).floor();
      s.disc(x, y, z, 14, _halo[k], edge: _clear, sides: 8);
      s.disc(x, y, z, 2.6, _spark[k], sides: 5);
    }
    s.resetMaterial();
  }

  void _peeper(Scene3 s, double x, double y, double face, double up, double clock, int i) {
    s.resetMaterial();
    s.lightFrom(x + math.cos(face) * 24, y + math.sin(face) * 24);
    s.push();
    s.translate(x, y, _wallTop);
    s.rotateZ(face);
    // It rises from behind the wall, stretching a little as it comes.
    final squash = 0.25 + 0.75 * up;
    s.translate(-9 * (1 - up), 0, -15 * (1 - up));
    s.scale(_peeperSize, _peeperSize, _peeperSize * squash);
    final bob = math.sin(clock * 2.3 + i) * 0.8;
    s.ball(0, 0, 9 + bob, 13, 13.5, 13, _body, sides: 7, rings: 4);
    // Two paws on the wall.
    s.ball(10, -9, 1.5, 4, 3.4, 3, _bodyDark, sides: 5, rings: 2);
    s.ball(10, 9, 1.5, 4, 3.4, 3, _bodyDark, sides: 5, rings: 2);
    // Eyes that shine in the dark, glance about and blink.
    final glance = 2.2 * math.sin(clock * 0.8 + i * 2);
    final open = eyesOpen(clock, i) * (up > 1 ? 1 : up);
    s.glow = 1;
    s.bias = -6;
    s.disc(10.5, -5.2 + glance, 12.5 + bob, 3.5, cream, sides: 8, squash: 0.15 + 0.85 * open);
    s.disc(10.5, 5.2 + glance, 12.5 + bob, 3.5, cream, sides: 8, squash: 0.15 + 0.85 * open);
    s.pop();
    s.resetMaterial();
  }

  /// Moths circling the lit title bulb at screen point ([bx], [by]). Small
  /// and dusty, with wings in a V: they must not read as a pair of eyes.
  void moths(Canvas canvas, double bx, double by, double clock, double amount) {
    if (amount <= 0.02) return;
    for (var i = 0; i < 3; i++) {
      final turn = i.isOdd ? -1.0 : 1.0;
      final a = clock * (1.5 + 0.35 * i) * turn + i * 2.1;
      final reach = 40 + 9 * i + 7 * math.sin(clock * 0.9 + i);
      final x = bx + math.cos(a) * reach;
      final y = by + 8 + math.sin(a) * reach * 0.62 + 5 * math.sin(clock * 3.1 + i * 1.7);
      // Wings beat between spread and nearly shut.
      final spread = 0.35 + 0.75 * math.sin(clock * 23 + i * 2).abs();
      canvas.save();
      canvas.translate(x, y);
      // It flies the way it circles, nose first.
      canvas.rotate(a + turn * math.pi / 2 + math.pi / 2);
      _fill.color = _mothWing;
      canvas.save();
      canvas.rotate(-spread);
      canvas.drawOval(_wing, _fill);
      canvas.restore();
      canvas.save();
      canvas.rotate(spread);
      canvas.drawOval(_wing, _fill);
      canvas.restore();
      _fill.color = _mothBody;
      canvas.drawOval(_mothShape, _fill);
      canvas.restore();
    }
  }

  static const Color _mothWing = Color(0xD9B9AE9A), _mothBody = Color(0xFF5E4A30);
  static const Rect _wing = Rect.fromLTRB(-1.7, -6.2, 1.7, 0.4);
  static const Rect _mothShape = Rect.fromLTRB(-1.1, -3.2, 1.1, 2.6);
}
