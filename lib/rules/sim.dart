/// The rules of UP NEPA! in plain Dart. Nothing here draws or touches
/// Flutter, so the whole game can be run and tested without a screen.
///
/// This file is the core: the player, the torch, bolts, units, the meter and
/// the night cycle. Enemies, the boss, upgrades and items plug in as
/// [RulesModule]s, each in its own file.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;
import 'boss_rules.dart';
import 'enemy_rules.dart';
import 'item_rules.dart';
import 'upgrade_rules.dart';

enum Phase {
  /// Waiting for the first tap.
  ready,

  /// The night: enemies come, the meter fills.
  dark,

  /// The hush after the meter fills.
  silence,

  /// The wave of light is crossing the compound.
  wave,

  /// Bright and safe. The player picks an upgrade.
  bright,

  /// The bulbs are dying.
  fading,
  gameOver,
}

enum SimEvent {
  shoot,
  enemyHit,
  enemyKilled,
  unitPickup,
  playerHit,
  hitBlocked,
  heal,
  meterFull,
  upNepa,
  upgradePicked,
  nightStart,
  gameOver,
  // Raised by modules.
  batteryPickup,
  fuelPickup,
  generatorOn,
  generatorOff,
  warning,
  snakeDash,
  split,
  bossArrives,
  bossSlam,
  bossSpark,
  bossSummon,
  bossDefeated,
}

enum EnemyKind { shade, smallShade, mosquito, creeper, bigShade, wireSnake, boss }

class Enemy {
  bool active = false;
  EnemyKind kind = EnemyKind.shade;
  double x = 0, y = 0;
  double hp = 0, maxHp = 0, radius = 0, speed = 0;

  /// Knockback velocity, which decays quickly. The core applies it.
  double kx = 0, ky = 0;

  /// 1 is normal knockback, 0 cannot be pushed.
  double knockbackScale = 1;

  /// Counts down after a hit, for the white flash.
  double flash = 0;

  /// Multiplies every bit of damage it takes. 1 is normal.
  double damageScale = 1;

  /// False while the enemy cannot hurt by touch.
  bool touchHurts = true;

  /// Units dropped and score given when killed (not by the wave).
  int unitDrop = 1;
  int score = b.scoreShade;

  /// True when the enemy stood in light during this step. Set by the core.
  bool lit = false;

  /// Above 0 while it runs for the fence (see [GameSim.scareOff]): seconds
  /// left before it is gone. It cannot hurt or be hurt on the way.
  double flee = 0;

  /// Seconds left dazed after being thrown back by a hit on the player. A
  /// dazed enemy does not move or attack by itself.
  double stagger = 0;

  // Free for each kind's own behaviour.
  int state = 0;
  double timer = 0, vx = 0, vy = 0, angle = 0, wobble = 0;

  void clear(EnemyKind k) {
    active = true;
    kind = k;
    x = y = hp = maxHp = radius = speed = kx = ky = flash = 0;
    knockbackScale = 1;
    damageScale = 1;
    touchHurts = true;
    unitDrop = 1;
    score = b.scoreShade;
    lit = false;
    flee = 0;
    stagger = 0;
    state = 0;
    timer = vx = vy = angle = wobble = 0;
  }
}

class Bolt {
  bool active = false;
  double x = 0, y = 0, vx = 0, vy = 0, life = 0, damage = 0;
}

class Unit {
  bool active = false;
  double x = 0, y = 0, age = 0;
}

/// Something an enemy threw. It hurts the player on touch.
class Spark {
  bool active = false;
  double x = 0, y = 0, vx = 0, vy = 0, life = 0, radius = 0;
}

/// A warning drawn on the ground before an attack lands: a circle at (x, y)
/// with radius [size], or a line from (x, y) to (x2, y2) that is [size] wide.
class Telegraph {
  bool active = false;
  bool line = false;
  double x = 0, y = 0, x2 = 0, y2 = 0, size = 0, age = 0, duration = 0;
}

/// The player's numbers that upgrades change. Reset at the start of a run.
class PlayerStats {
  double beamLength = b.beamLength;
  double beamHalfAngle = b.beamHalfAngle;
  double boltDamage = b.boltDamage;
  double fireInterval = b.fireInterval;
  double moveSpeed = b.playerSpeed;

  /// Multiplies how fast the battery drains.
  double batteryDrain = 1;

  void reset() {
    beamLength = b.beamLength;
    beamHalfAngle = b.beamHalfAngle;
    boltDamage = b.boltDamage;
    fireInterval = b.fireInterval;
    moveSpeed = b.playerSpeed;
    batteryDrain = 1;
  }
}

/// A part of the rules that lives in its own file. The core calls these at
/// fixed points; every method does nothing unless overridden.
abstract class RulesModule {
  /// A new run is starting. Forget everything.
  void reset(GameSim s) {}

  /// A night is starting (also called for night 1).
  void nightStart(GameSim s) {}

  /// Once per step while it is dark.
  void update(GameSim s, double dt) {}

  /// Once per step during the wave, the bright time and the fade.
  void updateSafe(GameSim s, double dt) {}

  /// Move one enemy. Return true if this module handled it; otherwise the
  /// core walks it straight at the player.
  bool updateEnemy(GameSim s, Enemy e, double dt) => false;

  /// An enemy died. [byWave] is true when UP NEPA! did it.
  void enemyKilled(GameSim s, Enemy e, {required bool byWave}) {}

  /// The player is about to lose a heart. Return true to block it.
  bool absorbHit(GameSim s) => false;

  /// Is this point lit by something this module owns?
  bool isLit(GameSim s, double x, double y) => false;

  /// Is the player standing somewhere this module keeps safe? Nothing at all
  /// can hurt them there.
  bool shelters(GameSim s) => false;

  /// An ordinary enemy is being moved out of the way by force. Call off
  /// whatever it was in the middle of.
  void enemyShoved(GameSim s, Enemy e) {}

  /// The meter is full. Return true to hold UP NEPA! back for now.
  bool holdUpNepa(GameSim s) => false;

  /// An enemy is leaving without being killed (it was scared off). Forget it.
  void enemyLeft(GameSim s, Enemy e) {}
}

/// What the player (or the test bot) wants to do this step.
class SimInput {
  /// Movement, each from -1 to 1. Longer than 1 is clamped.
  double moveX = 0, moveY = 0;

  /// Where to point the torch. Null lets the torch aim by itself.
  double? aimAngle;

  /// Start, or play again.
  bool start = false;

  /// Which of the offered upgrades to take (0, 1 or 2), or null.
  int? pick;
}

double angleDiff(double a, double c) {
  var d = (a - c) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  return d;
}

class GameSim {
  GameSim({int? seed}) : rng = math.Random(seed) {
    modules = [enemyRules, bossRules, upgradeRules, itemRules];
    _reset();
  }

  final math.Random rng;

  final EnemyRules enemyRules = EnemyRules();
  final BossRules bossRules = BossRules();
  final UpgradeRules upgradeRules = UpgradeRules();
  final ItemRules itemRules = ItemRules();
  late final List<RulesModule> modules;

  final List<Enemy> enemies = List.generate(b.maxEnemies, (_) => Enemy());
  final List<Bolt> bolts = List.generate(b.maxBolts, (_) => Bolt());
  final List<Unit> units = List.generate(b.maxUnits, (_) => Unit());
  final List<Spark> sparks = List.generate(b.maxSparks, (_) => Spark());
  final List<Telegraph> telegraphs = List.generate(b.maxTelegraphs, (_) => Telegraph());

  /// What happened during the last [step], for sound and effects.
  final List<SimEvent> events = [];

  final PlayerStats stats = PlayerStats();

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

  /// True when the current UP NEPA! is the boss's huge one.
  bool hugeUpNepa = false;

  /// Battery charge from 0 to 1. The item module drains and refills it.
  double battery = 1;

  /// The upgrades on offer during the bright time, and whether one was taken.
  List<Upgrade> offer = const [];
  bool picked = true;

  /// For tests and the debug display.
  bool invincible = false;

  /// True while the upgrade cards are on the screen and one can be picked.
  bool get choosing =>
      phase == Phase.bright && !picked && offer.isNotEmpty && phaseTime >= b.upgradeCardDelay;

  /// True from night 6 on: the first boss night is behind the player.
  bool get overtime => night > b.bossFirstNight;

  double _fireCooldown = 0;

  /// True when the player aimed by hand during this step.
  bool _manualAim = false;

  /// Where fleeing enemies run from.
  double _scareX = 0, _scareY = 0;

  int get meterTarget => b.meterBase + b.meterPerNight * (night - 1);
  int get enemyCap {
    final cap = math.min(b.maxEnemies, b.enemyCapBase + b.enemyCapPerNight * (night - 1));
    // The boss counts as one of them.
    return bossRules.fightOn ? math.min(cap, b.bossFightEnemyCap + 1) : cap;
  }

  int get activeEnemies {
    var n = 0;
    for (final e in enemies) {
      if (e.active) n++;
    }
    return n;
  }

  double get waveMaxRadius =>
      math.sqrt(b.worldWidth * b.worldWidth + b.worldHeight * b.worldHeight) / 2 + 40;

  /// The beam as it is right now, after upgrades and battery.
  double get beamLength => stats.beamLength * (b.batteryMinLength + (1 - b.batteryMinLength) * battery);
  double get beamHalfAngle => stats.beamHalfAngle;
  double get beamBrightness => b.batteryMinBrightness + (1 - b.batteryMinBrightness) * battery;

  void _reset() {
    for (final e in enemies) {
      e.active = false;
    }
    _clearShots();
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
    hugeUpNepa = false;
    battery = 1;
    offer = const [];
    picked = true;
    _fireCooldown = 0;
    stats.reset();
    for (final m in modules) {
      m.reset(this);
    }
  }

  void _clearShots() {
    for (final s in bolts) {
      s.active = false;
    }
    for (final s in sparks) {
      s.active = false;
    }
    for (final t in telegraphs) {
      t.active = false;
    }
  }

  void _setPhase(Phase p) {
    phase = p;
    phaseTime = 0;
  }

  void _startNight() {
    meter = 0;
    safety = 0;
    hugeUpNepa = false;
    _setPhase(Phase.dark);
    for (final m in modules) {
      m.nightStart(this);
    }
    events.add(SimEvent.nightStart);
  }

  /// Start a new run from any state.
  void startRun() {
    _reset();
    _startNight();
  }

  /// Debug: jump straight to the start of a night, keeping upgrades.
  void debugSkipToNight(int n) {
    if (phase == Phase.ready || phase == Phase.gameOver) startRun();
    for (final e in enemies) {
      e.active = false;
    }
    _clearShots();
    // Nothing is carried over from the night that was skipped.
    for (final u in units) {
      u.active = false;
    }
    itemRules.carryingFuel = false;
    night = math.max(1, n);
    nightsSurvived = night - 1;
    offer = const [];
    picked = true;
    _startNight();
  }

  /// Debug: fill the meter now.
  void fillMeter() {
    if (phase == Phase.dark) meter = meterTarget;
  }

  /// Debug: bring UP NEPA! now. With a boss in the compound that means
  /// defeating it (the huge one); otherwise the meter is filled, which on a
  /// boss night brings the boss.
  void debugUpNepa() {
    if (phase != Phase.dark) return;
    if (bossRules.boss != null) {
      bossRules.defeatNow(this);
    } else {
      fillMeter();
    }
  }

  /// Begin the UP NEPA! sequence now. Modules call this for special cases
  /// (the boss's final blast); normally a full meter does it.
  void triggerUpNepa({bool huge = false}) {
    if (phase != Phase.dark) return;
    meter = meterTarget;
    hugeUpNepa = huge;
    _setPhase(Phase.silence);
    events.add(SimEvent.meterFull);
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
        if (input.start && phaseTime > b.gameOverLock) startRun();
      case Phase.dark:
        _movePlayer(dt, input);
        _aim(dt, input);
        _markLit();
        for (final m in modules) {
          m.update(this, dt);
        }
        _moveEnemies(dt);
        _fire(dt);
        _moveBolts(dt);
        _moveSparks(dt);
        _ageTelegraphs(dt);
        _moveUnits(dt);
        _touchEnemies();
        if (safety > 0) safety -= dt;
        if (phase == Phase.dark && meter >= meterTarget) {
          var held = false;
          for (final m in modules) {
            if (m.holdUpNepa(this)) {
              held = true;
              break;
            }
          }
          if (!held) triggerUpNepa();
        }
      case Phase.silence:
        // Everything holds its breath.
        if (phaseTime >= b.silenceTime) {
          _setPhase(Phase.wave);
          waveRadius = 0;
          events.add(SimEvent.upNepa);
        }
      case Phase.wave:
        _safeStep(dt, input);
        waveRadius = waveMaxRadius * (phaseTime / b.waveTime);
        final cx = b.worldWidth / 2, cy = b.worldHeight / 2;
        final done = phaseTime >= b.waveTime;
        for (final e in enemies) {
          if (!e.active) continue;
          final dx = e.x - cx, dy = e.y - cy;
          if (done || dx * dx + dy * dy <= waveRadius * waveRadius) {
            kill(e, byWave: true);
          }
        }
        if (done) {
          _clearShots();
          score += b.scoreNight * night;
          nightsSurvived = night;
          offer = upgradeRules.rollOffer(this);
          picked = offer.isEmpty;
          _setPhase(Phase.bright);
        }
      case Phase.bright:
        _safeStep(dt, input);
        // Nothing can be picked before the cards are on the screen.
        final pick = choosing ? input.pick : null;
        if (pick != null && pick >= 0 && pick < offer.length) {
          upgradeRules.apply(this, offer[pick]);
          picked = true;
          events.add(SimEvent.upgradePicked);
          // Leave a short moment after the choice, then let the bulbs die.
          phaseTime = math.max(phaseTime, b.brightTime - b.afterPickTime);
        }
        if (picked && phaseTime >= b.brightTime) {
          offer = const [];
          _setPhase(Phase.fading);
        }
      case Phase.fading:
        _safeStep(dt, input);
        if (phaseTime >= b.fadeTime) {
          night += 1;
          _startNight();
        }
    }
  }

  void _safeStep(double dt, SimInput input) {
    _movePlayer(dt, input);
    _aim(dt, input);
    _moveUnits(dt);
    for (final m in modules) {
      m.updateSafe(this, dt);
    }
  }

  void _movePlayer(double dt, SimInput input) {
    var mx = input.moveX, my = input.moveY;
    final len = math.sqrt(mx * mx + my * my);
    if (len > 1) {
      mx /= len;
      my /= len;
    }
    px = (px + mx * stats.moveSpeed * dt).clamp(b.wallMargin, b.worldWidth - b.wallMargin);
    py = (py + my * stats.moveSpeed * dt).clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin);
  }

  /// Is the point inside the torch beam?
  bool inBeam(double x, double y, [double radius = 0]) {
    final dx = x - px, dy = y - py;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d > beamLength + radius) return false;
    return angleDiff(math.atan2(dy, dx), aim).abs() <= beamHalfAngle;
  }

  /// Is the point in any light: the beam, the glow round the player, a small
  /// light, or something a module lights?
  bool isLit(double x, double y, [double radius = 0]) {
    if (inBeam(x, y, radius)) return true;
    final dx = x - px, dy = y - py;
    if (dx * dx + dy * dy <= b.playerGlowRadius * b.playerGlowRadius) return true;
    if (inSmallLight(x, y)) return true;
    for (final m in modules) {
      if (m.isLit(this, x, y)) return true;
    }
    return false;
  }

  /// Is the point inside one of the small lights that are always on?
  bool inSmallLight(double x, double y) {
    for (final l in b.smallLights) {
      final dx = x - l[0], dy = y - l[1];
      if (dx * dx + dy * dy <= l[2] * l[2]) return true;
    }
    return false;
  }

  void _markLit() {
    for (final e in enemies) {
      if (e.active) e.lit = isLit(e.x, e.y, e.radius);
    }
  }

  /// The nearest living enemy to the player, or null. Enemies running away
  /// do not count.
  Enemy? nearestEnemy({bool inBeamOnly = false}) {
    Enemy? best;
    var bestD = double.infinity;
    for (final e in enemies) {
      if (!e.active || e.flee > 0) continue;
      if (inBeamOnly && !inBeam(e.x, e.y, e.radius)) continue;
      final dx = e.x - px, dy = e.y - py;
      final d = dx * dx + dy * dy;
      if (d < bestD) {
        bestD = d;
        best = e;
      }
    }
    return best;
  }

  /// What the self-aiming torch goes for: the nearest enemy, except that a
  /// boss that can be hurt and is within reach of the beam comes first,
  /// unless something else is close.
  Enemy? autoTarget({bool inBeamOnly = false}) {
    final near = nearestEnemy(inBeamOnly: inBeamOnly);
    final boss = bossRules.boss;
    if (near == null || boss == null || identical(near, boss) || !bossRules.canBeHurt) return near;
    if (inBeamOnly && !inBeam(boss.x, boss.y, boss.radius)) return near;
    // A boss the beam cannot reach is not worth turning to.
    final bx = boss.x - px, by = boss.y - py;
    final reach = beamLength + boss.radius;
    if (bx * bx + by * by > reach * reach) return near;
    final dx = near.x - px, dy = near.y - py;
    final r = b.autoAimBossIgnoreRadius;
    return dx * dx + dy * dy <= r * r ? near : boss;
  }

  void _aim(double dt, SimInput input) {
    final wanted = input.aimAngle;
    _manualAim = wanted != null;
    if (wanted != null) {
      aim = wanted;
      return;
    }
    final target = autoTarget();
    if (target == null) return;
    final d = angleDiff(math.atan2(target.y - py, target.x - px), aim);
    final maxTurn = b.autoAimTurnRate * dt;
    aim += d.clamp(-maxTurn, maxTurn);
  }

  /// Take an enemy from the pool. Returns null when the night's cap is
  /// reached (pass [ignoreCap] for splits and summons; the pool size still
  /// limits those). The caller fills in hp, radius, speed and the rest.
  Enemy? spawn(EnemyKind kind, double x, double y, {bool ignoreCap = false}) {
    if (!ignoreCap && activeEnemies >= enemyCap) return null;
    for (final e in enemies) {
      if (e.active) continue;
      e.clear(kind);
      e.x = x;
      e.y = y;
      return e;
    }
    return null;
  }

  /// Shorthand used by tests and the boss: one ordinary Shade over the fence.
  Enemy? spawnShade() => enemyRules.spawnShade(this);

  /// A random point just outside the wall, not too close to the player.
  /// Writes the result to [edgeX] and [edgeY].
  double edgeX = 0, edgeY = 0;
  void pickEdgePoint() {
    for (var tries = 0; tries < 8; tries++) {
      final side = rng.nextInt(4);
      final t = rng.nextDouble();
      const out = b.spawnOutside;
      switch (side) {
        case 0:
          edgeX = t * b.worldWidth;
          edgeY = b.hudHeight - out;
        case 1:
          edgeX = t * b.worldWidth;
          edgeY = b.worldHeight + out;
        case 2:
          edgeX = -out;
          edgeY = b.hudHeight + t * (b.worldHeight - b.hudHeight);
        default:
          edgeX = b.worldWidth + out;
          edgeY = b.hudHeight + t * (b.worldHeight - b.hudHeight);
      }
      final dx = edgeX - px, dy = edgeY - py;
      if (dx * dx + dy * dy >= b.spawnMinDistance * b.spawnMinDistance) break;
    }
  }

  /// Walk an enemy straight at a point at its own speed.
  void walkToward(Enemy e, double tx, double ty, double dt, [double speedScale = 1]) {
    final dx = tx - e.x, dy = ty - e.y;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d > 0.001) {
      e.x += dx / d * e.speed * speedScale * dt;
      e.y += dy / d * e.speed * speedScale * dt;
    }
  }

  void _moveEnemies(double dt) {
    final decay = math.exp(-b.knockbackDecay * dt);
    for (final e in enemies) {
      if (!e.active) continue;
      if (e.flee > 0) {
        _flee(e, dt);
        continue;
      }
      if (e.stagger > 0) {
        // Dazed: it only slides with its knockback.
        e.stagger -= dt;
        e.x += e.kx * dt;
        e.y += e.ky * dt;
        e.kx *= decay;
        e.ky *= decay;
        if (e.flash > 0) e.flash -= dt;
        continue;
      }
      var handled = false;
      for (final m in modules) {
        if (m.updateEnemy(this, e, dt)) {
          handled = true;
          break;
        }
      }
      if (!e.active) continue;
      if (!handled) walkToward(e, px, py, dt);
      e.x += e.kx * dt;
      e.y += e.ky * dt;
      e.kx *= decay;
      e.ky *= decay;
      if (e.flash > 0) e.flash -= dt;
    }
  }

  /// Send an ordinary enemy running for the fence, away from ([fromX],
  /// [fromY]). It is gone once it is over the wall, with no score and no
  /// units.
  void scareOff(Enemy e, double fromX, double fromY) {
    if (!e.active || e.flee > 0) return;
    _scareX = fromX;
    _scareY = fromY;
    e
      ..flee = b.bossScareTime
      ..touchHurts = false
      ..kx = 0
      ..ky = 0;
    for (final m in modules) {
      m.enemyLeft(this, e);
    }
    // Whatever it was in the middle of, it is running now.
    e
      ..state = e.kind == EnemyKind.creeper ? EnemyRules.creeperRush : 0
      ..timer = 0;
  }

  void _flee(Enemy e, double dt) {
    final dx = e.x - _scareX, dy = e.y - _scareY;
    final d = math.sqrt(dx * dx + dy * dy);
    final nx = d > 0.001 ? dx / d : 0.0, ny = d > 0.001 ? dy / d : 1.0;
    e.x += nx * b.bossScareSpeed * dt;
    e.y += ny * b.bossScareSpeed * dt;
    e.angle = math.atan2(ny, nx);
    e.flee -= dt;
    // Gone once it is out of sight over the wall (or behind the HUD).
    final r = e.radius;
    final over = e.x < -r || e.x > b.worldWidth + r || e.y < b.hudHeight - r || e.y > b.worldHeight + r;
    if (over || e.flee <= 0) e.active = false;
  }

  void _fire(double dt) {
    _fireCooldown -= dt;
    if (_fireCooldown > 0) return;
    final target = _manualAim ? nearestEnemy(inBeamOnly: true) : autoTarget(inBeamOnly: true);
    if (target == null) return;
    Bolt? s;
    for (final c in bolts) {
      if (!c.active) {
        s = c;
        break;
      }
    }
    if (s == null) return;
    _fireCooldown = stats.fireInterval;
    final a = math.atan2(target.y - py, target.x - px);
    s
      ..active = true
      ..x = px + math.cos(a) * b.playerRadius
      ..y = py + math.sin(a) * b.playerRadius
      ..vx = math.cos(a) * b.boltSpeed
      ..vy = math.sin(a) * b.boltSpeed
      ..damage = stats.boltDamage
      ..life = (beamLength + b.boltOvershoot) / b.boltSpeed;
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
        if (!e.active || e.flee > 0) continue;
        final dx = e.x - s.x, dy = e.y - s.y;
        final r = e.radius + b.boltRadius;
        if (dx * dx + dy * dy > r * r) continue;
        s.active = false;
        damage(e, s.damage, fromX: s.x - s.vx, fromY: s.y - s.vy);
        break;
      }
    }
  }

  /// Throw a spark that hurts the player on touch. Returns null if the pool
  /// is full.
  Spark? addSpark(double x, double y, double vx, double vy, {
    double life = b.sparkLife,
    double radius = b.sparkRadius,
  }) {
    for (final s in sparks) {
      if (s.active) continue;
      s
        ..active = true
        ..x = x
        ..y = y
        ..vx = vx
        ..vy = vy
        ..life = life
        ..radius = radius;
      return s;
    }
    return null;
  }

  void _moveSparks(double dt) {
    for (final s in sparks) {
      if (!s.active) continue;
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.life -= dt;
      const out = b.sparkOutside;
      if (s.life <= 0 || s.x < -out || s.x > b.worldWidth + out || s.y < -out || s.y > b.worldHeight + out) {
        s.active = false;
        continue;
      }
      final dx = s.x - px, dy = s.y - py;
      final r = s.radius + b.playerRadius;
      if (dx * dx + dy * dy <= r * r) {
        s.active = false;
        hurtPlayer();
      }
    }
  }

  /// Draw a warning circle on the ground for [duration] seconds.
  Telegraph? warnCircle(double x, double y, double radius, double duration) =>
      _warn(false, x, y, x, y, radius, duration);

  /// Draw a warning line, [width] wide, for [duration] seconds.
  Telegraph? warnLine(double x, double y, double x2, double y2, double width, double duration) =>
      _warn(true, x, y, x2, y2, width, duration);

  Telegraph? _warn(bool line, double x, double y, double x2, double y2, double size, double duration) {
    for (final t in telegraphs) {
      if (t.active) continue;
      t
        ..active = true
        ..line = line
        ..x = x
        ..y = y
        ..x2 = x2
        ..y2 = y2
        ..size = size
        ..age = 0
        ..duration = duration;
      events.add(SimEvent.warning);
      return t;
    }
    return null;
  }

  void _ageTelegraphs(double dt) {
    for (final t in telegraphs) {
      if (!t.active) continue;
      t.age += dt;
      if (t.age >= t.duration) t.active = false;
    }
  }

  /// Hurt an enemy. It is pushed away from ([fromX], [fromY]).
  void damage(Enemy e, double amount, {double? fromX, double? fromY}) {
    if (!e.active || e.flee > 0) return;
    e.hp -= amount * e.damageScale;
    e.flash = b.hitFlashTime;
    if (fromX != null && fromY != null) {
      final dx = e.x - fromX, dy = e.y - fromY;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > 0.001) {
        e.kx += dx / d * b.boltKnockback * e.knockbackScale;
        e.ky += dy / d * b.boltKnockback * e.knockbackScale;
      }
    }
    if (e.hp <= 0) {
      kill(e, byWave: false);
    } else {
      events.add(SimEvent.enemyHit);
    }
  }

  /// Remove an enemy. The wave gives score but no units.
  void kill(Enemy e, {required bool byWave}) {
    if (!e.active) return;
    e.active = false;
    score += e.score;
    events.add(SimEvent.enemyKilled);
    if (!byWave) {
      for (var i = 0; i < e.unitDrop; i++) {
        // The first lands where the enemy stood; the rest scatter round it.
        final sx = i == 0 ? 0.0 : (rng.nextDouble() - 0.5) * b.unitScatter;
        final sy = i == 0 ? 0.0 : (rng.nextDouble() - 0.5) * b.unitScatter;
        dropUnit(e.x + sx, e.y + sy);
      }
    }
    for (final m in modules) {
      m.enemyKilled(this, e, byWave: byWave);
    }
  }

  void dropUnit(double x, double y) {
    for (final u in units) {
      if (u.active) continue;
      u
        ..active = true
        ..x = x.clamp(b.wallMargin, b.worldWidth - b.wallMargin)
        ..y = y.clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin)
        ..age = 0;
      return;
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
      if (!e.active || !e.touchHurts) continue;
      final dx = e.x - px, dy = e.y - py;
      final r = e.radius + b.playerRadius;
      if (dx * dx + dy * dy > r * r) continue;
      hurtPlayer();
      return;
    }
  }

  /// True while the player stands somewhere a module keeps safe (the
  /// running generator's circle).
  bool get sheltered {
    for (final m in modules) {
      if (m.shelters(this)) return true;
    }
    return false;
  }

  /// Take one heart from the player, unless they are safe or something
  /// blocks it. Returns true if a heart was lost. Every attack in the game
  /// goes through here.
  bool hurtPlayer() {
    if (safety > 0 || invincible || phase != Phase.dark || sheltered) return false;
    safety = b.hitSafetyTime;
    // Throw everything nearby back, so the safe time is a real escape.
    for (final o in enemies) {
      if (!o.active) continue;
      final ox = o.x - px, oy = o.y - py;
      final od = math.sqrt(ox * ox + oy * oy);
      if (od > b.hitKnockbackRadius || o.flee > 0) continue;
      final nx = od > 0.001 ? ox / od : 1.0, ny = od > 0.001 ? oy / od : 0.0;
      var push = b.hitKnockback * o.knockbackScale;
      if (o.kind != EnemyKind.boss) {
        o.stagger = b.hitStaggerTime;
        // Heavy ones are thrown less far, but every one of them ends up
        // clear of the player. (Knockback that decays at rate k carries a
        // body its speed divided by k.)
        final clear = o.radius + b.playerRadius + b.hitClearMargin - od;
        if (clear > 0) {
          for (final m in modules) {
            m.enemyShoved(this, o);
          }
          push = math.max(push, clear * b.knockbackDecay + o.speed);
        }
      }
      o.kx = nx * push;
      o.ky = ny * push;
    }
    for (final m in modules) {
      if (m.absorbHit(this)) {
        events.add(SimEvent.hitBlocked);
        return false;
      }
    }
    hearts -= 1;
    events.add(SimEvent.playerHit);
    if (hearts <= 0) {
      hearts = 0;
      _setPhase(Phase.gameOver);
      events.add(SimEvent.gameOver);
    }
    return true;
  }

  /// Give hearts back, up to the maximum. Returns true if any were restored.
  bool heal([int amount = 1]) {
    if (hearts >= b.playerHearts) return false;
    hearts = math.min(b.playerHearts, hearts + amount);
    events.add(SimEvent.heal);
    return true;
  }
}
