import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../render3d/camera3.dart';
import '../render3d/lights.dart';
import '../render3d/particles.dart';
import '../render3d/scene3.dart';
import '../rules/sim.dart';
import 'balance.dart' as b;
import 'layers/boss_layer.dart';
import 'layers/debug_layer.dart';
import 'layers/enemy_layer.dart';
import 'layers/fx_layer.dart';
import 'layers/item_layer.dart';
import 'layers/player_layer.dart';
import 'layers/ui_layer.dart';
import 'layers/upgrade_layer.dart';
import 'layers/view_layer.dart';
import 'layers/world_layer.dart';
import 'settings.dart';
import 'theme.dart' as theme;
import 'up_nepa_game.dart';

export 'theme.dart';

/// Draws the whole game from the state of the [GameSim], in 3D.
///
/// This class is only the order of work; everything that is drawn lives in a
/// layer (see [ViewLayer] for the steps of a frame). The picture is:
///
///  1. the ground, drawn flat through the camera's ground transform;
///  2. the darkness: one offscreen sheet with a soft hole for every light;
///  3. the 3D scene: flat-shaded models, each lit by the same lights;
///  4. glows, then the HUD and menus in plain screen space.
///
/// The strip just below the HUD (design y 84 to 150) is laid out like this,
/// and every layer keeps to it:
///  * y 90 to 110, left: the row of owned upgrades (upgrade layer).
///  * y 90 to 110, right: first-time hints about items (item layer).
///  * y 114 to 150, centre: the boss's name and health bar (boss layer), or,
///    when there is no boss, one short line from the interface layer.
class SimView extends Component with HasGameReference<UpNepaGame> {
  GameSim get sim => game.sim;
  Settings get settings => game.settings;

  final Camera3 cam = Camera3();
  final Lights lightList = Lights();
  late final Scene3 scene = Scene3(cam, lightList);

  /// Little flying bits any layer may throw: `v.fx.burst(...)`.
  final Particles fx = Particles();

  /// Drawn in this order. Taps are offered in the reverse order.
  final List<ViewLayer> layers = [
    WorldLayer(),
    // The interface comes early so that its HUD strip and screens sit under
    // the other layers' gauges, cards and panels.
    UiLayer(),
    ItemLayer(),
    EnemyLayer(),
    BossLayer(),
    PlayerLayer(),
    UpgradeLayer(),
    FxLayer(),
    DebugLayer(),
  ];

  /// HUD regions, in design units. The meter is drawn by the interface
  /// layer; the battery gauge by the item layer.
  static const Rect meterBar = Rect.fromLTWH(16, 50, 390, 22);
  static const Rect batteryBar = Rect.fromLTWH(418, 50, 106, 22);

  /// Where the centre line of the strip below the HUD goes (see above).
  static const double stripLineY = 130;

  /// The 540 x 960 design box.
  static const Rect box = Rect.fromLTWH(0, 0, b.worldWidth, b.worldHeight);

  /// The part of the screen that can be seen, in design units. It always
  /// holds [box]; on a wide or long screen it is bigger.
  Rect screen = box;

  // How design units map to real pixels.
  double _fitScale = 1, _fitX = 0, _fitY = 0;

  /// Paints for any layer to borrow. Set what you need before each use.
  final Paint fill = Paint();
  final Paint stroke = Paint()..style = PaintingStyle.stroke;
  final Paint cutPaint = Paint()..blendMode = BlendMode.dstOut;

  TextPaint get hudText => theme.hudText;
  TextPaint get smallText => theme.smallText;
  TextPaint get bigText => theme.bigText;
  TextPaint get titleText => theme.titleText;
  TextPaint get wideText => theme.wideText;

  final ui.Shader _unitCut = ui.Gradient.radial(
    Offset.zero,
    1,
    const [Color(0xD9000000), Color(0x00000000)],
  );

  /// Seconds since start-up, for animation. Keeps running while paused.
  double time = 0;

  /// The camera's base settings; effects change [Camera3.zoom] and friends
  /// for a moment and they ease back to these.
  double punch = 0;

  /// Older way to open a soft round hole in the darkness. Only valid inside
  /// [ViewLayer.cut]; new code adds a light in [ViewLayer.lights] instead.
  void cutLight(Canvas canvas, double x, double y, double radius) {
    cutPaint.shader = _unitCut;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(radius);
    canvas.drawCircle(Offset.zero, 1, cutPaint);
    canvas.restore();
    cutPaint.shader = null;
  }

  /// How much of the huge UP NEPA!'s screen shake is drawn.
  static const double hugeShakeShare = 0.7;

  /// The last part of the wave, in seconds, over which the night lifts.
  static const double waveDawn = 0.3;

  /// How dark the night is right now, 0 to 1.
  double get dark {
    switch (sim.phase) {
      case Phase.bright:
        return 0;
      case Phase.fading:
        // The bulbs die one by one, so the dark comes back in steps.
        final step = (sim.phaseTime / b.fadeTime * b.fadeSteps).floor().clamp(0, b.fadeSteps);
        return b.darkness * step / b.fadeSteps;
      case Phase.silence:
        return math.min(0.98, b.darkness + 0.04);
      case Phase.wave:
        // The wave only reaches so far: as it ends, the night beyond it lifts
        // too, so nothing is left to pop into daylight when the light is on.
        final left = (b.waveTime - sim.phaseTime) / waveDawn;
        if (left >= 1) return b.darkness;
        if (left <= 0) return 0;
        return b.darkness * left * left * (3 - 2 * left);
      default:
        return b.darkness;
    }
  }

  /// How much of the mains light is on, 0 (night) to 1 (UP NEPA!). Bulbs,
  /// windows and street lamps follow this.
  double get power => (1 - dark / b.darkness).clamp(0.0, 1.0);

  /// Make the picture jump towards the viewer and settle back: [amount] 1 is
  /// a big moment. Does nothing when the player asked for calm.
  void punchIn(double amount) {
    if (settings.calm) return;
    punch = math.max(punch, amount);
  }

  void _fit() {
    final size = game.size;
    if (size.x <= 0 || size.y <= 0) return;
    _fitScale = math.min(size.x / b.worldWidth, size.y / b.worldHeight);
    _fitX = (size.x - b.worldWidth * _fitScale) / 2;
    _fitY = (size.y - b.worldHeight * _fitScale) / 2;
    screen = Rect.fromLTWH(-_fitX / _fitScale, -_fitY / _fitScale, size.x / _fitScale, size.y / _fitScale);
  }

  /// A real screen position in design units.
  Offset toDesign(Offset real) {
    _fit();
    return Offset((real.dx - _fitX) / _fitScale, (real.dy - _fitY) / _fitScale);
  }

  /// The ground point under a real screen position.
  Offset groundAt(Offset real) {
    final d = toDesign(real);
    cam.unproject(d.dx, d.dy);
    return Offset(cam.gx, cam.gy);
  }

  @override
  void update(double dt) {
    // A long frame (a hidden tab coming back) must not fling animations
    // ahead of the rules, which drop the same gap.
    if (dt > 0.1) dt = 0.1;
    time += dt;
    punch = math.max(0, punch - dt * 2.2);
    fx.update(dt);
    for (final l in layers) {
      l.update(dt, this);
    }
  }

  void event(SimEvent e) {
    for (final l in layers) {
      l.event(e, this);
    }
  }

  @override
  void render(Canvas canvas) {
    _fit();
    canvas.save();
    canvas.translate(_fitX, _fitY);
    canvas.scale(_fitScale);

    var shake = settings.calm ? Offset.zero : game.shakeOffset;
    // The shake of the huge UP NEPA! (after the boss) is a long, strong one:
    // it is drawn a little smaller than the rules' number.
    if (sim.hugeUpNepa && (sim.phase == Phase.wave || sim.phase == Phase.bright)) shake *= hugeShakeShare;
    cam
      ..shakeX = shake.dx
      ..shakeY = shake.dy
      ..zoom = 1 + 0.06 * punch * punch
      ..update();

    lightList.clear();
    lightList.dark = dark;
    for (final l in layers) {
      l.lights(lightList, this);
    }

    for (final l in layers) {
      l.backdrop(canvas, this);
    }

    canvas.save();
    canvas.transform(cam.groundMatrix);
    for (final l in layers) {
      l.ground(canvas, this);
    }
    canvas.restore();

    lightList.cutSheet(canvas, cam, screen, _legacyCuts);

    canvas.save();
    canvas.transform(cam.groundMatrix);
    for (final l in layers) {
      l.groundGlow(canvas, this);
    }
    canvas.restore();

    scene.begin();
    for (final l in layers) {
      scene.resetMaterial();
      l.build(scene, this);
    }
    fx.build(scene);
    scene.flush(canvas);

    for (final l in layers) {
      l.glow(canvas, this);
    }
    for (final l in layers) {
      l.hud(canvas, this);
    }
    for (final l in layers) {
      l.overlay(canvas, this);
    }
    canvas.restore();
  }

  void _legacyCuts(Canvas canvas) {
    for (final l in layers) {
      l.cut(canvas, this);
    }
  }
}
