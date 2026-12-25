import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart';

import 'balance.dart';

/// Build label shown in the corner, set by CI with --dart-define=BUILD=...
const String buildLabel = String.fromEnvironment('BUILD', defaultValue: 'dev');

const Color nightBlue = Color(0xFF0B1030);
const Color compoundBlue = Color(0xFF141B4D);
const Color warmYellow = Color(0xFFFFD45A);

/// Phase 1: an empty game that proves the pipeline. One fixed-size compound,
/// one bulb that pulses, and the build label.
class UpNepaGame extends FlameGame {
  UpNepaGame()
      : super(
          camera: CameraComponent.withFixedResolution(
            width: worldWidth,
            height: worldHeight,
          ),
        );

  @override
  Color backgroundColor() => nightBlue;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    world.add(_Compound());
    world.add(_Bulb()..position = Vector2(worldWidth / 2, worldHeight * 0.42));
    world.add(
      TextComponent(
        text: 'UP NEPA!',
        anchor: Anchor.center,
        position: Vector2(worldWidth / 2, worldHeight * 0.26),
        textRenderer: TextPaint(
          style: const TextStyle(
            color: warmYellow,
            fontSize: 72,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
      ),
    );
    world.add(
      TextComponent(
        text: 'Phase 1: the pipeline works',
        anchor: Anchor.center,
        position: Vector2(worldWidth / 2, worldHeight * 0.58),
        textRenderer: TextPaint(
          style: const TextStyle(color: Color(0xFFB8C0FF), fontSize: 24),
        ),
      ),
    );
    world.add(
      TextComponent(
        text: 'build $buildLabel',
        anchor: Anchor.bottomCenter,
        position: Vector2(worldWidth / 2, worldHeight - 24),
        textRenderer: TextPaint(
          style: const TextStyle(color: Color(0x99B8C0FF), fontSize: 16),
        ),
      ),
    );
  }
}

class _Compound extends Component {
  final Paint _fill = Paint()..color = compoundBlue;
  final Paint _wall = Paint()
    ..color = const Color(0xFF2A3380)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6;

  @override
  void render(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 0, worldWidth, worldHeight);
    canvas.drawRect(rect, _fill);
    canvas.drawRect(rect.deflate(3), _wall);
  }
}

class _Bulb extends PositionComponent {
  double _time = 0;
  final Paint _glow = Paint();
  final Paint _core = Paint()..color = warmYellow;

  @override
  void update(double dt) => _time += dt;

  @override
  void render(Canvas canvas) {
    final pulse = 0.5 + 0.5 * math.sin(_time * 2.2);
    final radius = 90 + 30 * pulse;
    _glow.shader = ui.Gradient.radial(
      Offset.zero,
      radius,
      [warmYellow.withValues(alpha: 0.55), warmYellow.withValues(alpha: 0)],
    );
    canvas.drawCircle(Offset.zero, radius, _glow);
    canvas.drawCircle(Offset.zero, 22, _core);
  }
}
