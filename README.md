# UP NEPA!

An arcade shooter for web and Android. The power has gone out in a Nigerian compound, creatures made of darkness are coming over the fence, and your torch is your weapon. Fill the prepaid meter and the light comes back: **UP NEPA!**

- **Play on the web:** https://nasredeenabdulhaleem.github.io/up-nepa/
- **Android APK:** https://github.com/nasredeenabdulhaleem/up-nepa/releases/latest

## Status

| Phase | What | State |
|---|---|---|
| 1 | Pipeline: empty game on GitHub Pages, signed APK | done |
| 2 | Light test: player, torch, darkness | done |
| 3 | Fun test: Shades, units, meter, UP NEPA!, hearts, restart | done |
| 4 | Full game: all enemies, upgrades, battery, generator, boss | done |
| 5 | Look and sound, now in 3D: models, animation, effects, menus, settings, sound and music | done, **waiting for feedback** |
| 6 | Finish: balance, performance on real phones, link preview and icons | next |

## Controls

| | Move | Aim |
|---|---|---|
| Phone, one thumb | Drag anywhere | Automatic: the torch turns to the nearest enemy |
| Phone, two thumbs | First thumb down | A second thumb takes over the aim while it is held |
| Computer | WASD or arrow keys | Mouse |

Escape or P pauses on a computer. On a phone, tap the pause button next to the hearts. Leaving the tab or the app pauses too. Keys 1, 2 and 3 pick an upgrade card.

Settings (the gear on the start, pause and results screens): music, sound, vibration, and less flashing and shaking. They and the best score are kept on the device; if the browser blocks storage the game still runs and simply forgets them.

## What is in the game

**The look.** The game is drawn in 3D: a low-poly compound seen from above and behind, with a water tank, washing line, parked keke, plastic chairs, a gate, a cat that watches from the wall, and the street and neighbours' houses beyond. At night only the torch, two small lamps and a few candles give light. When the meter fills there is half a second of silence, then bulbs catch one after another across the whole street, a wave of light sweeps the yard, the crowd shouts, and the neighbours come out to cheer.

**Enemies.** Each one warns before it attacks.

| Enemy | What it does |
|---|---|
| Shade | Walks at you. Later nights bring more, and faster |
| Mosquitoes | A fast swarm of tiny ones. Weak alone, a problem together |
| Creeper | Stands still while the torch, a lamp or the generator lights it, rushes when it is in the dark. The small compound lights only hold it for 3 seconds |
| Big Shade | Slow and tough. Splits into 2 or 3 small Shades when it dies |
| Wire Snake | Stops, shows a red line, then dashes along it |

**Upgrades.** After every UP NEPA! you pick one of three cards. Each upgrade has three levels.

| Upgrade | Each level gives |
|---|---|
| Big Torch | Beam 55 longer and 7 degrees wider on each side |
| Fresh Batteries | Bolts hit 0.5 harder, battery drains a quarter slower |
| Rechargeable Lamp | One more lamp circling you. Lamps burn what they touch |
| Mosquito Coil | A smoke ring that hurts everything inside. Wider and stronger each level |
| Mama's Slippers | Slippers that hunt enemies: one, then a pair, then a pair more often |
| Inverter | Blocks one more hit each night |
| Running Shoes | 32 faster |
| Suya | One heart back, straight away |

**Battery.** The torch runs down in the dark and goes flat in about 44 seconds. A flat torch still works, but the beam is half as long and dim. Killed enemies sometimes drop a cell, more often the lower the battery is. A cell gives back 35%, and UP NEPA! gives back 15%.

**Generator.** From night 2 a can of fuel appears. Carry it to the generator in the corner and it runs for 10 seconds. Nothing can hurt you while you stand inside its circle, right up to the drawn edge: everything else is pushed out and held too far away to reach you, and whatever its light touches burns. The noise calls extra small Shades for the first 5 seconds.

**Boss.** Night 5 ends with The Transformer. It slams the ground, throws rings of sparks and calls Shades. UP NEPA! waits until it falls. If the fight drags past 25 seconds it starts to overheat: it turns red, smokes, and every hit does more and more damage.

**Overtime.** After the first boss the nights keep coming and keep getting harder. The top of the screen says OVERTIME.

**Debug display.** Tap the version number on the start screen five times within three seconds. During a run, tap the night number at the top five times instead. On a computer, press the backquote key (`` ` ``). It shows frame rate and counts, and has buttons to jump to any night, call the boss, force UP NEPA!, turn off damage and add a heart. It steps aside while the upgrade cards are showing.

## How it is built

One Flutter codebase using the [Flame](https://flame-engine.org) engine. Nobody needs Flutter or Android Studio installed: GitHub Actions builds everything.

| Workflow | When it runs | What it does |
|---|---|---|
| `check` | Every push that changes code | `flutter analyze` and `flutter test` |
| `deploy-web` | Push to `main` that changes code or assets | Same checks, builds the web version, publishes to GitHub Pages |
| `release-apk` | By hand only: Actions > release-apk > Run workflow | Same checks, builds one signed APK for arm and arm64, attaches it to a GitHub Release |

All three run on Linux, cache Flutter, cancel older runs on the same branch, and stop after 20 minutes. The Flutter version is pinned to 3.50.1 in each workflow file (`FLUTTER_VERSION`).

## Tuning the game

Every balance number lives in [lib/game/balance.dart](lib/game/balance.dart). Change it there, push to `main`, and the web version updates in a few minutes.

## Code layout

| Path | What |
|---|---|
| [lib/game/balance.dart](lib/game/balance.dart) | Every tunable number |
| [lib/rules/sim.dart](lib/rules/sim.dart) | The core rules, in plain Dart with no drawing: player, torch, bolts, units, meter, nights. Everything comes from fixed-size pools |
| [lib/rules/enemy_rules.dart](lib/rules/enemy_rules.dart) | Spawning, and how each enemy moves and attacks |
| [lib/rules/boss_rules.dart](lib/rules/boss_rules.dart) | The Transformer |
| [lib/rules/upgrade_rules.dart](lib/rules/upgrade_rules.dart) | The upgrade cards and what each upgrade does |
| [lib/rules/item_rules.dart](lib/rules/item_rules.dart) | Battery, cells, fuel and the generator |
| [lib/rules/bot.dart](lib/rules/bot.dart) | The two automatic test players: a careful one and a clumsy novice |
| [lib/game/up_nepa_game.dart](lib/game/up_nepa_game.dart) | Game loop, controls, pause, screen shake |
| [lib/game/platform.dart](lib/game/platform.dart) | Tells a computer from a phone, for the words on screen only |
| [lib/render3d/](lib/render3d) | The small 3D renderer: camera, shapes, lighting and darkness, particles |
| [lib/game/sim_view.dart](lib/game/sim_view.dart) | The order in which a frame is drawn |
| [lib/game/layers/](lib/game/layers) | One file per part of the picture: world, player, enemies, boss, items, upgrades, effects, interface, debug display |
| [lib/game/world/](lib/game/world), [actors/](lib/game/actors), [boss/](lib/game/boss), [items/](lib/game/items), [fx/](lib/game/fx), [ui/](lib/game/ui) | The models, animation, effects and menus those layers use |
| [lib/game/settings.dart](lib/game/settings.dart) | Settings and best score, saved on the device |
| [lib/audio/](lib/audio) | Sound, music and vibration |
| [tool/](tool) | The scripts that make and check every sound |
| [test/](test) | Tests for each rules file, the debug display and controls, plus several hundred runs by the test players in [test/sim_test.dart](test/sim_test.dart) |

The test players print their results in every `flutter test` run. Numbers below are from the phase 4 build.

- **The careful player** dodges, collects cells, uses the generator and waits 3 seconds to read the cards, so it plays like a careful person, not an expert. Over 200 runs it reaches night 6.3 on average (best: night 9) in runs of about 4 minutes 15 seconds, and no run is endless. It never dies on night 1 or 2. It meets the boss in 7 runs out of 8 and beats it in 82% of all runs, about 3 minutes 35 seconds in, after a 35 second fight.
- **The clumsy novice** drifts about, never dodges a warning, never fetches a cell or fuel and picks cards at random. Its one reflex is to back away from whatever is about to touch it. Over 150 runs it loses 0.00, 0.02 and 0.58 hearts on nights 1, 2 and 3, and 91% of its runs see night 4. It does not beat the boss.
- **The generator** is checked by playing the same 150 runs with and without fetching fuel. Fetching it does not cost runs (83% beat the boss with it, 79% without; over 1,000 runs the two are level at 79% and 80%) and shortens nights 2 to 4 from 32 to 29 seconds.
- **Boss fight length** by upgrades, measured from full hearts: about 60 seconds with none, 43 with one damage upgrade among four, 26 with Fresh Batteries three times and Slippers.

## Android signing

Release APKs are signed with a keystore made for this game. It is **not** in this repo. The `release-apk` workflow reads it from three GitHub Secrets:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The keystore file, base64 encoded |
| `ANDROID_KEYSTORE_PASSWORD` | The keystore password (the key uses the same one) |
| `ANDROID_KEY_ALIAS` | `upnepa` |

If any secret is missing, the workflow stops with a clear error. It never falls back to a debug key, and it checks the finished APK's certificate before releasing.

**Back up the keystore and its password.** Android only installs an update over an existing app when both are signed with the same key. If the keystore is lost, everyone has to uninstall and reinstall, and loses their best score. Keep a copy of the keystore file and the password in a password manager or other safe place away from this computer.

To add or replace the secrets (needs the [GitHub CLI](https://cli.github.com), run from the folder holding the keystore):

```sh
base64 -i up-nepa-upload.p12 | gh secret set ANDROID_KEYSTORE_BASE64 --repo nasredeenabdulhaleem/up-nepa
gh secret set ANDROID_KEYSTORE_PASSWORD --repo nasredeenabdulhaleem/up-nepa < password.txt
gh secret set ANDROID_KEY_ALIAS --repo nasredeenabdulhaleem/up-nepa --body upnepa
```

Or paste the same three values in the browser under Settings > Secrets and variables > Actions > New repository secret.

To make a brand new keystore (only if the old one is lost):

```sh
openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c 32 > password.txt
openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 10950 -subj "/CN=UP NEPA"
openssl pkcs12 -export -inkey key.pem -in cert.pem -name upnepa -out up-nepa-upload.p12 -passout file:password.txt
rm key.pem cert.pem
```

## Decisions

Recorded here so they can be questioned later.

- **Play area is fixed at 540 x 960 world units, portrait.** Every device sees exactly this area, scaled to fit, so scores are comparable.
- **3D is drawn by a small renderer of our own on Flutter's ordinary canvas**, not by a GPU 3D engine. Flame's GPU 3D package does not run on the web, and the brief asks for one codebase for web and Android. Models are flat-shaded triangles, sorted far to near and drawn in one call. The rules are still 2D and were not changed by the move to 3D.
- **The camera is fixed**, looking down at 58 degrees from behind the near kerb, so the whole play area is always in view and every device sees the same thing. The near wall is only a kerb so it never hides anything.
- **Darkness is one offscreen layer over the ground**: a dark sheet with a soft hole for every light. Models are lit from the same list of lights, so anything outside the light is a dark shape with a pair of glowing eyes. Light in the air (torch cone, wave, rays) is drawn as additive triangles, so it can only brighten the picture and never hides an enemy. No blurs.
- **All art is drawn in code.** There are no image files. Nothing carries a brand name or logo.
- **On the web, sound uses the browser's own Web Audio engine**; on Android it uses the `audioplayers` plugin through `flame_audio`. The plugin's web side makes one audio context per sound, which Safari does not allow in the numbers this game needs, and it cannot loop music layers in step.
- **Sharing uses the device's share sheet**; where there is none, the result text is copied to the clipboard.
- **First-run teaching** is four short lines, each waiting until the player has done the thing. It ends for good the first time the meter fills.
- **The cheering neighbours and the strings of coloured bulbs** were added so that the whole street visibly comes alive at UP NEPA!.
- **The torch fires light bolts** at the nearest enemy inside the beam. Aiming decides what gets hit; the player never presses a fire button.
- **The rules run at a fixed 120 steps per second**, separate from the frame rate, so the game plays the same on a 60 Hz phone and a 144 Hz monitor.
- **Two-thumb aim is by order, not by side of the screen**: the first finger down moves, a second finger aims. It works the same for left-handed players.
- **The boss arrives when the night 5 meter fills**, and UP NEPA! is held back until it falls. It returns every 5 nights, stronger each time.
- **When the boss lands, ordinary enemies run away** over the wall and give nothing. No new ones spawn during the fight except the Shades the boss calls: the generator's noise calls nobody while the boss is here. Without this the fight could not be won with a basic torch.
- **The boss overheats.** It has 290 hit points. From 25 seconds after it lands, every hit does 12% more damage for each further second, up to 8 times. This keeps the first boss fight between about 25 and 60 seconds on average, whatever upgrades were picked. Overheating alone never ends the fight: the player still has to hit it.
- **The boss stays below its own health bar.** It wanders between y 270 and 430, and the bar only appears once the boss has come down past it.
- **Auto-aim prefers the boss**, unless another enemy is within 150 of the player.
- **The boss drops a battery cell each time it loses a fifth of its health**, so a long fight does not end with a flat torch.
- **The glow around the player does not freeze Creepers.** The beam, lamps and the generator do. Otherwise a Creeper could never reach you.
- **The two small compound lights hold a Creeper for 3 seconds only.** Then it shivers and rushes through, so Creepers cannot park in them for the whole night.
- **A lamp lights no further than it burns**, so a Creeper frozen by a lamp is always being hurt by it.
- **A Big Shade splits** into 2 or 3 small Shades when it dies.
- **A Wire Snake's dash is fixed once the warning line shows.** It does not follow you, so stepping off the line always works.
- **The generator circle is safe, all the way to its drawn edge.** While it runs, a player whose centre is inside the circle cannot lose a heart to anything. Enemies are held their own size plus the player's size outside it, heavy ones are moved out as fast as light ones, snake dashes and their warning lines stop short of it, sparks die in it and boss slams never land on it. Everything its light reaches burns.
- **The generator runs 10 seconds and dims slowly for the last 3** as a warning. Its noise calls small Shades for the first 5 seconds only. When the fuel runs out it backfires and throws back whatever was waiting at the edge, so the light going out is not an instant hit. The next fuel can appears 30 seconds after it stops, or 8 seconds into the next night if that comes first.
- **A hit throws every nearby enemy clear of the player**, heavy ones too, so the 1.3 seconds of safety are a real escape. The boss is not moved.
- **Shades take 3 bolts on nights 1 and 2, 4 on nights 3 and 4, and 5 on night 5** with a plain torch. Spawning starts slow (one every 1.2 seconds) and reaches the old night 5 pace on night 5. This is what keeps the first nights kind to a new player.
- **Words on screen say "click" and name keys on a computer, "tap" on a phone.** Every control works on both.
- **Carrying fuel is free.** It does not slow you or stop the torch.
- **Battery: 44 seconds from full to flat** in the dark, and it does not drain in the light. Flat means half beam length, not no torch. Cell drop chance rises from 1% on a full battery to 11% on a flat one.
- **Suya can be picked three times in a run**, like every other upgrade. If nothing is left to offer, the bright time just ends.
- **Upgrade cards ignore taps and keys for the first 0.6 seconds**, so a thumb already on the screen does not pick by accident.
- **The debug display opens from two tap areas** (the version number on the start screen, the night number during a run) **and the backquote key.** During a run those taps still move the player.
- **After UP NEPA!, leftover units still give score** but do not count towards the next night's meter.
- **`AUTOPLAY` and `WARP` build flags** let the test bot play and skip ahead. They exist so screenshots can be taken without a person, and are off in every published build.
- **No Material or Cupertino widgets.** The app starts straight into the Flame game, with no stock Flutter styling and no icon fonts to download.
- **Web renderer is bundled with the game** (`--no-web-resources-cdn`) instead of loaded from Google's CDN. The page makes no third-party requests.
- **Web build is JavaScript plus CanvasKit, not WebAssembly Dart.** It is the build that behaves the same in Chrome, Safari, Firefox and Edge today.
- **Android application id is `com.upnepa.up_nepa`.** It cannot change once people have installed the app without them reinstalling.
- **The keystore is PKCS12 and was made with OpenSSL**, because Java is not installed on the development machine. Gradle reads it the same way as one made with `keytool`.
- **The build label** (`web.12`, `apk.3`) is shown at the bottom of the screen so you can tell which build you are looking at.
- **`check` and `deploy-web` both run on a push to `main`.** The checks run twice there; that keeps `deploy-web` safe on its own and costs about two minutes of free runner time.

## Download size

Measured on the phase 5 build, gzip-compressed as browsers receive it:

| | Size |
|---|---|
| Game code (`main.dart.js`) | 0.5 MB |
| Renderer in Chrome and Edge | 2.1 MB |
| Renderer in Safari and Firefox | 2.9 MB |
| Sound and music (47 files, loaded in the background) | 1.1 MB |
| Font | 0.03 MB |

So the first visit downloads about 3.7 MB in Chrome and 4.5 MB in Safari. Most of it is Flutter's renderer, which is cached after the first visit. The game starts before the sound has finished loading. The `deploy-web` run summary reports the current numbers on every deploy.

## Credits and licences

- [Flutter](https://flutter.dev), BSD 3-Clause
- [Flame](https://flame-engine.org) and flame_audio, MIT
- [audioplayers](https://pub.dev/packages/audioplayers), MIT
- [shared_preferences](https://pub.dev/packages/shared_preferences) and [share_plus](https://pub.dev/packages/share_plus), BSD 3-Clause
- **Font:** Lilita One by Juan Montoreano, SIL Open Font License 1.1. The licence is in [assets/fonts/OFL-LilitaOne.txt](assets/fonts/OFL-LilitaOne.txt).
- **Art:** all drawn in code for this game. No third-party art.
- **Sound.** Every sound and all the music in UP NEPA! was synthesised for this game by the scripts in [tool/](tool) (`python3 tool/make_audio.py`): original work, made from arithmetic, with no samples or recordings from anyone else. The synthesiser uses only the Python standard library. MP3 files were encoded with LAME (through the `lameenc` Python package); short effects are plain WAV. `tool/check_audio.py` measures every file (it needs `afconvert`, which comes with macOS).
- **The "UP NEPA!" shout** is a synthesised placeholder. To use a real recording, save it as `assets/audio/up_nepa.mp3` (MP3, about 2 to 3 seconds, starting right on the shout with no silence in front) and push; the game plays whatever is in that file at the moment the light comes back. Credit the people in the recording here.

Nobody has listened to the sounds yet: they were made and checked by measurement only.
