import '../game/settings.dart';
import '../rules/sim.dart';

/// All sound and vibration. The game calls these at fixed points; nothing
/// here may ever throw or block, and the game must play the same with it
/// silent.
class GameAudio {
  GameAudio(this.settings);

  final Settings settings;

  /// Load sounds. Called once at start-up; must not make any noise.
  Future<void> load() async {}

  /// Called on the first press of Play. Browsers only allow sound after a
  /// press, so this is where sound may begin.
  void unlock() {}

  /// Called for every thing that happens in the rules.
  void event(SimEvent e, GameSim sim) {}

  /// Called every frame: music that grows, hum, crickets.
  void update(double dt, GameSim sim, {required bool paused}) {}

  /// Called when a setting changes, and when the app is hidden or shown.
  void refresh({bool hidden = false}) {}
}
