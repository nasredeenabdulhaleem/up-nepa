import 'package:shared_preferences/shared_preferences.dart';

/// The player's choices and best score, kept on the device.
///
/// If storage is blocked (private browsing, a locked-down browser) everything
/// still works; it is just forgotten when the page closes.
class Settings {
  bool music = true;
  bool sound = true;
  bool vibration = true;

  /// Less flashing and no screen shake.
  bool calm = false;

  /// Best score and most nights survived in one run.
  int best = 0;
  int bestNights = 0;

  /// True once the first-run teaching has been seen.
  bool taught = false;

  SharedPreferences? _store;

  Future<void> load() async {
    try {
      final s = await SharedPreferences.getInstance();
      _store = s;
      music = s.getBool('music') ?? music;
      sound = s.getBool('sound') ?? sound;
      vibration = s.getBool('vibration') ?? vibration;
      calm = s.getBool('calm') ?? calm;
      best = s.getInt('best') ?? best;
      bestNights = s.getInt('bestNights') ?? bestNights;
      taught = s.getBool('taught') ?? taught;
    } catch (_) {
      _store = null;
    }
  }

  /// Save everything. Safe to call often; failures are ignored.
  void save() {
    final s = _store;
    if (s == null) return;
    try {
      s.setBool('music', music);
      s.setBool('sound', sound);
      s.setBool('vibration', vibration);
      s.setBool('calm', calm);
      s.setInt('best', best);
      s.setInt('bestNights', bestNights);
      s.setBool('taught', taught);
    } catch (_) {}
  }

  /// Record a finished run. Returns true if it is a new best score.
  bool record(int score, int nights) {
    final isBest = score > best;
    if (isBest) best = score;
    if (nights > bestNights) bestNights = nights;
    save();
    return isBest;
  }
}
