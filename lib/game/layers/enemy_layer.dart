import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/enemy_rules.dart';
import '../../rules/sim.dart';
import '../actors/actor_math.dart';
import '../actors/enemy_models.dart';
import '../actors/enemy_vis.dart';
import '../balance.dart' as b;
import '../sim_view.dart';
import 'view_layer.dart';

const Color _shadow = Color(0x30000010);
const Color _shadowCore = Color(0x38000010);
const Color _longShadow = Color(0x34000010);
const Color _bigShadeRing = Color(0xFFC9B3FF);
const Color _bigShadeRingBack = Color(0x50C9B3FF);

/// The Creeper's warning ring at nine strengths, made once.
final List<Color> _creeperWarn = List.generate(9, (i) => Color.fromRGBO(255, 154, 61, 0.35 + 0.6 * i / 8));

const Color _smoke = Color(0xFF2A1A55);
const Color _wisp = Color(0xAA8F7BD0);
const Color _smokeSnake = Color(0xFF3A3440);
const Color _bitsShade = Color(0xFFB79CFF);
const Color _bitsMosquito = Color(0xFFBFEFD0);
const Color _bitsCreeper = Color(0xFFFF6F86);
const Color _bitsSnake = Color(0xFFFFB45A);
const Color _spark = Color(0xFFFFE96B);
const Color _popWhite = Color(0xFFFFFFFF);
const Color _popWhiteClear = Color(0x00FFFFFF);
const Color _lightBits = Color(0xFFFFF1B0);
const Color _popWarm = Color(0xFFFFF1B0);
const Color _popWarmClear = Color(0x00FFD45A);
const Color _stoneDust = Color(0xFFD5DAF0);
const Color _dust = Color(0xFF8A93B8);
const Color _sweat = Color(0xFF9AD8FF);

/// Draws every enemy except the boss.
///
/// Each kind has its own outline and its own way of moving so it reads at a
/// glance (see [EnemyModels]). In the dark an enemy is a faint shape with a
/// pair of glowing eyes; in light it shows its colours and cowers in the
/// beam. This layer also notices enemies arriving, dying and getting away
/// (the rules' events carry no position) and plays those moments.
class EnemyLayer extends ViewLayer {
  final EnemyTracker _tracker = EnemyTracker();
  final EnemyModels _models = EnemyModels();
  final math.Random _random = math.Random(5);

  /// Enemies that just ran off: they are drawn a little longer, leaping the
  /// fence, although the rules have already let them go.
  final List<EnemyVis> _ghosts = List.generate(10, (i) => EnemyVis(100 + i));
  static const double _ghostTime = 0.5;

  // Soft flashes where enemies were destroyed: x, y, z, size, age, life,
  // and 1 for the warm kind (dissolved by the wave).
  static const int _maxPops = 48;
  final Float32List _pops = Float32List(_maxPops * 7);
  int _nextPop = 0;

  void _pop(double x, double y, double z, double size, double life, bool warm) {
    final i = _nextPop * 7;
    _nextPop = (_nextPop + 1) % _maxPops;
    _pops[i] = x;
    _pops[i + 1] = y;
    _pops[i + 2] = z;
    _pops[i + 3] = size;
    _pops[i + 4] = 0;
    _pops[i + 5] = life;
    _pops[i + 6] = warm ? 1 : 0;
  }

  late final void Function(EnemyVis v, Gone how) _onGone = _gone;
  SimView? _view;

  double _rand(double spread) => (_random.nextDouble() - 0.5) * 2 * spread;

  @override
  void event(SimEvent e, SimView v) {
    // Anything still here when a night begins was taken away by the rules,
    // not destroyed: no puffs for it, however late this frame comes.
    if (e == SimEvent.nightStart) _tracker.clear();
  }

  @override
  void update(double dt, SimView v) {
    _view = v;
    _tracker.update(v.sim, dt, _onGone);
    for (final e in _tracker.vis) {
      if (e.active) _emit(v, e, dt);
    }
    for (var i = 0; i < _maxPops * 7; i += 7) {
      if (_pops[i + 5] > 0) _pops[i + 4] += dt;
    }
    for (final g in _ghosts) {
      if (!g.active) continue;
      g
        ..age = g.age + dt
        ..x = g.x + g.vx * dt
        ..y = g.y + g.vy * dt
        ..hopSpeed = g.hopSpeed - 1300 * dt
        ..hop = g.hop + g.hopSpeed * dt
        ..puff = g.puff + dt
        ..alpha = ((_ghostTime - g.puff) / 0.2).clamp(0.0, 1.0);
      if (g.puff >= _ghostTime) g.active = false;
    }
  }

  /// Smoke off an enemy caught in the beam, dust behind a rushing Creeper,
  /// sweat off one that is running away, sparks off a dashing snake.
  void _emit(SimView v, EnemyVis e, double dt) {
    final fx = v.fx;
    final z = e.lift;
    if (e.changed) {
      if (e.kind == EnemyKind.creeper && e.state == EnemyRules.creeperFrozen && e.flee <= 0) {
        // Turned to stone with a crack.
        e.squashSpeed -= 6;
        fx.burst(e.x, e.y, z + 8, 5, _stoneDust, speed: 70, up: 60, life: 0.35, size: 2.6, glow: 0.3);
      } else if (e.kind == EnemyKind.wireSnake && e.state == EnemyRules.snakeDash) {
        fx.burst(e.x, e.y, z + 6, 8, _spark, speed: 150, up: 90, life: 0.3, size: 3);
      }
    }
    e.puff -= dt;
    if (e.puff > 0) return;
    if (e.flee > 0) {
      e.puff = 0.1;
      fx.add(e.x, e.y, z + e.radius * 2.1, _rand(45), _rand(45), 80, _sweat, life: 0.4, size: 2.6, glow: 0.6);
      return;
    }
    switch (e.kind) {
      case EnemyKind.creeper:
        if (e.state == EnemyRules.creeperRush && e.speed > 80) {
          e.puff = 0.07;
          fx.add(
            e.x + _rand(5),
            e.y + _rand(5),
            z + 2,
            -e.vx * 0.15,
            -e.vy * 0.15,
            25,
            _dust,
            life: 0.35,
            size: 3.6,
            gravity: -10,
            glow: 0.12,
          );
        }
      case EnemyKind.wireSnake:
        if (e.state == EnemyRules.snakeDash) {
          e.puff = 0.03;
          fx.add(e.x, e.y, z + 5, _rand(70), _rand(70), 60, _spark, life: 0.3, size: 2.6);
        } else if (e.state == EnemyRules.snakeRest) {
          e.puff = 0.22;
          fx.add(e.x, e.y, z + 8, _rand(8), _rand(8), 30, _smokeSnake, life: 0.6, size: 3.6, gravity: -40, glow: 0.2);
        } else if (e.suffer > 0.5) {
          _smokeOff(v, e);
        }
      case EnemyKind.mosquito:
        break;
      default:
        if (e.suffer > 0.5) _smokeOff(v, e);
    }
  }

  void _smokeOff(SimView v, EnemyVis e) {
    e.puff = 0.09 + _random.nextDouble() * 0.08;
    v.fx.add(
      e.x + _rand(e.radius * 0.6),
      e.y + _rand(e.radius * 0.6),
      e.lift + e.radius * 2.3 * actorScale,
      _rand(16),
      _rand(16),
      70,
      _wisp,
      life: 0.5,
      size: 2.4 + e.radius * 0.1,
      gravity: -60,
      drag: 2,
      glow: 0.3,
    );
  }

  void _gone(EnemyVis e, Gone how) {
    final v = _view;
    if (v == null) return;
    final fx = v.fx;
    final r = e.radius * actorScale, z = e.lift + r;
    switch (how) {
      case Gone.cleared:
        break;
      case Gone.fled:
        // It leaps the fence: keep drawing it for a moment.
        for (final g in _ghosts) {
          if (g.active) continue;
          g.copyFrom(e);
          g
            ..vx = math.cos(e.angle) * b.bossScareSpeed
            ..vy = math.sin(e.angle) * b.bossScareSpeed
            ..hopSpeed = 520
            ..puff = 0
            ..flee = 1;
          break;
        }
      case Gone.byLight:
        // Dissolves into light: warm bits that float up.
        final n = e.kind == EnemyKind.mosquito ? 2 : (e.kind == EnemyKind.bigShade ? 10 : 5);
        fx.burst(
          e.x,
          e.y,
          z,
          n,
          _lightBits,
          speed: 45,
          up: 110,
          life: 0.75,
          size: 2.5 + r * 0.14,
          gravity: -170,
          drag: 2.2,
          spread: r,
        );
        _pop(e.x, e.y, z, r * 2.6, 0.45, true);
      case Gone.killed:
        // Poof: dark smoke, bright bits and one quick pop of white.
        final big = e.kind == EnemyKind.bigShade;
        final tiny = e.kind == EnemyKind.mosquito;
        final bits = switch (e.kind) {
          EnemyKind.mosquito => _bitsMosquito,
          EnemyKind.creeper => _bitsCreeper,
          EnemyKind.wireSnake => _bitsSnake,
          _ => _bitsShade,
        };
        fx.burst(
          e.x,
          e.y,
          z,
          tiny ? 2 : (big ? 16 : 7),
          e.kind == EnemyKind.wireSnake ? _smokeSnake : _smoke,
          speed: big ? 110 : 70,
          up: 60,
          life: big ? 0.8 : 0.55,
          size: big ? 11 : 3 + r * 0.3,
          gravity: -40,
          drag: 3,
          glow: 0.35,
          spread: r * 0.5,
        );
        fx.burst(
          e.x,
          e.y,
          z,
          tiny ? 3 : (big ? 16 : 6),
          bits,
          speed: big ? 260 : 170,
          up: big ? 220 : 150,
          life: big ? 0.6 : 0.45,
          size: big ? 5 : 3.5,
        );
        if (e.kind == EnemyKind.wireSnake) {
          fx.burst(e.x, e.y, z, 6, _spark, speed: 220, up: 160, life: 0.35, size: 2.6);
        }
        _pop(e.x, e.y, z, r * (big ? 2.4 : 2), big ? 0.26 : 0.18, false);
        if (big) v.punchIn(0.25);
    }
  }

  @override
  void lights(Lights l, SimView v) {
    // A sparking snake lights itself up.
    for (final e in _tracker.vis) {
      if (!e.active || e.kind != EnemyKind.wireSnake || e.flee > 0) continue;
      if (e.state == EnemyRules.snakeWarn) {
        l.point(e.x, e.y, v.settings.calm ? 44 : 40 + math.sin(v.time * 40) * 6);
      } else if (e.state == EnemyRules.snakeDash) {
        l.point(e.x, e.y, 34, 0.7);
      }
    }
  }

  /// Shadows: a soft round one under everybody, and a long one stretching
  /// away from the torch for those standing in its beam.
  @override
  void ground(Canvas canvas, SimView v) {
    final sim = v.sim;
    final night = v.dark > 0.3;
    for (final e in _tracker.vis) {
      if (!e.active) continue;
      final lift = e.lift;
      if (lift > 30) continue;
      final at = Offset(e.x, e.y + e.offY);
      if (e.kind == EnemyKind.mosquito) {
        // Small and faint: it is up in the air.
        v.fill.color = _shadow;
        canvas.drawCircle(at, 5.5, v.fill);
        continue;
      }
      final r = e.radius * actorScale * e.grow * (e.kind == EnemyKind.creeper ? 1.25 : 0.95) * (1 - lift / 60);
      if (night && e.inBeam && lift < 4) {
        final dx = e.x - sim.px, dy = e.y - sim.py;
        final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
        final length = e.radius * actorScale * (e.kind == EnemyKind.creeper ? 1.6 : 3.2);
        v.stroke
          ..color = _longShadow
          ..strokeWidth = r * 1.5
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(at, Offset(at.dx + dx / d * length, at.dy + dy / d * length), v.stroke);
        v.stroke.strokeCap = StrokeCap.butt;
      }
      v.fill.color = _shadow;
      canvas.drawCircle(at, r, v.fill);
      v.fill.color = _shadowCore;
      canvas.drawCircle(at, r * 0.65, v.fill);
    }
  }

  /// Marks on the ground that show in the dark too: the Big Shade's ring of
  /// hit points, and the ring that closes on a Creeper about to rush.
  @override
  void groundGlow(Canvas canvas, SimView v) {
    for (final e in _tracker.vis) {
      if (!e.active || e.flee > 0 || e.lift > 30) continue;
      if (e.kind == EnemyKind.bigShade) {
        final at = Offset(e.x, e.y + e.offY);
        final radius = e.radius * actorScale + 7;
        v.stroke
          ..color = _bigShadeRingBack
          ..strokeWidth = 3.5;
        canvas.drawCircle(at, radius, v.stroke);
        v.stroke.color = _bigShadeRing;
        final ring = Rect.fromCircle(center: at, radius: radius);
        canvas.drawArc(ring, -math.pi / 2, 2 * math.pi * e.hpShare, false, v.stroke);
      } else if (e.kind == EnemyKind.creeper && e.state == EnemyRules.creeperTell) {
        // Wide and faint at first, tight and bright when it goes.
        final wind = 1 - (e.timer / b.creeperTellTime).clamp(0.0, 1.0);
        v.stroke
          ..color = _creeperWarn[(wind * 8).round()]
          ..strokeWidth = 2.5 + 1.5 * wind;
        canvas.drawCircle(Offset(e.x, e.y), e.radius * actorScale * (2.5 - 1.2 * wind), v.stroke);
      }
    }
  }

  @override
  void build(Scene3 s, SimView v) {
    _models
      ..time = v.time
      ..calm = v.settings.calm
      ..torchX = v.sim.px
      ..torchY = v.sim.py;
    for (final e in _tracker.vis) {
      if (e.active) _models.draw(s, e);
    }
    for (final g in _ghosts) {
      if (g.active) _models.draw(s, g);
    }
    // Flashes: a soft ball of light that swells and fades.
    s
      ..resetMaterial()
      ..glow = 1;
    for (var i = 0; i < _maxPops * 7; i += 7) {
      final life = _pops[i + 5];
      if (life <= 0) continue;
      final t = _pops[i + 4] / life;
      if (t >= 1) {
        _pops[i + 5] = 0;
        continue;
      }
      final warm = _pops[i + 6] > 0;
      s.alpha = (1 - t) * (1 - t) * (v.settings.calm ? 0.6 : 0.95);
      s.disc(
        _pops[i],
        _pops[i + 1],
        _pops[i + 2],
        _pops[i + 3] * (0.45 + 0.55 * math.sqrt(t)),
        warm ? _popWarm : _popWhite,
        edge: warm ? _popWarmClear : _popWhiteClear,
        sides: 10,
      );
    }
    s.resetMaterial();
  }
}
