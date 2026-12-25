/// Enemies other than the boss: how each kind moves and attacks, and which
/// ones come over the fence on which night.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;
import 'sim.dart';

class EnemyRules extends RulesModule {
  // Values of [Enemy.state] for a Creeper.
  static const int creeperFrozen = 0;
  static const int creeperTell = 1;
  static const int creeperRush = 2;

  // Values of [Enemy.state] for a Wire Snake.
  static const int snakeApproach = 0;
  static const int snakeWarn = 1;
  static const int snakeDash = 2;
  static const int snakeRest = 3;

  /// The columns of [b.spawnMix], in order.
  static const List<EnemyKind> mixKinds = [
    EnemyKind.shade,
    EnemyKind.mosquito,
    EnemyKind.creeper,
    EnemyKind.bigShade,
    EnemyKind.wireSnake,
  ];

  /// Multiplies how fast enemies come over the fence. 1 is normal, 0 stops
  /// them. Set back to 1 at the start of every night.
  double spawnRate = 1;

  double _spawnTimer = 0;

  // Big Shades that died and have not split yet. They split at the start of
  // the next step, so nothing takes a place in the pool while the core is
  // still telling the other modules about the death.
  static const int _maxSplits = b.maxSplits;
  final List<double> _splitX = List.filled(_maxSplits, 0);
  final List<double> _splitY = List.filled(_maxSplits, 0);
  int _splits = 0;

  final List<int> _alive = List.filled(mixKinds.length, 0);
  final List<double> _weights = List.filled(mixKinds.length, 0);

  /// The first night each kind may appear on, read from [b.spawnMix].
  int firstNight(EnemyKind kind) {
    final k = mixKinds.indexOf(kind == EnemyKind.smallShade ? EnemyKind.bigShade : kind);
    if (k < 0) return 1;
    for (var n = 0; n < b.spawnMix.length; n++) {
      if (b.spawnMix[n][k] > 0) return n + 1;
    }
    return b.spawnMix.length + 1;
  }

  @override
  void reset(GameSim s) {
    _spawnTimer = b.firstSpawnDelay;
    _splits = 0;
    spawnRate = 1;
  }

  @override
  void nightStart(GameSim s) {
    _spawnTimer = s.night == 1 ? b.firstSpawnDelay : b.firstSpawnDelayLater;
    _splits = 0;
    spawnRate = 1;
  }

  double _spawnInterval(GameSim s) {
    final early = math.min(s.night, b.bossFirstNight);
    final perNight = b.spawnInterval *
        math.pow(b.spawnIntervalNightFactor, early - 1) *
        math.pow(b.spawnIntervalOvertimeFactor, s.night - early);
    final ramp = 1 - (1 - b.spawnRampTo) * math.min(1.0, s.phaseTime / b.spawnRampTime);
    return math.max(b.spawnIntervalMin, perNight * ramp);
  }

  @override
  void update(GameSim s, double dt) {
    _doSplits(s);
    _spawnTimer -= dt * spawnRate;
    if (_spawnTimer > 0) return;
    _spawnTimer = _spawnInterval(s);
    _spawnFromMix(s);
  }

  // ── Spawn director ────────────────────────────────────────────────────────

  double _mixWeight(GameSim s, int k) {
    final rows = b.spawnMix;
    if (s.night <= rows.length) return rows[s.night - 1][k];
    final extra = math.min(s.night - rows.length, b.spawnMixOvertimeNights);
    return rows.last[k] + b.spawnMixOvertime[k] * extra;
  }

  /// How many Mosquitoes arrive together tonight.
  int swarmSizeFor(GameSim s) =>
      math.min(b.swarmSizeMax, b.swarmSize + math.max(0, s.night - b.spawnMix.length));

  void _spawnFromMix(GameSim s) {
    for (var k = 0; k < _alive.length; k++) {
      _alive[k] = 0;
    }
    var total = 0;
    for (final e in s.enemies) {
      if (!e.active) continue;
      total++;
      final k = mixKinds.indexOf(e.kind);
      if (k >= 0) _alive[k]++;
    }
    final room = s.enemyCap - total;
    if (room <= 0) return;
    final swarm = swarmSizeFor(s);

    var sum = 0.0;
    for (var k = 0; k < _weights.length; k++) {
      final kind = mixKinds[k];
      var w = _mixWeight(s, k);
      if (k > 0 && w > 0) {
        final first = firstNight(kind);
        final limit = math.min(b.aliveMax[k], b.aliveFirstNight[k] + b.alivePerNight[k] * (s.night - first));
        if (s.night == first && s.phaseTime < b.newKindDelay) {
          w = 0;
        } else if (kind == EnemyKind.mosquito) {
          if (_alive[k] > (limit - 1) * swarm || room < b.swarmMinRoom) w = 0;
        } else if (_alive[k] >= limit) {
          w = 0;
        }
      }
      _weights[k] = w;
      sum += w;
    }

    var roll = s.rng.nextDouble() * sum;
    var pick = 0;
    for (var k = 0; k < _weights.length; k++) {
      roll -= _weights[k];
      if (roll < 0) {
        pick = k;
        break;
      }
    }
    if (mixKinds[pick] == EnemyKind.mosquito) {
      spawnSwarm(s);
    } else {
      spawnKind(s, mixKinds[pick]);
    }
  }

  // ── Making enemies ────────────────────────────────────────────────────────

  double _hpScale(GameSim s, EnemyKind kind) =>
      1 + b.enemyHpGrowth * math.max(0, s.night - firstNight(kind));

  /// Bring one Shade over the fence, or put it at ([x], [y]). [small] makes
  /// the little kind a Big Shade splits into. Returns null when the cap is
  /// reached, unless [ignoreCap]. The boss uses this to summon.
  Enemy? spawnShade(GameSim s, {double? x, double? y, bool small = false, bool ignoreCap = false}) {
    if (x == null || y == null) {
      s.pickEdgePoint();
      x = s.edgeX;
      y = s.edgeY;
    }
    final e = s.spawn(small ? EnemyKind.smallShade : EnemyKind.shade, x, y, ignoreCap: ignoreCap);
    if (e == null) return null;
    final speed = math.min(b.shadeSpeedMax, b.shadeSpeed + b.shadeSpeedPerNight * (s.night - 1));
    if (small) {
      e
        ..radius = b.smallShadeRadius
        ..hp = b.smallShadeHp * _hpScale(s, EnemyKind.smallShade)
        ..speed = speed * b.smallShadeSpeedScale
        ..score = b.scoreSmallShade;
    } else {
      e
        ..radius = b.shadeRadius
        ..hp = b.shadeHp + b.shadeHpPerNight * (s.night - 1)
        ..speed = speed;
    }
    e.maxHp = e.hp;
    return e;
  }

  /// Bring one enemy of any kind (not the boss) over the fence, or put it at
  /// ([x], [y]). For Mosquitoes this is a single one; see [spawnSwarm].
  Enemy? spawnKind(GameSim s, EnemyKind kind, {double? x, double? y, bool ignoreCap = false}) {
    switch (kind) {
      case EnemyKind.boss:
        return null;
      case EnemyKind.shade:
        return spawnShade(s, x: x, y: y, ignoreCap: ignoreCap);
      case EnemyKind.smallShade:
        return spawnShade(s, x: x, y: y, small: true, ignoreCap: ignoreCap);
      default:
    }
    if (x == null || y == null) {
      s.pickEdgePoint();
      x = s.edgeX;
      y = s.edgeY;
    }
    final e = s.spawn(kind, x, y, ignoreCap: ignoreCap);
    if (e == null) return null;
    final grow = _hpScale(s, kind);
    switch (kind) {
      case EnemyKind.mosquito:
        e
          ..radius = b.mosquitoRadius
          ..hp = b.mosquitoHp
          ..speed = b.mosquitoSpeed
          ..unitDrop = 0
          ..score = b.scoreMosquito
          ..wobble = s.rng.nextDouble() * 2 * math.pi;
      case EnemyKind.creeper:
        e
          ..radius = b.creeperRadius
          ..hp = b.creeperHp * grow
          ..speed = b.creeperSpeed
          ..knockbackScale = b.creeperKnockback
          ..unitDrop = b.creeperUnits
          ..score = b.scoreCreeper
          // It comes over the fence already running.
          ..state = creeperRush;
      case EnemyKind.bigShade:
        e
          ..radius = b.bigShadeRadius
          ..hp = b.bigShadeHp * grow
          ..speed = b.bigShadeSpeed
          ..knockbackScale = b.bigShadeKnockback
          ..unitDrop = b.bigShadeUnits
          ..score = b.scoreBigShade;
      case EnemyKind.wireSnake:
        e
          ..radius = b.snakeRadius
          ..hp = b.snakeHp * grow
          ..speed = b.snakeSpeed
          ..knockbackScale = b.snakeKnockback
          ..unitDrop = b.snakeUnits
          ..score = b.scoreSnake
          ..angle = math.atan2(s.py - y, s.px - x);
      default:
    }
    e.maxHp = e.hp;
    return e;
  }

  /// Bring a swarm of Mosquitoes over the fence together, or put it round
  /// ([x], [y]). Returns how many came (fewer than asked when the cap is near).
  int spawnSwarm(GameSim s, {double? x, double? y, int? count, bool ignoreCap = false}) {
    if (x == null || y == null) {
      s.pickEdgePoint();
      x = s.edgeX;
      y = s.edgeY;
    }
    final n = count ?? swarmSizeFor(s);
    var made = 0;
    for (var i = 0; i < n; i++) {
      final e = spawnKind(
        s,
        EnemyKind.mosquito,
        x: x + (s.rng.nextDouble() - 0.5) * b.swarmSpread,
        y: y + (s.rng.nextDouble() - 0.5) * b.swarmSpread,
        ignoreCap: ignoreCap,
      );
      if (e == null) break;
      // Only some carry a unit, so a whole swarm is worth one or two.
      if (i % b.mosquitoesPerUnit == 0) e.unitDrop = 1;
      made++;
    }
    return made;
  }

  // ── Behaviour ─────────────────────────────────────────────────────────────

  @override
  bool updateEnemy(GameSim s, Enemy e, double dt) {
    switch (e.kind) {
      case EnemyKind.mosquito:
        _mosquito(s, e, dt);
        return true;
      case EnemyKind.creeper:
        _creeper(s, e, dt);
        return true;
      case EnemyKind.wireSnake:
        _snake(s, e, dt);
        return true;
      default:
        // Shades of every size walk straight at the player: the core does it.
        return false;
    }
  }

  void _mosquito(GameSim s, Enemy e, double dt) {
    final dx = s.px - e.x, dy = s.py - e.y;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < 0.001) return;
    e.wobble += b.mosquitoWeaveRate * dt;
    final side = math.cos(e.wobble) * b.mosquitoWeaveSpeed;
    final nx = dx / d, ny = dy / d;
    e.x += (nx * e.speed - ny * side) * dt;
    e.y += (ny * e.speed + nx * side) * dt;
  }

  /// Is this Creeper in light that holds it for as long as it shines: the
  /// torch beam, a lamp or the generator?
  bool creeperInStrongLight(GameSim s, Enemy e) {
    if (!e.lit) return false;
    if (s.inBeam(e.x, e.y, e.radius)) return true;
    for (final m in s.modules) {
      if (m.isLit(s, e.x, e.y)) return true;
    }
    if (!b.creeperGlowFreezes) return false;
    final dx = e.x - s.px, dy = e.y - s.py;
    return dx * dx + dy * dy <= b.playerGlowRadius * b.playerGlowRadius;
  }

  /// Is this Creeper in light that freezes it right now? The small lights
  /// that are always on only hold it for a few seconds.
  bool creeperInLight(GameSim s, Enemy e) =>
      creeperInStrongLight(s, e) || (s.inSmallLight(e.x, e.y) && e.wobble < b.creeperSmallLightPatience);

  void _creeper(GameSim s, Enemy e, double dt) {
    // [Enemy.wobble] counts how long a small light alone has held it. Once
    // its patience is gone it stays gone until it is out of that light.
    if (!s.inSmallLight(e.x, e.y)) {
      e.wobble = 0;
    } else if (!creeperInStrongLight(s, e)) {
      e.wobble += dt;
    }
    if (creeperInLight(s, e)) {
      e.state = creeperFrozen;
      return;
    }
    if (e.state == creeperFrozen) {
      e.state = creeperTell;
      e.timer = b.creeperTellTime;
    }
    if (e.state == creeperTell) {
      e.timer -= dt;
      if (e.timer > 0) return;
      e.state = creeperRush;
    }
    e.angle = math.atan2(s.py - e.y, s.px - e.x);
    s.walkToward(e, s.px, s.py, dt);
  }

  /// How far along its line a Wire Snake at ([x], [y]) heading ([vx], [vy])
  /// can go before it would touch the running generator's circle. Infinity
  /// when the generator is off or the line misses the circle.
  double _reachToGenerator(GameSim s, double x, double y, double vx, double vy) {
    if (!s.itemRules.generatorOn) return double.infinity;
    final ox = x - b.genX, oy = y - b.genY;
    // The same distance the generator holds a snake at.
    final r = b.generatorRadius + b.snakeRadius + b.playerRadius + b.generatorHoldMargin;
    final along = ox * vx + oy * vy;
    final c = ox * ox + oy * oy - r * r;
    // Already touching it: no dash at all.
    if (c <= 0) return 0;
    final disc = along * along - c;
    if (along >= 0 || disc <= 0) return double.infinity;
    return math.max(0, -along - math.sqrt(disc));
  }

  /// The warning line that belongs to this sparking snake, or null.
  Telegraph? _snakeLine(GameSim s, Enemy e) {
    for (final t in s.telegraphs) {
      if (t.active && t.line && t.x == e.x && t.y == e.y) return t;
    }
    return null;
  }

  void _snakeRest(Enemy e) {
    e
      ..state = snakeRest
      ..timer = b.snakeRestTime
      ..knockbackScale = b.snakeKnockback;
  }

  void _snake(GameSim s, Enemy e, double dt) {
    const minX = b.wallMargin, maxX = b.worldWidth - b.wallMargin;
    const minY = b.hudHeight + b.wallMargin, maxY = b.worldHeight - b.wallMargin;
    switch (e.state) {
      case snakeApproach:
        final dx = s.px - e.x, dy = s.py - e.y;
        e.angle = math.atan2(dy, dx);
        final inside = e.x >= minX && e.x <= maxX && e.y >= minY && e.y <= maxY;
        if (!inside || dx * dx + dy * dy > b.snakeStopRange * b.snakeStopRange) {
          s.walkToward(e, s.px, s.py, dt);
          return;
        }
        // Plant, fix the line, and start sparking. From here the path never
        // changes, whatever the player does.
        e.vx = math.cos(e.angle);
        e.vy = math.sin(e.angle);
        var len = b.snakeDashLength;
        if (e.vx > 0.001) len = math.min(len, (maxX - e.x) / e.vx);
        if (e.vx < -0.001) len = math.min(len, (minX - e.x) / e.vx);
        if (e.vy > 0.001) len = math.min(len, (maxY - e.y) / e.vy);
        if (e.vy < -0.001) len = math.min(len, (minY - e.y) / e.vy);
        // The generator's circle is safe: the dash stops at its edge.
        len = math.min(len, _reachToGenerator(s, e.x, e.y, e.vx, e.vy));
        if (len < b.snakeRadius) {
          // No room for a dash from here (it is up against the safe circle).
          s.walkToward(e, s.px, s.py, dt);
          return;
        }
        e
          ..wobble = len
          ..state = snakeWarn
          ..timer = b.snakeWarnTime
          ..knockbackScale = 0
          ..kx = 0
          ..ky = 0;
        s.warnLine(e.x, e.y, e.x + e.vx * len, e.y + e.vy * len, b.snakeWarnWidth, b.snakeWarnTime);
      case snakeWarn:
        // The generator may have started since the line was drawn: shorten
        // the line so it still tells the truth.
        final reach = _reachToGenerator(s, e.x, e.y, e.vx, e.vy);
        if (reach < e.wobble) {
          e.wobble = reach;
          final line = _snakeLine(s, e);
          if (line != null) {
            if (reach <= 0) {
              line.active = false;
            } else {
              line
                ..x2 = e.x + e.vx * reach
                ..y2 = e.y + e.vy * reach;
            }
          }
          if (reach <= 0) {
            // It is inside the circle itself. Call the dash off.
            _snakeRest(e);
            return;
          }
        }
        e.timer -= dt;
        if (e.timer > 0) return;
        e
          ..state = snakeDash
          ..timer = e.wobble / b.snakeDashSpeed;
        s.events.add(SimEvent.snakeDash);
      case snakeDash:
        var t = math.min(dt, e.timer);
        // A generator that starts in the middle of a dash still stops it.
        final reach = _reachToGenerator(s, e.x, e.y, e.vx, e.vy);
        var stopped = false;
        if (reach < b.snakeDashSpeed * t) {
          t = reach / b.snakeDashSpeed;
          stopped = true;
        }
        e.x += e.vx * b.snakeDashSpeed * t;
        e.y += e.vy * b.snakeDashSpeed * t;
        e.timer -= dt;
        if (e.timer > 0 && !stopped) return;
        _snakeRest(e);
      default:
        e.timer -= dt;
        if (e.timer <= 0) e.state = snakeApproach;
    }
  }

  /// A Wire Snake that is moved while it sparks or dashes gives the dash up:
  /// its line on the ground would no longer be true.
  @override
  void enemyShoved(GameSim s, Enemy e) {
    if (e.kind != EnemyKind.wireSnake || (e.state != snakeWarn && e.state != snakeDash)) return;
    if (e.state == snakeWarn) _snakeLine(s, e)?.active = false;
    _snakeRest(e);
  }

  // ── Deaths ────────────────────────────────────────────────────────────────

  @override
  void enemyLeft(GameSim s, Enemy e) {
    if (e.kind == EnemyKind.wireSnake && e.state == snakeWarn) {
      // The dash will never come, so take its line off the ground.
      _snakeLine(s, e)?.active = false;
    }
  }

  @override
  void enemyKilled(GameSim s, Enemy e, {required bool byWave}) {
    enemyLeft(s, e);
    if (e.kind == EnemyKind.bigShade && !byWave && _splits < _maxSplits) {
      _splitX[_splits] = e.x;
      _splitY[_splits] = e.y;
      _splits++;
    }
  }

  void _doSplits(GameSim s) {
    for (var i = 0; i < _splits; i++) {
      final n = b.bigShadeSplitMin + s.rng.nextInt(b.bigShadeSplitMax - b.bigShadeSplitMin + 1);
      final turn = s.rng.nextDouble() * 2 * math.pi;
      for (var j = 0; j < n; j++) {
        final a = turn + j * 2 * math.pi / n;
        final e = spawnShade(
          s,
          x: _splitX[i] + math.cos(a) * b.smallShadeRadius,
          y: _splitY[i] + math.sin(a) * b.smallShadeRadius,
          small: true,
          ignoreCap: true,
        );
        if (e == null) break;
        e
          ..kx = math.cos(a) * b.bigShadeSplitPush
          ..ky = math.sin(a) * b.bigShadeSplitPush;
      }
      s.events.add(SimEvent.split);
    }
    _splits = 0;
  }
}
