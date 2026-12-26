import 'sound_bank.dart';

/// Short buzzes of the phone.
enum Buzz { light, medium, heavy, long }

/// The thing that actually makes noise. The game talks only to this, so the
/// rest of the sound code never touches a plugin and can be tested.
///
/// Rules for every implementation: no method may throw, none may wait for
/// anything, and a call that cannot be carried out is simply dropped.
abstract class AudioBackend {
  /// Fetch and prepare every sound, in the background. Silent.
  Future<void> load();

  /// The player has pressed Play: sound is now allowed (browsers insist).
  void unlock();

  /// Play [sound]'s file number [file] once. [rate] 1 is normal pitch.
  void play(Sfx sound, int file, double volume, double rate);

  /// Cut off every short sound that is still ringing.
  void stopShots();

  /// Start or stop a group of loops together. [restart] starts them from the
  /// beginning; otherwise they carry on from where they were stopped.
  void run(List<Loop> loops, {required bool on, bool restart = false});

  void volume(Loop loop, double volume);

  /// The tab or app went out of sight (or came back).
  void hidden(bool hidden);

  void buzz(Buzz kind);

  /// One line about what is coming out right now, for automated checks.
  String probe() => '';
}

/// Makes no sound at all. Used where there is no audio (tests), and as what
/// is left when the real thing fails.
class SilentBackend extends AudioBackend {
  @override
  Future<void> load() async {}

  @override
  void unlock() {}

  @override
  void play(Sfx sound, int file, double volume, double rate) {}

  @override
  void stopShots() {}

  @override
  void run(List<Loop> loops, {required bool on, bool restart = false}) {}

  @override
  void volume(Loop loop, double volume) {}

  @override
  void hidden(bool hidden) {}

  @override
  void buzz(Buzz kind) {}
}
