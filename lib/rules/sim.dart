/// The rules of UP NEPA! in plain Dart. Nothing here draws or touches
/// Flutter, so the whole game can be run and tested without a screen.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;

enum Phase {
  /// Waiting for the first tap.
  ready,

  /// The night: enemies come, the meter fills.
  dark,

  /// The hush after the meter fills.
  silence,

  /// The wave of light is crossing the compound.
  wave,

  /// Bright and safe.
  bright,

  /// The bulbs are dying.
  fading,
  gameOver,
}

enum SimEvent { shoot, enemyHit, enemyKilled, unitPickup, playerHit, meterFull, upNepa, nightStart, gameOver }

class Enemy {
  bool active = false;
  double x = 0, y = 0;
  double hp = 0, radius = 0, speed = 0;

  /// Knockback velocity, which decays quickly.
  double kx = 0, ky = 0;

  /// Counts down after a hit, for the white flash.
  double flash = 0;
}

class Bolt {
  bool active = false;
  double x = 0, y = 0, vx = 0, vy = 0, life = 0;
}

class Unit {
  bool active = false;
  double x = 0, y = 0, age = 0;
}

/// What the player (or the test bot) wants to do this step.
class SimInput {
  /// Movement, each from -1 to 1. Longer than 1 is clamped.
  double moveX = 0, moveY = 0;

  /// Where to point the torch. Null lets the torch aim by itself.
  double? aimAngle;

  /// Start, or play again.
  bool start = false;
}

double angleDiff(double a, double c) {
  var d = (a - c) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  return d;
}

class GameSim {
  GameSim({int? seed}) : _rng = math.Random(seed) {
    _reset();
  }

  final math.Random _rng;

  final List<Enemy> enemies = List.generate(b.maxEnemies, (_) => Enemy());
  final List<Bolt> bolts = List.generate(b.maxBolts, (_) => Bolt());
  final List<Unit> units = List.generate(b.maxUnits, (_) => Unit());

  /// What happened during the last [step], for sound and effects.
  final List<SimEvent> events = [];

  Phase phase = Phase.ready;

  /// Seconds spent in the current phase.
  double phaseTime = 0;

  int night = 1;
  int score = 0;
  int hearts = b.playerHearts;
  int meter = 0;

  /// Nights that ended with UP NEPA!.
  int nightsSurvived = 0;

  double px = 0, py = 0;
  double aim = -math.pi / 2;

  /// Safe time left after a hit.
  double safety = 0;
  double waveRadius = 0;

  /// For tests and the debug display.
  bool invincible = false;

  double _fireCooldown = 0;
  double _spawnTimer = 0;

  int get meterTarget => b.meterBase + b.meterPerNight * (night - 1);
  int get enemyCap => math.min(b.maxEnemies, b.enemyCapBase + b.enemyCapPerNight * (night - 1));
  int get activeEnemies => enemies.where((e) => e.active).length;
  double get waveMaxRadius =>
      math.sqrt(b.worldWidth * b.worldWidth + b.worldHeight * b.worldHeight) / 2 + 40;

  void _reset() {
    for (final e in enemies) {
      e.active = false;
    }
    for (final s in bolts) {
      s.active = false;
    }
    for (final u in units) {
      u.active = false;
    }
    night = 1;
    score = 0;
    hearts = b.playerHearts;
    meter = 0;
    nightsSurvived = 0;
    px = b.worldWidth / 2;
    py = b.worldHeight * 0.6;
    aim = -math.pi / 2;
    safety = 0;
    waveRadius = 0;
    _fireCooldown = 0;
    _spawnTimer = 1.0;
  }

  void _setPhase(Phase p) {
    phase = p;
    phaseTime = 0;
  }

  /// Start a new run from any state.
  void startRun() {
    _reset();
    _setPhase(Phase.dark);
    events.add(SimEvent.nightStart);
  }

  /// Advance the game by [dt] seconds.
  void step(double dt, SimInput input) {
    events.clear();
    phaseTime += dt;

    switch (phase) {
      case Phase.ready:
        if (input.start) startRun();
      case Phase.gameOver:
        // A short lock so a thumb still on the screen does not restart at once.
        if (input.start && phaseTime > 0.7) startRun();
      case Phase.dark:
        _movePlayer(dt, input);
        _aim(dt, input);
        _spawn(dt);
        _moveEnemies(dt);
        _fire(dt);
        _moveBolts(dt);
        _moveUnits(dt);
        _touchEnemies();
        if (safety > 0) safety -= dt;
        if (phase == Phase.dark && meter >= meterTarget) {
          _setPhase(Phase.silence);
          events.add(SimEvent.meterFull);
        }
      case Phase.silence:
        // Everything holds its breath.
        if (phaseTime >= b.silenceTime) {
          _setPhase(Phase.wave);
          waveRadius = 0;
          events.add(SimEvent.upNepa);
        }
      case Phase.wave:
        _movePlayer(dt, input);
        _aim(dt, input);
        _moveUnits(dt);
        waveRadius = waveMaxRadius * (phaseTime / b.waveTime);
        final cx = b.worldWidth / 2, cy = b.worldHeight / 2;
        final done = phaseTime >= b.waveTime;
        for (final e in enemies) {
          if (!e.active) continue;
          final dx = e.x - cx, dy = e.y - cy;
          if (done || dx * dx + dy * dy <= waveRadius * waveRadius) {
            _kill(e, dropUnit: false);
          }
        }
        if (done) {
          for (final s in bolts) {
            s.active = false;
          }
          score += b.scoreNight * night;
          nightsSurvived = night;
          _setPhase(Phase.bright);
        }
      case Phase.bright:
        _movePlayer(dt, input);
        _aim(dt, input);
        _moveUnits(dt);
        if (phaseTime >= b.brightTime) _setPhase(Phase.fading);
      case Phase.fading:
        _movePlayer(dt, input);
        _aim(dt, input);
        _moveUnits(dt);
        if (phaseTime >= b.fadeTime) {
          night += 1;
          meter = 0;
          safety = 0;
          _spawnTimer = 0.6;
          _setPhase(Phase.dark);
          events.add(SimEvent.nightStart);
        }
    }
  }

  void _movePlayer(double dt, SimInput input) {
    var mx = input.moveX, my = input.moveY;
    final len = math.sqrt(mx * mx + my * my);
    if (len > 1) {
      mx /= len;
      my /= len;
    }
    px = (px + mx * b.playerSpeed * dt).clamp(b.wallMargin, b.worldWidth - b.wallMargin);
    py = (py + my * b.playerSpeed * dt).clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin);
  }

  Enemy? _nearestEnemy({bool inBeamOnly = false}) {
    Enemy? best;
    var bestD = double.infinity;
    for (final e in enemies) {
      if (!e.active) continue;
      final dx = e.x - px, dy = e.y - py;
      final d = math.sqrt(dx * dx + dy * dy);
      if (inBeamOnly) {
        if (d > b.beamLength + e.radius) continue;
        if (angleDiff(math.atan2(dy, dx), aim).abs() > b.beamHalfAngle) continue;
      }
      if (d < bestD) {
        bestD = d;
        best = e;
      }
    }
    return best;
  }

  void _aim(double dt, SimInput input) {
    final wanted = input.aimAngle;
    if (wanted != null) {
      aim = wanted;
      return;
    }
    final target = _nearestEnemy();
    if (target == null) return;
    final d = angleDiff(math.atan2(target.y - py, target.x - px), aim);
    final maxTurn = b.autoAimTurnRate * dt;
    aim += d.clamp(-maxTurn, maxTurn);
  }

  double get _currentSpawnInterval {
    final perNight = b.spawnInterval * math.pow(b.spawnIntervalNightFactor, night - 1);
    final ramp = 1 - (1 - b.spawnRampTo) * math.min(1.0, phaseTime / b.spawnRampTime);
    return math.max(b.spawnIntervalMin, perNight * ramp);
  }

  void _spawn(double dt) {
    _spawnTimer -= dt;
    if (_spawnTimer > 0) return;
    _spawnTimer = _currentSpawnInterval;
    spawnShade();
  }

  /// Bring one Shade over the fence. Returns null when the cap is reached.
  Enemy? spawnShade() {
    if (activeEnemies >= enemyCap) return null;
    final e = enemies.firstWhere((e) => !e.active);
    // A point just outside the wall, not too close to the player.
    var x = 0.0, y = 0.0;
    for (var tries = 0; tries < 8; tries++) {
      final side = _rng.nextInt(4);
      final t = _rng.nextDouble();
      const out = 24.0;
      switch (side) {
        case 0:
          x = t * b.worldWidth;
          y = b.hudHeight - out;
        case 1:
          x = t * b.worldWidth;
          y = b.worldHeight + out;
        case 2:
          x = -out;
          y = b.hudHeight + t * (b.worldHeight - b.hudHeight);
        default:
          x = b.worldWidth + out;
          y = b.hudHeight + t * (b.worldHeight - b.hudHeight);
      }
      final dx = x - px, dy = y - py;
      if (dx * dx + dy * dy >= b.spawnMinDistance * b.spawnMinDistance) break;
    }
    e
      ..active = true
      ..x = x
      ..y = y
      ..radius = b.shadeRadius
      ..hp = b.shadeHp + b.shadeHpPerNight * (night - 1)
      ..speed = math.min(b.shadeSpeedMax, b.shadeSpeed + b.shadeSpeedPerNight * (night - 1))
      ..kx = 0
      ..ky = 0
      ..flash = 0;
    return e;
  }

  void _moveEnemies(double dt) {
    final decay = math.exp(-6 * dt);
    for (final e in enemies) {
      if (!e.active) continue;
      final dx = px - e.x, dy = py - e.y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > 0.001) {
        e.x += dx / d * e.speed * dt;
        e.y += dy / d * e.speed * dt;
      }
      e.x += e.kx * dt;
      e.y += e.ky * dt;
      e.kx *= decay;
      e.ky *= decay;
      if (e.flash > 0) e.flash -= dt;
    }
  }

  void _fire(double dt) {
    _fireCooldown -= dt;
    if (_fireCooldown > 0) return;
    final target = _nearestEnemy(inBeamOnly: true);
    if (target == null) return;
    Bolt? s;
    for (final c in bolts) {
      if (!c.active) {
        s = c;
        break;
      }
    }
    if (s == null) return;
    _fireCooldown = b.fireInterval;
    final a = math.atan2(target.y - py, target.x - px);
    s
      ..active = true
      ..x = px + math.cos(a) * b.playerRadius
      ..y = py + math.sin(a) * b.playerRadius
      ..vx = math.cos(a) * b.boltSpeed
      ..vy = math.sin(a) * b.boltSpeed
      ..life = (b.beamLength + 40) / b.boltSpeed;
    events.add(SimEvent.shoot);
  }

  void _moveBolts(double dt) {
    for (final s in bolts) {
      if (!s.active) continue;
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.life -= dt;
      if (s.life <= 0) {
        s.active = false;
        continue;
      }
      for (final e in enemies) {
        if (!e.active) continue;
        final dx = e.x - s.x, dy = e.y - s.y;
        final r = e.radius + b.boltRadius;
        if (dx * dx + dy * dy > r * r) continue;
        s.active = false;
        damage(e, b.boltDamage, fromX: s.x - s.vx, fromY: s.y - s.vy);
        break;
      }
    }
  }

  /// Hurt an enemy. It is pushed away from ([fromX], [fromY]).
  void damage(Enemy e, double amount, {double? fromX, double? fromY}) {
    e.hp -= amount;
    e.flash = 0.1;
    if (fromX != null && fromY != null) {
      final dx = e.x - fromX, dy = e.y - fromY;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > 0.001) {
        e.kx += dx / d * b.boltKnockback;
        e.ky += dy / d * b.boltKnockback;
      }
    }
    if (e.hp <= 0) {
      _kill(e, dropUnit: true);
    } else {
      events.add(SimEvent.enemyHit);
    }
  }

  void _kill(Enemy e, {required bool dropUnit}) {
    e.active = false;
    score += b.scoreShade;
    events.add(SimEvent.enemyKilled);
    if (!dropUnit) return;
    for (final u in units) {
      if (u.active) continue;
      u
        ..active = true
        ..x = e.x.clamp(b.wallMargin, b.worldWidth - b.wallMargin)
        ..y = e.y.clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin)
        ..age = 0;
      break;
    }
  }

  void _moveUnits(double dt) {
    for (final u in units) {
      if (!u.active) continue;
      u.age += dt;
      if (u.age > b.unitLifetime) {
        u.active = false;
        continue;
      }
      final dx = px - u.x, dy = py - u.y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d <= b.unitPickupRadius) {
        u.active = false;
        score += b.scoreUnit;
        // After UP NEPA! leftover units are worth score only.
        if (phase == Phase.dark) meter = math.min(meterTarget, meter + 1);
        events.add(SimEvent.unitPickup);
      } else if (d <= b.unitMagnetRadius) {
        final stepLen = math.min(d, b.unitFlySpeed * dt);
        u.x += dx / d * stepLen;
        u.y += dy / d * stepLen;
      }
    }
  }

  void _touchEnemies() {
    if (safety > 0 || invincible) return;
    for (final e in enemies) {
      if (!e.active) continue;
      final dx = e.x - px, dy = e.y - py;
      final r = e.radius + b.playerRadius;
      final d2 = dx * dx + dy * dy;
      if (d2 > r * r) continue;
      hearts -= 1;
      safety = b.hitSafetyTime;
      events.add(SimEvent.playerHit);
      // Throw everything nearby back, so the safe time is a real escape.
      for (final o in enemies) {
        if (!o.active) continue;
        final ox = o.x - px, oy = o.y - py;
        final od = math.sqrt(ox * ox + oy * oy);
        if (od > 90) continue;
        final nx = od > 0.001 ? ox / od : 1.0, ny = od > 0.001 ? oy / od : 0.0;
        o.kx = nx * b.hitKnockback;
        o.ky = ny * b.hitKnockback;
      }
      if (hearts <= 0) {
        hearts = 0;
        _setPhase(Phase.gameOver);
        events.add(SimEvent.gameOver);
      }
      return;
    }
  }

  /// Debug: fill the meter now.
  void fillMeter() {
    if (phase == Phase.dark) meter = meterTarget;
  }
}
