import 'dart:io' show Platform;

import 'audio_backend.dart';
import 'players_backend.dart';

/// On a phone or computer: the audio plugin. Under `flutter test` there is no
/// plugin (and touching it would fail the test), so tests get silence.
AudioBackend createBackend() =>
    Platform.environment.containsKey('FLUTTER_TEST') ? SilentBackend() : PlayersBackend();
