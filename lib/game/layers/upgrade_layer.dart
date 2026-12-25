import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/painting.dart' show FontWeight, TextStyle;

import '../../rules/sim.dart';
import '../../rules/upgrade_rules.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

/// Draws the upgrade cards, and the lamp, coil and slippers in play.
class UpgradeLayer extends ViewLayer {
  // ── Card layout (world units). The cards sit in the lower half, clear of
  // the "UP NEPA!" title at y 400, where a thumb reaches them easily. ───────
  static const double _cardLeft = 24, _cardWidth = 492, _cardHeight = 136, _cardGap = 14;
  static const double _cardsTop = 496;
  static const double _headingY = 468;

  /// Seconds the cards take to slide in.
  static const double _cardSlide = 0.18;

  // ── HUD row: x 16 to 320, y 90 to 110. ────────────────────────────────────
  static const double _rowLeft = 16, _rowMid = 100, _rowStep = 34;

  static const Color _cardFill = Color(0xF2141A45);
  static const Color _cardInner = Color(0xFF232B66);
  static const Color _pipOff = Color(0xFF3A3F66);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _grey = Color(0xFFAEB4D6);
  static const Color _green = Color(0xFF3DDC97);
  static const Color _smoke = Color(0xFFBFE8C8);
  static const Color _pink = Color(0xFFFF6FA5);
  static const Color _orange = Color(0xFFFF8A3D);
  static const Color _brown = Color(0xFFB5551F);
  static const Color _inverterBlue = Color(0xFF5C6BC0);

  final TextPaint _cardTitle = TextPaint(
    style: const TextStyle(color: _white, fontSize: 25, fontWeight: FontWeight.w900),
  );
  final TextPaint _cardBlurb = TextPaint(
    style: const TextStyle(color: paleBlue, fontSize: 18, fontWeight: FontWeight.w600),
  );
  final TextPaint _heading = TextPaint(
    style: const TextStyle(color: warmYellow, fontSize: 24, fontWeight: FontWeight.w900),
  );
  final TextPaint _keyText = TextPaint(
    style: const TextStyle(color: nightBlue, fontSize: 20, fontWeight: FontWeight.w900),
  );
  final TextPaint _popText = TextPaint(
    style: const TextStyle(color: warmYellow, fontSize: 30, fontWeight: FontWeight.w900),
  );
  final TextPaint _popShadow = TextPaint(
    style: const TextStyle(color: nightBlue, fontSize: 30, fontWeight: FontWeight.w900),
  );

  // Icon shapes, drawn in a square from -1 to 1 and scaled.
  static final Path _torchCone = Path()
    ..moveTo(0.15, -0.25)
    ..lineTo(1, -0.85)
    ..lineTo(1, 0.85)
    ..lineTo(0.15, 0.25)
    ..close();
  static final Path _boltShape = Path()
    ..moveTo(0.15, -0.5)
    ..lineTo(-0.35, 0.12)
    ..lineTo(0, 0.12)
    ..lineTo(-0.15, 0.6)
    ..lineTo(0.38, -0.05)
    ..lineTo(0.02, -0.05)
    ..close();
  static final Path _shoeShape = Path()
    ..moveTo(-0.95, 0.4)
    ..lineTo(-0.95, -0.4)
    ..lineTo(-0.45, -0.45)
    ..lineTo(-0.1, -0.05)
    ..lineTo(0.6, 0.0)
    ..lineTo(0.95, 0.25)
    ..lineTo(0.95, 0.4)
    ..close();
  static const Rect _unitRect = Rect.fromLTRB(-1, -1, 1, 1);

  /// Keys 1 to 3 are shown on the cards where there is a keyboard.
  static final bool _showKeys = defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  /// View time when the last pick was first seen, for the pop.
  double _pickSeenAt = -1;

  /// The cards are not drawn (and cannot be tapped) while the game is paused.
  bool _cardsShowing(SimView v) => v.sim.choosing && !v.game.runPaused;

  static final RRect _headingBand = RRect.fromRectAndRadius(
    const Rect.fromLTWH(_cardLeft, _headingY - 19, _cardWidth, 38),
    const Radius.circular(10),
  );
  static final List<RRect> _cardShapes = [
    for (var i = 0; i < b.upgradeOfferSize; i++)
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_cardLeft, _cardsTop + i * (_cardHeight + _cardGap), _cardWidth, _cardHeight),
        const Radius.circular(18),
      ),
  ];
  static final List<RRect> _keyShapes = [
    for (var i = 0; i < b.upgradeOfferSize; i++)
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_cardLeft + _cardWidth - 44, _cardsTop + i * (_cardHeight + _cardGap) + 12, 30, 30),
        const Radius.circular(6),
      ),
  ];
  static const List<String> _keyLabels = ['1', '2', '3'];
  static const Color _rowBack = Color(0xB80B1030);
  static const Color _lampHalo = Color(0x38FFD45A);
  static const Color _emptyCell = Color(0xB3AEB4D6);

  /// Smoke colours from faint to strong, made once.
  static final List<Color> _smokeShades = [for (var i = 0; i < 16; i++) _smoke.withValues(alpha: 0.08 + 0.4 * i / 15)];
  static Color _smokeAt(double alpha) => _smokeShades[(((alpha - 0.08) / 0.4) * 15).round().clamp(0, 15)];

  // Fixed places for text, made once.
  final Vector2 _at = Vector2.zero();
  final Vector2 _zero = Vector2.zero();
  final Vector2 _shadowAt = Vector2(2, 3);
  final Vector2 _headingAt = Vector2(b.worldWidth / 2, _headingY);
  double _rowWidth = -1;
  RRect _rowBackShape = RRect.zero;

  /// The words of the pop, rebuilt only when the pick changes.
  Upgrade? _popFor;
  String _popLabel = '';

  Rect _cardRect(int i) =>
      Rect.fromLTWH(_cardLeft, _cardsTop + i * (_cardHeight + _cardGap), _cardWidth, _cardHeight);

  bool _inPlay(SimView v) => v.sim.phase != Phase.ready;

  // ── In the compound ───────────────────────────────────────────────────────

  @override
  void cut(Canvas canvas, SimView v) {
    if (!_inPlay(v)) return;
    final u = v.sim.upgradeRules;
    for (var i = 0; i < u.lampCount; i++) {
      v.cutLight(canvas, u.lampX[i], u.lampY[i], b.lampGlowRadius);
    }
  }

  @override
  void over(Canvas canvas, SimView v) {
    if (!_inPlay(v)) return;
    final s = v.sim;
    final u = s.upgradeRules;

    // The coil's smoke: a faint ring with puffs drifting round it.
    final radius = u.coilRadius;
    if (radius > 0) {
      // Flashes each time the smoke bites.
      final bite = (1 - u.coilPulse / 0.25).clamp(0.0, 1.0);
      v.stroke
        ..color = _smokeAt(0.14 + 0.3 * bite)
        ..strokeWidth = 3 + 3 * bite;
      canvas.drawCircle(Offset(s.px, s.py), radius, v.stroke);
      const puffs = 14;
      for (var i = 0; i < puffs; i++) {
        final a = v.time * 0.7 + i * 2 * math.pi / puffs;
        final r = radius - 7 + math.sin(v.time * 1.9 + i * 1.7) * 7;
        v.fill.color = _smokeAt(0.2 + 0.12 * math.sin(v.time * 2.3 + i));
        canvas.drawCircle(
          Offset(s.px + math.cos(a) * r, s.py + math.sin(a) * r),
          7 + 3 * math.sin(v.time * 1.3 + i * 2.1),
          v.fill,
        );
      }
    }

    for (var i = 0; i < u.lampCount; i++) {
      final p = Offset(u.lampX[i], u.lampY[i]);
      v.fill.color = _lampHalo;
      canvas.drawCircle(p, b.lampTouchRadius + 2 * math.sin(v.time * 9 + i), v.fill);
      _icon(canvas, v, Upgrade.rechargeableLamp, p.dx, p.dy, 26);
    }

    for (final sl in u.slippers) {
      if (!sl.active) continue;
      canvas.save();
      canvas.translate(sl.x, sl.y);
      canvas.rotate(sl.spin);
      _icon(canvas, v, Upgrade.mamasSlippers, 0, 0, 30);
      canvas.restore();
    }

    _drawPickPop(canvas, v);
  }

  /// After a pick, its name pops up over the player until the bright time ends.
  void _drawPickPop(Canvas canvas, SimView v) {
    final s = v.sim;
    final last = s.upgradeRules.lastPicked;
    if (s.phase != Phase.bright || !s.picked || s.offer.isEmpty || last == null) {
      _pickSeenAt = -1;
      return;
    }
    if (_pickSeenAt < 0) _pickSeenAt = v.time;
    final age = v.time - _pickSeenAt;
    final pop = 1 + 0.6 * math.max(0, 1 - age / 0.18);
    final x = s.px.clamp(190.0, b.worldWidth - 190.0);
    final y = math.max(b.hudHeight + 70, s.py - 62 - math.min(age, 0.5) * 24);
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(pop);
    if (_popFor != last) {
      _popFor = last;
      _popLabel = '${UpgradeRules.title(last)}!';
    }
    _popShadow.render(canvas, _popLabel, _shadowAt, anchor: Anchor.center);
    _popText.render(canvas, _popLabel, _zero, anchor: Anchor.center);
    _pips(canvas, v, -16, 28, s.upgradeRules.level(last), -1, 5, 16);
    canvas.restore();
  }

  // ── HUD ───────────────────────────────────────────────────────────────────

  @override
  void hud(Canvas canvas, SimView v) {
    if (!_inPlay(v)) return;
    final u = v.sim.upgradeRules;
    // Suya is eaten at once, so it is not shown as owned.
    var width = 0.0;
    for (final up in Upgrade.values) {
      if (up == Upgrade.suya || u.level(up) == 0) continue;
      width += up == Upgrade.inverter ? _inverterWidth(u) : _rowStep;
    }
    if (width == 0) return;
    v.fill.color = _rowBack;
    if (width != _rowWidth) {
      _rowWidth = width;
      _rowBackShape = RRect.fromRectAndRadius(
        Rect.fromLTWH(_rowLeft - 4, _rowMid - 11, width + 4, 22),
        const Radius.circular(6),
      );
    }
    canvas.drawRRect(_rowBackShape, v.fill);
    var x = _rowLeft;
    for (final up in Upgrade.values) {
      final level = u.level(up);
      if (up == Upgrade.suya || level == 0) continue;
      _icon(canvas, v, up, x + 9, _rowMid, 17);
      if (up == Upgrade.inverter) {
        // One cell per hit it can block: full while the charge is there.
        final cells = u.inverterMaxCharges;
        for (var i = 0; i < cells; i++) {
          final cell = Rect.fromLTWH(x + 22 + i * 10, _rowMid - 8, 7, 16);
          if (i < u.inverterCharges) {
            v.fill.color = warmYellow;
            canvas.drawRect(cell, v.fill);
          } else {
            v.stroke
              ..color = _emptyCell
              ..strokeWidth = 1.5;
            canvas.drawRect(cell.deflate(0.75), v.stroke);
          }
        }
        x += _inverterWidth(u);
      } else {
        for (var i = 0; i < b.upgradeMaxLevel; i++) {
          v.fill.color = i < level ? warmYellow : _pipOff;
          canvas.drawCircle(Offset(x + 23, _rowMid + 6 - i * 6), 2.2, v.fill);
        }
        x += _rowStep;
      }
    }
  }

  double _inverterWidth(UpgradeRules u) => 22 + u.inverterMaxCharges * 10 + 6;

  // ── The choice ────────────────────────────────────────────────────────────

  @override
  void overlay(Canvas canvas, SimView v) {
    if (!_cardsShowing(v)) return;
    final s = v.sim;
    final slide = ((s.phaseTime - b.upgradeCardDelay) / _cardSlide).clamp(0.0, 1.0);
    final drop = (1 - slide) * (1 - slide) * 60;

    canvas.save();
    canvas.translate(0, drop);
    // A dark band behind the heading so it reads over the bright floor.
    v.fill.color = const Color(0xCC0B1030);
    canvas.drawRRect(_headingBand, v.fill);
    _heading.render(canvas, 'LIGHT DON COME! PICK ONE', _headingAt, anchor: Anchor.center);

    for (var i = 0; i < s.offer.length; i++) {
      _drawCard(canvas, v, i, s.offer[i]);
    }
    canvas.restore();
  }

  void _drawCard(Canvas canvas, SimView v, int i, Upgrade up) {
    final r = _cardRect(i);
    final rr = _cardShapes[i];
    v.fill.color = _cardFill;
    canvas.drawRRect(rr, v.fill);
    v.stroke
      ..color = warmYellow
      ..strokeWidth = 3;
    canvas.drawRRect(rr, v.stroke);

    final iconX = r.left + 68, midY = r.center.dy;
    v.fill.color = _cardInner;
    canvas.drawCircle(Offset(iconX, midY), 50, v.fill);
    _icon(canvas, v, up, iconX, midY, 62);

    final newLevel = v.sim.upgradeRules.level(up) + 1;
    final textX = r.left + 134;
    _at.setValues(textX, r.top + 34);
    _cardTitle.render(canvas, UpgradeRules.title(up), _at, anchor: Anchor.centerLeft);
    _at.setValues(textX, r.top + 70);
    _cardBlurb.render(canvas, UpgradeRules.blurb(up, newLevel), _at, anchor: Anchor.centerLeft);
    // Pips show the level this card takes the upgrade to; the new one beats.
    _pips(canvas, v, textX + 8, r.top + 106, newLevel, newLevel - 1, 7, 24);

    if (_showKeys) {
      v.fill.color = paleBlue;
      canvas.drawRRect(_keyShapes[i], v.fill);
      _at.setValues(r.right - 29, r.top + 27);
      _keyText.render(canvas, _keyLabels[i], _at, anchor: Anchor.center);
    }
  }

  /// A row of level pips starting at ([x], [y]). [beat] is the index of a pip
  /// to pulse, or -1.
  void _pips(Canvas canvas, SimView v, double x, double y, int level, int beat, double radius, double step) {
    for (var i = 0; i < b.upgradeMaxLevel; i++) {
      final c = Offset(x + i * step, y);
      if (i < level) {
        v.fill.color = warmYellow;
        canvas.drawCircle(c, i == beat ? radius + 1.5 * math.sin(v.time * 9) : radius, v.fill);
      } else {
        v.fill.color = _pipOff;
        canvas.drawCircle(c, radius, v.fill);
      }
    }
  }

  @override
  bool tap(SimView v, double x, double y) {
    // A paused game wants the tap to carry on.
    if (!_cardsShowing(v)) return false;
    for (var i = 0; i < v.sim.offer.length; i++) {
      if (_cardRect(i).contains(Offset(x, y))) {
        v.game.pendingPick = i;
        break;
      }
    }
    // Swallow every tap while the cards are up, so one that lands between
    // them does not start a drag.
    return true;
  }

  // ── Icons ─────────────────────────────────────────────────────────────────

  /// Draws the picture for [up], [size] across and centred on ([cx], [cy]).
  void _icon(Canvas canvas, SimView v, Upgrade up, double cx, double cy, double size) {
    final fill = v.fill, stroke = v.stroke;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(size / 2);
    switch (up) {
      case Upgrade.bigTorch:
        fill.color = const Color(0xD9FFD45A);
        canvas.drawPath(_torchCone, fill);
        fill.color = _grey;
        canvas.drawRect(const Rect.fromLTRB(-1, -0.2, 0.05, 0.2), fill);
        canvas.drawRect(const Rect.fromLTRB(0.0, -0.36, 0.26, 0.36), fill);
      case Upgrade.freshBatteries:
        fill.color = _grey;
        canvas.drawRect(const Rect.fromLTRB(-0.22, -1, 0.22, -0.78), fill);
        fill.color = _green;
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(-0.55, -0.8, 0.55, 0.95), const Radius.circular(0.15)),
          fill,
        );
        fill.color = _white;
        canvas.drawRect(const Rect.fromLTRB(-0.3, -0.02, 0.3, 0.16), fill);
        canvas.drawRect(const Rect.fromLTRB(-0.09, -0.23, 0.09, 0.37), fill);
      case Upgrade.rechargeableLamp:
        stroke
          ..color = _grey
          ..strokeWidth = 0.12;
        canvas.drawArc(const Rect.fromLTRB(-0.36, -1, 0.36, -0.2), math.pi, math.pi, false, stroke);
        fill.color = warmYellow;
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(-0.46, -0.48, 0.46, 0.66), const Radius.circular(0.3)),
          fill,
        );
        fill.color = const Color(0xFFFFF6C8);
        canvas.drawCircle(const Offset(0, 0.1), 0.24, fill);
        fill.color = _grey;
        canvas.drawRect(const Rect.fromLTRB(-0.4, -0.64, 0.4, -0.44), fill);
        canvas.drawRect(const Rect.fromLTRB(-0.52, 0.62, 0.52, 0.86), fill);
      case Upgrade.mosquitoCoil:
        stroke
          ..color = _green
          ..strokeWidth = 0.17;
        canvas.drawArc(_unitRect.deflate(0.14), -0.4, 5.2, false, stroke);
        canvas.drawCircle(Offset.zero, 0.46, stroke);
        fill.color = _green;
        canvas.drawCircle(Offset.zero, 0.14, fill);
        // The glowing tip.
        fill.color = _orange;
        canvas.drawCircle(Offset(math.cos(-0.4) * 0.86, math.sin(-0.4) * 0.86), 0.17, fill);
      case Upgrade.mamasSlippers:
        fill.color = _pink;
        canvas.drawOval(const Rect.fromLTRB(-0.5, -0.98, 0.5, 0.98), fill);
        stroke
          ..color = _white
          ..strokeWidth = 0.15
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(const Offset(0, -0.5), const Offset(-0.4, 0.12), stroke);
        canvas.drawLine(const Offset(0, -0.5), const Offset(0.4, 0.12), stroke);
        stroke.strokeCap = StrokeCap.butt;
      case Upgrade.inverter:
        fill.color = _inverterBlue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTRB(-0.9, -0.72, 0.9, 0.8), const Radius.circular(0.18)),
          fill,
        );
        fill.color = warmYellow;
        canvas.drawPath(_boltShape, fill);
      case Upgrade.runningShoes:
        fill.color = _orange;
        canvas.drawPath(_shoeShape, fill);
        fill.color = _white;
        canvas.drawRect(const Rect.fromLTRB(-0.95, 0.4, 0.95, 0.6), fill);
        canvas.drawRect(const Rect.fromLTRB(-0.3, -0.2, -0.18, 0.1), fill);
        canvas.drawRect(const Rect.fromLTRB(-0.06, -0.08, 0.06, 0.16), fill);
      case Upgrade.suya:
        stroke
          ..color = const Color(0xFFE8D5A8)
          ..strokeWidth = 0.1;
        canvas.drawLine(const Offset(-0.95, 0.95), const Offset(0.95, -0.95), stroke);
        fill.color = _brown;
        canvas.drawCircle(const Offset(-0.42, 0.42), 0.27, fill);
        canvas.drawCircle(const Offset(0.44, -0.44), 0.27, fill);
        fill.color = const Color(0xFFD9772B);
        canvas.drawCircle(const Offset(0.01, -0.01), 0.27, fill);
    }
    canvas.restore();
  }
}
