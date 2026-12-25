/// The battery, the things that lie on the ground to be picked up, and the
/// generator in the corner.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;
import 'sim.dart';

enum PickupKind { battery, fuel }

/// Something lying on the ground that the player collects by walking over it.
class Pickup {
  bool active = false;
  PickupKind kind = PickupKind.battery;
  double x = 0, y = 0, age = 0;
}

class ItemRules extends RulesModule {
  /// Room for every battery cell plus the one fuel can.
  final List<Pickup> pickups = List.generate(b.maxBatteryPickups + 1, (_) => Pickup());

  /// True while the player holds a fuel can. Only the end of the run loses it.
  bool carryingFuel = false;

  bool generatorOn = false;

  /// Seconds of fuel left while the generator runs.
  double generatorTime = 0;

  double get genX => b.genX;
  double get genY => b.genY;
  double get generatorRadius => b.generatorRadius;

  /// True in the last seconds before the generator stops.
  bool get generatorEnding => generatorOn && generatorTime <= b.generatorWarnTime;

  /// The fuel can on the ground, or null.
  Pickup? get fuelOnGround {
    for (final p in pickups) {
      if (p.active && p.kind == PickupKind.fuel) return p;
    }
    return null;
  }

  int get batteryPickupsOnGround {
    var n = 0;
    for (final p in pickups) {
      if (p.active && p.kind == PickupKind.battery) n++;
    }
    return n;
  }

  double _fuelTimer = 0;
  double _spawnTimer = 0;
  double _burnTimer = 0;

  /// True once this UP NEPA! has topped the battery up.
  bool _safeDone = false;

  @override
  void reset(GameSim s) {
    for (final p in pickups) {
      p.active = false;
    }
    carryingFuel = false;
    generatorOn = false;
    generatorTime = 0;
    _fuelTimer = b.fuelDelay;
    _spawnTimer = 0;
    _burnTimer = 0;
    _safeDone = false;
  }

  @override
  void nightStart(GameSim s) {
    // Cells left from last night are gone. A fuel can stays where it lies:
    // the player may already know where it is.
    for (final p in pickups) {
      if (p.kind == PickupKind.battery || s.night < b.fuelFirstNight) p.active = false;
    }
    if (generatorOn) _stopGenerator(s);
    _fuelTimer = b.fuelDelay;
    _safeDone = false;
  }

  @override
  void update(GameSim s, double dt) {
    s.battery = math.max(0, s.battery - dt / b.batteryLife * s.stats.batteryDrain);

    if (s.night >= b.fuelFirstNight && !carryingFuel && !generatorOn && fuelOnGround == null) {
      _fuelTimer -= dt;
      if (_fuelTimer <= 0) placeFuel(s);
    }
    _movePickups(s, dt);

    if (carryingFuel && !generatorOn) {
      final dx = s.px - b.genX, dy = s.py - b.genY;
      if (dx * dx + dy * dy <= b.generatorUseRadius * b.generatorUseRadius) startGenerator(s);
    }
    if (generatorOn) _runGenerator(s, dt);
  }

  @override
  void updateSafe(GameSim s, double dt) {
    if (!_safeDone) {
      _safeDone = true;
      s.battery = math.min(1, s.battery + b.batteryUpNepaTopUp);
      // The whole compound is lit now, so the generator has nothing to do.
      if (generatorOn) _stopGenerator(s);
    }
    _movePickups(s, dt);
  }

  @override
  void enemyKilled(GameSim s, Enemy e, {required bool byWave}) {
    if (byWave || batteryPickupsOnGround >= b.maxBatteryPickups) return;
    final chance =
        b.batteryDropChanceFull + (b.batteryDropChanceFlat - b.batteryDropChanceFull) * (1 - s.battery);
    if (s.rng.nextDouble() >= chance) return;
    // A little to one side, so it does not hide under the unit.
    dropBattery(s, e.x + (s.rng.nextDouble() - 0.5) * b.batteryDropSpread, e.y + b.batteryDropBelow);
  }

  @override
  bool isLit(GameSim s, double x, double y) {
    if (!generatorOn) return false;
    final dx = x - b.genX, dy = y - b.genY;
    final r = b.generatorRadius + b.generatorLitReach;
    return dx * dx + dy * dy <= r * r;
  }

  /// Nothing can hurt a player who stands inside the running generator's
  /// circle: the drawn edge is the edge of the safe place.
  @override
  bool shelters(GameSim s) {
    if (!generatorOn) return false;
    final dx = s.px - b.genX, dy = s.py - b.genY;
    return dx * dx + dy * dy <= b.generatorRadius * b.generatorRadius;
  }

  /// How far from the generator the middle of [e] is held while it runs: far
  /// enough that it cannot touch a player standing on the rim.
  double holdDistance(Enemy e) => b.generatorRadius + e.radius + b.playerRadius + b.generatorHoldMargin;

  /// Put a battery cell on the ground. Returns null when enough lie there
  /// already.
  Pickup? dropBattery(GameSim s, double x, double y) {
    if (batteryPickupsOnGround >= b.maxBatteryPickups) return null;
    return _add(PickupKind.battery, x, y);
  }

  /// Put the fuel can somewhere away from the generator and the player.
  /// Returns null when there is already a can in the world.
  Pickup? placeFuel(GameSim s) {
    if (carryingFuel || fuelOnGround != null) return null;
    // If no random spot fits, the corner opposite the generator will do.
    var x = b.fuelFallbackX, y = b.fuelFallbackY;
    for (var tries = 0; tries < b.fuelPlaceTries; tries++) {
      final tx = b.fuelWallInset + s.rng.nextDouble() * (b.worldWidth - 2 * b.fuelWallInset);
      final ty =
          b.hudHeight + b.fuelWallInset + s.rng.nextDouble() * (b.worldHeight - b.hudHeight - 2 * b.fuelWallInset);
      final gx = tx - b.genX, gy = ty - b.genY;
      if (gx * gx + gy * gy < b.fuelMinFromGenerator * b.fuelMinFromGenerator) continue;
      final dx = tx - s.px, dy = ty - s.py;
      if (dx * dx + dy * dy < b.fuelMinFromPlayer * b.fuelMinFromPlayer) continue;
      x = tx;
      y = ty;
      break;
    }
    return _add(PickupKind.fuel, x, y);
  }

  Pickup? _add(PickupKind kind, double x, double y) {
    for (final p in pickups) {
      if (p.active) continue;
      p
        ..active = true
        ..kind = kind
        ..x = x.clamp(b.wallMargin, b.worldWidth - b.wallMargin)
        ..y = y.clamp(b.hudHeight + b.wallMargin, b.worldHeight - b.wallMargin)
        ..age = 0;
      return p;
    }
    return null;
  }

  void _movePickups(GameSim s, double dt) {
    for (final p in pickups) {
      if (!p.active) continue;
      p.age += dt;
      // Only cells time out. The fuel can waits.
      if (p.kind == PickupKind.battery && p.age > b.batteryPickupLifetime) {
        p.active = false;
        continue;
      }
      final dx = s.px - p.x, dy = s.py - p.y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d <= b.pickupRadius) {
        p.active = false;
        if (p.kind == PickupKind.battery) {
          s.battery = math.min(1, s.battery + b.batteryPickupCharge);
          s.events.add(SimEvent.batteryPickup);
        } else {
          carryingFuel = true;
          s.events.add(SimEvent.fuelPickup);
        }
      } else if (d <= b.pickupMagnetRadius) {
        final stepLen = math.min(d, b.pickupFlySpeed * dt);
        p.x += dx / d * stepLen;
        p.y += dy / d * stepLen;
      }
    }
  }

  /// Start the generator, using up the carried fuel if there is any. Also
  /// used by tests and the debug display.
  void startGenerator(GameSim s) {
    carryingFuel = false;
    generatorOn = true;
    generatorTime = b.generatorTime;
    _spawnTimer = b.generatorSpawnInterval;
    _burnTimer = 0;
    // Everything already inside gets a shove on its way out. Heavy things
    // feel it less, but [_runGenerator] moves them all out just as fast.
    for (final e in s.enemies) {
      if (!e.active || e.flee > 0 || e.kind == EnemyKind.boss) continue;
      var dx = e.x - b.genX, dy = e.y - b.genY;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d >= holdDistance(e)) continue;
      if (d < 0.001) {
        dx = 1;
        dy = -1;
      }
      final len = math.sqrt(dx * dx + dy * dy);
      e.kx = dx / len * b.generatorStartKnockback * e.knockbackScale;
      e.ky = dy / len * b.generatorStartKnockback * e.knockbackScale;
    }
    s.events.add(SimEvent.generatorOn);
  }

  void _stopGenerator(GameSim s) {
    generatorOn = false;
    generatorTime = 0;
    _fuelTimer = b.fuelRespawnDelay;
    s.events.add(SimEvent.generatorOff);
  }

  /// The last cough of the engine throws back whatever was waiting at the
  /// edge of the light.
  void _backfire(GameSim s) {
    for (final e in s.enemies) {
      if (!e.active || e.flee > 0 || e.kind == EnemyKind.boss) continue;
      final dx = e.x - b.genX, dy = e.y - b.genY;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < 0.001 || d > holdDistance(e) + b.generatorStopReach) continue;
      for (final m in s.modules) {
        m.enemyShoved(s, e);
      }
      e.kx = dx / d * b.generatorStopKnockback * e.knockbackScale;
      e.ky = dy / d * b.generatorStopKnockback * e.knockbackScale;
    }
  }

  void _runGenerator(GameSim s, double dt) {
    generatorTime -= dt;
    if (generatorTime <= 0) {
      _backfire(s);
      _stopGenerator(s);
      return;
    }

    // The noise brings more of them over the fence, until it starts to
    // sputter. Not during a boss fight: that is the boss's to fill.
    _spawnTimer -= dt;
    if (_spawnTimer <= 0 && generatorTime > b.generatorQuietTime && !s.bossRules.fightOn) {
      _spawnTimer = b.generatorSpawnInterval;
      // Small, quick ones: they reach the light while it is still on, and
      // burn at its edge.
      s.enemyRules.spawnShade(s, small: true);
    }

    _burnTimer -= dt;
    final burn = _burnTimer <= 0;
    if (burn) _burnTimer = b.generatorBurnTick;

    for (final e in s.enemies) {
      if (!e.active || e.flee > 0) continue;
      var dx = e.x - b.genX, dy = e.y - b.genY;
      var d = math.sqrt(dx * dx + dy * dy);
      // Held far enough out that it cannot reach a player on the rim.
      final edge = holdDistance(e);
      // Whatever its light reaches burns, so a Creeper frozen at the edge of
      // it is always being hurt, and so does anything held at the edge.
      final burnAt = math.max(edge, b.generatorRadius + b.generatorLitReach) + b.generatorBurnReach;
      if (d >= burnAt) continue;
      if (d < 0.001) {
        dx = 0.7071;
        dy = -0.7071;
        d = 1;
      }
      final nx = dx / d, ny = dy / d;
      // The boss is the one thing too heavy to move. It burns instead, and
      // like everything else it cannot hurt anyone inside the circle.
      if (d < edge && e.kind != EnemyKind.boss) {
        for (final m in s.modules) {
          m.enemyShoved(s, e);
        }
        final push = math.min(edge - d, b.generatorPushSpeed * dt);
        e.x += nx * push;
        e.y += ny * push;
        // Knockback must not carry it back in.
        final inward = e.kx * nx + e.ky * ny;
        if (inward < 0) {
          e.kx -= inward * nx;
          e.ky -= inward * ny;
        }
      }
      if (burn) s.damage(e, b.generatorBurnDamage);
    }

    for (final p in s.sparks) {
      if (!p.active) continue;
      final dx = p.x - b.genX, dy = p.y - b.genY;
      if (dx * dx + dy * dy <= b.generatorRadius * b.generatorRadius) p.active = false;
    }
  }
}
