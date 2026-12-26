import 'dart:ui';

import '../../render3d/lights.dart';
import '../../render3d/scene3.dart';
import '../../rules/sim.dart';
import '../fx/light_mesh.dart';
import '../fx/moment.dart';
import '../fx/screen_fx.dart';
import '../fx/shots_fx.dart';
import '../fx/torch_fx.dart';
import '../fx/warnings_fx.dart';
import '../sim_view.dart';
import 'view_layer.dart';

/// Light and effects. Each part lives in its own file under `fx/`:
///
///  * [UpNepaMoment]: the UP NEPA! sequence, from the hush to the fade;
///  * [TorchFx]: the torch's cone of light in the air;
///  * [ShotsFx]: bolts of light, units and enemy sparks;
///  * [WarningsFx]: warnings on the ground before an attack;
///  * [ScreenFx]: soft rims round the screen that tell how the player is.
///
/// Light in the air is collected in a [LightMesh] and added to the picture
/// in one go, after the 3D scene.
class FxLayer extends ViewLayer {
  final UpNepaMoment moment = UpNepaMoment();
  final TorchFx torch = TorchFx();
  final ShotsFx shots = ShotsFx();
  final WarningsFx warnings = WarningsFx();
  final ScreenFx screen = ScreenFx();

  final LightMesh _air = LightMesh(3000);
  final LightMesh _top = LightMesh(260);

  @override
  void update(double dt, SimView v) {
    moment.update(dt, v);
    torch.update(dt, v);
    shots.update(dt, v);
    warnings.update(dt, v);
    screen.update(dt, v);
  }

  @override
  void event(SimEvent e, SimView v) {
    moment.event(e, v);
    torch.event(e, v);
    shots.event(e, v);
    screen.event(e, v);
  }

  @override
  void lights(Lights l, SimView v) {
    moment.lights(l, v);
    torch.lights(l, v);
    shots.lights(l, v);
  }

  @override
  void groundGlow(Canvas canvas, SimView v) {
    torch.groundGlow(canvas, v);
    shots.groundGlow(canvas, v);
    warnings.groundGlow(canvas, v);
    moment.groundGlow(canvas, v);
  }

  @override
  void build(Scene3 s, SimView v) {
    shots.build(s, v);
  }

  @override
  void glow(Canvas canvas, SimView v) {
    _air.begin();
    // The UP NEPA! moment goes in first: if the mesh ever fills up, it is a
    // bolt's tail that is dropped and never a piece of the wave of light.
    moment.glow(canvas, _air, v);
    torch.glow(_air, v);
    shots.glow(_air, v);
    _air.flush(canvas);
    screen.glow(canvas, v);
  }

  @override
  void overlay(Canvas canvas, SimView v) {
    _top.begin();
    shots.overlay(_top, v);
    moment.overlay(canvas, _top, v);
    _top.flush(canvas);
  }
}
