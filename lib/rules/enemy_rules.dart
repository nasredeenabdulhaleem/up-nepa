/// Enemies other than the boss: how each kind moves and attacks, and which
/// ones come over the fence on which night.
library;

import 'dart:math' as math;

import '../game/balance.dart' as b;
import 'sim.dart';

class EnemyRules extends RulesModule {
  double _spawnTimer = 0;

  @override
  void reset(GameSim s) {
    _spawnTimer = 1.0;
  }

  @override
  void nightStart(GameSim s) {
    _spawnTimer = s.night == 1 ? 1.0 : 0.6;
  }

  double _spawnInterval(GameSim s) {
    final perNight = b.spawnInterval * math.pow(b.spawnIntervalNightFactor, s.night - 1);
    final ramp = 1 - (1 - b.spawnRampTo) * math.min(1.0, s.phaseTime / b.spawnRampTime);
    return math.max(b.spawnIntervalMin, perNight * ramp);
  }

  @override
  void update(GameSim s, double dt) {
    _spawnTimer -= dt;
    if (_spawnTimer > 0) return;
    _spawnTimer = _spawnInterval(s);
    spawnShade(s);
  }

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
    e
      ..radius = b.shadeRadius
      ..hp = b.shadeHp + b.shadeHpPerNight * (s.night - 1)
      ..speed = math.min(b.shadeSpeedMax, b.shadeSpeed + b.shadeSpeedPerNight * (s.night - 1));
    e.maxHp = e.hp;
    return e;
  }
}
