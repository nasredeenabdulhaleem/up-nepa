import 'audio_backend.dart';
import 'players_backend.dart';
import 'web_audio_backend.dart';

/// In a browser: its own Web Audio engine when it has one (every current
/// browser does), which loops without a gap and keeps the music layers
/// exactly in step. Otherwise the audio plugin.
AudioBackend createBackend() => WebAudioBackend.supported ? WebAudioBackend() : PlayersBackend();
