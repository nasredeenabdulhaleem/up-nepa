/// Upgrades: what is offered after UP NEPA! and what each one does.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;
import 'sim.dart';

enum Upgrade {
  bigTorch,
  freshBatteries,
  rechargeableLamp,
  mosquitoCoil,
  mamasSlippers,
  inverter,
  runningShoes,
  suya,
}

/// One of Mama's slippers in the air.
class Slipper {
  bool active = false;
  double x = 0, y = 0;

  /// Turns as it flies, for the drawing.
  double spin = 0;

  /// Seconds since it was thrown.
  double age = 0;

  /// True once it has hit (or given up) and is coming home.
  bool returning = false;
  Enemy? target;
}

class UpgradeRules extends RulesModule {
  static const List<String> _titles = [
    'BIG TORCH',
    'FRESH BATTERIES',
    'RECHARGEABLE LAMP',
    'MOSQUITO COIL',
    "MAMA'S SLIPPERS",
    'INVERTER',
    'RUNNING SHOES',
    'SUYA',
  ];

  /// What each level adds, in plain words. One line per level.
  static const List<List<String>> _blurbs = [
    ['Wider, longer beam', 'Even wider, even longer', 'Lights up half the compound'],
    ['Stronger bolts, slower drain', 'Even stronger, even slower drain', 'Strongest bolts, slowest drain'],
    ['A lamp circles you and burns them', 'A second lamp joins the circle', 'Three lamps. Nothing gets close'],
    ['Smoke ring hurts anything close', 'Wider ring, stronger smoke', 'Widest ring, strongest smoke'],
    ['A slipper flies out and hunts', 'Now she throws the pair', 'The pair, thrown much faster'],
    ['Blocks one hit each night', 'Blocks two hits each night', 'Blocks three hits each night'],
    ['Run faster', 'Run even faster', 'Nothing can catch you'],
    ['Restores one heart', 'Restores one heart', 'Restores one heart'],
  ];

  /// The name on the card, in capitals.
  static String title(Upgrade u) => _titles[u.index];

  /// One line saying what taking [u] to [level] (1 to 3) adds.
  static String blurb(Upgrade u, int level) => _blurbs[u.index][(level - 1).clamp(0, b.upgradeMaxLevel - 1)];

  /// How many times each upgrade has been taken this run.
  final Map<Upgrade, int> levels = {};

  int level(Upgrade u) => levels[u] ?? 0;

  /// The upgrade taken most recently, for the confirmation on screen.
  Upgrade? lastPicked;

  // ── Rechargeable Lamp ─────────────────────────────────────────────────────
  /// Where each lamp is. Only the first [lampCount] entries mean anything.
  final List<double> lampX = List.filled(b.upgradeMaxLevel, 0);
  final List<double> lampY = List.filled(b.upgradeMaxLevel, 0);
  int get lampCount => level(Upgrade.rechargeableLamp);
  double _lampAngle = 0, _lampTimer = 0;

  // ── Mosquito Coil ─────────────────────────────────────────────────────────
  /// Radius of the smoke ring, or 0 without the coil.
  double get coilRadius {
    final l = level(Upgrade.mosquitoCoil);
    return l == 0 ? 0 : b.coilRadius + b.coilRadiusPerLevel * (l - 1);
  }

  double get coilDamage => b.coilDamage + b.coilDamagePerLevel * (level(Upgrade.mosquitoCoil) - 1);

  /// Seconds since the smoke last bit, for the drawing.
  double coilPulse = 0;
  double _coilTimer = 0;

  // ── Mama's Slippers ───────────────────────────────────────────────────────
  final List<Slipper> slippers = List.generate(b.maxSlippers, (_) => Slipper());
  double _throwTimer = 0;

  // ── Inverter ──────────────────────────────────────────────────────────────
  /// Hits the inverter can still block tonight.
  int inverterCharges = 0;

  /// Hits the inverter can block on a fresh night.
  int get inverterMaxCharges => level(Upgrade.inverter) * b.inverterChargesPerLevel;

  @override
  void reset(GameSim s) {
    levels.clear();
    lastPicked = null;
    _lampAngle = 0;
    _lampTimer = 0;
    _coilTimer = 0;
    coilPulse = 0;
    _throwTimer = 0;
    inverterCharges = 0;
    for (final sl in slippers) {
      sl
        ..active = false
        ..target = null;
    }
    _placeLamps(s);
  }

  @override
  void nightStart(GameSim s) {
    inverterCharges = inverterMaxCharges;
    _lampTimer = b.lampTick;
    _coilTimer = b.coilTick;
    _throwTimer = b.slipperFirstThrow;
    for (final sl in slippers) {
      sl
        ..active = false
        ..target = null;
    }
  }

  /// True when [u] can still be offered.
  bool canOffer(GameSim s, Upgrade u) {
    if (level(u) >= b.upgradeMaxLevel) return false;
    if (u == Upgrade.suya && s.hearts >= b.playerHearts) return false;
    return true;
  }

  /// Up to three different upgrades to offer. Empty means no choice is shown.
  List<Upgrade> rollOffer(GameSim s) {
    final pool = [
      for (final u in Upgrade.values)
        if (canOffer(s, u)) u,
    ];
    final n = math.min(b.upgradeOfferSize, pool.length);
    // Shuffle only as far as needed.
    for (var i = 0; i < n; i++) {
      final j = i + s.rng.nextInt(pool.length - i);
      final t = pool[i];
      pool[i] = pool[j];
      pool[j] = t;
    }
    return pool.sublist(0, n);
  }

  /// The player took [u].
  void apply(GameSim s, Upgrade u) {
    if (level(u) >= b.upgradeMaxLevel) return;
    levels[u] = level(u) + 1;
    lastPicked = u;
    switch (u) {
      case Upgrade.bigTorch:
        s.stats.beamLength += b.bigTorchLength;
        s.stats.beamHalfAngle += b.bigTorchHalfAngle;
      case Upgrade.freshBatteries:
        s.stats.boltDamage += b.freshBatteriesDamage;
        s.stats.batteryDrain *= b.freshBatteriesDrainFactor;
      case Upgrade.rechargeableLamp:
        _placeLamps(s);
      case Upgrade.mosquitoCoil:
      case Upgrade.mamasSlippers:
        // Nothing to set: these read their level as they run.
        break;
      case Upgrade.inverter:
        inverterCharges = math.min(inverterMaxCharges, inverterCharges + b.inverterChargesPerLevel);
      case Upgrade.runningShoes:
        s.stats.moveSpeed += b.runningShoesSpeed;
      case Upgrade.suya:
        s.heal(b.suyaHearts);
    }
  }

  @override
  bool absorbHit(GameSim s) {
    if (inverterCharges <= 0) return false;
    inverterCharges -= 1;
    return true;
  }

  @override
  bool isLit(GameSim s, double x, double y) {
    final n = lampCount;
    for (var i = 0; i < n; i++) {
      final dx = x - lampX[i], dy = y - lampY[i];
      if (dx * dx + dy * dy <= b.lampLightRadius * b.lampLightRadius) return true;
    }
    return false;
  }

  @override
  void update(GameSim s, double dt) {
    _updateLamps(s, dt, burn: true);
    _updateCoil(s, dt);
    _updateSlippers(s, dt, hunt: true);
  }

  @override
  void updateSafe(GameSim s, double dt) {
    _updateLamps(s, dt, burn: false);
    coilPulse += dt;
    _updateSlippers(s, dt, hunt: false);
  }

  void _placeLamps(GameSim s) {
    final n = lampCount;
    for (var i = 0; i < n; i++) {
      final a = _lampAngle + i * 2 * math.pi / n;
      lampX[i] = s.px + math.cos(a) * b.lampOrbitRadius;
      lampY[i] = s.py + math.sin(a) * b.lampOrbitRadius;
    }
  }

  void _updateLamps(GameSim s, double dt, {required bool burn}) {
    final n = lampCount;
    if (n == 0) return;
    _lampAngle = (_lampAngle + b.lampOrbitSpeed * dt) % (2 * math.pi);
    _placeLamps(s);
    if (!burn) return;
    _lampTimer -= dt;
    if (_lampTimer > 0) return;
    _lampTimer += b.lampTick;
    for (var i = 0; i < n; i++) {
      final lx = lampX[i], ly = lampY[i];
      for (final e in s.enemies) {
        if (!e.active) continue;
        final dx = e.x - lx, dy = e.y - ly;
        final r = e.radius + b.lampTouchRadius;
        if (dx * dx + dy * dy <= r * r) s.damage(e, b.lampDamage, fromX: lx, fromY: ly);
      }
    }
  }

  void _updateCoil(GameSim s, double dt) {
    coilPulse += dt;
    final radius = coilRadius;
    if (radius <= 0) return;
    _coilTimer -= dt;
    if (_coilTimer > 0) return;
    _coilTimer += b.coilTick;
    coilPulse = 0;
    final dmg = coilDamage;
    for (final e in s.enemies) {
      if (!e.active) continue;
      final dx = e.x - s.px, dy = e.y - s.py;
      final r = e.radius + radius;
      // No push: smoke stings, it does not shove.
      if (dx * dx + dy * dy <= r * r) s.damage(e, dmg);
    }
  }

  /// The closest enemy to ([x], [y]) that is within slipper range of the
  /// player. Enemies another slipper is already after come second.
  Enemy? _slipperTarget(GameSim s, double x, double y) {
    Enemy? best, bestTaken;
    var bestD = double.infinity, bestTakenD = double.infinity;
    for (final e in s.enemies) {
      if (!e.active || e.flee > 0) continue;
      final rx = e.x - s.px, ry = e.y - s.py;
      final reach = b.slipperRange + e.radius;
      if (rx * rx + ry * ry > reach * reach) continue;
      final dx = e.x - x, dy = e.y - y;
      final d = dx * dx + dy * dy;
      var taken = false;
      for (final sl in slippers) {
        if (sl.active && !sl.returning && identical(sl.target, e)) {
          taken = true;
          break;
        }
      }
      if (taken) {
        if (d < bestTakenD) {
          bestTakenD = d;
          bestTaken = e;
        }
      } else if (d < bestD) {
        bestD = d;
        best = e;
      }
    }
    return best ?? bestTaken;
  }

  bool _throwSlipper(GameSim s) {
    final target = _slipperTarget(s, s.px, s.py);
    if (target == null) return false;
    for (final sl in slippers) {
      if (sl.active) continue;
      sl
        ..active = true
        ..x = s.px
        ..y = s.py
        ..spin = 0
        ..age = 0
        ..returning = false
        ..target = target;
      return true;
    }
    return false;
  }

  void _updateSlippers(GameSim s, double dt, {required bool hunt}) {
    final l = level(Upgrade.mamasSlippers);
    if (l > 0 && hunt) {
      _throwTimer -= dt;
      if (_throwTimer <= 0) {
        var thrown = false;
        for (var i = 0; i < b.slippersPerThrow[l - 1]; i++) {
          if (_throwSlipper(s)) thrown = true;
        }
        // With nothing to hunt, stay ready and throw the moment there is.
        _throwTimer = thrown ? b.slipperThrowInterval[l - 1] : 0;
      }
    }
    for (final sl in slippers) {
      if (!sl.active) continue;
      sl.age += dt;
      sl.spin += b.slipperSpin * dt;
      if (!hunt || sl.age > b.slipperMaxFlight) sl.returning = true;
      if (!sl.returning) {
        var t = sl.target;
        if (t == null || !t.active || t.flee > 0) {
          t = sl.target = _slipperTarget(s, sl.x, sl.y);
          if (t == null) sl.returning = true;
        }
      }
      final t = sl.returning ? null : sl.target;
      final tx = t?.x ?? s.px, ty = t?.y ?? s.py;
      final dx = tx - sl.x, dy = ty - sl.y;
      final d = math.sqrt(dx * dx + dy * dy);
      final reach = t == null ? b.playerRadius : t.radius + b.slipperRadius;
      final move = b.slipperSpeed * dt;
      if (d <= reach + move) {
        if (t == null) {
          sl
            ..active = false
            ..target = null;
        } else {
          s.damage(t, b.slipperDamage, fromX: sl.x, fromY: sl.y);
          sl
            ..returning = true
            ..target = null;
        }
        continue;
      }
      sl.x += dx / d * move;
      sl.y += dy / d * move;
    }
  }
}
