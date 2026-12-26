/// Building with `--dart-define=AUDIO_TEST=true` lets a machine check the
/// sound: it starts without waiting for a press, and prints once a second
/// what the audio engine is doing. Never set in a real build.
const bool audioTest = bool.fromEnvironment('AUDIO_TEST');
