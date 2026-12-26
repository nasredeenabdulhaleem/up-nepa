import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/gestures.dart' show GestureBinding, PointerEvent;
import 'package:flutter/painting.dart' show TextStyle;

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../../rules/upgrade_rules.dart';
import '../balance.dart' as b;
import '../items/card_moves.dart';
import '../items/item_models.dart';
import '../items/upgrade_icons.dart';
import '../platform.dart';
import '../sim_view.dart';
import 'view_layer.dart';

/// Draws the upgrade cards, the row of owned upgrades, and every upgrade
/// that can be seen in the compound: lamps, coil, slippers, the inverter's
/// shield, and the little show each one puts on when it is picked.
class UpgradeLayer extends ViewLayer {
  // ── Drawing-only numbers ──────────────────────────────────────────────────
  /// How far a lamp's pool of light reaches on the ground. It fades towards
  /// its rim, so this is more than what the rules count as lit.
  static const double _lampPool = b.lampLightRadius * 1.9;

  /// Seconds the inverter's pop is seen for when it takes a hit.
  static const double _blockTime = 0.5;

  /// Seconds of show at the player's feet after a pick.
  static const double _flourishTime = 0.75;

  /// Points kept of each slipper's path, and how far apart they are.
  static const int _trailLength = 4;
  static const double _trailStep = 11;

  static const Color _cardFill = Color(0xF7141A45);
  static const Color _cardShade = Color(0x7A000010);
  static const Color _cardInner = Color(0xFF232B66);
  static const Color _pipOff = Color(0xFF3A3F66);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _smoke = Color(0xFFBFE8C8);
  static const Color _smokeClear = Color(0x00BFE8C8);
  static const Color _shieldBlue = Color(0xFF8FBCFF);
  static const Color _shieldPale = Color(0xFFD6E6FF);
  static const Color _dust = Color(0x99D8CDB4);
  static const Color _shadow = Color(0x55000010);
  static const Color _chipBack = Color(0xE0141A45);
  static const Color _lampHalo = Color(0x30FFD45A);
  static const Color _lampStreak = Color(0xFFFFF6C8);
  static const Color _slipperStreak = Color(0xFFFFC2DA);
  static const Color _emptyCell = Color(0xB3AEB4D6);

  final TextPaint _cardTitle = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: _white, fontSize: 26, letterSpacing: 0.5),
  );
  final TextPaint _cardBlurb = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: paleBlue, fontSize: 18),
  );
  final TextPaint _tagText = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: warmYellow, fontSize: 15, letterSpacing: 0.8),
  );
  final TextPaint _heading = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: nightBlue, fontSize: 24, letterSpacing: 0.6),
  );
  final TextPaint _keyText = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: nightBlue, fontSize: 20),
  );
  final TextPaint _popText = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: warmYellow, fontSize: 30),
  );
  final TextPaint _popShadow = TextPaint(
    style: const TextStyle(fontFamily: gameFont, color: nightBlue, fontSize: 30),
  );

  /// Keys 1 to 3 are shown on the cards where there is a keyboard.
  static bool get _showKeys => onComputer;

  /// The cards are not drawn (and cannot be tapped) while the game is paused.
  bool _cardsShowing(SimView v) => v.sim.choosing && !v.game.runPaused;

  // ── Shapes that never change, made once ───────────────────────────────────
  static final RRect _headingBand = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-178, -CardMoves.headingHeight / 2, 356, CardMoves.headingHeight),
    const Radius.circular(CardMoves.headingHeight / 2),
  );
  static final RRect _headingShade = _headingBand.shift(const Offset(0, 4));
  static final List<Rect> _cardRects = [for (var i = 0; i < b.upgradeOfferSize; i++) CardMoves.cardRect(i)];
  static final List<RRect> _cardShapes = [
    for (final r in _cardRects) RRect.fromRectAndRadius(r, const Radius.circular(20)),
  ];
  static final List<RRect> _cardShades = [for (final r in _cardShapes) r.shift(const Offset(0, 7))];
  static final List<RRect> _keyShapes = [
    for (final r in _cardRects)
      RRect.fromRectAndRadius(Rect.fromLTWH(r.right - 46, r.top + 12, 32, 30), const Radius.circular(7)),
  ];
  static final List<RRect> _keyShades = [for (final r in _keyShapes) r.shift(const Offset(0, 3))];
  static const List<String> _keyLabels = ['1', '2', '3'];
  static const List<String> _levelTags = ['NEW!', 'LEVEL 2', 'TOP LEVEL'];
  static const String _suyaTag = '+1 HEART';
  static const String _headingWords = 'LIGHT DON COME! PICK ONE';
  static final RRect _pip = RRect.fromRectAndRadius(const Rect.fromLTWH(-9, -6, 18, 12), const Radius.circular(4));
  static final RRect _pipBack = _pip.inflate(2.5);
  static final RRect _chip = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, -CardMoves.rowHeight / 2, CardMoves.rowStep - 4, CardMoves.rowHeight),
    const Radius.circular(7),
  );
  static final List<RRect> _inverterChips = [
    for (var level = 1; level <= b.upgradeMaxLevel; level++)
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          0,
          -CardMoves.rowHeight / 2,
          CardMoves.slotWidth(Upgrade.inverter, level) - 4,
          CardMoves.rowHeight,
        ),
        const Radius.circular(7),
      ),
  ];

  // Fixed places for text, made once.
  final Vector2 _at = Vector2.zero();
  final Vector2 _zero = Vector2.zero();
  final Vector2 _shadowAt = Vector2(2, 3);
  final Map<String, double> _widths = {};

  /// The words of the pop, rebuilt only when the pick changes.
  Upgrade? _popFor;
  String _popLabel = '';

  // ── Moving parts ──────────────────────────────────────────────────────────
  final math.Random _random = math.Random(5);

  /// The coil floats beside the player and follows with a little lag.
  double _coilX = 0, _coilY = 0, _coilSmoke = 0;
  bool _coilPlaced = false;

  /// Where the player was last frame, and how fast they are going.
  double _lastPx = 0, _lastPy = 0, _speed = 0, _dustDue = 0;

  /// The last few places of each slipper, newest first, for its trail.
  final Float32List _trail = Float32List(b.maxSlippers * _trailLength * 2);
  final Uint8List _trailCount = Uint8List(b.maxSlippers);
  final List<bool> _wasReturning = List.filled(b.maxSlippers, false);

  /// Seconds since the inverter took a hit, and since an upgrade was picked.
  double _blockAge = 9, _flourish = 9;
  Upgrade? _flourishFor;

  /// The card that was picked, and seconds since (the clock stops in a pause).
  int _pickIndex = -1;
  double _pickAge = 9;

  /// How much each card is lifted by the mouse over it, 0 to 1.
  final Float64List _hover = Float64List(b.upgradeOfferSize);
  int _hoverIndex = -1;

  // The mouse, for the cards' hover. Touch has no hover.
  static bool _watching = false;
  static Offset? _mouse;

  static void _onPointer(PointerEvent e) {
    _mouse = e.kind == PointerDeviceKind.mouse ? e.position : null;
  }

  bool _inPlay(SimView v) => v.sim.phase != Phase.ready;

  /// 0 to 1 and a little beyond: how far [up]'s things in the world have
  /// popped into being since it was picked.
  double _appear(Upgrade up) => _flourishFor == up ? CardMoves.bounce(_flourish / 0.5) : 1;

  // ── Following the rules ───────────────────────────────────────────────────

  @override
  void update(double dt, SimView v) {
    final s = v.sim;
    final u = s.upgradeRules;
    final paused = v.game.runPaused;
    _blockAge += dt;
    _flourish += dt;
    if (!paused) _pickAge += dt;
    for (var i = 0; i < _hover.length; i++) {
      final want = i == _hoverIndex ? 1.0 : 0.0;
      _hover[i] += (want - _hover[i]) * math.min(1.0, dt * 14);
    }
    if (!_inPlay(v)) {
      _coilPlaced = false;
      return;
    }
    if (dt > 0) {
      final dx = s.px - _lastPx, dy = s.py - _lastPy;
      _speed = math.sqrt(dx * dx + dy * dy) / dt;
      // Running Shoes: dust kicks up behind fast feet.
      final shoes = u.level(Upgrade.runningShoes);
      if (shoes > 0 && !paused && _speed > 60 && _speed < 2000) {
        _dustDue += dt * (5 + 5 * shoes);
        while (_dustDue >= 1) {
          _dustDue -= 1;
          final r = _random;
          v.fx.add(
            s.px - dx / dt * 0.03 + (r.nextDouble() - 0.5) * 10,
            s.py - dy / dt * 0.03 + (r.nextDouble() - 0.5) * 10,
            2,
            -dx / dt * 0.12,
            -dy / dt * 0.12,
            24 + r.nextDouble() * 26,
            _dust,
            life: 0.36 + 0.06 * shoes,
            size: 4.0 + shoes,
            gravity: 40,
            drag: 2.5,
            glow: 0.1,
          );
        }
      }
      _lastPx = s.px;
      _lastPy = s.py;
    }
    if (paused) return;

    if (u.coilRadius > 0) {
      final tx = s.px + math.cos(v.time * 0.9) * 27, ty = s.py + math.sin(v.time * 0.9) * 17;
      final far = (tx - _coilX).abs() + (ty - _coilY).abs() > 240;
      if (!_coilPlaced || far) {
        _coilPlaced = true;
        _coilX = tx;
        _coilY = ty;
      }
      final k = math.min(1.0, dt * 7);
      _coilX += (tx - _coilX) * k;
      _coilY += (ty - _coilY) * k;
      // A curl of smoke from its burning end.
      _coilSmoke += dt * 8;
      while (_coilSmoke >= 1) {
        _coilSmoke -= 1;
        final a = _coilTurn(v);
        final c = math.cos(a), sn = math.sin(a);
        final tipX = ItemModels.coilTipX * _coilScale, tipY = ItemModels.coilTipY * _coilScale;
        v.fx.add(
          _coilX + c * tipX - sn * tipY,
          _coilY + sn * tipX + c * tipY,
          _coilHeight(v) + 9,
          math.sin(v.time * 3.1) * 9,
          math.cos(v.time * 2.3) * 6,
          26,
          _smoke,
          life: 0.8,
          size: 4.6,
          gravity: -22,
          drag: 0.8,
          glow: 0.55,
        );
      }
    } else {
      _coilPlaced = false;
    }

    for (var i = 0; i < u.slippers.length; i++) {
      final sl = u.slippers[i];
      if (!sl.active) {
        _trailCount[i] = 0;
        _wasReturning[i] = false;
        continue;
      }
      // A slap: it has just hit something and turned for home.
      if (sl.returning && !_wasReturning[i] && s.phase == Phase.dark && sl.age < b.slipperMaxFlight) {
        v.fx.burst(sl.x, sl.y, 22, 7, _white, speed: 170, up: 90, life: 0.3, size: 4, gravity: 300);
        v.fx.burst(sl.x, sl.y, 22, 5, ItemModels.slipperPink, speed: 110, up: 140, life: 0.4, size: 4.5);
      }
      _wasReturning[i] = sl.returning;
      final o = i * _trailLength * 2;
      final n = _trailCount[i];
      final dx = sl.x - _trail[o], dy = sl.y - _trail[o + 1];
      if (n == 0 || dx * dx + dy * dy >= _trailStep * _trailStep) {
        for (var k = _trailLength * 2 - 1; k >= 2; k--) {
          _trail[o + k] = _trail[o + k - 2];
        }
        _trail[o] = sl.x;
        _trail[o + 1] = sl.y;
        if (n < _trailLength) _trailCount[i] = n + 1;
      }
    }
  }

  static const double _coilScale = 1.45;
  double _coilTurn(SimView v) => v.time * 0.8;
  double _coilHeight(SimView v) => 25 + math.sin(v.time * 2.7) * 2.5;

  @override
  void event(SimEvent e, SimView v) {
    final s = v.sim;
    if (e == SimEvent.hitBlocked) {
      _blockAge = 0;
      v.punchIn(0.35);
      v.fx.burst(s.px, s.py, 26, 18, _shieldBlue, speed: 260, up: 120, life: 0.5, size: 5, gravity: 240);
      v.fx.burst(s.px, s.py, 26, 8, _white, speed: 160, up: 200, life: 0.4, size: 3.5, gravity: 240);
    } else if (e == SimEvent.upgradePicked) {
      final up = s.upgradeRules.lastPicked;
      if (up == null) return;
      _pickIndex = s.offer.indexOf(up);
      _pickAge = 0;
      _flourish = 0;
      _flourishFor = up;
      _throwFlourish(v, up);
    }
  }

  /// The burst at the player's feet for the upgrade just taken.
  void _throwFlourish(SimView v, Upgrade up) {
    final s = v.sim;
    final c = UpgradeIcons.accent(up);
    v.fx.burst(s.px, s.py, 20, 16, c, speed: 190, up: 230, life: 0.7, size: 5, gravity: 420);
    switch (up) {
      case Upgrade.bigTorch:
        // A fan of light thrown down the beam.
        for (var i = -4; i <= 4; i++) {
          final a = s.aim + i * 0.1;
          v.fx.add(s.px, s.py, 24, math.cos(a) * 520, math.sin(a) * 520, 30, warmYellow,
              life: 0.45, size: 5, gravity: 0, drag: 2.2);
        }
      case Upgrade.freshBatteries:
        // Charge fizzing upwards.
        v.fx.burst(s.px, s.py, 10, 14, _white, speed: 50, up: 60, life: 0.9, size: 3.2, gravity: -260, spread: 16);
      case Upgrade.runningShoes:
        v.fx.burst(s.px, s.py, 3, 16, _dust, speed: 240, up: 50, life: 0.5, size: 7, gravity: 60, drag: 3, glow: 0.2);
      case Upgrade.suya:
        v.fx.burst(s.px, s.py, 44, 10, heartColor, speed: 70, up: 60, life: 0.9, size: 5, gravity: -150);
        v.fx.burst(s.px, s.py, 30, 8, const Color(0xFFD9772B), speed: 150, up: 260, life: 0.6, size: 4.5);
      case Upgrade.mosquitoCoil:
        v.fx.burst(s.px, s.py, 14, 18, _smoke, speed: 260, up: 30, life: 0.7, size: 8, gravity: -40, drag: 2.6, glow: 0.5);
      case Upgrade.rechargeableLamp:
      case Upgrade.mamasSlippers:
      case Upgrade.inverter:
        break;
    }
  }

  // ── In the compound ───────────────────────────────────────────────────────

  @override
  void lights(Lights l, SimView v) {
    if (!_inPlay(v)) return;
    final s = v.sim;
    final u = s.upgradeRules;
    for (var i = 0; i < u.lampCount; i++) {
      l.point(u.lampX[i], u.lampY[i], _lampPool);
    }
    if (u.coilRadius > 0 && _coilPlaced) l.point(_coilX, _coilY, 30, 0.45);
    if (_blockAge < 0.3) l.point(s.px, s.py, 120, 1 - _blockAge / 0.3);
  }

  @override
  void ground(Canvas canvas, SimView v) {
    if (!_inPlay(v)) return;
    final u = v.sim.upgradeRules;
    v.fill.color = _shadow;
    for (var i = 0; i < u.lampCount; i++) {
      final x = u.lampX[i], y = u.lampY[i];
      canvas.drawOval(Rect.fromLTRB(x - 8, y - 4, x + 8, y + 6), v.fill);
    }
    for (final sl in u.slippers) {
      if (sl.active) canvas.drawOval(Rect.fromLTRB(sl.x - 11, sl.y - 5, sl.x + 11, sl.y + 7), v.fill);
    }
    if (u.coilRadius > 0 && _coilPlaced) {
      canvas.drawOval(Rect.fromLTRB(_coilX - 10, _coilY - 5, _coilX + 10, _coilY + 7), v.fill);
    }
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    if (!_inPlay(v)) return;
    final s = v.sim;
    final u = s.upgradeRules;
    final t = v.time;
    final at = Offset(s.px, s.py);

    // The coil's smoke: the ring is exactly how far it stings.
    final radius = u.coilRadius * math.min(1.0, _appear(Upgrade.mosquitoCoil));
    if (radius > 0) {
      // It swells each time the smoke bites.
      final bite = (1 - u.coilPulse / 0.25).clamp(0.0, 1.0);
      v.stroke
        ..color = _smoke.withValues(alpha: 0.1 + 0.12 * bite)
        ..strokeWidth = 16 + 6 * bite;
      canvas.drawCircle(at, radius - 8, v.stroke);
      v.stroke
        ..color = _smoke.withValues(alpha: 0.42 + 0.4 * bite)
        ..strokeWidth = 2.5 + 3 * bite;
      canvas.drawCircle(at, radius, v.stroke);
    }

    // Under each lamp, the patch that burns them.
    for (var i = 0; i < u.lampCount; i++) {
      final p = Offset(u.lampX[i], u.lampY[i]);
      v.fill.color = _lampHalo;
      canvas.drawCircle(p, b.lampTouchRadius + 2 * math.sin(t * 9 + i), v.fill);
      v.stroke
        ..color = const Color(0x80FFD45A)
        ..strokeWidth = 2;
      canvas.drawCircle(p, b.lampTouchRadius, v.stroke);
    }

    if (_blockAge < _blockTime) {
      // The inverter took the hit: one ring thrown out along the ground.
      final p = _blockAge / _blockTime;
      v.stroke
        ..color = _shieldBlue.withValues(alpha: (1 - p) * (v.settings.calm ? 0.5 : 0.9))
        ..strokeWidth = 9 * (1 - p) + 1.5;
      canvas.drawCircle(at, 26 + 90 * CardMoves.smooth(p), v.stroke);
    }

    final shown = _flourishFor;
    if (shown != null && _flourish < _flourishTime) {
      final p = _flourish / _flourishTime;
      v.stroke
        ..color = UpgradeIcons.accent(shown).withValues(alpha: (1 - p) * 0.9)
        ..strokeWidth = 8 * (1 - p) + 1.5;
      canvas.drawCircle(at, 18 + 76 * CardMoves.smooth(p), v.stroke);
    }
  }

  @override
  void build(Scene3 s, SimView v) {
    if (!_inPlay(v)) return;
    final sim = v.sim;
    final u = sim.upgradeRules;
    final t = v.time;
    final px = sim.px, py = sim.py;

    // ── Rechargeable lamps: little lanterns swinging round the player ───────
    final lampPop = _appear(Upgrade.rechargeableLamp);
    for (var i = 0; i < u.lampCount; i++) {
      final x = u.lampX[i], y = u.lampY[i];
      final angle = math.atan2(y - py, x - px);
      final z = 9 + math.sin(t * 5 + i * 2.1) * 3;
      // A streak of light where it has just been.
      s.glow = 1;
      var ax = x, ay = y;
      for (var k = 1; k <= 3; k++) {
        final a = angle - k * 0.17;
        final bx = px + math.cos(a) * b.lampOrbitRadius, by = py + math.sin(a) * b.lampOrbitRadius;
        s.alpha = 0.85 - k * 0.22;
        s.ribbon(ax, ay, z + 11, bx, by, z + 11, 11.0 - k * 2.6, k == 1 ? _lampStreak : ItemModels.lampWarm);
        ax = bx;
        ay = by;
      }
      s.alpha = 1;
      s.bias = 12;
      s.disc(x, y, z + 11, 24, const Color(0x80FFD45A), edge: const Color(0x00FFD45A), sides: 8);
      s.bias = 0;
      s.glow = 0;
      s.lightFixed(1);
      s.push();
      s.translate(x, y, z);
      s.rotateZ(angle + math.pi / 2);
      // It leans into the turn and swings on its handle.
      s.rotateY(0.2 + math.sin(t * 5 + i) * 0.1);
      s.scale(1.45 * lampPop);
      ItemModels.lamp(s);
      s.pop();
    }

    // ── Mosquito coil ───────────────────────────────────────────────────────
    final ring = u.coilRadius;
    if (ring > 0 && _coilPlaced) {
      final pop = _appear(Upgrade.mosquitoCoil);
      final bite = (1 - u.coilPulse / 0.25).clamp(0.0, 1.0);
      s.lightFixed(math.max(0.75, v.lightList.at(_coilX, _coilY)));
      s.push();
      s.translate(_coilX, _coilY, _coilHeight(v) - 7);
      s.rotateZ(_coilTurn(v));
      s.scale(_coilScale * pop);
      ItemModels.coil(s);
      s.glow = 1;
      s.disc(ItemModels.coilTipX, ItemModels.coilTipY, 7, 6 + 2.5 * bite, const Color(0xAAFF8A3D),
          edge: const Color(0x00FF8A3D), sides: 8);
      s.disc(ItemModels.coilTipX, ItemModels.coilTipY, 7, 2.4, ItemModels.coilEmber, sides: 6);
      s.pop();
      // Puffs drifting round the ring, so it has some height to it.
      s.glow = 0.75;
      const puffs = 7;
      final reach = ring * math.min(1.0, pop);
      for (var i = 0; i < puffs; i++) {
        final a = t * 0.7 + i * 2 * math.pi / puffs;
        final r = reach - 5 + math.sin(t * 1.9 + i * 1.7) * 6;
        s.alpha = 0.3 + 0.1 * math.sin(t * 2.3 + i) + 0.3 * bite;
        s.disc(px + math.cos(a) * r, py + math.sin(a) * r, 9 + 4 * math.sin(t * 1.3 + i * 2.1),
            10 + 2 * math.sin(t * 1.3 + i * 2.1) + 5 * bite, _smoke,
            edge: _smokeClear, sides: 6);
      }
      s.alpha = 1;
      s.glow = 0;
    }

    // ── Mama's slippers ─────────────────────────────────────────────────────
    for (var i = 0; i < u.slippers.length; i++) {
      final sl = u.slippers[i];
      if (!sl.active) continue;
      final z = 24 + math.sin(sl.age * 9) * 3;
      // The whoosh behind it.
      s.glow = 1;
      final o = i * _trailLength * 2;
      var ax = sl.x, ay = sl.y;
      final n = _trailCount[i];
      for (var k = 0; k < n; k++) {
        final bx = _trail[o + k * 2], by = _trail[o + k * 2 + 1];
        s.alpha = 0.95 - 0.2 * k;
        s.ribbon(ax, ay, z, bx, by, z, 15.0 - k * 3.2, k == 0 ? _white : _slipperStreak);
        ax = bx;
        ay = by;
      }
      s.alpha = 1;
      s.glow = 0;
      s.lightFixed(1);
      s.push();
      s.translate(sl.x, sl.y, z);
      s.rotateZ(sl.spin);
      s.rotateX(0.5);
      s.scale(1.6);
      ItemModels.slipper(s);
      s.pop();
    }

    // ── Inverter: a shimmering shield with one spark for each hit it holds ──
    final charges = u.inverterCharges;
    if (charges > 0) {
      final pop = _appear(Upgrade.inverter);
      s.glow = 1;
      // Two broken rings, tilted against each other and turning opposite
      // ways: a cage of light.
      const dashes = 7;
      final r = 29 * pop;
      for (var ringNo = 0; ringNo < 2; ringNo++) {
        final turn = ringNo == 0 ? t * 1.7 : -t * 1.3;
        final tilt = ringNo == 0 ? 9.0 : -9.0;
        for (var k = 0; k < dashes; k++) {
          final a0 = turn + k * 2 * math.pi / dashes, a1 = a0 + 2 * math.pi / dashes * 0.66;
          s.alpha = 0.7 + 0.3 * math.sin(t * 4 + k * 1.3 + ringNo);
          s.ribbon(
            px + math.cos(a0) * r,
            py + math.sin(a0) * r,
            24 + tilt * math.cos(a0 - turn * 0.3),
            px + math.cos(a1) * r,
            py + math.sin(a1) * r,
            24 + tilt * math.cos(a1 - turn * 0.3),
            ringNo == 0 ? 3.2 : 2.2,
            ringNo == 0 ? _shieldBlue : _shieldPale,
          );
        }
      }
      s.alpha = 1;
      for (var c = 0; c < charges; c++) {
        final a = -t * 2.3 + c * 2 * math.pi / charges;
        final x = px + math.cos(a) * 31, y = py + math.sin(a) * 31, z = 32 + 6 * math.sin(t * 3 + c * 2);
        s.disc(x, y, z, 10, const Color(0x99FFD45A), edge: const Color(0x00FFD45A), sides: 6);
        s.disc(x, y, z, 4.2, warmYellow, sides: 4);
      }
      s.glow = 0;
    }
    if (_blockAge < _blockTime) {
      // The pop when it takes a hit: the shield bursts outwards.
      final p = _blockAge / _blockTime;
      final calm = v.settings.calm;
      s.glow = 1;
      s.bias = -30;
      s.alpha = (1 - p) * (calm ? 0.4 : 0.85);
      s.disc(px, py, 25, 34 + 46 * CardMoves.smooth(p), _white, edge: const Color(0x00D6E6FF), sides: 12);
      s.bias = 0;
      const shards = 8;
      final r0 = 30 + 50 * CardMoves.smooth(p), r1 = r0 + 16 * (1 - p);
      for (var k = 0; k < shards; k++) {
        final a = k * 2 * math.pi / shards + 0.3;
        final c = math.cos(a), sn = math.sin(a);
        s.ribbon(px + c * r0, py + sn * r0, 25 + 20 * p, px + c * r1, py + sn * r1, 25 + 26 * p, 5 * (1 - p) + 1,
            _white, end: _shieldBlue);
      }
      s.alpha = 1;
      s.glow = 0;
    }

    // ── The show when an upgrade is picked: a ring of its colour climbs up
    // the player. ────────────────────────────────────────────────────────────
    final shown = _flourishFor;
    if (shown != null && _flourish < _flourishTime) {
      final c = UpgradeIcons.accent(shown);
      s.glow = 1;
      for (var ringNo = 0; ringNo < 2; ringNo++) {
        final p = (_flourish - ringNo * 0.14) / (_flourishTime - 0.14);
        if (p <= 0 || p >= 1) continue;
        final r = 20 + 9 * math.sin(p * math.pi), z = 3 + 58 * p;
        s.alpha = 1 - p;
        const parts = 8;
        for (var k = 0; k < parts; k++) {
          final a0 = k * 2 * math.pi / parts + p * 3, a1 = a0 + 2 * math.pi / parts * 0.7;
          s.ribbon(px + math.cos(a0) * r, py + math.sin(a0) * r, z, px + math.cos(a1) * r, py + math.sin(a1) * r, z,
              5 * (1 - p) + 1.5, ringNo == 0 ? c : _white);
        }
      }
      s.alpha = 1;
      s.glow = 0;
    }
    s.lightPerVertex();
  }

  // ── HUD: the row of owned upgrades ────────────────────────────────────────

  @override
  void hud(Canvas canvas, SimView v) {
    if (!_inPlay(v)) return;
    final u = v.sim.upgradeRules;
    final justPicked = _pickAge < CardMoves.landsAt + 0.35 ? u.lastPicked : null;
    var x = CardMoves.rowLeft;
    for (final up in Upgrade.values) {
      final level = u.level(up);
      final width = CardMoves.slotWidth(up, level);
      // Suya is eaten at once, so it is not shown as owned.
      if (width == 0) continue;
      var shownLevel = level;
      var pop = 0.0;
      if (up == justPicked) {
        // The card is still on its way: the row changes when it lands.
        final since = _pickAge - CardMoves.landsAt;
        if (since < 0) {
          shownLevel = level - 1;
        } else {
          pop = 1 - since / 0.35;
        }
      }
      if (shownLevel > 0) _drawChip(canvas, v, up, x, shownLevel, pop);
      x += width;
    }
  }

  void _drawChip(Canvas canvas, SimView v, Upgrade up, double x, int level, double pop) {
    final u = v.sim.upgradeRules;
    final inverter = up == Upgrade.inverter;
    final shape = inverter ? _inverterChips[(level - 1).clamp(0, b.upgradeMaxLevel - 1)] : _chip;
    final accent = UpgradeIcons.accent(up);
    canvas.save();
    canvas.translate(x, CardMoves.rowMid);
    if (pop > 0) {
      final grow = 1 + 0.45 * pop * pop;
      canvas.translate(shape.width / 2, 0);
      canvas.scale(grow);
      canvas.translate(-shape.width / 2, 0);
    }
    v.fill.color = _chipBack;
    canvas.drawRRect(shape, v.fill);
    v.stroke
      ..color = pop > 0 ? Color.lerp(accent, _white, pop)! : accent
      ..strokeWidth = 1.6;
    canvas.drawRRect(shape, v.stroke);
    UpgradeIcons.draw(canvas, v.fill, v.stroke, up, 11.5, 0, 15, 0, lively: 0);
    if (inverter) {
      // One cell per hit it can block: full while the charge is there. The
      // one just spent flashes as it empties.
      final cells = level * b.inverterChargesPerLevel;
      for (var i = 0; i < cells; i++) {
        final cell = Rect.fromLTWH(23.0 + i * CardMoves.chargeStep, -6.5, 6, 13);
        if (i < u.inverterCharges) {
          v.fill.color = warmYellow;
          canvas.drawRect(cell, v.fill);
        } else {
          if (i == u.inverterCharges && _blockAge < _blockTime) {
            v.fill.color = _white.withValues(alpha: 1 - _blockAge / _blockTime);
            canvas.drawRect(cell.inflate(2 * (_blockAge / _blockTime)), v.fill);
          }
          v.stroke
            ..color = _emptyCell
            ..strokeWidth = 1.5;
          canvas.drawRect(cell.deflate(0.75), v.stroke);
        }
      }
    } else {
      // Level pips: three small bars, bottom to top.
      for (var i = 0; i < b.upgradeMaxLevel; i++) {
        v.fill.color = i < level ? warmYellow : _pipOff;
        canvas.drawRect(Rect.fromLTWH(22.5, 3.5 - i * 5.5, 6, 3.6), v.fill);
      }
    }
    canvas.restore();
  }

  // ── The choice ────────────────────────────────────────────────────────────

  @override
  void overlay(Canvas canvas, SimView v) {
    final s = v.sim;
    if (v.game.runPaused) {
      _hoverIndex = -1;
      return;
    }
    if (_cardsShowing(v)) {
      _findHover(v);
      final since = s.phaseTime - b.upgradeCardDelay;
      _drawHeading(canvas, v, CardMoves.bounce(since / 0.35));
      for (var i = 0; i < s.offer.length && i < _cardRects.length; i++) {
        final p = CardMoves.flyShare(i, since);
        if (p <= 0) continue;
        final e = CardMoves.bounce(p);
        final hover = _hover[i];
        // Once landed it floats a little, so the row never looks frozen.
        final float = p >= 1 ? math.sin(v.time * 2.2 + i * 1.3) * 1.6 : 0.0;
        _drawCard(
          canvas,
          v,
          i,
          s.offer[i],
          dy: (1 - e) * CardMoves.flyDrop + float - 4 * hover,
          turn: (1 - e) * (i.isEven ? 0.1 : -0.1),
          size: (0.86 + 0.14 * math.min(1.0, e)) * (1 + 0.03 * hover),
          lit: hover,
        );
      }
    } else {
      _hoverIndex = -1;
      if (s.phase == Phase.bright && s.picked && _pickIndex >= 0 && _pickAge < CardMoves.fallTime) {
        _drawLeaving(canvas, v);
      }
    }
    _drawPickPop(canvas, v);
  }

  /// Which card the mouse is over, for the lift.
  void _findHover(SimView v) {
    if (!_watching) {
      _watching = true;
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    }
    final m = _mouse;
    if (m == null) {
      _hoverIndex = -1;
      return;
    }
    final d = v.toDesign(m);
    _hoverIndex = CardMoves.cardAt(d.dx, d.dy, v.sim.offer.length);
  }

  void _drawHeading(Canvas canvas, SimView v, double size) {
    if (size <= 0) return;
    canvas.save();
    canvas.translate(b.worldWidth / 2, CardMoves.headingY);
    canvas.scale(size);
    v.fill.color = _cardShade;
    canvas.drawRRect(_headingShade, v.fill);
    v.fill.color = warmYellow;
    canvas.drawRRect(_headingBand, v.fill);
    v.stroke
      ..color = _white
      ..strokeWidth = 2.5;
    canvas.drawRRect(_headingBand, v.stroke);
    _fitText(canvas, _heading, _headingWords, 0, 0, 330, centred: true);
    canvas.restore();
  }

  /// After the pick: the chosen card swells, then shrinks away to its place
  /// in the row (or, for suya, to the hearts); the others drop off the screen.
  void _drawLeaving(Canvas canvas, SimView v) {
    final s = v.sim;
    final u = s.upgradeRules;
    final a = _pickAge;
    for (var i = 0; i < s.offer.length && i < _cardRects.length; i++) {
      if (i == _pickIndex) continue;
      final dir = i.isEven ? -1.0 : 1.0;
      _drawCard(canvas, v, i, s.offer[i], dx: dir * 70 * a, dy: 1500 * a * a, turn: dir * 0.9 * a * a);
    }
    if (_pickIndex >= s.offer.length || a >= CardMoves.landsAt) return;
    final up = s.offer[_pickIndex];
    if (a < CardMoves.pressTime) {
      final press = math.sin(a / CardMoves.pressTime * math.pi / 2);
      _drawCard(canvas, v, _pickIndex, up, size: 1 + 0.07 * press, lit: 1, flash: 1 - press * 0.5, picked: true);
      return;
    }
    final q = CardMoves.smooth((a - CardMoves.pressTime) / CardMoves.homeTime);
    final from = _cardRects[_pickIndex].center;
    double tx, ty;
    if (up == Upgrade.suya) {
      tx = 26.0 + (s.hearts - 1).clamp(0, b.playerHearts - 1) * 30;
      ty = 26;
    } else {
      final level = u.level(up);
      tx = CardMoves.slotLeft(up, u.level) + (CardMoves.slotWidth(up, level) - 4) / 2;
      ty = CardMoves.rowMid;
    }
    _drawCard(
      canvas,
      v,
      _pickIndex,
      up,
      dx: (tx - from.dx) * q,
      dy: (ty - from.dy) * q - math.sin(q * math.pi) * 30,
      turn: -0.25 * math.sin(q * math.pi),
      size: 1.07 + (0.07 - 1.07) * q,
      lit: 1,
      picked: true,
    );
  }

  /// One card, moved by ([dx], [dy]), turned and scaled about its middle.
  /// [lit] 0 to 1 brightens its edge; [flash] 0 to 1 washes it white.
  void _drawCard(
    Canvas canvas,
    SimView v,
    int i,
    Upgrade up, {
    double dx = 0,
    double dy = 0,
    double turn = 0,
    double size = 1,
    double lit = 0,
    double flash = 0,
    bool picked = false,
  }) {
    final r = _cardRects[i];
    final rr = _cardShapes[i];
    final accent = UpgradeIcons.accent(up);
    final t = v.time;
    final u = v.sim.upgradeRules;
    canvas.save();
    canvas.translate(r.center.dx + dx, r.center.dy + dy);
    canvas.rotate(turn);
    canvas.scale(size);
    canvas.translate(-r.center.dx, -r.center.dy);

    v.fill.color = _cardShade;
    canvas.drawRRect(_cardShades[i], v.fill);
    v.fill.color = _cardFill;
    canvas.drawRRect(rr, v.fill);

    // The picture, on a turning sunburst of the upgrade's colour.
    final iconX = r.left + 70, midY = r.center.dy;
    v.fill.color = _cardInner;
    canvas.drawCircle(Offset(iconX, midY), 52, v.fill);
    canvas.save();
    canvas.translate(iconX, midY);
    canvas.rotate(t * 0.5 + i);
    canvas.scale(52);
    v.fill.color = accent.withValues(alpha: 0.26 + 0.2 * lit);
    canvas.drawPath(UpgradeIcons.burst, v.fill);
    canvas.restore();
    v.stroke
      ..color = accent
      ..strokeWidth = 3.5;
    canvas.drawCircle(Offset(iconX, midY), 52, v.stroke);
    final hop = math.sin(t * 3 + i * 1.9).abs() * 3 * (0.5 + lit);
    UpgradeIcons.draw(canvas, v.fill, v.stroke, up, iconX, midY - hop + 1.5, 68 + 5 * lit, t + i * 0.7);

    // Words. They are squeezed if ever they are too long, never cut.
    final level = u.level(up);
    // The pips show the level this card takes the upgrade to. Once picked,
    // the rules have already counted it.
    final newLevel = (picked ? level : level + 1).clamp(1, b.upgradeMaxLevel);
    final textX = r.left + 138;
    final room = r.right - 18 - textX;
    _fitText(canvas, _cardTitle, UpgradeRules.title(up), textX, r.top + 35, _showKeys ? room - 40 : room);
    _fitText(canvas, _cardBlurb, UpgradeRules.blurb(up, newLevel), textX, r.top + 69, room);
    for (var k = 0; k < b.upgradeMaxLevel; k++) {
      canvas.save();
      canvas.translate(textX + 9 + k * 24, r.top + 105);
      if (k == newLevel - 1) {
        // The new one beats.
        canvas.scale(1.12 + 0.14 * math.sin(t * 8));
        v.fill.color = _white;
      } else {
        v.fill.color = k < newLevel ? accent : _pipOff;
      }
      canvas.drawRRect(_pip, v.fill);
      canvas.restore();
    }
    _fitText(
      canvas,
      _tagText,
      up == Upgrade.suya ? _suyaTag : _levelTags[newLevel - 1],
      textX + 80,
      r.top + 105.5,
      room - 80,
    );

    if (_showKeys) {
      v.fill.color = const Color(0xFF7F87C4);
      canvas.drawRRect(_keyShades[i], v.fill);
      v.fill.color = paleBlue;
      canvas.drawRRect(_keyShapes[i], v.fill);
      _at.setValues(r.right - 30, r.top + 27);
      _keyText.render(canvas, _keyLabels[i], _at, anchor: Anchor.center);
    }

    if (flash > 0) {
      v.fill.color = _white.withValues(alpha: 0.55 * flash);
      canvas.drawRRect(rr, v.fill);
    }
    v.stroke
      ..color = lit > 0 ? Color.lerp(warmYellow, _white, 0.75 * lit)! : warmYellow
      ..strokeWidth = 3.5 + 1.5 * lit;
    canvas.drawRRect(rr, v.stroke);
    canvas.restore();
  }

  /// Writes [text] with its left middle (or, [centred], its middle) at
  /// ([x], [y]), squeezed sideways if it is wider than [room].
  void _fitText(
    Canvas canvas,
    TextPaint paint,
    String text,
    double x,
    double y,
    double room, {
    bool centred = false,
  }) {
    final width = _widths[text] ??= paint.getLineMetrics(text).width;
    final anchor = centred ? Anchor.center : Anchor.centerLeft;
    if (width <= room || width <= 0) {
      _at.setValues(x, y);
      paint.render(canvas, text, _at, anchor: anchor);
      return;
    }
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(room / width, 1);
    paint.render(canvas, text, _zero, anchor: anchor);
    canvas.restore();
  }

  /// After a pick, its name pops up over the player until the bright time
  /// ends.
  void _drawPickPop(Canvas canvas, SimView v) {
    final s = v.sim;
    final last = s.upgradeRules.lastPicked;
    if (s.phase != Phase.bright || !s.picked || s.offer.isEmpty || last == null) return;
    // It waits for the card to get out of the way.
    final age = _pickAge - CardMoves.pressTime;
    if (age < 0) return;
    v.cam.project(s.px, s.py, 64);
    final pop = CardMoves.bounce(age / 0.3);
    final x = v.cam.sx.clamp(170.0, b.worldWidth - 170.0);
    final y = math.max(b.hudHeight + 96.0, v.cam.sy - 44 - math.min(age, 0.5) * 24);
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(pop);
    if (_popFor != last) {
      _popFor = last;
      _popLabel = '${UpgradeRules.title(last)}!';
    }
    _fitText(canvas, _popShadow, _popLabel, _shadowAt.x, _shadowAt.y, 320, centred: true);
    _fitText(canvas, _popText, _popLabel, 0, 0, 320, centred: true);
    final level = s.upgradeRules.level(last);
    final accent = UpgradeIcons.accent(last);
    for (var k = 0; k < b.upgradeMaxLevel; k++) {
      canvas.save();
      canvas.translate((k - 1) * 22.0, 30);
      canvas.scale(0.8);
      v.fill.color = nightBlue;
      canvas.drawRRect(_pipBack, v.fill);
      v.fill.color = k < level ? accent : _pipOff;
      canvas.drawRRect(_pip, v.fill);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool tap(SimView v, double x, double y) {
    // A paused game wants the tap to carry on.
    if (!_cardsShowing(v)) return false;
    final i = CardMoves.cardAt(x, y, v.sim.offer.length);
    if (i >= 0) v.game.pendingPick = i;
    // Swallow every tap while the cards are up, so one that lands between
    // them does not start a drag.
    return true;
  }
}
