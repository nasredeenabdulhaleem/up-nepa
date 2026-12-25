/// The automatic test players. They play many runs quickly, to catch games
/// that are impossible or endless and to measure the balance.
///
/// There are two. [Bot] is the careful one described below. [NovicePlayer],
/// further down, is a clumsy first-timer, used to check that the early nights
/// are kind to someone who has never played.
///
/// [Bot]:
/// It plays like a careful one-thumb player: the torch aims itself, and the
/// bot only chooses where to walk. A few times a second it tries a ring of
/// directions, looks a short way ahead along each, and takes the one that is
/// safest and gets it nearest to what it wants. It sees only what a player
/// sees: warnings, sparks, enemies, pickups and the HUD.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../game/balance.dart' as b;
import 'enemy_rules.dart';
import 'item_rules.dart';
import 'sim.dart';
import 'upgrade_rules.dart';

// ── The bot's own numbers ───────────────────────────────────────────────────
/// It decides again this often (seconds), and holds its thumb in between,
/// much as a person's reactions would.
const double _thinkEvery = 0.2;

/// Directions tried each time (plus standing still).
const int _directions = 12;

/// How far ahead it looks along each direction: this many steps of this
/// many seconds.
const int _lookSteps = 6;
const double _lookStep = 0.17;

/// At the end of the look ahead, enemies within this distance count as a
/// crowd to stay out of.
const double _crowdCare = 170;

/// Seconds it spends reading the cards before it picks, like a person.
const double botReadTime = 3;

/// Extra room it leaves round anything that hurts.
const double _margin = 10;

/// It starts to mind an enemy this far beyond touching distance.
const double _enemyCare = 60;

/// It keeps this far from the walls when it can, so it is not cornered.
const double _wallCare = 110;

/// It goes for a battery cell below this charge.
const double _cellBelow = 0.6;

/// In a boss fight it stands about this far from the boss (or closer, when
/// the beam is short).
const double _bossRange = 235;

/// Where it waits when there is nothing to do.
const double _homeX = b.worldWidth / 2, _homeY = b.worldHeight * 0.58;

/// It leaves the generator's circle when this little fuel is left.
const double _leaveGenerator = 0.9;

/// It does not bother with the generator when the meter needs fewer units
/// than this.
const int _generatorMinUnitsLeft = 6;

/// While the generator runs it goes for units up to this far outside the
/// circle.
const double _generatorReach = 150;

/// With fuel in hand it runs straight for the generator from this close.
const double _dashRange = 300;

// Costs. Only their sizes against each other matter.
const double _costHit = 1000;
const double _costWarned = 320;
const double _costEnemy = 15;
const double _costWall = 150;
const double _costCrowd = 3;
const double _costGoalEscape = 0.45;
const double _costGoalBoss = 0.4;

/// It thinks about escaping when this many enemies are within this distance
/// (beyond touching), or two when it is near a wall.
const int _escapeCrowd = 4;
const double _escapeNear = 130;

/// The spots it considers escaping to: a grid over the middle of the
/// compound.
const int _gridCols = 4, _gridRows = 6;
const double _gridLeft = 110, _gridTop = 210, _gridBottom = 110;

/// How open a spot is counts up to this distance from the nearest enemy;
/// each unit of walking to it costs this much; a spot with an enemy in the
/// way loses this much.
const double _openCap = 260;
const double _escapeFar = 0.3;
const double _escapeBlocked = 140;
const double _costGoal = 0.13;
const double _costTurn = 2.5;
const double _costLeaveCircle = 400;

/// Which upgrade to take first when several are offered. Suya jumps the
/// queue when hearts are low.
const List<Upgrade> _wishList = [
  Upgrade.freshBatteries,
  Upgrade.mamasSlippers,
  Upgrade.rechargeableLamp,
  Upgrade.bigTorch,
  Upgrade.mosquitoCoil,
  Upgrade.inverter,
  Upgrade.runningShoes,
  Upgrade.suya,
];

class BotResult {
  BotResult(this.night, this.score, this.seconds, this.finished);
  final int night;
  final int score;
  final double seconds;

  /// False when the run hit the time limit instead of ending.
  final bool finished;

  /// Hearts lost on each night (index 0 is night 1).
  final List<int> heartsLost = [];

  /// Battery charge when each night ended with UP NEPA! (index 0 is night 1).
  final List<double> batteryAtNightEnd = [];

  /// How long each finished night's dark part took, in seconds.
  final List<double> nightSeconds = [];

  /// True when the first boss arrived, and when it was beaten.
  bool metBoss = false, beatBoss = false;

  /// Hearts in hand when the first boss arrived, and hearts lost while it
  /// was in the compound.
  int heartsAtBoss = 0, heartsLostToBoss = 0;

  /// Run time when the first boss fell, and how long that fight took.
  double bossKillSeconds = 0, bossFightSeconds = 0;

  /// Times the generator was started.
  int generatorStarts = 0;
}

class Bot {
  Bot({this.useGenerator = true, this.collectCells = true, this.readTime = botReadTime});

  /// Whether it carries fuel to the generator.
  final bool useGenerator;

  /// Whether it goes out of its way for battery cells.
  final bool collectCells;

  /// Seconds it looks at the upgrade cards before picking.
  final double readTime;

  /// The [GameSim.phaseTime] at which it decides next.
  double _nextThink = 0;
  double _mx = 0, _my = 0;

  // What it can see this time, copied out once so each direction is cheap to
  // judge: x, y, speed toward the player, touching distance.
  final Float64List _ex = Float64List(b.maxEnemies), _ey = Float64List(b.maxEnemies);
  final Float64List _es = Float64List(b.maxEnemies), _er = Float64List(b.maxEnemies);
  int _en = 0;

  // Line dangers (snake warnings and dashes): from, to, half width.
  static const int _maxLines = b.maxTelegraphs + 8;
  final Float64List _lx = Float64List(_maxLines), _ly = Float64List(_maxLines);
  final Float64List _lx2 = Float64List(_maxLines), _ly2 = Float64List(_maxLines);
  final Float64List _lw = Float64List(_maxLines);

  /// Seconds until each line becomes dangerous.
  final Float64List _lt = Float64List(_maxLines);
  int _ln = 0;

  // Where each enemy has got to during one imagined walk.
  final Float64List _tx = Float64List(b.maxEnemies), _ty = Float64List(b.maxEnemies);

  double _goalX = _homeX, _goalY = _homeY;
  double _goalWeight = _costGoal;
  bool _stayInCircle = false;

  /// True while it runs the last stretch to the generator with fuel: walls
  /// and crowds are forgotten, only hits count.
  bool _dashing = false;

  /// Seconds of generator light left, or 0.
  double _genLeft = 0;

  /// Fills [input] with what the bot wants to do now.
  void think(GameSim sim, SimInput input) {
    input
      ..aimAngle = null
      ..pick = _pick(sim);
    if (sim.phase != Phase.dark) {
      _nextThink = 0;
      _walkWhileSafe(sim, input);
      return;
    }
    // A new night (or a debug skip) starts the clock again.
    if (sim.phaseTime < _nextThink - _thinkEvery) _nextThink = 0;
    if (sim.phaseTime >= _nextThink) {
      _nextThink = sim.phaseTime + _thinkEvery;
      _decide(sim);
    }
    input
      ..moveX = _mx
      ..moveY = _my;
  }

  // ── Upgrades ──────────────────────────────────────────────────────────────

  int? _pick(GameSim sim) {
    if (sim.phase != Phase.bright || sim.picked || sim.offer.isEmpty) return null;
    if (sim.phaseTime < b.upgradeCardDelay + readTime) return null;
    final offer = sim.offer;
    // Low on hearts: eat.
    if (sim.hearts < b.playerHearts - 1 || (sim.hearts < b.playerHearts && sim.night >= b.bossFirstNight - 2)) {
      final suya = offer.indexOf(Upgrade.suya);
      if (suya >= 0) return suya;
    }
    var best = 0, bestRank = 1 << 20;
    for (var i = 0; i < offer.length; i++) {
      final rank = _wishList.indexOf(offer[i]);
      if (rank < bestRank) {
        bestRank = rank;
        best = i;
      }
    }
    return best;
  }

  // ── Bright time ───────────────────────────────────────────────────────────

  void _walkWhileSafe(GameSim sim, SimInput input) {
    // Nothing can hurt: fetch the fuel can if one is lying about, pick up
    // leftover units, otherwise walk home.
    var tx = _homeX, ty = _homeY;
    final fuel = sim.itemRules.fuelOnGround;
    if (useGenerator && fuel != null) {
      tx = fuel.x;
      ty = fuel.y;
    } else {
      var best = double.infinity;
      for (final u in sim.units) {
        if (!u.active) continue;
        final dx = u.x - sim.px, dy = u.y - sim.py;
        final d = dx * dx + dy * dy;
        if (d < best) {
          best = d;
          tx = u.x;
          ty = u.y;
        }
      }
    }
    final dx = tx - sim.px, dy = ty - sim.py;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < 6) {
      _mx = _my = 0;
    } else {
      _mx = dx / d;
      _my = dy / d;
    }
    input
      ..moveX = _mx
      ..moveY = _my;
  }

  // ── The dark ──────────────────────────────────────────────────────────────

  void _decide(GameSim sim) {
    _look(sim);
    _chooseGoal(sim);
    final speed = sim.stats.moveSpeed;
    var bestCost = double.infinity, bestX = 0.0, bestY = 0.0;
    for (var k = -1; k < _directions; k++) {
      var ux = 0.0, uy = 0.0;
      if (k >= 0) {
        final a = k * 2 * math.pi / _directions;
        ux = math.cos(a);
        uy = math.sin(a);
      }
      final cost = _tryWalk(sim, ux, uy, speed) - _costTurn * (ux * _mx + uy * _my);
      if (cost < bestCost) {
        bestCost = cost;
        bestX = ux;
        bestY = uy;
      }
    }
    _mx = bestX;
    _my = bestY;
  }

  /// Imagine walking in one direction for a moment while every enemy keeps
  /// chasing, and say how badly it goes. Lower is better.
  double _tryWalk(GameSim sim, double ux, double uy, double speed) {
    for (var i = 0; i < _en; i++) {
      _tx[i] = _ex[i];
      _ty[i] = _ey[i];
    }
    var x = sim.px, y = sim.py, cost = 0.0, t = 0.0;
    // How near the walk gets to the goal. It stops there if it arrives.
    var nearest = math.sqrt((_goalX - x) * (_goalX - x) + (_goalY - y) * (_goalY - y));
    var arrived = false;
    for (var h = 0; h < _lookSteps; h++) {
      t += _lookStep;
      if (!arrived) {
        x = (x + ux * speed * _lookStep).clamp(b.wallMargin, b.worldWidth - b.wallMargin);
        y = (y + uy * speed * _lookStep).clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin);
        final gx = _goalX - x, gy = _goalY - y;
        final g = math.sqrt(gx * gx + gy * gy);
        if (g < nearest) nearest = g;
        if (g < speed * _lookStep * 0.6) arrived = true;
      }
      // Trouble that is close in time counts for more.
      final weight = 1.5 - h / _lookSteps;

      // Nothing can touch a player who stands in the generator's light.
      final lit = _genLeft > t && _inCircle(x, y, 0);

      // Enemies chase.
      for (var i = 0; i < _en; i++) {
        final sp = _es[i];
        var dx = x - _tx[i], dy = y - _ty[i];
        var d = math.sqrt(dx * dx + dy * dy);
        if (sp > 0 && d > 0.001) {
          final go = math.min(d, sp * _lookStep);
          _tx[i] += dx / d * go;
          _ty[i] += dy / d * go;
          d -= go;
        }
        final touch = _er[i];
        if (lit) continue;
        if (d <= touch) {
          cost += _costHit * weight;
        } else if (d < touch + _enemyCare) {
          final k = 1 - (d - touch) / _enemyCare;
          cost += _costEnemy * k * k * weight / _lookSteps;
        }
      }

      // Warning circles: be out before they land.
      for (final w in sim.telegraphs) {
        if (!w.active || w.line) continue;
        final dx = x - w.x, dy = y - w.y;
        final r = w.size + _margin;
        if (dx * dx + dy * dy > r * r) continue;
        final left = w.duration - w.age;
        if (t >= left - 0.12 && t <= left + _lookStep) {
          cost += _costHit * weight;
        } else if (t < left) {
          cost += _costWarned / _lookSteps;
        }
      }

      // Lines a snake will dash (or is dashing) along.
      for (var i = 0; i < _ln; i++) {
        if (t < _lt[i]) continue;
        final ax = _lx[i], ay = _ly[i];
        final sx = _lx2[i] - ax, sy = _ly2[i] - ay;
        final len2 = sx * sx + sy * sy;
        var f = len2 > 0.001 ? ((x - ax) * sx + (y - ay) * sy) / len2 : 0.0;
        f = f.clamp(0.0, 1.0);
        final dx = x - (ax + sx * f), dy = y - (ay + sy * f);
        if (dx * dx + dy * dy <= _lw[i] * _lw[i]) cost += _costHit * weight * 0.5;
      }

      // Sparks fly straight.
      for (final p in sim.sparks) {
        if (!p.active) continue;
        final dx = x - (p.x + p.vx * t), dy = y - (p.y + p.vy * t);
        final r = p.radius + b.playerRadius + _margin;
        if (dx * dx + dy * dy <= r * r) cost += _costHit * weight;
      }

      if (_stayInCircle) {
        if (!_inCircle(x, y, b.playerRadius + 4)) cost += _costLeaveCircle;
      } else if (!_dashing) {
        cost += (_wall(x - b.wallMargin) +
                _wall(b.worldWidth - b.wallMargin - x) +
                _wall(y - b.hudHeight - b.wallMargin) +
                _wall(b.worldHeight - b.wallMargin - y)) /
            _lookSteps;
      }
    }

    // Where it ends up: not against a wall, not in a crowd, nearer the goal.
    if (!_stayInCircle && !_dashing) {
      for (var i = 0; i < _en; i++) {
        final dx = x - _tx[i], dy = y - _ty[i];
        final d = math.sqrt(dx * dx + dy * dy) - _er[i];
        if (d < _crowdCare) cost += _costCrowd * (1 - math.max(0.0, d) / _crowdCare);
      }
    }
    return cost + _goalWeight * nearest;
  }

  /// Copy out the enemies and the line dangers.
  void _look(GameSim sim) {
    _en = 0;
    _ln = 0;
    for (final t in sim.telegraphs) {
      if (!t.active || !t.line || _ln >= _maxLines) continue;
      _lx[_ln] = t.x;
      _ly[_ln] = t.y;
      _lx2[_ln] = t.x2;
      _ly2[_ln] = t.y2;
      _lw[_ln] = b.snakeRadius + b.playerRadius + _margin;
      _lt[_ln] = t.duration - t.age - 0.15;
      _ln++;
    }
    for (final e in sim.enemies) {
      if (!e.active || e.flee > 0) continue;
      var speed = e.speed;
      switch (e.kind) {
        case EnemyKind.boss:
          speed = 0;
        case EnemyKind.creeper:
          if (e.state == EnemyRules.creeperFrozen && e.lit) speed = 0;
        case EnemyKind.wireSnake:
          if (e.state == EnemyRules.snakeDash && _ln < _maxLines) {
            // The line on the ground is gone, but the dash is still coming.
            final left = math.max(0.0, e.timer) * b.snakeDashSpeed;
            _lx[_ln] = e.x;
            _ly[_ln] = e.y;
            _lx2[_ln] = e.x + e.vx * left;
            _ly2[_ln] = e.y + e.vy * left;
            _lw[_ln] = b.snakeRadius + b.playerRadius + _margin;
            _lt[_ln] = 0;
            _ln++;
          }
          if (e.state != EnemyRules.snakeApproach) speed = 0;
        default:
      }
      _ex[_en] = e.x;
      _ey[_en] = e.y;
      _es[_en] = speed;
      _er[_en] = e.radius + b.playerRadius + (e.kind == EnemyKind.boss ? _margin * 2 : _margin);
      _en++;
    }
  }

  void _chooseGoal(GameSim sim) {
    final it = sim.itemRules;
    final boss = sim.bossRules.boss;
    _stayInCircle = false;
    _dashing = false;
    _goalWeight = _costGoal;
    _genLeft = it.generatorOn ? it.generatorTime : 0;

    // The generator is running: its circle is home. Dart out for units that
    // are close by, and come back.
    if (it.generatorOn && it.generatorTime > _leaveGenerator && _nearCircle(sim.px, sim.py, _generatorReach)) {
      final u = _bestUnit(sim, nearCircleOnly: true);
      if (u != null) {
        _goalX = u.x;
        _goalY = u.y;
      } else {
        // Wait just inside the rim on the open side.
        final stand = b.generatorRadius - 48;
        _goalX = b.genX + stand * 0.6;
        _goalY = b.genY - stand * 0.8;
        _stayInCircle = _inCircle(sim.px, sim.py, 0);
      }
      _dashing = true;
      return;
    }

    // With fuel in hand and the generator close, run for it: its light is
    // the safest place there is.
    final wantsGenerator =
        useGenerator && boss == null && it.carryingFuel && !it.generatorOn && sim.meterTarget - sim.meter >= _generatorMinUnitsLeft;
    if (wantsGenerator) {
      final dx = sim.px - b.genX, dy = sim.py - b.genY;
      if (dx * dx + dy * dy < _dashRange * _dashRange) {
        _dashing = true;
        _goalWeight = _costGoalEscape;
        _goalX = b.genX;
        _goalY = b.genY;
        return;
      }
    }

    if (_escape(sim)) return;

    // A battery cell, when the torch is getting dim.
    if (collectCells && sim.battery < _cellBelow) {
      Pickup? cell;
      var best = double.infinity;
      for (final p in it.pickups) {
        if (!p.active || p.kind != PickupKind.battery) continue;
        final dx = p.x - sim.px, dy = p.y - sim.py;
        final d = dx * dx + dy * dy;
        if (d < best) {
          best = d;
          cell = p;
        }
      }
      if (cell != null) {
        _goalX = cell.x;
        _goalY = cell.y;
        return;
      }
    }

    if (boss != null) {
      // Stand below it, close enough for the beam to reach.
      final range = math.max(b.bossRadius + b.playerRadius + 70, math.min(_bossRange, sim.beamLength + b.bossRadius - 30));
      _goalX = boss.x.clamp(b.wallMargin + _wallCare, b.worldWidth - b.wallMargin - _wallCare);
      _goalY = math.min(boss.y + range, b.worldHeight - b.wallMargin - _wallCare);
      // Holding this spot is how the fight is won: do not drift off it.
      _goalWeight = _costGoalBoss;
      return;
    }

    if (wantsGenerator) {
      _goalX = b.genX;
      _goalY = b.genY;
      return;
    }

    final u = _bestUnit(sim, nearCircleOnly: false);
    if (u != null) {
      _goalX = u.x;
      _goalY = u.y;
      return;
    }

    final fuel = it.fuelOnGround;
    if (useGenerator && fuel != null && !it.generatorOn) {
      _goalX = fuel.x;
      _goalY = fuel.y;
      return;
    }
    _goalX = _homeX;
    _goalY = _homeY;
  }

  bool _nearCircle(double x, double y, double reach) {
    final dx = x - b.genX, dy = y - b.genY;
    final r = b.generatorRadius + reach;
    return dx * dx + dy * dy <= r * r;
  }

  bool _inCircle(double x, double y, double inset) {
    final dx = x - b.genX, dy = y - b.genY;
    final r = b.generatorRadius - inset;
    return dx * dx + dy * dy <= r * r;
  }

  /// The unit most worth walking to: near, and not in a crowd.
  Unit? _bestUnit(GameSim sim, {required bool nearCircleOnly}) {
    Unit? best;
    var bestCost = double.infinity;
    for (final u in sim.units) {
      if (!u.active) continue;
      if (nearCircleOnly && !_nearCircle(u.x, u.y, _generatorReach)) continue;
      final dx = u.x - sim.px, dy = u.y - sim.py;
      var cost = math.sqrt(dx * dx + dy * dy);
      for (var i = 0; i < _en; i++) {
        final ex = _ex[i] - u.x, ey = _ey[i] - u.y;
        if (ex * ex + ey * ey < 70 * 70) cost += 55;
      }
      if (cost < bestCost) {
        bestCost = cost;
        best = u;
      }
    }
    return best;
  }

  double _wall(double d) {
    if (d >= _wallCare) return 0;
    final k = 1 - d / _wallCare;
    return _costWall * k * k;
  }

  /// With enemies closing in, pick the most open spot in the compound that
  /// can still be reached, and make for it. Returns false when there is no
  /// need.
  bool _escape(GameSim sim) {
    var close = 0;
    for (var i = 0; i < _en; i++) {
      final dx = _ex[i] - sim.px, dy = _ey[i] - sim.py;
      final r = _er[i] + _escapeNear;
      if (dx * dx + dy * dy < r * r) close++;
    }
    final wall = math.min(
      math.min(sim.px - b.wallMargin, b.worldWidth - b.wallMargin - sim.px),
      math.min(sim.py - b.hudHeight - b.wallMargin, b.worldHeight - b.wallMargin - sim.py),
    );
    if (close < (wall < _wallCare ? 2 : _escapeCrowd)) return false;

    var best = double.negativeInfinity;
    for (var gy = 0; gy < _gridRows; gy++) {
      for (var gx = 0; gx < _gridCols; gx++) {
        final qx = _gridLeft + gx * (b.worldWidth - 2 * _gridLeft) / (_gridCols - 1);
        final qy = _gridTop + gy * (b.worldHeight - _gridBottom - _gridTop) / (_gridRows - 1);
        final px = qx - sim.px, py = qy - sim.py;
        final len2 = px * px + py * py;
        var open = _openCap, blocked = false;
        for (var i = 0; i < _en; i++) {
          final ex = _ex[i], ey = _ey[i];
          final dx = ex - qx, dy = ey - qy;
          final d = math.sqrt(dx * dx + dy * dy) - _er[i];
          if (d < open) open = d;
          // Is this enemy standing in the way?
          var f = len2 > 0.001 ? ((ex - sim.px) * px + (ey - sim.py) * py) / len2 : 0.0;
          f = f.clamp(0.0, 1.0);
          final wx = ex - (sim.px + px * f), wy = ey - (sim.py + py * f);
          final r = _er[i] + _margin * 2;
          if (wx * wx + wy * wy < r * r) blocked = true;
        }
        final score = open - _escapeFar * math.sqrt(len2) - (blocked ? _escapeBlocked : 0);
        if (score > best) {
          best = score;
          _goalX = qx;
          _goalY = qy;
        }
      }
    }
    _goalWeight = _costGoalEscape;
    return true;
  }
}

// ── The clumsy one ──────────────────────────────────────────────────────────
/// How long the novice stands and looks before it first moves.
const double noviceIdleTime = 5;

/// It changes its mind after between this many seconds and this many more.
const double _noviceHoldMin = 0.4, _noviceHoldExtra = 0.9;

/// Each time, the chance that it walks to a unit it can see, and the chance
/// that it just stands. The rest of the time it wanders off at random.
const double _noviceToUnit = 0.5, _noviceStand = 0.2;

/// It only notices units this close.
const double _noviceSeesUnit = 300;

/// It takes a card (any card) this long after they appear.
const double _noviceReadTime = 2;

/// A player who has never played and reads nothing. It stands still for the
/// first seconds, then drifts: towards a unit it can see, or at random, or
/// not at all. It never dodges a warning, never fetches a cell or fuel, and
/// takes a random card (Suya when hurt).
///
/// Its one reflex: when something is within [flee] of touching it, it walks
/// straight away from that thing. With [flee] at 0 it has none (a beginner).
///
/// Its dice are its own, seeded, so it does not disturb the game's.
class NovicePlayer {
  NovicePlayer(int seed, {this.flee = 70}) : _rng = math.Random(seed * 104729 + 3);

  final double flee;
  final math.Random _rng;
  double _clock = 0, _until = 0, _mx = 0, _my = 0;

  /// Fills [input] with what it does during the next [dt] seconds.
  void think(GameSim sim, SimInput input, double dt) {
    final t = _clock;
    _clock += dt;
    input
      ..moveX = 0
      ..moveY = 0
      ..aimAngle = null
      ..pick = null;
    if (sim.choosing && sim.phaseTime >= b.upgradeCardDelay + _noviceReadTime) {
      final suya = sim.offer.indexOf(Upgrade.suya);
      input.pick = sim.hearts < b.playerHearts && suya >= 0 ? suya : _rng.nextInt(sim.offer.length);
    }
    if (t < noviceIdleTime) return;
    if (t >= _until) {
      _until = t + _noviceHoldMin + _rng.nextDouble() * _noviceHoldExtra;
      final roll = _rng.nextDouble();
      _mx = _my = 0;
      if (roll < _noviceToUnit) {
        var best = _noviceSeesUnit;
        for (final u in sim.units) {
          if (!u.active) continue;
          final dx = u.x - sim.px, dy = u.y - sim.py;
          final d = math.sqrt(dx * dx + dy * dy);
          if (d < best) {
            best = d;
            _mx = dx / math.max(1, d);
            _my = dy / math.max(1, d);
          }
        }
      }
      if ((roll < _noviceToUnit && _mx == 0 && _my == 0) || (roll >= _noviceToUnit && roll < 1 - _noviceStand)) {
        final a = _rng.nextDouble() * 2 * math.pi;
        _mx = math.cos(a);
        _my = math.sin(a);
      }
    }
    input
      ..moveX = _mx
      ..moveY = _my;
    if (flee <= 0 || sim.phase != Phase.dark) return;
    Enemy? near;
    var best = flee;
    for (final e in sim.enemies) {
      if (!e.active || e.flee > 0) continue;
      final dx = e.x - sim.px, dy = e.y - sim.py;
      final gap = math.sqrt(dx * dx + dy * dy) - e.radius - b.playerRadius;
      if (gap < best) {
        best = gap;
        near = e;
      }
    }
    if (near != null) {
      final dx = sim.px - near.x, dy = sim.py - near.y;
      final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
      input
        ..moveX = dx / d
        ..moveY = dy / d;
    }
  }
}

final Bot _sharedBot = Bot();

/// Fills [input] with what the test player wants to do. Used by the game's
/// AUTOPLAY debug flag; tests use [playBotRun].
void botThink(GameSim sim, SimInput input) => _sharedBot.think(sim, input);

/// Play one whole run with the test player and say how it went.
BotResult playBotRun(
  int seed, {
  double limitSeconds = 900,
  double dt = 1 / 60,
  bool useGenerator = true,
  bool collectCells = true,
  double readTime = botReadTime,
  int stopAfterNight = 1 << 30,
  void Function(GameSim sim)? eachStep,
}) {
  final bot = Bot(useGenerator: useGenerator, collectCells: collectCells, readTime: readTime);
  return _playRun(seed, bot.think, limitSeconds, dt, stopAfterNight, eachStep);
}

/// Play one whole run with the clumsy [NovicePlayer] and say how it went.
/// [flee] 0 makes it the beginner with no reflexes at all.
BotResult playNoviceRun(
  int seed, {
  double flee = 70,
  double limitSeconds = 900,
  double dt = 1 / 60,
  int stopAfterNight = 1 << 30,
}) {
  final novice = NovicePlayer(seed, flee: flee);
  return _playRun(seed, (sim, input) => novice.think(sim, input, dt), limitSeconds, dt, stopAfterNight, null);
}

BotResult _playRun(
  int seed,
  void Function(GameSim sim, SimInput input) think,
  double limitSeconds,
  double dt,
  int stopAfterNight,
  void Function(GameSim sim)? eachStep,
) {
  final sim = GameSim(seed: seed)..startRun();
  final input = SimInput();
  final hearts = <int>[0];
  final battery = <double>[];
  final nightSeconds = <double>[];
  var t = 0.0, bossAt = -1.0, killAt = -1.0, nightStart = 0.0;
  var met = false, beat = false, heartsAtBoss = 0, lostToBoss = 0, starts = 0;
  while (sim.phase != Phase.gameOver && t < limitSeconds && sim.night <= stopAfterNight) {
    think(sim, input);
    sim.step(dt, input);
    t += dt;
    eachStep?.call(sim);
    for (final ev in sim.events) {
      switch (ev) {
        case SimEvent.playerHit:
          while (hearts.length < sim.night) {
            hearts.add(0);
          }
          hearts[sim.night - 1]++;
          if (met && !beat && sim.night == b.bossFirstNight) lostToBoss++;
        case SimEvent.nightStart:
          while (hearts.length < sim.night) {
            hearts.add(0);
          }
          nightStart = t;
        case SimEvent.meterFull:
          battery.add(sim.battery);
          nightSeconds.add(t - nightStart);
        case SimEvent.bossArrives:
          if (!met) {
            met = true;
            bossAt = t;
            heartsAtBoss = sim.hearts;
          }
        case SimEvent.bossDefeated:
          if (!beat) {
            beat = true;
            killAt = t;
          }
        case SimEvent.generatorOn:
          starts++;
        default:
      }
    }
  }
  return BotResult(sim.night, sim.score, t, sim.phase == Phase.gameOver || sim.night > stopAfterNight)
    ..heartsLost.addAll(hearts)
    ..batteryAtNightEnd.addAll(battery)
    ..nightSeconds.addAll(nightSeconds)
    ..metBoss = met
    ..beatBoss = beat
    ..heartsAtBoss = heartsAtBoss
    ..heartsLostToBoss = lostToBoss
    ..bossKillSeconds = beat ? killAt : 0
    ..bossFightSeconds = beat ? killAt - bossAt : 0
    ..generatorStarts = starts;
}
