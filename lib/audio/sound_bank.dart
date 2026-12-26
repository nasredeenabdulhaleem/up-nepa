/// The list of every sound file and how it is used. The files are made by
/// `tool/make_audio.py`; their loudness against each other is set there, so
/// most volumes here are 1.
library;

/// Short sounds that play once.
enum Sfx {
  bolt(['bolt_0.wav', 'bolt_1.wav', 'bolt_2.wav'], gap: 0.09, pitch: 0.04, soften: 0.2),
  hit(['hit.wav'], gap: 0.07, pitch: 0.06, soften: 0.25),
  kill(['kill_0.wav', 'kill_1.wav', 'kill_2.wav', 'kill_3.wav'], gap: 0.06, pitch: 0.03, soften: 0.15),
  pickup(
    [
      'pickup_0.wav', 'pickup_1.wav', 'pickup_2.wav', 'pickup_3.wav', //
      'pickup_4.wav', 'pickup_5.wav', 'pickup_6.wav', 'pickup_7.wav',
    ],
    gap: 0.05,
  ),
  split(['split.wav'], gap: 0.1, pitch: 0.05),
  warn(['warn.wav'], gap: 0.12),
  click(['click.wav'], gap: 0.04),
  block(['block.wav'], gap: 0.12, pitch: 0.03),
  hurt(['hurt.wav'], gap: 0.2),
  bossSpark(['boss_spark.wav'], gap: 0.12, pitch: 0.06, soften: 0.2),
  meterFull(['meter_full.wav']),
  dash(['dash.mp3'], gap: 0.15, pitch: 0.05),
  battery(['battery.mp3'], gap: 0.2),
  fuel(['fuel.mp3'], gap: 0.2),
  heal(['heal.mp3'], gap: 0.2),
  upgrade(['upgrade.mp3'], gap: 0.2),
  genStart(['gen_start.mp3'], gap: 0.5),
  genStop(['gen_stop.mp3'], gap: 0.5),
  bossArrive(['boss_arrive.mp3'], gap: 1),
  bossSlam(['boss_slam.mp3'], gap: 0.25, pitch: 0.03),
  bossSummon(['boss_summon.mp3'], gap: 0.4),
  bossDead(['boss_dead.mp3'], gap: 1),
  flicker(['flicker.mp3'], gap: 0.5),
  lightsOut(['lights_out.mp3'], gap: 0.5),
  gameOver(['game_over.mp3'], gap: 1),

  /// The crowd's shout. The owner replaces this file with a real recording.
  upNepa(['up_nepa.mp3'], gap: 1);

  const Sfx(this.files, {this.gap = 0, this.pitch = 0, this.soften = 0});

  /// One file, or several that take turns or climb in pitch.
  final List<String> files;

  /// The shortest time between two plays, in seconds. Anything sooner is
  /// dropped, so fast events never pile up into noise.
  final double gap;

  /// How far the pitch may wander at random each play (0.04 is 4%).
  final double pitch;

  /// How much quieter a play may randomly be (0.2 is up to 20% quieter).
  final double soften;
}

/// Sounds that run round and round. The first six are the music: five layers
/// of the night groove with exactly the same length, and the bright mix.
enum Loop {
  bed('music_bed.mp3', music: true),
  perc('music_perc.mp3', music: true),
  bass('music_bass.mp3', music: true),
  guitar('music_guitar.mp3', music: true),
  boss('music_boss.mp3', music: true),
  bright('music_bright.mp3', music: true),
  crickets('crickets.mp3', seconds: 8),
  hum('gen_loop.mp3', seconds: 2),
  mosquito('mosquito.mp3', seconds: 2);

  const Loop(this.file, {this.music = false, this.seconds = 16.56});

  final String file;

  /// Music obeys the music setting; the rest obey the sound setting.
  final bool music;

  /// The true length of the loop. A player that does not skip the padding an
  /// MP3 carries at its ends can use this to loop the right stretch.
  final double seconds;

  /// The night layers. They are always started and stopped together, so they
  /// stay in step.
  static const List<Loop> night = [bed, perc, bass, guitar, boss];
}

/// Where the files are, inside the app's assets.
const String audioFolder = 'assets/audio/';
