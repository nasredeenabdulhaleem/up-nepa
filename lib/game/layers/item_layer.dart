import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show FontWeight, TextStyle;

import '../../rules/item_rules.dart';
import '../../rules/sim.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

const Color _cellGreen = Color(0xFF3DDC97);
const Color _cellDark = Color(0xFF14503A);
const Color _lowOrange = Color(0xFFFF9A3D);
const Color _lowRed = Color(0xFFFF4D4D);
const Color _canRed = Color(0xFFE5392F);
const Color _canDark = Color(0xFF7A1712);
const Color _genBody = Color(0xFFE0A526);
const Color _genDark = Color(0xFF4A3A12);
const Color _genMetal = Color(0xFF8C93A8);
const Color _white = Color(0xFFFFFFFF);

/// Draws the battery gauge, pickups and the generator.
class ItemLayer extends ViewLayer {
  /// A jerrycan about 22 wide and 28 tall, centred on the origin.
  final Path _can = Path()
    ..moveTo(-11, -8)
    ..lineTo(-5, -14)
    ..lineTo(7, -14)
    ..lineTo(11, -10)
    ..lineTo(11, 14)
    ..lineTo(-11, 14)
    ..close();

  /// A small arrow pointing down, its tip on the origin.
  final Path _arrow = Path()
    ..moveTo(0, 0)
    ..lineTo(-11, -14)
    ..lineTo(-4, -14)
    ..lineTo(-4, -26)
    ..lineTo(4, -26)
    ..lineTo(4, -14)
    ..lineTo(11, -14)
    ..close();

  // First-time teaching. Each hint is shown once per session.
  bool _lowHintShown = false;
  bool _fuelHintShown = false;
  double _lowHintUntil = -1;
  double _fuelHintUntil = -1;

  static const double _hintTime = 5;

  /// Hints go at the right of the top row of the strip below the HUD, beside
  /// the owned upgrades (see [SimView]). The text is small enough to stay
  /// clear of a full row of them.
  static const double _hintY = 100;
  final Vector2 _hintAt = Vector2(SimView.batteryBar.right, _hintY);
  final TextPaint _hintText = TextPaint(
    style: const TextStyle(color: paleBlue, fontSize: 16, fontWeight: FontWeight.w700),
  );
  final TextPaint _hintLow = TextPaint(
    style: const TextStyle(color: _lowOrange, fontSize: 16, fontWeight: FontWeight.w700),
  );

  // Shapes that never change, made once.
  static const Rect _genRect = Rect.fromLTWH(-28, -16, 56, 32);
  static final RRect _genShape = RRect.fromRectAndRadius(_genRect, const Radius.circular(5));
  static final RRect _cellShape = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-8, -12, 16, 25),
    const Radius.circular(3),
  );
  static final Rect _gaugeBody = Rect.fromLTWH(
    SimView.batteryBar.left,
    SimView.batteryBar.top,
    SimView.batteryBar.width - 8,
    SimView.batteryBar.height,
  );
  static final RRect _gaugeShape = RRect.fromRectAndRadius(_gaugeBody, const Radius.circular(5));
  static const Color _safeFloor = Color(0x33FFD45A);

  static bool _playing(GameSim s) => s.phase != Phase.ready && s.phase != Phase.gameOver;

  @override
  void ground(Canvas canvas, SimView v) {
    final it = v.sim.itemRules;
    if (it.generatorOn) {
      // The safe floor.
      v.fill.color = _safeFloor;
      canvas.drawCircle(Offset(it.genX, it.genY), it.generatorRadius, v.fill);
    }
    _drawGenerator(canvas, v, it);
  }

  void _drawGenerator(Canvas canvas, SimView v, ItemRules it) {
    final on = it.generatorOn;
    final t = v.time;
    canvas.save();
    canvas.translate(it.genX, it.genY);

    if (on) {
      // Smoke puffs from the exhaust.
      for (var i = 0; i < 3; i++) {
        final p = (t * 0.9 + i / 3) % 1;
        v.fill.color = Color.fromRGBO(200, 205, 220, (1 - p) * 0.55);
        canvas.drawCircle(Offset(20 + p * 10, -30 - p * 34), 4 + p * 7, v.fill);
      }
      canvas.translate(math.sin(t * 61) * 1.4, math.cos(t * 47) * 1.1);
    }

    // Feet.
    v.fill.color = _genDark;
    canvas.drawRect(const Rect.fromLTWH(-24, 14, 10, 6), v.fill);
    canvas.drawRect(const Rect.fromLTWH(14, 14, 10, 6), v.fill);
    // Exhaust pipe.
    v.fill.color = _genMetal;
    canvas.drawRect(const Rect.fromLTWH(16, -30, 8, 16), v.fill);
    canvas.drawRect(const Rect.fromLTWH(13, -33, 14, 5), v.fill);
    // Body.
    v.fill.color = on ? _genBody : const Color(0xFF9C7A2A);
    canvas.drawRRect(_genShape, v.fill);
    v.fill.color = _genDark;
    canvas.drawRect(const Rect.fromLTWH(-22, -10, 20, 14), v.fill);
    // Vent slits.
    v.stroke
      ..color = _genDark
      ..strokeWidth = 2;
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(Offset(4, -8.0 + i * 6), Offset(22, -8.0 + i * 6), v.stroke);
    }
    // The lamp on the panel: dead when off, green when running.
    v.fill.color = on ? _cellGreen : const Color(0xFF5A1F1F);
    canvas.drawCircle(const Offset(-12, -3), 3.5, v.fill);
    // Pull cord with its handle.
    v.stroke
      ..color = _white
      ..strokeWidth = 2;
    final swing = on ? math.sin(t * 18) * 3 : 0.0;
    canvas.drawLine(const Offset(-28, 2), Offset(-38 + swing, 10), v.stroke);
    v.fill.color = _canRed;
    canvas.drawRect(Rect.fromLTWH(-43 + swing, 8, 8, 5), v.fill);
    // Outline.
    v.stroke
      ..color = _genDark
      ..strokeWidth = 2.5;
    canvas.drawRRect(_genShape, v.stroke);
    canvas.restore();
  }

  /// How bright the generator's light is, from 0 to 1. In its last seconds
  /// it dims and comes back, slowly and smoothly: a warning, never a blink.
  double _genGlow(ItemRules it) {
    if (!it.generatorEnding) return 1;
    final turns = (b.generatorWarnTime - it.generatorTime) * b.generatorWarnPulse;
    return 0.5 + 0.5 * math.cos(turns * 2 * math.pi);
  }

  @override
  void cut(Canvas canvas, SimView v) {
    final it = v.sim.itemRules;
    if (it.generatorOn) {
      // A clear lit disc for the safe circle, then a soft spill around it.
      v.cutPaint
        ..shader = null
        ..color = Color.fromRGBO(0, 0, 0, 0.6 + 0.3 * _genGlow(it));
      canvas.drawCircle(Offset(it.genX, it.genY), it.generatorRadius, v.cutPaint);
      v.cutPaint.color = const Color(0xFF000000);
      v.cutLight(canvas, it.genX, it.genY, it.generatorRadius * 1.5);
    }
    for (final p in it.pickups) {
      if (p.active) v.cutLight(canvas, p.x, p.y, 34);
    }
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    final s = v.sim;
    final it = s.itemRules;
    final t = v.time;

    if (it.generatorOn) {
      // The edge of the safe circle, which is also the fuel gauge: the bright
      // part shrinks as the fuel burns.
      final c = Offset(it.genX, it.genY);
      final ending = it.generatorEnding;
      final glow = 0.4 + 0.6 * _genGlow(it);
      v.stroke
        ..color = (ending ? _lowRed : warmYellow).withValues(alpha: 0.35)
        ..strokeWidth = 3;
      canvas.drawCircle(c, it.generatorRadius, v.stroke);
      {
        final share = (it.generatorTime / b.generatorTime).clamp(0.0, 1.0);
        v.stroke
          ..color = (ending ? _lowRed : warmYellow).withValues(alpha: glow)
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: it.generatorRadius),
          -math.pi / 2,
          math.pi * 2 * share,
          false,
          v.stroke,
        );
        v.stroke.strokeCap = StrokeCap.butt;
      }
      // A small bar over the generator as well, for when the ring is off
      // screen or crowded.
      v.fill.color = const Color(0xFF1D2452);
      canvas.drawRect(Rect.fromLTWH(it.genX - 26, it.genY - 50, 52, 7), v.fill);
      {
        v.fill.color = (ending ? _lowRed : warmYellow).withValues(alpha: glow);
        canvas.drawRect(
          Rect.fromLTWH(it.genX - 26, it.genY - 50, 52 * (it.generatorTime / b.generatorTime).clamp(0.0, 1.0), 7),
          v.fill,
        );
      }
    }

    if (!_playing(s)) return;

    // Pickups are drawn on top of the darkness: finding them is the point.
    for (final p in it.pickups) {
      if (!p.active) continue;
      if (p.kind == PickupKind.battery) {
        final left = b.batteryPickupLifetime - p.age;
        if (left < b.pickupBlinkTime && (p.age * 8).floor().isOdd) continue;
      }
      final bob = math.sin(t * 5 + p.x) * 2;
      final pulse = 0.5 + 0.5 * math.sin(t * 6 + p.y);
      // Drops in with a little pop.
      final pop = p.age < 0.2 ? 0.5 + p.age / 0.2 * 0.5 : 1.0;
      canvas.save();
      canvas.translate(p.x, p.y + bob);
      canvas.scale(pop);
      if (p.kind == PickupKind.battery) {
        v.stroke
          ..color = _cellGreen.withValues(alpha: 0.25 + 0.35 * pulse)
          ..strokeWidth = 2;
        canvas.drawCircle(Offset.zero, 17 + pulse * 3, v.stroke);
        _drawCell(canvas, v);
      } else {
        v.stroke
          ..color = _canRed.withValues(alpha: 0.35 + 0.45 * pulse)
          ..strokeWidth = 3;
        canvas.drawCircle(Offset.zero, 22 + pulse * 6, v.stroke);
        _drawCan(canvas, v);
      }
      canvas.restore();
    }

    if (it.carryingFuel) {
      // The can rides above the player's head…
      canvas.save();
      canvas.translate(s.px, s.py - 34 + math.sin(t * 6) * 2);
      canvas.scale(0.75);
      _drawCan(canvas, v);
      canvas.restore();
      // …and the generator calls for it.
      if (!it.generatorOn) {
        final pulse = (t * 1.2) % 1;
        v.stroke
          ..color = warmYellow.withValues(alpha: 1 - pulse)
          ..strokeWidth = 4;
        canvas.drawCircle(Offset(it.genX, it.genY), 24 + pulse * 40, v.stroke);
        v.stroke.color = warmYellow;
        canvas.drawCircle(Offset(it.genX, it.genY), 24, v.stroke);
        canvas.save();
        canvas.translate(it.genX, it.genY - 40 - (math.sin(t * 7) + 1) * 5);
        v.fill.color = warmYellow;
        canvas.drawPath(_arrow, v.fill);
        canvas.restore();
      }
    }
  }

  /// A battery cell about 14 wide and 24 tall, centred on the origin.
  void _drawCell(Canvas canvas, SimView v) {
    v.fill.color = _white;
    canvas.drawRect(const Rect.fromLTWH(-3.5, -15, 7, 4), v.fill);
    v.fill.color = _cellGreen;
    canvas.drawRRect(_cellShape, v.fill);
    v.stroke
      ..color = _cellDark
      ..strokeWidth = 2;
    canvas.drawRRect(_cellShape, v.stroke);
    // The plus.
    v.fill.color = _white;
    canvas.drawRect(const Rect.fromLTWH(-5, -1, 10, 3), v.fill);
    canvas.drawRect(const Rect.fromLTWH(-1.5, -4.5, 3, 10), v.fill);
  }

  void _drawCan(Canvas canvas, SimView v) {
    v.fill.color = _canRed;
    canvas.drawPath(_can, v.fill);
    v.stroke
      ..color = _canDark
      ..strokeWidth = 2;
    canvas.drawPath(_can, v.stroke);
    // Spout, handle and the cross pressed into the side.
    v.fill.color = _white;
    canvas.drawRect(const Rect.fromLTWH(4, -18, 5, 5), v.fill);
    v.stroke.strokeWidth = 2.5;
    canvas.drawLine(const Offset(-8, -4), const Offset(-2, -10), v.stroke);
    canvas.drawLine(const Offset(-6, 0), const Offset(6, 10), v.stroke);
    canvas.drawLine(const Offset(6, 0), const Offset(-6, 10), v.stroke);
  }

  @override
  void hud(Canvas canvas, SimView v) {
    final s = v.sim;
    if (s.phase == Phase.ready) return;
    final it = s.itemRules;
    final t = v.time;
    final level = s.battery.clamp(0.0, 1.0);

    // The gauge: a battery lying on its side, with the nub on the right.
    const bar = SimView.batteryBar;
    final body = _gaugeBody;
    final r = _gaugeShape;
    final low = level < b.batteryLowLevel;
    final Color c = level > 0.6 ? _cellGreen : (low ? _lowRed : _lowOrange);
    v.fill.color = const Color(0xFF1D2452);
    canvas.drawRRect(r, v.fill);
    // Nearly empty: the last sliver blinks gently. It is never drawn empty,
    // because the torch never goes out.
    final nearlyEmpty = level < 0.15;
    final alpha = nearlyEmpty ? 0.55 + 0.45 * math.sin(t * 7) : 1.0;
    final inner = body.deflate(4);
    v.fill.color = c.withValues(alpha: alpha);
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.top, math.max(5, inner.width * level), inner.height),
      v.fill,
    );
    final edge = low && (t * 3).floor().isOdd ? _lowRed : paleBlue;
    v.fill.color = edge;
    canvas.drawRect(Rect.fromLTWH(body.right, bar.top + 6, 6, bar.height - 12), v.fill);
    v.stroke
      ..color = edge
      ..strokeWidth = 2;
    canvas.drawRRect(r, v.stroke);

    if (it.carryingFuel) {
      canvas.save();
      canvas.translate(392, 26);
      canvas.scale(0.7);
      _drawCan(canvas, v);
      canvas.restore();
    }

    if (!_playing(s)) return;

    // First-time teaching, one hint at a time. Nothing is taught during a
    // boss fight: there is enough to read, and the hint keeps for later.
    if (s.bossRules.boss != null || s.phase != Phase.dark) return;
    if (!_lowHintShown && low) {
      _lowHintShown = true;
      _lowHintUntil = t + _hintTime;
    }
    if (!_fuelHintShown && it.fuelOnGround != null) {
      _fuelHintShown = true;
      _fuelHintUntil = t + _hintTime;
    }
    if (t < _lowHintUntil && low) {
      _hintLow.render(canvas, 'Low battery: find a cell', _hintAt, anchor: Anchor.centerRight);
    } else if (t < _fuelHintUntil && !it.generatorOn) {
      _hintText.render(canvas, 'Fuel! Carry it to the generator', _hintAt, anchor: Anchor.centerRight);
    }
  }
}
