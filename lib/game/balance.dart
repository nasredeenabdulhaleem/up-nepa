/// Every tunable number in the game lives in this file.
///
/// Distances are in world units (the play area is 540 x 960), speeds in
/// units per second, times in seconds, angles in radians.
library;

import 'dart:math' as math;

// ── Play area ───────────────────────────────────────────────────────────────
/// The fixed play area. Every device sees exactly this, so scores are fair.
const double worldWidth = 540;
const double worldHeight = 960;

/// How close to the compound wall the player can walk.
const double wallMargin = 22;

/// The top strip is kept for the HUD; the player cannot walk under it.
const double hudHeight = 84;

/// Rules run at this fixed rate whatever the screen's frame rate is.
const double fixedStep = 1 / 120;

// ── Player ──────────────────────────────────────────────────────────────────
const double playerRadius = 15;
const double playerSpeed = 200;
const int playerHearts = 3;

/// Safe time after being hit.
const double hitSafetyTime = 1.3;

/// How hard an enemy is thrown back when it hits the player.
const double hitKnockback = 320;

// ── Torch ───────────────────────────────────────────────────────────────────
const double beamLength = 310;
const double beamHalfAngle = 30 * math.pi / 180;

/// How fast the torch turns when it aims by itself.
const double autoAimTurnRate = 7.5;

/// Seconds between light bolts.
const double fireInterval = 0.2;
const double boltSpeed = 620;
const double boltRadius = 5;
const double boltDamage = 1;
const double boltKnockback = 70;
const int maxBolts = 32;

// ── Shade ───────────────────────────────────────────────────────────────────
const double shadeRadius = 16;
const double shadeHp = 3;

/// Extra hit points per night after the first.
const double shadeHpPerNight = 0.34;
const double shadeSpeed = 50;
const double shadeSpeedPerNight = 6;
const double shadeSpeedMax = 110;

// ── Spawning ────────────────────────────────────────────────────────────────
/// Seconds between spawns at the start of night 1.
const double spawnInterval = 1.25;

/// Each night multiplies the interval by this.
const double spawnIntervalNightFactor = 0.9;
const double spawnIntervalMin = 0.3;

/// Within one night, spawning speeds up to this share of the interval…
const double spawnRampTo = 0.6;

/// …over this many seconds.
const double spawnRampTime = 45;

/// Enemies never spawn closer to the player than this.
const double spawnMinDistance = 240;

/// Most enemies alive at once on night 1, and how many more each night.
const int enemyCapBase = 10;
const int enemyCapPerNight = 3;

/// Hard limit, whatever the night.
const int maxEnemies = 48;

// ── Units and the meter ─────────────────────────────────────────────────────
/// Units needed to fill the meter on night 1, and how many more each night.
const int meterBase = 18;
const int meterPerNight = 7;

const double unitPickupRadius = 20;

/// Units fly to the player from this far away.
const double unitMagnetRadius = 95;
const double unitFlySpeed = 460;

/// Units vanish after this long on the ground.
const double unitLifetime = 14;
const int maxUnits = 64;

// ── UP NEPA! ────────────────────────────────────────────────────────────────
/// The hush before the light comes back.
const double silenceTime = 0.5;

/// How long the wave of light takes to cross the compound.
const double waveTime = 0.9;

/// Bright and safe time after the wave.
const double brightTime = 4.0;

/// How long the bulbs take to die, and in how many steps.
const double fadeTime = 2.0;
const int fadeSteps = 4;

// ── Score ───────────────────────────────────────────────────────────────────
const int scoreShade = 10;
const int scoreUnit = 2;

/// Multiplied by the night number when UP NEPA! happens.
const int scoreNight = 100;

// ── Look (numbers only; colours live with the drawing code) ─────────────────
/// How dark the night is. 1 is pitch black.
const double darkness = 0.93;

/// Radius of the faint glow around the player.
const double playerGlowRadius = 62;

/// Small lights that are always on: x, y, radius.
const List<List<double>> smallLights = [
  [70, 150, 70],
  [470, 880, 60],
];

/// Screen shake in world units, and how long it lasts.
const double shakeUpNepa = 7;
const double shakeUpNepaTime = 0.6;
const double shakeHit = 5;
const double shakeHitTime = 0.25;

// ── Battery (shared numbers; the rest are in the battery section below) ─────
/// With a flat battery the beam keeps this share of its length…
const double batteryMinLength = 0.5;

/// …and this share of its brightness. It never goes out.
const double batteryMinBrightness = 0.45;

// ── Upgrade choice ──────────────────────────────────────────────────────────
/// Bright time left after an upgrade is picked.
const double afterPickTime = 1.2;

// ── Touch controls ──────────────────────────────────────────────────────────
/// Drag this far (screen points) for full speed.
const double stickRadius = 56;

/// The aim thumb must move this far before it takes over the aim.
const double aimDeadZone = 10;

// ════════════════════════════════════════════════════════════════════════════
// ENEMIES: Mosquitoes, Creeper, Big Shade, Wire Snake, and which nights they
// appear on.
// ════════════════════════════════════════════════════════════════════════════

// (enemy numbers go here)


// ════════════════════════════════════════════════════════════════════════════
// BOSS: The Transformer.
// ════════════════════════════════════════════════════════════════════════════

/// The boss ends this night, and comes back every so many nights after.
const int bossFirstNight = 5;
const int bossEvery = 5;

const double bossRadius = 46;
const double bossHp = 110;

/// Each return (night 10, 15, …) adds this share of the first hit points.
const double bossHpPerReturn = 0.6;
const int bossScore = 1500;

/// Below this share of its hit points it gets angry.
const double bossAngryShare = 0.5;

/// The entrance: it comes down from the top fence and cannot hurt or be hurt.
const double bossEnterTime = 2.0;
const double bossHomeX = worldWidth / 2;
const double bossHomeY = 260;

/// The warning circle where it lands is this much wider than the boss.
const double bossLandMargin = 14;

/// It wanders inside this band of the upper compound (centre of the boss).
const double bossZoneTop = 215;
const double bossZoneBottom = 430;
const double bossSpeed = 38;
const double bossAngrySpeedFactor = 1.5;

/// It picks a new spot at least this often, within this far (sideways) of
/// the player.
const double bossWanderTime = 4.0;
const double bossWanderSpread = 260;

/// Free time between attacks, when the player can shoot in peace.
const double bossPause = 1.7;
const double bossAngryPauseFactor = 0.6;

/// Each return multiplies the pause by this, down to the minimum.
const double bossReturnPauseFactor = 0.85;
const double bossPauseMin = 0.55;

/// Ground slam: warning circles at and near the player.
const double bossSlamWarn = 1.15;
const double bossSlamWarnAngry = 0.95;
const double bossSlamRadius = 76;
const int bossSlamCircles = 2;
const int bossSlamCirclesAngry = 3;
const int bossSlamMaxCircles = 3;

/// The extra circles land this far from the player.
const double bossSlamSpreadMin = 95;
const double bossSlamSpreadMax = 165;

/// How long the squash after a slam is drawn.
const double bossSlamSquashTime = 0.3;

/// Sparks: a wind-up, then rings thrown outwards.
const double bossSparkWarn = 0.95;
const int bossSparkCount = 9;
const int bossSparkAngryExtra = 2;
const int bossSparkPerReturn = 1;
const int bossSparkMax = 14;

/// Rings per attack, and the gap between them.
const int bossSparkVolleys = 1;
const int bossSparkVolleysAngry = 2;
const double bossSparkVolleyGap = 0.55;
const double bossSparkSpeed = 115;
const double bossSparkLife = 6.5;
const double bossSparkRadius = 7;

/// Summon: Shades over the fence.
const double bossSummonWarn = 0.85;
const int bossSummonCount = 2;
const int bossSummonAngryExtra = 1;
const int bossSummonMax = 4;

/// Most summoned Shades alive at once.
const int bossSummonMaxAlive = 5;

/// Look: the pool of light around the boss.
const double bossLightRadius = 120;


// ════════════════════════════════════════════════════════════════════════════
// UPGRADES
// ════════════════════════════════════════════════════════════════════════════

// (upgrade numbers go here)


// ════════════════════════════════════════════════════════════════════════════
// BATTERY, PICKUPS AND THE GENERATOR
// ════════════════════════════════════════════════════════════════════════════

// (battery, pickup and generator numbers go here)


// ════════════════════════════════════════════════════════════════════════════
// DEBUG DISPLAY
// ════════════════════════════════════════════════════════════════════════════

// (debug display numbers go here)
