/// The Transformer, the boss that ends night 5.
///
/// On a boss night the meter fills as usual, but instead of UP NEPA! the
/// boss comes down from the top fence. It cycles through three attacks, each
/// with a warning, with pauses in between. Killing it sets off the huge
/// UP NEPA!.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;
import 'sim.dart';

class BossRules extends RulesModule {
  // Values of [Enemy.state] for the boss.
  static const int entering = 0;
  static const int idle = 1;
  static const int slamWind = 2;
  static const int sparkWind = 3;
  static const int summonWind = 4;

  /// The boss while the fight is on, otherwise null.
  Enemy? boss;

  /// 1 for the first boss (night 5), 2 for the next (night 10), and so on.
  int level = 1;

  /// Where the boss was when it died, for the drawing of the final blast.
  double lastX = b.bossHomeX, lastY = b.bossHomeY;

  /// True once tonight's boss is gone.
  bool _done = false;
  int _nextAttack = 0;

  /// Length of the current state, to tell how far a wind-up has got.
  double _stateTime = 1;

  final List<double> _slamX = List.filled(b.bossSlamMaxCircles, 0);
  final List<double> _slamY = List.filled(b.bossSlamMaxCircles, 0);
  int _slamCount = 0;

  int _volleysLeft = 0;
  double _volleyTimer = 0, _volleyAngle = 0;

  final List<Enemy?> _summoned = List.filled(b.bossSummonMaxAlive, null);

  double _targetX = b.bossHomeX, _targetY = b.bossHomeY, _wanderTimer = 0;

  /// The next share of hit points at which a battery cell is knocked out.
  double _nextCell = 1 - b.bossCellShare;

  /// Seconds since it landed.
  double fightTime = 0;

  /// How much extra every hit does because the fight has dragged: 1 is
  /// normal, and it climbs once the boss starts to overheat.
  double get damageScale => (1 + b.bossOverheatPerSecond * (fightTime - b.bossOverheatAfter))
      .clamp(1.0, b.bossOverheatMax);

  /// How hot it is running, from 0 (not at all) to 1 (as hot as it gets).
  double get overheat => boss == null ? 0 : (damageScale - 1) / (b.bossOverheatMax - 1);

  /// True from the boss's arrival until it dies. Ordinary spawning is
  /// thinned while this is true.
  bool get fightOn => boss != null;

  /// False while there is no boss, or it is still making its entrance.
  bool get canBeHurt {
    final e = boss;
    return e != null && e.active && e.state != entering;
  }

  /// Below half hit points: faster and meaner.
  bool get angry {
    final e = boss;
    return e != null && e.hp <= e.maxHp * b.bossAngryShare;
  }

  /// Hit points left, from 0 to 1.
  double get hpShare {
    final e = boss;
    return e == null || e.maxHp <= 0 ? 0 : (e.hp / e.maxHp).clamp(0.0, 1.0);
  }

  /// How far the current wind-up (or the entrance) has got, from 0 to 1.
  /// 0 while it is idle.
  double get windUp {
    final e = boss;
    if (e == null || e.state == idle) return 0;
    return (1 - e.timer / _stateTime).clamp(0.0, 1.0);
  }

  /// Summoned Shades still alive.
  int get summonedAlive {
    var n = 0;
    for (final e in _summoned) {
      if (e != null && e.active) n++;
    }
    return n;
  }

  bool isBossNight(int night) => night >= b.bossFirstNight && (night - b.bossFirstNight) % b.bossEvery == 0;

  double get _minX => b.wallMargin + b.bossRadius;
  double get _maxX => b.worldWidth - b.wallMargin - b.bossRadius;

  void _forget() {
    boss = null;
    fightTime = 0;
    _done = false;
    _nextAttack = 0;
    _slamCount = 0;
    _volleysLeft = 0;
    for (var i = 0; i < _summoned.length; i++) {
      _summoned[i] = null;
    }
  }

  @override
  void reset(GameSim s) {
    _forget();
    level = 1;
    lastX = b.bossHomeX;
    lastY = b.bossHomeY;
  }

  @override
  void nightStart(GameSim s) => _forget();

  @override
  bool holdUpNepa(GameSim s) {
    if (_done || !isBossNight(s.night)) return false;
    if (boss == null) _arrive(s);
    return boss != null;
  }

  void _arrive(GameSim s) {
    final startY = b.hudHeight - b.bossRadius;
    var e = s.spawn(EnemyKind.boss, b.bossHomeX, startY, ignoreCap: true);
    if (e == null) {
      // The pool is full. Quietly send one ordinary enemy home to make room.
      for (var i = s.enemies.length - 1; i >= 0; i--) {
        final o = s.enemies[i];
        if (o.active && o.kind != EnemyKind.boss) {
          o.active = false;
          break;
        }
      }
      e = s.spawn(EnemyKind.boss, b.bossHomeX, startY, ignoreCap: true);
    }
    if (e == null) {
      // Never hold the night without a boss to end it.
      _done = true;
      return;
    }
    level = 1 + (s.night - b.bossFirstNight) ~/ b.bossEvery;
    e
      ..radius = b.bossRadius
      ..hp = b.bossHp * (1 + b.bossHpPerReturn * (level - 1))
      ..speed = b.bossSpeed
      ..knockbackScale = 0
      ..unitDrop = 0
      ..score = b.bossScore * level
      ..touchHurts = false
      ..state = entering
      ..timer = b.bossEnterTime;
    e.maxHp = e.hp;
    _stateTime = b.bossEnterTime;
    _nextAttack = 0;
    _volleysLeft = 0;
    _slamCount = 0;
    _nextCell = 1 - b.bossCellShare;
    fightTime = 0;
    boss = e;
    // The fight is the boss's: far fewer ordinary enemies come while it lasts.
    s.enemyRules.spawnRate = b.bossFightSpawnRate;
    // Show where it will land, so nobody is standing there.
    s.warnCircle(b.bossHomeX, b.bossHomeY, b.bossRadius + b.bossLandMargin, b.bossEnterTime);
    s.events.add(SimEvent.bossArrives);
  }

  @override
  void update(GameSim s, double dt) {
    final e = boss;
    if (e == null) return;
    if (!e.active || e.kind != EnemyKind.boss) {
      // Removed by something other than a kill (a debug skip).
      boss = null;
      return;
    }
    if (e.wobble > 0) e.wobble -= dt;
    if (e.state != entering && _nextCell > 0 && e.hp <= e.maxHp * _nextCell) {
      // A cell is knocked loose and lands in front of it.
      _nextCell -= b.bossCellShare;
      s.itemRules.dropBattery(s, e.x, e.y + b.bossCellDrop);
    }
    if (_volleysLeft > 0) {
      _volleyTimer -= dt;
      if (_volleyTimer <= 0) _throwRing(s, e);
    }
    if (e.state != entering) fightTime += dt;
    e.damageScale = damageScale;
    e.timer -= dt;
    switch (e.state) {
      case entering:
        // Nothing can wear it down before the fight starts.
        e.hp = e.maxHp;
        final t = (1 - e.timer / b.bossEnterTime).clamp(0.0, 1.0);
        final ease = t * t * (3 - 2 * t);
        final startY = b.hudHeight - b.bossRadius;
        e.x = b.bossHomeX;
        e.y = startY + (b.bossHomeY - startY) * ease;
        if (e.timer <= 0) {
          e.touchHurts = true;
          _wanderTimer = 0;
          _rest(s, e);
          // It lands, and everything else in the compound runs for the fence.
          for (final o in s.enemies) {
            if (o.active && !identical(o, e)) s.scareOff(o, e.x, e.y);
          }
        }
        return;
      case idle:
        _wander(s, e, dt);
        if (e.timer <= 0) _startAttack(s, e);
      case slamWind:
        _keepSlamsOffGenerator(s);
        if (e.timer <= 0) {
          _slam(s, e);
          _rest(s, e);
        }
      case sparkWind:
        if (e.timer <= 0) {
          _volleysLeft = angry ? b.bossSparkVolleysAngry : b.bossSparkVolleys;
          _volleyAngle = s.rng.nextDouble() * 2 * math.pi;
          _throwRing(s, e);
          _rest(s, e);
        }
      case summonWind:
        if (e.timer <= 0) {
          _summon(s);
          _rest(s, e);
        }
    }
    e.x = e.x.clamp(_minX, _maxX);
    e.y = e.y.clamp(b.bossZoneTop, b.bossZoneBottom);
  }

  /// The boss is moved in [update]; the core must not walk it at the player.
  @override
  bool updateEnemy(GameSim s, Enemy e, double dt) => e.kind == EnemyKind.boss;

  void _setState(Enemy e, int state, double time) {
    e.state = state;
    e.timer = time;
    _stateTime = math.max(0.01, time);
  }

  /// The pause after an attack, when the player can shoot in peace.
  void _rest(GameSim s, Enemy e) {
    var pause = b.bossPause * math.pow(b.bossReturnPauseFactor, level - 1);
    if (angry) pause *= b.bossAngryPauseFactor;
    _setState(e, idle, math.max(b.bossPauseMin, pause));
  }

  void _wander(GameSim s, Enemy e, double dt) {
    _wanderTimer -= dt;
    final dx = _targetX - e.x, dy = _targetY - e.y;
    if (_wanderTimer <= 0 || dx * dx + dy * dy < b.bossWanderArrive * b.bossWanderArrive) {
      _wanderTimer = b.bossWanderTime;
      // Stay roughly above the player, but never come down after them.
      _targetX = (s.px + (s.rng.nextDouble() - 0.5) * b.bossWanderSpread).clamp(_minX, _maxX);
      _targetY = b.bossZoneTop + s.rng.nextDouble() * (b.bossZoneBottom - b.bossZoneTop);
    }
    s.walkToward(e, _targetX, _targetY, dt, angry ? b.bossAngrySpeedFactor : 1);
  }

  void _startAttack(GameSim s, Enemy e) {
    var attack = _nextAttack % 3;
    _nextAttack++;
    // No room for more Shades: slam instead.
    if (attack == 2 && summonedAlive >= b.bossSummonMaxAlive) attack = 0;
    switch (attack) {
      case 0:
        final warn = angry ? b.bossSlamWarnAngry : b.bossSlamWarn;
        final wanted = angry ? b.bossSlamCirclesAngry : b.bossSlamCircles;
        _slamCount = 0;
        for (var i = 0; i < wanted && i < b.bossSlamMaxCircles; i++) {
          var x = s.px, y = s.py;
          if (i > 0) {
            final a = s.rng.nextDouble() * 2 * math.pi;
            final d = b.bossSlamSpreadMin + s.rng.nextDouble() * (b.bossSlamSpreadMax - b.bossSlamSpreadMin);
            x = (x + math.cos(a) * d).clamp(b.wallMargin, b.worldWidth - b.wallMargin);
            y = (y + math.sin(a) * d).clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin);
          }
          // The generator's circle is safe: a slam lands beside it or not at
          // all.
          if (s.itemRules.generatorOn) {
            final reach = b.generatorRadius + b.bossSlamRadius;
            var gx = x - b.genX, gy = y - b.genY;
            var gd = math.sqrt(gx * gx + gy * gy);
            if (gd < reach) {
              if (gd < 0.001) {
                gx = 0.7071;
                gy = -0.7071;
                gd = 1;
              }
              x = (b.genX + gx / gd * reach).clamp(b.wallMargin, b.worldWidth - b.wallMargin);
              y = (b.genY + gy / gd * reach).clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin);
              if (_touchesGenerator(x, y)) continue;
            }
          }
          // A circle that could not be shown does not hurt.
          if (s.warnCircle(x, y, b.bossSlamRadius, warn) == null) continue;
          _slamX[_slamCount] = x;
          _slamY[_slamCount] = y;
          _slamCount++;
        }
        _setState(e, slamWind, warn);
      case 1:
        // The warning is the wind-up itself: it stands still, turns yellow
        // and gathers sparks. A circle here would hide that.
        s.events.add(SimEvent.warning);
        _setState(e, sparkWind, b.bossSparkWarn);
      default:
        _setState(e, summonWind, b.bossSummonWarn);
    }
  }

  bool _touchesGenerator(double x, double y) {
    final dx = x - b.genX, dy = y - b.genY;
    // A hair of slack, so a circle placed exactly beside it counts as clear.
    final reach = b.generatorRadius + b.bossSlamRadius - 0.01;
    return dx * dx + dy * dy < reach * reach;
  }

  /// A generator that starts during the wind-up takes any slam circle that
  /// overlaps it off the ground.
  void _keepSlamsOffGenerator(GameSim s) {
    if (!s.itemRules.generatorOn) return;
    for (var i = _slamCount - 1; i >= 0; i--) {
      final x = _slamX[i], y = _slamY[i];
      if (!_touchesGenerator(x, y)) continue;
      for (final t in s.telegraphs) {
        if (t.active && !t.line && t.x == x && t.y == y && t.size == b.bossSlamRadius) t.active = false;
      }
      _slamCount--;
      _slamX[i] = _slamX[_slamCount];
      _slamY[i] = _slamY[_slamCount];
    }
  }

  /// Debug: end the fight now, as if the last bolt had just landed.
  void defeatNow(GameSim s) {
    final e = boss;
    if (e == null || !e.active) return;
    if (e.state == entering) _rest(s, e);
    s.kill(e, byWave: false);
  }

  void _slam(GameSim s, Enemy e) {
    e.wobble = b.bossSlamSquashTime;
    s.events.add(SimEvent.bossSlam);
    for (var i = 0; i < _slamCount; i++) {
      final dx = s.px - _slamX[i], dy = s.py - _slamY[i];
      if (dx * dx + dy * dy <= b.bossSlamRadius * b.bossSlamRadius) {
        s.hurtPlayer();
        break;
      }
    }
    _slamCount = 0;
  }

  void _throwRing(GameSim s, Enemy e) {
    var n = b.bossSparkCount + b.bossSparkPerReturn * (level - 1);
    if (angry) n += b.bossSparkAngryExtra;
    n = math.min(n, b.bossSparkMax);
    for (var i = 0; i < n; i++) {
      final a = _volleyAngle + i * 2 * math.pi / n;
      final cx = math.cos(a), cy = math.sin(a);
      s.addSpark(
        e.x + cx * e.radius * b.bossSparkStartShare,
        e.y + cy * e.radius * b.bossSparkStartShare,
        cx * b.bossSparkSpeed,
        cy * b.bossSparkSpeed,
        life: b.bossSparkLife,
        radius: b.bossSparkRadius,
      );
    }
    s.events.add(SimEvent.bossSpark);
    _volleysLeft--;
    // The next ring goes through the gaps of this one.
    _volleyAngle += math.pi / n;
    _volleyTimer = b.bossSparkVolleyGap;
  }

  void _summon(GameSim s) {
    var n = b.bossSummonCount + (level - 1);
    if (angry) n += b.bossSummonAngryExtra;
    n = math.min(n, b.bossSummonMax);
    for (var i = 0; i < _summoned.length && n > 0; i++) {
      final old = _summoned[i];
      if (old != null && old.active) continue;
      final shade = s.enemyRules.spawnShade(s, ignoreCap: true);
      if (shade == null) break;
      _summoned[i] = shade;
      n--;
    }
    s.events.add(SimEvent.bossSummon);
  }

  @override
  void enemyLeft(GameSim s, Enemy e) {
    for (var i = 0; i < _summoned.length; i++) {
      if (identical(_summoned[i], e)) _summoned[i] = null;
    }
  }

  @override
  void enemyKilled(GameSim s, Enemy e, {required bool byWave}) {
    if (!identical(e, boss)) {
      enemyLeft(s, e);
      return;
    }
    if (e.state == entering && !byWave) {
      // Something very strong hit it on the way in. The fight is not skipped.
      e.active = true;
      e.hp = e.maxHp;
      s.score -= e.score;
      return;
    }
    boss = null;
    _done = true;
    lastX = e.x;
    lastY = e.y;
    _volleysLeft = 0;
    _slamCount = 0;
    for (var i = 0; i < _summoned.length; i++) {
      _summoned[i] = null;
    }
    if (byWave) return;
    // The blast takes its own attacks with it.
    for (final p in s.sparks) {
      p.active = false;
    }
    for (final t in s.telegraphs) {
      t.active = false;
    }
    s.events.add(SimEvent.bossDefeated);
    s.triggerUpNepa(huge: true);
  }
}
