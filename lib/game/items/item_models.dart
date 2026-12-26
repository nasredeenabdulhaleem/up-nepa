import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../render3d/scene3.dart';

/// The low-poly models of everything that can be picked up or owned: battery
/// cell, fuel can, generator, lamp, mosquito coil, slipper.
///
/// Every function adds its shapes at the origin of the scene's current
/// transform and leaves the transform as it found it. The caller sets the
/// place, the turn, the size and how the model is lit.
abstract final class ItemModels {
  // ── Colours ───────────────────────────────────────────────────────────────
  static const Color cellGreen = Color(0xFF3DDC97);
  static const Color _cellDeep = Color(0xFF1FA870);
  static const Color _cellGold = Color(0xFFFFD45A);
  static const Color _steel = Color(0xFFE6EAF8);

  static const Color canRed = Color(0xFFE5392F);
  static const Color _canLight = Color(0xFFFF6A55);
  static const Color _canDark = Color(0xFF8E1F18);
  static const Color _spout = Color(0xFFFFD45A);

  static const Color _tank = Color(0xFFFFC233);
  static const Color _tankTop = Color(0xFFFFDE7A);
  static const Color _tankCold = Color(0xFFB8923A);
  static const Color _tankColdTop = Color(0xFFCFAE5E);
  static const Color _frame = Color(0xFF252A4A);
  static const Color _rubber = Color(0xFF181B30);
  static const Color _engine = Color(0xFF8C93A8);
  static const Color _engineTop = Color(0xFFA7AEC4);
  static const Color _fin = Color(0xFFC3C9DC);
  static const Color _alternator = Color(0xFFC6402F);
  static const Color _alternatorCap = Color(0xFF7E8499);
  static const Color _pipe = Color(0xFF9AA1B6);
  static const Color _soot = Color(0xFF2B2F45);
  static const Color _panel = Color(0xFF2E3458);
  static const Color _lampOn = Color(0xFF6BFFB0);
  static const Color _lampOff = Color(0xFFB03A3A);
  static const Color _workLight = Color(0xFFFFF3C4);
  static const Color _workLightOff = Color(0xFF4A4F6C);
  static const Color _white = Color(0xFFFFFFFF);

  static const Color lampWarm = Color(0xFFFFD45A);
  static const Color _lampCore = Color(0xFFFFF6C8);
  static const Color _lampMetal = Color(0xFF596080);
  static const Color _lampDark = Color(0xFF30344F);

  static const Color coilGreen = Color(0xFF2FAE6E);
  static const Color _coilLight = Color(0xFF58D992);
  static const Color coilEmber = Color(0xFFFF8A3D);

  static const Color slipperPink = Color(0xFFFF6FA5);
  static const Color _slipperTop = Color(0xFFFFA3C6);

  // ── Battery cell ──────────────────────────────────────────────────────────

  /// A chunky battery cell standing on end, 14 across and 22 tall, centred on
  /// the origin.
  static void cell(Scene3 s) {
    s.cyl(0, 0, -11, 7, 7, 14, cellGreen, sides: 6, top: _cellDeep);
    s.cyl(0, 0, 3, 7, 7, 5, _cellGold, sides: 6, top: _steel);
    s.cyl(0, 0, 8, 3, 3, 3, _steel, sides: 5);
  }

  // ── Fuel can ──────────────────────────────────────────────────────────────

  /// A jerrycan 18 wide, 9 deep and 27 tall, standing on the origin.
  static void fuelCan(Scene3 s) {
    s.block(0, 0, 0, 18, 9, 18, canRed, top: _canLight);
    // The pressed panel on each side.
    s.box(0, 4.6, 9, 12, 0.8, 10, _canLight);
    s.box(0, -4.6, 9, 12, 0.8, 10, _canLight);
    // Shoulder, handle and spout.
    s.block(-2.5, 0, 18, 13, 9, 4, canRed, top: _canLight);
    s.box(-3, 0, 25, 11, 3, 2.4, _canDark);
    s.cyl(6.5, 0, 18, 2.4, 2, 7, _spout, sides: 5);
  }

  // ── Generator ─────────────────────────────────────────────────────────────

  /// Where the smoke leaves the exhaust, in the generator's own space.
  static const double exhaustX = 21, exhaustY = -8, exhaustZ = 47;

  /// Where the work light's lamp is, in the generator's own space.
  static const double workLightX = -28, workLightY = -14, workLightZ = 57;

  /// A small petrol generator about 60 long, 30 deep and 34 tall, standing on
  /// the origin with its long side along x and its panel facing the camera.
  /// The tank rides over the engine on the left; on the right the red drum
  /// of the alternator and the silencer are open to the sky.
  ///
  /// [on]: running. [light] 0 to 1: how bright the work light is. [cord]: how
  /// far the pull handle has swung. [breath] -1 to 1: the engine's own shake,
  /// which the tank follows the other way.
  static void generator(Scene3 s, {required bool on, double light = 0, double cord = 0, double breath = 0}) {
    final wasGlow = s.glow;
    // Skids.
    s.block(-22, 0, 0, 5, 32, 3, _rubber);
    s.block(22, 0, 0, 5, 32, 3, _rubber);

    // Engine with cooling fins, squashing a little as it runs.
    s.push();
    s.translate(0, 0, 3);
    s.scale(1, 1, 1 + 0.05 * breath);
    s.block(-11, 0, 0, 24, 22, 17, _engine, top: _engineTop);
    s.block(-11, 0, 5, 26.5, 24.5, 1.8, _fin);
    s.block(-11, 0, 10.5, 26.5, 24.5, 1.8, _fin);
    s.pop();

    // Alternator: a red drum lying on its side.
    s.push();
    s.translate(2, 0, 13);
    s.rotateY(math.pi / 2);
    s.cyl(0, 0, 0, 9.5, 9.5, 23, _alternator, sides: 8, top: _alternatorCap);
    s.pop();

    // Recoil starter and its pull cord, on the side that faces the camera.
    s.push();
    s.translate(-12, 11, 12);
    s.rotateX(-math.pi / 2);
    s.cyl(0, 0, 0, 6, 5, 3, _panel, sides: 7, top: _fin);
    s.pop();
    s.ribbon(-12, 14.5, 12, -21 + cord, 18, 6, 1.6, _white);
    s.box(-21 + cord, 18, 5, 6, 3, 3, canRed);

    // Control panel with its little lamp: green when running.
    s.block(15, 13, 3, 16, 2.5, 13, _panel);
    s.glow = 1;
    s.disc(11, 15, 12, on ? 2.8 : 1.9, on ? _lampOn : _lampOff, sides: 6);
    s.glow = wasGlow;
    s.box(18.5, 14.6, 8, 5, 0.8, 5, _fin);

    // Fuel tank, riding over the engine, with a stripe and a filler cap.
    s.push();
    s.translate(0, 0, 21 - 0.6 * breath);
    s.block(-9, 0, 0, 37, 25, 9, on ? _tank : _tankCold, top: on ? _tankTop : _tankColdTop);
    s.block(-9, 0, 9, 27, 15, 2, on ? _tankTop : _tankColdTop);
    s.box(-9, 12.6, 4.5, 37, 0.8, 3, _alternator);
    s.cyl(-17, 0, 11, 3.8, 3.8, 2.4, _rubber, sides: 8, top: canRed);
    s.pop();

    // Exhaust: a silencer over the drum, and a pipe with a sooty tip.
    s.block(19, -8, 23, 15, 9, 7, _pipe, top: _fin);
    s.cyl(exhaustX, exhaustY, 30, 2.3, 2.3, 12, _pipe, sides: 5, caps: false);
    s.cyl(exhaustX, exhaustY, 41, 3.4, 3.4, 5, _soot, sides: 5);

    // Tube frame.
    for (var i = 0; i < 4; i++) {
      final x = (i & 1) == 0 ? -28.0 : 28.0, y = (i & 2) == 0 ? -14.0 : 14.0;
      s.block(x, y, 0, 2.6, 2.6, 32, _frame);
    }
    s.box(0, -14, 32, 58.6, 2.6, 2.6, _frame);
    s.box(0, 14, 32, 58.6, 2.6, 2.6, _frame);
    s.box(-28, 0, 32, 2.6, 28, 2.6, _frame);
    s.box(28, 0, 32, 2.6, 28, 2.6, _frame);

    // Work light on a pole at the back corner.
    s.block(workLightX, workLightY, 33, 2, 2, 21, _frame);
    if (light > 0) {
      s.glow = math.max(wasGlow, light);
      s.box(workLightX + 1, workLightY + 1, workLightZ, 10, 8, 7, _workLight);
      s.glow = wasGlow;
    } else {
      s.box(workLightX + 1, workLightY + 1, workLightZ, 10, 8, 7, _workLightOff);
    }
  }

  // ── Arrow ─────────────────────────────────────────────────────────────────

  /// A fat arrow pointing down, its tip on the origin, 30 tall.
  static void arrow(Scene3 s, Color color, Color tip) {
    s.cyl(0, 0, 0, 0, 10, 14, tip, sides: 6);
    s.cyl(0, 0, 14, 4.5, 4.5, 16, color, sides: 6);
  }

  // ── Rechargeable lamp ─────────────────────────────────────────────────────

  /// A little lantern standing on the origin, 13 across and 26 tall with its
  /// handle. Seen from above it is mostly its bright dome.
  static void lamp(Scene3 s) {
    final wasGlow = s.glow;
    s.cyl(0, 0, 0, 6.5, 6, 3.5, _lampDark, sides: 6, top: _lampMetal);
    s.glow = 1;
    s.cyl(0, 0, 3.5, 5, 6.5, 10.5, lampWarm, sides: 6, caps: false);
    s.ball(0, 0, 14, 6.5, 6.5, 4.5, _lampCore, sides: 6, rings: 3);
    s.glow = wasGlow;
    // The carrying handle.
    s.ribbon(-6.5, 0, 14, -5, 0, 24, 1.5, _lampMetal);
    s.ribbon(-5, 0, 24, 5, 0, 24, 1.5, _lampMetal);
    s.ribbon(5, 0, 24, 6.5, 0, 14, 1.5, _lampMetal);
  }

  // ── Mosquito coil ─────────────────────────────────────────────────────────

  static const int _coilSteps = 12;
  static const double coilSize = 11;
  static final Float32List _coilPoints = _makeCoil();

  static Float32List _makeCoil() {
    final p = Float32List((_coilSteps + 1) * 2);
    for (var i = 0; i <= _coilSteps; i++) {
      final f = i / _coilSteps;
      final a = f * 2.25 * 2 * math.pi;
      final r = 1.6 + (coilSize - 1.6) * f;
      p[i * 2] = math.cos(a) * r;
      p[i * 2 + 1] = math.sin(a) * r;
    }
    return p;
  }

  /// Where the burning end of the coil is, in its own space.
  static double get coilTipX => _coilPoints[_coilSteps * 2];
  static double get coilTipY => _coilPoints[_coilSteps * 2 + 1];

  /// A flat green spiral 22 across on a little tin stand, the spiral 7 above
  /// the origin. The burning tip is drawn by the caller.
  static void coil(Scene3 s) {
    s.cyl(0, 0, 0, 5, 4, 1.5, _lampMetal, sides: 6);
    s.cyl(0, 0, 1.5, 0.9, 0.9, 5.5, _lampMetal, sides: 4, caps: false);
    final p = _coilPoints;
    for (var i = 0; i < _coilSteps; i++) {
      final j = i * 2;
      s.ribbon(p[j], p[j + 1], 7, p[j + 2], p[j + 3], 7, 2.6, i.isEven ? coilGreen : _coilLight);
    }
  }

  // ── Slipper ───────────────────────────────────────────────────────────────

  /// One rubber slipper lying flat, 24 long, centred on the origin with its
  /// toe towards +x.
  static void slipper(Scene3 s) {
    s.box(-4, 0, 0, 17, 10, 3, slipperPink, top: _slipperTop);
    s.box(8, 0, 0, 7, 8, 3, slipperPink, top: _slipperTop);
    // The strap: a V from the toe post to each side.
    s.ribbon(6, 0, 5, -1, -4.6, 1.8, 2.2, _white);
    s.ribbon(6, 0, 5, -1, 4.6, 1.8, 2.2, _white);
    s.ribbon(6, 0, 1.5, 6, 0, 5, 1.6, _white);
  }
}
