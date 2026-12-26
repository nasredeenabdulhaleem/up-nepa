import 'dart:ui';

/// Where every button and panel of the interface sits, in the 540 x 960
/// design box. Kept apart from the drawing so it can be checked by tests.
abstract final class UiLayout {
  static const Rect box = Rect.fromLTWH(0, 0, 540, 960);

  /// The smallest height of anything meant to be pressed.
  static const double minTouch = 56;

  // ── Start screen ──────────────────────────────────────────────────────────
  static const Rect play = Rect.fromLTWH(110, 700, 320, 100);
  static const Rect gear = Rect.fromLTWH(464, 18, 60, 60);

  /// A press this close to the small gear still counts as the gear, not as
  /// "tap anywhere to play".
  static const double gearReach = 20;

  // ── Pause screen ──────────────────────────────────────────────────────────
  static const Rect pauseCard = Rect.fromLTWH(60, 262, 420, 400);
  static const Rect carryOn = Rect.fromLTWH(100, 386, 340, 100);
  static const Rect pauseSettings = Rect.fromLTWH(120, 530, 300, 76);

  // ── Settings panel ────────────────────────────────────────────────────────
  static const int settingsRows = 4;
  static const Rect settingsCard = Rect.fromLTWH(36, 168, 468, 600);

  /// The whole row is the touch target; the switch sits at its right end.
  static Rect settingsRow(int i) => Rect.fromLTWH(56, 262 + i * 86.0, 428, 76);
  static Rect settingsSwitch(int i) => Rect.fromLTWH(382, 262 + i * 86.0 + 16, 88, 44);
  static const Rect done = Rect.fromLTWH(140, 646, 260, 76);

  // ── Game over ─────────────────────────────────────────────────────────────
  static const Rect resultsCard = Rect.fromLTWH(50, 190, 440, 416);
  static const Rect playAgain = Rect.fromLTWH(90, 654, 360, 100);
  static const Rect share = Rect.fromLTWH(106, 796, 240, 68);

  /// The way to the settings after a run, beside Share.
  static const Rect resultsGear = Rect.fromLTWH(366, 796, 68, 68);
}
