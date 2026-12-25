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
    // Shove everything that is already inside the circle out of it.
    for (final e in s.enemies) {
      if (!e.active) continue;
      var dx = e.x - b.genX, dy = e.y - b.genY;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d >= b.generatorRadius + e.radius) continue;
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

  void _runGenerator(GameSim s, double dt) {
    generatorTime -= dt;
    if (generatorTime <= 0) {
      _stopGenerator(s);
      return;
    }

    // The noise brings more of them over the fence, until it starts to
    // sputter.
    _spawnTimer -= dt;
    if (_spawnTimer <= 0 && generatorTime > b.generatorQuietTime) {
      _spawnTimer = b.generatorSpawnInterval;
      // Small, quick ones: they reach the light while it is still on, and
      // burn at its edge.
      s.enemyRules.spawnShade(s, small: true);
    }

    _burnTimer -= dt;
    final burn = _burnTimer <= 0;
    if (burn) _burnTimer = b.generatorBurnTick;

    for (final e in s.enemies) {
      if (!e.active) continue;
      var dx = e.x - b.genX, dy = e.y - b.genY;
      var d = math.sqrt(dx * dx + dy * dy);
      // The whole body is kept out, not just the middle of it.
      final edge = b.generatorRadius + e.radius;
      if (d >= edge + b.generatorBurnReach) continue;
      if (d < 0.001) {
        dx = 0.7071;
        dy = -0.7071;
        d = 1;
      }
      final nx = dx / d, ny = dy / d;
      if (d < edge && e.knockbackScale > 0) {
        final push = math.min(edge - d, b.generatorPushSpeed * e.knockbackScale * dt);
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
