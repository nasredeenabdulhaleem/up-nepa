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

/// How hard an enemy is thrown back when it hits the player, and how close
/// it must be to be thrown.
const double hitKnockback = 320;
const double hitKnockbackRadius = 90;

/// Whatever its weight, every ordinary enemy in that radius ends up at least
/// this far beyond touching distance, so the safe time is a real escape.
const double hitClearMargin = 45;

/// Enemies thrown back by a hit on the player stay dazed this long before
/// they come again, so a player who is slow to move is not hit the instant
/// the safe time ends.
const double hitStaggerTime = 0.7;

/// After the run ends, taps are ignored for this long, so a thumb still on
/// the screen does not start a new run at once.
const double gameOverLock = 0.7;

// ── Torch ───────────────────────────────────────────────────────────────────
const double beamLength = 310;
const double beamHalfAngle = 30 * math.pi / 180;

/// How fast the torch turns when it aims by itself.
const double autoAimTurnRate = 7.5;

/// While a boss is in the compound the self-aiming torch stays on it, unless
/// another enemy comes closer to the player than this.
const double autoAimBossIgnoreRadius = 150;

/// Seconds between light bolts.
const double fireInterval = 0.2;
const double boltSpeed = 620;
const double boltRadius = 5;
const double boltDamage = 1;
const double boltKnockback = 70;
const int maxBolts = 32;

/// A bolt flies this far past the end of the beam.
const double boltOvershoot = 40;

/// Knockback dies away at this rate (per second, exponential).
const double knockbackDecay = 6;

/// How long an enemy flashes white after a hit.
const double hitFlashTime = 0.1;

// ── Shade ───────────────────────────────────────────────────────────────────
const double shadeRadius = 16;
const double shadeHp = 2.5;

/// Extra hit points per night after the first.
const double shadeHpPerNight = 0.465;
const double shadeSpeed = 50;
const double shadeSpeedPerNight = 9.5;
const double shadeSpeedMax = 110;

// ── Spawning ────────────────────────────────────────────────────────────────
/// Seconds between spawns at the start of night 1.
const double spawnInterval = 1.2;

/// Each night multiplies the interval by this.
const double spawnIntervalNightFactor = 0.88;

/// In overtime (after the first boss night) each night multiplies it by this
/// as well, so no run lasts for ever.
const double spawnIntervalOvertimeFactor = 0.88;
const double spawnIntervalMin = 0.3;

/// Within one night, spawning speeds up to this share of the interval…
const double spawnRampTo = 0.6;

/// …over this many seconds.
const double spawnRampTime = 30;

/// Enemies never spawn closer to the player than this.
const double spawnMinDistance = 240;

/// Enemies appear this far outside the wall.
const double spawnOutside = 24;

/// Seconds before the first enemy of night 1, and of every later night.
const double firstSpawnDelay = 1.0;
const double firstSpawnDelayLater = 0.6;

/// Most enemies alive at once on night 1, and how many more each night.
const int enemyCapBase = 12;
const int enemyCapPerNight = 4;

/// Hard limit, whatever the night.
const int maxEnemies = 48;

// ── Units and the meter ─────────────────────────────────────────────────────
/// Units needed to fill the meter on night 1, and how many more each night.
const int meterBase = 16;
const int meterPerNight = 6;

const double unitPickupRadius = 20;

/// Units fly to the player from this far away.
const double unitMagnetRadius = 95;
const double unitFlySpeed = 460;

/// Units vanish after this long on the ground.
const double unitLifetime = 14;
const int maxUnits = 64;

/// When one enemy drops several units, they land inside a square this wide.
const double unitScatter = 40;

// ── Things enemies throw, and warnings on the ground ────────────────────────
/// Most sparks in the air, and most warnings on the ground, at once.
const int maxSparks = 48;
const int maxTelegraphs = 16;

/// A spark's life and size when the thrower does not say.
const double sparkLife = 3;
const double sparkRadius = 7;

/// Sparks that fly this far outside the play area are forgotten.
const double sparkOutside = 40;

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
  [80, 190, 70],
  [470, 880, 60],
];

/// Screen shake in world units, and how long it lasts.
const double shakeUpNepa = 7;
const double shakeUpNepaTime = 0.6;
const double shakeHit = 5;
const double shakeHitTime = 0.25;
const double shakeBossSlam = 6;
const double shakeBossSlamTime = 0.3;

/// The boss's huge UP NEPA!.
const double shakeHugeUpNepa = 13;
const double shakeHugeUpNepaTime = 1.1;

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

// ── Small Shade (what a Big Shade splits into) ──────────────────────────────
const double smallShadeRadius = 10;
const double smallShadeHp = 2;

/// A small Shade walks this much faster than an ordinary one.
const double smallShadeSpeedScale = 1.35;
const int scoreSmallShade = 5;

/// Every kind below gets this share more hit points for each night after the
/// night it first appears on (Mosquitoes stay at 1). It never stops growing,
/// which is what keeps overtime getting harder.
const double enemyHpGrowth = 0.1;

// ── Mosquitoes ──────────────────────────────────────────────────────────────
const double mosquitoRadius = 7;
const double mosquitoHp = 1;
const double mosquitoSpeed = 105;

/// Sideways weaving: top speed, and how fast it swings (radians per second).
const double mosquitoWeaveSpeed = 95;
const double mosquitoWeaveRate = 7;

/// How many arrive together. Each overtime night adds one, up to the limit.
const int swarmSize = 5;
const int swarmSizeMax = 9;

/// A swarm arrives inside a circle this wide.
const double swarmSpread = 34;

/// Fewer free places than this and no swarm comes (a Shade comes instead).
const int swarmMinRoom = 3;

/// One Mosquito in this many drops a unit; the rest drop nothing.
const int mosquitoesPerUnit = 3;
const int scoreMosquito = 3;

// ── Creeper ─────────────────────────────────────────────────────────────────
const double creeperRadius = 13;
const double creeperHp = 5;

/// Speed in the dark. In light it does not move at all.
const double creeperSpeed = 165;

/// After the light leaves it, it shivers for this long before it rushes.
const double creeperTellTime = 0.4;

/// The small lights that are always on only hold a Creeper for this long.
/// Then it shivers and rushes through them, so none can park there for good.
const double creeperSmallLightPatience = 3;

/// The faint glow round the player is too weak to freeze a Creeper: only the
/// torch beam and real lights do. Set true and a Creeper can never reach a
/// player who stands still.
const bool creeperGlowFreezes = false;
const double creeperKnockback = 0.35;
const int creeperUnits = 2;
const int scoreCreeper = 25;

// ── Big Shade ───────────────────────────────────────────────────────────────
const double bigShadeRadius = 28;
const double bigShadeHp = 14;
const double bigShadeSpeed = 30;
const double bigShadeKnockback = 0.2;

/// It splits into this many small Shades (picked at random in the range).
const int bigShadeSplitMin = 2;
const int bigShadeSplitMax = 3;

/// How hard the small Shades are thrown apart.
const double bigShadeSplitPush = 150;

/// Most Big Shades that can die in the same step and still all split.
const int maxSplits = 8;
const int bigShadeUnits = 1;
const int scoreBigShade = 40;

// ── Wire Snake ──────────────────────────────────────────────────────────────
const double snakeRadius = 12;
const double snakeHp = 4;

/// Speed while it slides into position.
const double snakeSpeed = 75;

/// It stops and starts sparking when it is this close to the player.
const double snakeStopRange = 220;

/// How long it sparks (and the line shows) before it dashes.
const double snakeWarnTime = 0.9;
const double snakeDashSpeed = 520;
const double snakeDashLength = 330;

/// Width of the warning line on the ground.
const double snakeWarnWidth = 26;

/// How long it lies still after a dash. This is the time to shoot it.
const double snakeRestTime = 1.3;

/// Knockback while sliding or resting. While sparking and dashing it cannot
/// be pushed, so the line on the ground is always true.
const double snakeKnockback = 0.8;
const int snakeUnits = 2;
const int scoreSnake = 30;

// ── Which kinds come on which night ─────────────────────────────────────────
/// Each time the spawn timer fires, one column is picked at random with these
/// weights. One row per night; a kind's first night is the first row where its
/// weight is above 0.
///
/// Columns: Shade, Mosquito swarm, Creeper, Big Shade, Wire Snake.
const List<List<double>> spawnMix = [
  [1, 0.00, 0.00, 0.00, 0.00], // night 1
  [1, 0.13, 0.00, 0.00, 0.00], // night 2
  [1, 0.13, 0.09, 0.06, 0.00], // night 3
  [1, 0.15, 0.13, 0.09, 0.08], // night 4
  [1, 0.17, 0.16, 0.11, 0.12], // night 5
];

/// After the last row, each further night adds this to every column…
const List<double> spawnMixOvertime = [0, 0.015, 0.03, 0.02, 0.03];

/// …for this many nights. After that only hit points keep growing.
const int spawnMixOvertimeNights = 12;

/// On its first night a kind stays away for this many seconds.
const double newKindDelay = 7;

/// Most alive at once of each kind (same columns; Mosquitoes count in
/// swarms): on its first night, how many more each later night, and the limit.
const List<int> aliveFirstNight = [99, 1, 1, 1, 1];
const List<int> alivePerNight = [0, 1, 1, 1, 1];
const List<int> aliveMax = [99, 3, 4, 3, 3];


// ════════════════════════════════════════════════════════════════════════════
// BOSS: The Transformer.
// ════════════════════════════════════════════════════════════════════════════

/// The boss ends this night, and comes back every so many nights after.
const int bossFirstNight = 5;
const int bossEvery = 5;

const double bossRadius = 46;
const double bossHp = 290;

/// Each return (night 10, 15, …) adds this share of the first hit points.
const double bossHpPerReturn = 0.6;
const int bossScore = 1500;

/// Below this share of its hit points it gets angry.
const double bossAngryShare = 0.5;

/// The entrance: it comes down from the top fence and cannot hurt or be hurt.
const double bossEnterTime = 2.0;
const double bossHomeX = worldWidth / 2;
const double bossHomeY = 290;

/// The warning circle where it lands is this much wider than the boss.
const double bossLandMargin = 14;

/// While the boss is in the compound, ordinary enemies come over the fence
/// at this share of the usual rate.
const double bossFightSpawnRate = 0;

/// …and stop coming while this many (not counting the boss) are alive.
const int bossFightEnemyCap = 6;

/// Each time the boss loses this share of its hit points, a battery cell is
/// knocked out of it, so a long fight does not end in the dark. The cell
/// lands this far below it.
const double bossCellShare = 0.2;
const double bossCellDrop = 95;

/// When it lands, every ordinary enemy runs for the fence at this speed, and
/// is gone once it is over the wall (no score, no units). The time is only a
/// limit: long enough to cross the whole compound.
const double bossScareSpeed = 430;
const double bossScareTime = 2.4;

/// It wanders inside this band of the upper compound (centre of the boss).
/// The top keeps its horns clear of its own health bar, even when it lifts
/// off the ground for a slam.
const double bossZoneTop = 270;
const double bossZoneBottom = 430;

/// It picks a new spot when it is this close to the one it was walking to.
const double bossWanderArrive = 6;
const double bossSpeed = 38;
const double bossAngrySpeedFactor = 1.5;

/// It picks a new spot at least this often, within this far (sideways) of
/// the player.
const double bossWanderTime = 4.0;
const double bossWanderSpread = 260;

/// Free time between attacks, when the player can shoot in peace.
const double bossPause = 1.0;
const double bossAngryPauseFactor = 0.5;

/// Each return multiplies the pause by this, down to the minimum.
const double bossReturnPauseFactor = 0.85;
const double bossPauseMin = 0.55;

/// Ground slam: warning circles at and near the player.
const double bossSlamWarn = 1.0;
const double bossSlamWarnAngry = 0.85;
const double bossSlamRadius = 82;
const int bossSlamCircles = 3;
const int bossSlamCirclesAngry = 4;
const int bossSlamMaxCircles = 4;

/// The extra circles land this far from the player.
const double bossSlamSpreadMin = 95;
const double bossSlamSpreadMax = 165;

/// How long the squash after a slam is drawn.
const double bossSlamSquashTime = 0.3;

/// Sparks: a wind-up, then rings thrown outwards.
const double bossSparkWarn = 0.95;
const int bossSparkCount = 12;
const int bossSparkAngryExtra = 3;
const int bossSparkPerReturn = 1;
const int bossSparkMax = 16;

/// Rings per attack, and the gap between them.
const int bossSparkVolleys = 1;
const int bossSparkVolleysAngry = 2;
const double bossSparkVolleyGap = 0.55;
const double bossSparkSpeed = 145;
const double bossSparkLife = 6.5;
const double bossSparkRadius = 7;

/// Sparks start this share of the boss's radius out from its middle.
const double bossSparkStartShare = 0.6;

/// Summon: Shades over the fence.
const double bossSummonWarn = 0.85;
const int bossSummonCount = 1;
const int bossSummonAngryExtra = 1;
const int bossSummonMax = 3;

/// Most summoned Shades alive at once.
const int bossSummonMaxAlive = 4;

/// A fight that drags makes it overheat: after this many seconds in the
/// compound every hit on it does this much more damage for each further
/// second, up to the limit. It glows red and smokes, so the player sees it.
const double bossOverheatAfter = 25;
const double bossOverheatPerSecond = 0.12;
const double bossOverheatMax = 8;

/// Look: the pool of light around the boss.
const double bossLightRadius = 120;

/// Look: being hit tints its outline for this long, and not again until this
/// long after, so steady fire cannot make it strobe.
const double bossHitTintTime = 0.12;
const double bossHitTintGap = 0.45;


// ════════════════════════════════════════════════════════════════════════════
// UPGRADES
// ════════════════════════════════════════════════════════════════════════════

/// Each upgrade can be taken this many times.
const int upgradeMaxLevel = 3;

/// How many upgrades are offered after UP NEPA!.
const int upgradeOfferSize = 3;

/// The cards stay hidden this long into the bright time, so UP NEPA! is seen
/// and a thumb already on the screen does not pick by accident.
const double upgradeCardDelay = 0.6;

// Big Torch: added per level.
const double bigTorchLength = 55;
const double bigTorchHalfAngle = 7 * math.pi / 180;

// Fresh Batteries: bolt damage added per level, and the battery drain is
// multiplied by the factor each level.
const double freshBatteriesDamage = 0.5;
const double freshBatteriesDrainFactor = 0.75;

// Rechargeable Lamp: one lamp per level, evenly spaced on a circle round the
// player.
const double lampOrbitRadius = 78;

/// Radians per second.
const double lampOrbitSpeed = 2.4;

/// An enemy this close to a lamp (plus its own radius) is burned.
const double lampTouchRadius = 20;

/// Points this close to a lamp count as lit. Kept no larger than the burn
/// reach on a Creeper (lampTouchRadius + creeperRadius), so a Creeper frozen
/// by a lamp is always being burned by it.
const double lampLightRadius = 32;

/// Look only: how wide the soft pool of light round a lamp is drawn. The
/// pool fades towards its rim, so this is a little more than what it lights.
const double lampGlowRadius = lampLightRadius * 1.25;

/// Seconds between burns, and the damage of each.
const double lampTick = 0.2;
const double lampDamage = 1.2;

// Mosquito Coil: a smoke ring round the player. Small damage to everything
// inside, so it clears swarms of weak things and barely scratches big ones.
const double coilRadius = 92;
const double coilRadiusPerLevel = 20;
const double coilTick = 0.5;
const double coilDamage = 0.5;
const double coilDamagePerLevel = 0.25;

// Mama's Slippers. One entry per level.
const List<double> slipperThrowInterval = [2.2, 2.2, 1.4];
const List<int> slippersPerThrow = [1, 2, 2];
const int maxSlippers = 6;

/// Seconds into each night before the first throw.
const double slipperFirstThrow = 0.5;

/// Only enemies this close to the player are hunted.
const double slipperRange = 360;
const double slipperSpeed = 460;
const double slipperRadius = 11;
const double slipperDamage = 4;

/// A slipper that has not caught anything after this long comes home.
const double slipperMaxFlight = 2.5;

/// Spin, in radians per second (for the drawing).
const double slipperSpin = 14;

// Inverter: hits blocked each night, per level.
const int inverterChargesPerLevel = 1;

// Running Shoes: speed added per level.
const double runningShoesSpeed = 32;

// Suya: hearts restored.
const int suyaHearts = 1;


// ════════════════════════════════════════════════════════════════════════════
// BATTERY, PICKUPS AND THE GENERATOR
// ════════════════════════════════════════════════════════════════════════════

// ── Battery ─────────────────────────────────────────────────────────────────
/// Seconds for a full battery to run flat in the dark (before upgrades).
const double batteryLife = 44;

/// Charge given back when UP NEPA! happens. Small on purpose: cells matter.
const double batteryUpNepaTopUp = 0.15;

/// Below this the gauge turns red and the first-time hint shows.
const double batteryLowLevel = 0.35;

// ── Pickups ─────────────────────────────────────────────────────────────────
/// Charge one battery cell gives back.
const double batteryPickupCharge = 0.35;

/// Chance that a killed enemy drops a cell: with a full battery, and with a
/// flat one. In between it slides, so a player in trouble is never starved.
const double batteryDropChanceFull = 0.01;
const double batteryDropChanceFlat = 0.11;

/// Most cells lying on the ground at once.
const int maxBatteryPickups = 2;

/// Cells vanish after this long, blinking for the last few seconds.
const double batteryPickupLifetime = 12;
const double pickupBlinkTime = 3;

const double pickupRadius = 22;

/// Pickups slide to the player from this far away.
const double pickupMagnetRadius = 64;
const double pickupFlySpeed = 300;

/// A dropped cell lands a little to one side of the enemy and below it, so
/// it does not hide under the unit.
const double batteryDropSpread = 40;
const double batteryDropBelow = 18;

// ── Fuel can ────────────────────────────────────────────────────────────────
/// The first night a fuel can appears on.
const int fuelFirstNight = 2;

/// Seconds into the night before the can appears…
const double fuelDelay = 8;

/// …and seconds after the generator stops before the next one does.
const double fuelRespawnDelay = 30;

/// The can appears at least this far from the generator and from the player,
/// and this far inside the walls.
const double fuelMinFromGenerator = 380;
const double fuelMinFromPlayer = 220;
const double fuelWallInset = 60;

/// Where the can goes when no random spot fits: the corner opposite the
/// generator.
const double fuelFallbackX = worldWidth - fuelWallInset - 30;
const double fuelFallbackY = hudHeight + fuelWallInset + 50;

/// How many random spots are tried first.
const int fuelPlaceTries = 12;

// ── Generator ───────────────────────────────────────────────────────────────
/// Where the generator sits: the bottom-left corner.
const double genX = 70;
const double genY = 880;

/// The player must carry the fuel this close to start it.
const double generatorUseRadius = 44;

/// How long one can of fuel lasts, and the radius of the safe circle.
const double generatorTime = 10;
const double generatorRadius = 120;

/// The last seconds dim and brighten as a warning: this many times a second.
const double generatorWarnTime = 3;
const double generatorWarnPulse = 2;

/// Enemies are held this far outside the drawn circle, on top of their own
/// size and the player's, so nothing can reach a player standing on the rim.
const double generatorHoldMargin = 3;

/// Enemies in its light burn: damage per tick, and seconds per tick.
const double generatorBurnDamage = 1.0;
const double generatorBurnTick = 0.5;

/// How far past the drawn circle its light counts as light for enemies, and
/// how much further than that (or than where an enemy is held) it burns.
const double generatorLitReach = 40;
const double generatorBurnReach = 4;

/// How fast anything inside is pushed out, whatever its weight, and the extra
/// shove it gets when the generator starts (that one is multiplied by the
/// enemy's knockback scale).
const double generatorPushSpeed = 900;
const double generatorStartKnockback = 420;

/// When the fuel runs out the engine backfires: everything waiting within
/// this distance of where it was held is thrown back this hard (times its
/// knockback scale), so the light going out is not an instant hit.
const double generatorStopKnockback = 300;
const double generatorStopReach = 45;

/// The noise brings one extra enemy over the fence this often.
const double generatorSpawnInterval = 0.45;

/// In its last seconds it sputters and calls no more of them, so the ones
/// already on their way are all that is left when the light goes.
const double generatorQuietTime = 5;


// ════════════════════════════════════════════════════════════════════════════
// DEBUG DISPLAY
// ════════════════════════════════════════════════════════════════════════════

/// Tap the version number this many times, within this many seconds.
const int debugTapCount = 5;
const double debugTapWindow = 3;

/// The frame rate is averaged over this long, and the worst frame is the
/// worst of this long.
const double debugFpsWindow = 0.5;
const double debugWorstWindow = 1;

/// Seconds between refreshes of the numbers, so they can be read.
const double debugTextRefresh = 0.25;

/// The panel is a strip along the bottom, from here down.
const double debugPanelTop = 800;

/// The highest night the chooser offers, and the night "BOSS" jumps to.
const int debugMaxNight = 30;
const int debugBossNight = 5;
