# Dust and Steel / Пыль и сталь — Godot 4

Godot 4.8 port of the HTML fighting game (`../index.html`). One project builds every version:

| Preset | What | Output |
|---|---|---|
| **Web (Poki)** | HTML5 for Poki: Poki SDK v2 shell, `gameplayStart/Stop`, ad break before each match, no threads (no special server headers needed) | `build/dust-and-steel-poki.zip` |
| **Web** | Plain HTML5 for any site / itch.io | `build/web/` |
| **Android** | APK, landscape, immersive | `build/android/dust-and-steel.apk` |
| **macOS / Windows / Linux** | Regular desktop version | `build/…` |

## Duels and movement

The bot estimates where a moving fighter will be at contact. It can step in against a sustained guard, punish a missed strike and retreat when there is room. Reaction time varies with difficulty. The bot gets one chance to react to a visible incoming attack.

Footsteps follow the distance travelled. A change of direction reverses the stride, and the knees absorb landings. Pausing a solo fight freezes the camera, including any impact shake. The menu layout and controls stay the same.

## Build
1. Install Godot 4.8 and its export templates (Editor → Manage Export Templates).
2. For Android: Java 17 + Android SDK, set in Editor Settings → Export → Android. Godot creates a debug keystore; for Google Play set a release keystore in the Android preset.
3. Run:
```bash
GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./build.sh all
```
Or open `project.godot` in the editor → Project → Export.

## What changed compared with the HTML version
- **Languages:** English and Русский, switch in the main menu (saved). The first launch follows the system language.
- **Texts:** the chosen fighters' names are used everywhere (menu, pause, tips, results) instead of the fixed «Лис / Страж»; Russian case and gender forms are correct (Искра *одолела* Стража, против *Котла*…); messages have random variants (round start, KO, victory, pause lines).
- **Night map:** new moonlit blue palette, highlighted mesa edges, a campfire with embers and fireflies.
- **No heavy contour:** fighters are drawn without the ink outline. `shaders/fighter_light.gdshader` lights the whole fighter layer: rim light from the sun or moon (position follows the day cycle), a soft shaded edge on the far side, ambient tint per time of day and warm light from the campfire at night.
- **Bot:** `scripts/ai.gd` — back-off n-gram model of the player's habits (by distance, decays between matches) + a Q-table of responses (block, step back, punch, kick, anti-air, special, grab, bait, rush), plus reflexes: whiff punish, anti-air, reactive block. It keeps learning online from your fights (`user://bot_memory.json`).
- **Pre-trained bot:** the neural network is trained in the engine by `tools/train_nn.gd` (see 1.14.0); the older Q-table is still pre-trained by `tools/train_bot.py`, which fights 6 player styles in a headless simulator with the game's real numbers and writes `ai/brain.json` (`python3 tools/train_bot.py 300`).
- Gamepad support, touch controls with multitouch (grab = hold Block + tap Punch).

## Code map
| File | |
|---|---|
| `scripts/game.gd` | main scene: game flow, combat, grab, ultra, bot driver, camera, layers |
| `scripts/fighter.gd` | fighter state + target pose |
| `scripts/draw.gd` | procedural fighters, weapons, items |
| `scripts/render.gd` | sky, canyon, circus, campfire, scenery, effects, HUD, loading screens with ink illustrations |
| `scripts/landscapes.gd` | parallax, windmills, waterfalls and props for Steppe and Grotto |
| `scripts/ui.gd` | menus, language switch, touch pad |
| `scripts/ai.gd` | learning bot: player model, neural-network decisions, tactics, short- and long-term memory |
| `scripts/nn.gd` | small neural network (multilayer perceptron, backpropagation, Adam) |
| `scripts/boot.gd` | start-up screen: the bouncing ball while the game loads, the update download, the Godot logo |
| `scripts/updater.gd` | updates from GitHub Releases: check, download, integrity, install, permissions |
| `scripts/update_ui.gd` | the update card with the changelog and the small download plate |
| `scripts/apk_sign.gd` | reads the signing certificate (SHA-256) of an APK from its v2/v3 signing block |
| `scripts/backup.gd` | copies the progress to `Documents/DustAndSteel` and back for a reinstall |
| `scripts/haptic_ai.gd` | vibration network: item, situation and blow strength in, a 320 ms vibration out; the teacher rules |
| `scripts/haptics.gd` | phone vibration: hand-made patterns, priorities, the AI vibration switch |
| `scripts/specials.gd` | every fighter's own Special, Aquarius's water form and its dodge network, the clash tap duel |
| `scripts/lang.gd` | EN/RU strings |
| `scripts/spacing.gd` | the bot's sense of distance: a tiny convolutional network over an occupancy grid |
| `scripts/audio.gd` | synthesised sounds, played through the C++ sound stage or Godot's panning |
| `../native/` | the C++ sound stage (Amplitude Audio SDK) and its build script; the built libraries are in `bin/` |
| `scripts/ads.gd` | ads in the store build (Yandex, Unity LevelPlay; no-op elsewhere), see `../docs/YANDEX_ADS.md` |
| `scripts/shop.gd` | paid ad removal through OpenIAP (Google Play Billing) in the store builds |
| `scripts/poki.gd` | Poki SDK bridge (no-op outside the Poki build) |
| `scripts/net.gd` | LAN multiplayer: room on port 83, room discovery, lobby (picks, votes), messages |
| `scripts/netsync.gd` | multiplayer payloads: arena XML, host snapshots, player 2 input |
| `scripts/netcodec.gd` | how snapshots travel: adaptive (deltas against acked snapshots, zstd when it helps, link adaptation) or original |
| `scripts/netplay.gd` | player 2's side: smooth playback of snapshots, prediction of its own fighter |
| `shaders/` | fighter lighting, impact blur |


## Boss "Inferno" (Пекло)
- In 70% of matches the boss bursts in at a random moment (round 1 or 2, 10–40 s in).
- Summon scene: glowing cracks spread over the floor, lava geysers burst out, the player is thrown back,
  the rival is lifted and floats out of the arena, the canyon slowly turns burgundy, then the "Inferno pit" loading screen wipes in.
- The fight moves to the hell map with lava. The boss has twice the HP of the enemy it replaces, is permanently sped up and hits twice as hard.
- Instead of weapons, throwables fall: knives (×3), shuriken (×3), bombs (×2). Pick one up and press Punch to throw it at the boss.
- The boss does not fall when beaten: it laughs and runs out of the arena.
- Test: `godot --fixed-fps 60 --path . -s tools/boss_test.gd`
- A copy of Godot lives next to the project: `../_godot_tmp/Godot.app`

## Stereo
Every sound is played where it happens (fighter, projectile, campfire, lava) and follows its source while it plays,
so it moves smoothly between the left and right speakers.

## Boss leap
Inferno leaps straight at the player every 3.5–6 s. A red ring marks the landing spot; it follows the player
while the boss crouches and locks at take-off. Stay inside: 22 damage and a knockdown. Move out: "Dodged!" and +5 Bunty.

## Combos and strikes
Each punch is randomly a straight, hook or uppercut; a first kick is randomly mid, low sweep or high.
Attacks have wind-up, overshoot and eased recovery frames; jumps have take-off / tuck / landing phases.
Named three-hit combos (bare hands):

| Input | Combo | Effect |
|---|---|---|
| P P K | Fire Whirl | spinning heel kick, knockback |
| K K P | Battering Ram | shoulder charge across the arena |
| P K K | Sky Uppercut | launches the opponent high |
| K P P | Hammer Fall | two-fist overhead slam, long stun |

Six victory animations (fist pump, waving hop, bow, flex, dance, taunt) are picked at random.

## Bunty (currency)
Start with 100. Earn: round win +15, match win +40, Inferno chased away +60, boss leap dodged +5.
Spend: a weapon for the arena on the fighter select screen (stick 20, dagger 30, club 35, sword 50),
or a revive when knocked out: fixed price 50, a 6-second countdown, at most 2 revives per match.
Revive = pillar of light, the fighter stands up with half HP and a short shield.

## A surprise boss decides the match (1.25.0)
A boss that bursts into a regular match decides it. Beat it and the match counts as won (two round wins, the match reward on top of the boss reward); lose to it and the match counts as lost. A draw with the boss resumes the interrupted duel: the original fighters return at neutral spacing with their previous health, energy, ultra meters, inventory and remaining time.

## Deimas

The new free fighter wears a green cloak with a clock clasp. Punch (J) opens a strip of six cards while throwing the usual strike. Select a card with 1–6, D-pad up/down, a click or a tap. Cast with Special (I) on the ground at full energy. The last selection stays active after the strip closes.

| Card | Effect |
|---|---|
| 1 Shaman | An ally makes up to three attempts to root the target. |
| 2 Zeus | An ally calls down up to three telegraphed bolts. |
| 3 Soul theft | Copy the opponent for 15 seconds of combat. Keep HP, inventory and player slot. Regular forms grant their own Special. Boss scripts stay with the boss. |
| 4 Stop time | Up to five seconds to move and strike while the arena and opponent freeze. Once per round. A knockout ends the effect. |
| 5 Fox / 6 Raven | Borrow that fighter's form and moves for 15 seconds. |

Block + Punch starts Last Second under the normal finisher rules. Run `godot --headless --fixed-fps 60 -s tools/deimas_test.gd` to check casting, timing, network state and loading tips.

## Real loading
The game synthesises every sound and draws every sprite once; the bar shows real progress.
It closes only when all assets are ready, and plays a chime at that moment.
Match loading uses ink illustrations on paper with tips. Brush strokes have an independent random stream so they cannot change a match.

## Signed Android APK
The temporary signing key was public and is retired. See [Android signing](../docs/ANDROID_SIGNING.md) for private signing, GitHub environment secrets and migration. Local releases require KEYSTORE, KEY_ALIAS and KEY_PASS. There is no fallback to a debug signature.

The automatic release job waits for the ANDROID_CERT_SHA256 repository variable. The signing job runs in the android-release environment and verifies the APK certificate, alignment and permissions before publishing. Bump version/name and version/code in export_presets.cfg and GAME_VER in scripts/net.gd together. Add notes to CHANGELOG.md.

## Arenas, arena objects and bosses
- Pick Canyon, Snow Pass, Bamboo Temple, Storm Port, Sunny Beach, Steppe or Grotto. All seven are available in LAN voting. Random avoids repeating the previous random pick during a session.
- In **Steppe**, hay bales break on impact and return after a delay. In **Grotto**, a collision with the crystals briefly slows the fighter.
- **Arena objects:**
  - Hazards: cactus, snowman, lantern and crates. A fighter knocked into one takes damage. A grab throws the enemy at the nearest hazard. Snowmen, lanterns and crates break and come back later.
  - Things to pick up: rock, snowball, pot, coconut and barrel. Press Q next to one to pick it up, then Punch to throw it. The bot does this too.
- **Bosses:** open them from the **Bosses** button, or meet one at random in the middle of a match.

| Boss | Arena | Mechanics | Defeat |
|---|---|---|---|
| Inferno | Inferno pit | Leaps at the player | Runs away |
| Frost | Snow Pass | Ice spikes run along the ground (jump over them). Ice armour blocks hits from the front and slows his turning. | Shatters |
| Shade | Bamboo Temple | Vanishes into smoke and comes back behind the player. Jumps and throws a fan of kunai. | Turns into crows |
| Thunder | Storm Port | Charges across the arena; hitting a wall stuns it. Calls lightning on marked spots. | Pilot ejects with a parachute |
| Confetti | Big top (circus) | Winds up a chattering-teeth box and lobs it: it lands, hops after the player and bites once (any strike smashes it, +8 special). Shoots a toy blaster: three laser bolts (block or jump). | Goes off like a balloon, zips around the tent and pops into confetti |

Confetti can also burst into a regular match (Hamilion stays in the Bosses menu only).

- Test: `godot --fixed-fps 60 --path . -s tools/arena_test.gd`

## Grab button, finishers, Hamilion
- **Grab** has its own button: E (or H) on the keyboard, the "Захват" button on the touch pad, L3 on a gamepad. Block + Punch no longer grabs.
- **Finishers:** from round 2, when the opponent has 25% HP or less and is close, press **Punch + Block** together. A skull and a hint appear over the enemy, and on phones both buttons glow. A finished fighter cannot be revived. The bot can finish you too.

| Fighter | Finisher | Fighter | Finisher |
|---|---|---|---|
| Fox | Fox Fire | Guard | Under Arrest |
| Wolf | Moon Howl | Hammer | Hammer of Doom |
| Crane | Crane Dive | Phantom | Void Cuts |
| Boulder | Rockslide | Boiler | Boiler Blast |
| Spark | Thunderbolt | Blade | Thousand Blades |

- **Hamilion** (chameleon boss, Dusty canyon) switches into the look and moves of Inferno, Frost, Shade and Thunder. Its colour shows which form it is in. In its own form it steals the fighters' combos. It can use any fighter's finisher in any round. When beaten, it sheds its skin and a small lizard runs away.
- Test: `godot --fixed-fps 60 --path . -s tools/fin_test.gd`

## New fighters (ids 10–13; bosses moved to ids 100–104)

| Fighter | Side | Traits |
|---|---|---|
| Tiger | Player | Berserk. Damage grows as his HP drops, up to ×2.2. Below 50% HP he shouts "Berserk!", glows red and his eyes burn. |
| Mantis | Player | Attacks 1.65× faster, walks 1.55× faster, scythes on his forearms. Lower HP and damage. |
| Volt | Enemy | Every melee hit sends lightning and stuns longer. From range he throws lightning balls. Jumps very high, leaving sparks. |
| Knight | Enemy | Enters with a **crossbow**, a new weapon: 6 bolts, aim pose, Punch to shoot. |

- The crossbow also drops from the sky and costs 45 Bunty in the shop.
- New finishers:
  - Tiger: Tiger Rampage
  - Mantis: Mantis Harvest
  - Volt: Overload
  - Knight: Volley
- Test: `godot --fixed-fps 60 --path . -s tools/roster_test.gd`

## Vibration, the beach, the ship and arenas that remember (1.5.0)

**Vibration** (`scripts/haptics.gd`, autoload `Haptics`). Each pattern is a sequence of pulses with its own strength and pauses, not one flat buzz:
- Menu: tap, select, confirm.
- Fighting: your hit, heavy hit, combo, lightning, taking a hit, a heavy hit, block, parry, grab.
- Enemy strikes: a soft nudge as the enemy winds up an attack; during an enemy combo, one beat per strike on the exact frame the blow lands (stronger on the 3rd strike and on a named combo), so the rhythm matches the screen.
- Big moments: ultra (rising), finisher (double heartbeat), KO (fading).
- Sea: the swell, a big wave, a slip, overboard.
- Results: round won or lost, match won (fanfare) or lost (slow fade).

It works on phones (amplitude on Android 8+) and on gamepads. The menu has a "Vibration" switch, and the APK requests `VIBRATE`.

**Beach.** Gulls fly over and drop eggs. An egg on the head costs 5 HP, staggers and slows, and yolk drips down. Sometimes a chick hatches from an egg and runs away. Palm trees are hazards and coconuts can be thrown. There is no surprise boss here; the surprise is the ship. It sails in, docks, and one fighter calls the other aboard. The camera glides to the gangplank, then a sea loading screen with ship tips wipes in.

**Ship.**
- The deck rocks: the world tilts and heaves, and fighters slide to the low side.
- Every 8–14 s a big wave knocks both fighters off their feet.
- Fish jump onto the deck. Stepping on one while walking or attacking makes you slip, and a flying fish can slap you.
- A fighter knocked or slipping past the deck edge (no rail there) falls into the sea and loses the round.

**Arena mood** (saved per map, from −3 to +3). Wins push it up and losses push it down:

| Map | After wins | After losses |
|---|---|---|
| Beach | Lighthouse burns, the sandcastle grows | Lighthouse goes dark and smokes, the castle washes away |
| Port | Lighthouse burns | Lighthouse goes dark |
| Canyon | Cacti bloom | Vultures circle |
| Snow | Northern lights | Blizzard |
| Bamboo | Petals fall | Lanterns go out |
| Ship | Your flag flies | Black flag, torn sail |

Test: `godot --fixed-fps 60 --path . -s tools/sea_test.gd`

## Multiplayer over the local network (1.6.0)

`scripts/net.gd` (autoload `Net`) and `scripts/netsync.gd`. Two players on one Wi-Fi network, each on their own device.

**Flow.** Main menu → **Multiplayer** → **Create room** or **Join room**.
- *Create room* (player 1) opens UDP port **83** and announces the room on the network (UDP broadcast, port 8384). The card shows the device's address.
- *Join room* (player 2) lists the rooms it hears, or takes player 1's address typed by hand.
- Both choose a fighter; the game waits until player 2 has chosen too. Then both vote for the arena: the same vote picks that arena, different votes pick one of the two at random.
- After the match both return to the fighter choice for a rematch. Leaving (pause → Menu) ends the room for both.

**Who sends what.** Player 1's copy (the host, port 83) runs the whole match; player 2's copy only sends input and draws what it receives.
- Host → player 2, once per match: the arena as XML (`NetSync.map_xml`: arena id, time of day, both fighters, every arena object with typed attributes).
- Host → player 2, every frame (`NetSync.snapshot`, ZSTD-compressed, about 2–4 KB): player 1's movement (X/Y, speed, facing) and pressed buttons (`p1`), the buttons player 2 may use right now (`avail`: punch, kick, block, special, ultra, grab, swap, finisher, ultra parry…), the bots' movements (`bots`: gulls, eggs, chicks, fish, Hamilion's lizard, Thunder's pilot, Confetti's teeth boxes), both fighters, particles, projectiles, the sea and the round state, plus the sounds and arena-wide vibrations of that frame.
- Player 2 → host, every frame (`NetSync.guest_input`): its movement on X/Y, the buttons held, and a press counter per button, so a press is never lost with a dropped packet.
- Reliable messages: hello/welcome, fighter picks, votes, start (with the XML), loaded, match over, bye.

**Ports.** Ports below 1024 need admin rights on Android, Linux and macOS. When port 83 cannot be opened the room uses **8383** and says so; player 2 finds it by the broadcast, and when typing an address it tries 83 first, then 8383. On Windows port 83 opens normally. The browser build has no UDP sockets, so the Multiplayer button is hidden there.

**What changes in a multiplayer match.** No bot, no surprise bosses, no revives, no Bunty rewards. The bot still learns in the background: both copies watch both players' moves (`_watch`) and fill the bot's player model and its answers (`Brain.watch`), saved when the match ends; the stats card shows how many moves it picked up there. Both fighters can parry each other's strikes and the ultra combo (the rings show for whoever is being hit). Pause only opens the card with Menu: the other player keeps playing. Player 2 feels its own hits, the hits it takes, the enemy's wind-up and each beat of an enemy combo, plus waves, quakes and KOs.

**Android.** The APK now asks for `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE` and `CHANGE_WIFI_MULTICAST_STATE`.

Test (two copies, real time, no `--fixed-fps`):
```
godot --headless --path . -s tools/net_test.gd -- host &
godot --headless --path . -s tools/net_test.gd -- guest       # add "ip" to type 127.0.0.1, "drop" to both for a host leaving mid-fight
```

## Confetti, falls, the ship exit, cutscene fades, finishers (1.7.0)
- **Varied KO falls** (`Fighter.ko_style`): on the back, face down, a spin, knees buckling first, or a bounce. The same fall never plays twice in a row; a thrown or airborne fighter never buckles at the knees.
- **Ship exit:** the winner who leaves the ship sprints to the deck edge, jumps over the rail and floats away under a parachute in their colours ("See you on shore!").
- **Smooth cutscenes:** during an ultra, grab, finisher, the boss summon and the ship voyage, the HP bars, timer, coins, pause button and touch pad fade out and back in instead of vanishing; the combo-cutscene darkening fades too.
- **Finishers:** pressing Punch a moment before Block now still starts the finisher (it used to start a jab).
- **Smarter bot:** continues a combo only when the hit landed (mixing punches and kicks, or three punches against a block), throws its ultra into an opening (a stagger, a whiffed strike, a jump), grabs a player who turtles, and backs off at low HP when the player's ultra is ready.

## Corners, mirror matches, rainbow paint, finisher haptics (1.8.0)
- **Corners:** a fighter pinned against a wall can no longer be walked through or locked in an endless string. The two bodies are kept apart on their current sides, with the middle point held off the walls (`_separate`, wider for bosses), and a hit on someone against the wall makes the attacker recoil instead (`_wall_push`).
- **Corner finisher** ("Cornered!"): four hits in a row on a fighter pinned in a corner start a cutscene for whoever lands them, player or bot. First a flurry against the wall, then the attacker grabs the victim, drags it backwards to the middle of the arena and slams it over the shoulder. A victim at 25% HP or less is knocked out; anyone else loses about a fifth of its HP and the round goes on from the open middle. Not against bosses or on the ship.
- **Mirror match in multiplayer:** when both players pick the same fighter, player 2 wears a second costume (`Fighter.make_alt`). Its colours are shifted, pale bodies become dark, and it gets a headband with streaming ribbons and a sash. The HUD shows "II" after the name.
- **Winner steps back:** after a knockout, and while the revive offer is open, the winner walks back from the fallen body, measured to its head, not its feet. When pinned between the body and a wall it hops over it. Then it taunts: fist pump, dance, flexing, "come on".
- **Rainbow coolant:** where it splashes, nearby arena objects and dropped items shimmer through the colours (`Pen.tint`), then fade back to normal over a few seconds. After about 7 seconds the rainbow coolant runs dry, the leak stops and the fluid is normal again ("The rainbow ran dry!").
- **Finisher haptics:** every blow inside a finisher gives a beat, slams and explosions a stronger one, and the final knockout a long fading rumble (`fin_hit`, `fin_heavy`, `fin_kill`). Player 2 feels them too.
- **Cutscenes:** arena objects, dropped items and puddles fade out smoothly during an ultra, grab or finisher, and come back afterwards.

## Grabs, five corner finishers, playtest fixes (1.9.0)
- **Grab:** the grabber stands an arm's length away (bigger for bosses) and holds the victim by the collar; the victim leans away and claws at the wrist. A boss lifts a normal fighter off its feet, a normal fighter reaches up to a boss. The throw always goes forward (harder into a hazard ahead), so the two never swap sides and nobody turns round on the spot.
- **No more spinning:** the side-memory in the body separation was removed; it fought throws and pushed fighters back and forth.
- **Ultra:** the touch buttons stay on screen during an ultra, so the parry and the breaker can be pressed. They still fade out for grabs, finishers and cinematics.
- **Dead means down:** a fighter at zero HP is always knocked out and takes no more input. A blocked boss ultra could leave the player at zero HP still standing and walking.
- **Five corner finishers**, never the same twice in a row: *Out of the corner!* (flurry, drag, slam), *Off the wall!* (kick into the wall, bounce, uppercut over the head, ground pound), *Suplex!* (clinch, knees, backwards throw, elbow drop), *Carousel!* (swung round by the arm, smacked into the wall, thrown into the middle), *Wall run!* (jabs, runs up the wall, flips off it into a drop kick, dash and slash). Each ends with the victim in the open.
- **Weapons in grabs and finishers** hang at the belt like a sheath (pointing down and back, away from the head) instead of sticking out of the fist through the victim. No items are picked up during grabs, finishers or celebrations.
- **Playtest fixes:** Hamilion copying Inferno could never change form again; a finisher could knock the victim out of the arena.

## Spinning knockout, weapons at the belt (1.9.1)
- **Spinning knockout** is a real turn now: the whole body does one cartwheel and then falls. Before, the fighter was flipped left-right every 0.09 s, which in the knockout slow-motion looked like endless mirroring. The fox's finisher whirl is a two-turn wheel of fire instead of the same flicker.
- **Weapons** of a fighter that is grabbed, in a finisher or knocked out hang at the belt, so no stick or blade pokes out of the head any more.

## Grab punch, falling coconuts, sea loading screen, lit objects (1.10.0)
- **Grab**: the grabber steps in to the victim instead of jumping into place, winds up the free fist and punches; the victim's head snaps back on the hit. A held rock, snowball or other throwable is put away during the grab (no more snowball in the mouth) and pops back into the hand when it ends.
- **Coconuts** no longer grow out of the sand: at the start of a round and after each respawn they shake in the palm crown, drop with a whoosh, bounce once and roll to their spot. A falling coconut can't be picked up.
- **Coconut hit**: the coconut cracks into two shell halves, white milk covers the head and runs down, then fades over a few seconds; the victim recoils with a whiplash (hips forward, head back).
- **Boarding** resets the phase of the rocking deck so it is independent of loading time.
- **Arena objects and dropped items** are drawn in their own layer through the fighters' light shader: they get the map's ambient, shade, rim light and fire glow, plus a slow sheen. The fighters' ground shadows are drawn above that layer.

## Turrets, fighters for Bunty, sea bosses, entrances, co-op vs a boss, nicknames (1.12.0)
- **Gunner** (player side) and **Sentry** (enemy side) set up a **turret** with Special: it unfolds an arm's length ahead and fires bursts of tracers at the enemy. Ammo is shared (24, shown on the HUD bar); when it runs out the turret blinks "out of ammo" and a **magazine floats down from the sky** on an orange parachute. Only its owner can pick it up (+12). Three hits smash the turret; after that the next one is ready 5 s later. The bot sets up its turret from range, walks to its magazines and backs off when hurt. Finishers: two turrets and a hail of tracers.
- **Fighters for Bunty**: **Panda** (250, slowly heals itself after 3 s out of trouble, up to 75 % HP) and **Raven** (350, a second jump in the air with a flap of feathers). On the select screen a locked fighter shows a padlock and its price; a tap buys it when there is enough Bunty. Both have their own finishers.
- **Sea bosses**: **Riptide** (Отлив, beach): dives into the sand, chases you as a fin and bursts up; calls a wave that rolls across the beach. Dies by sinking into the sea. **Captain Squall** (Капитан Шквал, ship deck): calls cannon fire on marked spots and throws an anchor on a chain that pulls you to him. Dies by running to the rail and going overboard.
- **Boss entrances**: no boss climbs out of the ground any more. Inferno comes down as a meteor, Frost freezes out of a blizzard, Shade gathers from crows, Thunder lands on rocket jets, Hamilion uncloaks, Confetti is fired from a circus cannon, Riptide leaps out of the sea, the Captain swings in on a rope. A boss that interrupts a match tears the sky open (a portal) or rises from the sea; only Inferno still cracks the ground.
- **Co-op in multiplayer**: in the lobby pick **"Together vs a boss"**, choose fighters, then vote for the boss. Both players fight one boss with **twice its HP**; the boss goes after the nearest player still standing. A fallen player gets up after 9 s with 35 % HP while the partner fights on; both down, or time up, and the boss wins. On the ship a player who falls overboard climbs back aboard. Fighters are `[player 1, boss, player 2]`; the guest steers fighter 2 (`game.coop`, `game.foe()`, `game.foes_of()`).
- **Profile**: the multiplayer menu has a nickname field (saved, up to 16 letters). Nicknames are exchanged when the players connect and shown in the lobby and over the HUD bars.
- Tests: `tools/extra_test.gd` (shop, turret, magazines, Panda, Raven, sea bosses, co-op played locally); `tools/net_test.gd -- host coop` / `-- guest coop` plays co-op over the network.

## Chrysanthemum, MAXIMUM, medicine, bull charge, sinking, XML arenas, bot sharing (1.13.0)
- **Chrysanthemum** (Хризантема, free, player side): a plant fighter. Her **grab** roots the enemy: vines grow up around it and hold it in place for 2.6 s (bosses 1.3 s), mashing buttons tears them sooner, and each rooting gives her +25 energy. **Special** grows **two plant golems** of bark and moss: they walk to the nearest enemy and hit hard (12 damage, big knockback), three hits smash one, they crumble after 12 s. Pinned against a wall or the rail she does a **thorn breaker** that throws everyone near her away (both players in co-op), every 8 s. Finisher: Deadly Bloom.
- **Captain in a corner**: instead of twitching against the rail he paws the deck, snorts and **charges like a bull** across the deck, hitting each player once and sending them sliding.
- **Sliding**: a boss's throw, knockout or bull charge sends the body **skidding** along the ground with a dust trail instead of stopping dead.
- **MAXIMUM** button (key M): once per boss fight, the boss loses half of the HP it has left. Works for the guest in co-op too.
- **Medicine**: a green flask that drops like other items; drinking it restores 32 HP smoothly over 4 s (green crosses rise from the fighter).
- **Sinking**: a body that goes over the ship's side, alive or knocked out (also after the round is decided), sinks in one of **five** ways: like a stone, floating then going under, corkscrewing, feet first, or drifting away; seen through the water, fading, with bubbles. With a revive, the player is pulled back aboard.
- **Parachutes** (magazines, the leaving winner): five canopy styles in the fighter's accent colour (stripes, star, checker, polka dots, square wing).
- **Arenas as XML** (`scripts/maps.gd`, `maps/*.xml`): an arena can be described by data only (palette, sun, clouds, parallax hills, ground, light, up to 6 arena objects) and is drawn by `Landscapes.generic`. **Oasis** ships as the first one. The files are checked strictly (size, id, colours, numbers clamped, known objects only).
- **Version handshake** (`net.gd`): hello/welcome carry the game version, the arenas and the number of fighters each device has. The host sends every XML arena the guest lacks (saved under `user://maps`, playable at once). Fighters and built-in arenas are program code, so those cannot be sent: what the other device lacks is greyed out in the lobby with a note to update it. A peer without the handshake (1.12 or older) is treated as having 1.12's fighters and arenas.
- **Bot sharing**: on connect player 2 uploads its bot's training data (response policy and habits from solo fights); player 1's device checks it (known actions and answers only, finite clamped values, size caps) together with its own, and merges it. During the match the bot trains on the host (the HUD shows moves seen and lessons for both players). At the end the host sends the trained model to player 2, whose device checks it again and applies it to its next fights.
- Tests: `tools/new_test.gd` (Chrysanthemum, golems, breaker, finisher, medicine, MAXIMUM, bull charge, slide, five sinkings, parachutes); `tools/net_test.gd -- host old` / `-- guest ip old` plays a device without the Oasis arena and without the newest fighter.

## Neural-network bot: tactics, memory, mistakes, self-play training (1.14.0)
- **A real neural network** (`scripts/nn.gd`): a multilayer perceptron with an **input layer of 40 neurons**, **two hidden layers** (32 and 16 neurons, tanh) and an **output layer of 14**, 2078 weights in all. It learns by backpropagation with the Adam optimiser. Weights are clipped and checked for broken numbers on load.
- **What the input layer sees:** distance (and near/mid/far), both health bars and the gap between them, energy and ultra meters, round time, whether the enemy is attacking and how far into the strike, blocking, hurt, in the air, just whiffed, how much room each fighter has to the wall, the player model's guess of the next move with its confidence, short-term memory (how often the enemy attacked, blocked, jumped, grabbed in the last 5 s), how the last answers went, the current tactic, and who holds a weapon.
- **What the output layer gives:** outputs 0–8 value the nine answers (block, step back, punch, kick, anti-air, special, grab, bait, rush), outputs 9–13 value the five **tactics**. The bot picks the best answer that makes sense right now (no grab from across the arena, no backing into a wall).
- **Tactics** for 4–6.5 s at a time: *pressure* (walk in, attack more, block less), *counter* (wait, block more, punish hard), *zone* (keep distance), *bait* (fake and punish), *grapple* (go for grabs). A tactic that is losing badly is dropped early. Each tactic is judged by the health swing while it was on, plus a bonus or penalty when the round ends.
- **Memory.** *Short-term* (this match): the enemy's recent moves and how each answer just went. An answer that cost health is held back in that situation for a while, so the bot does not repeat the same mistake. *Long-term* (saved in `user://bot_memory.json`): the network's weights, a replay memory of past situations (up to 3000 while playing, the last 500 saved) that is relearned a little at every decision (old lessons are not forgotten), and the player model.
- **Mistakes and learning:** the bot does not always play its best answer (more often on Easy, rarely on Hard). Each answer is judged by damage dealt minus taken in the next 0.9 s and the network is corrected at once; an answer that went badly is learned twice as hard. The menu shows the network, the rounds it was trained on, and in your fights the mistakes it made and how many it then did not repeat.
- **Trained by playing itself** (`tools/train_nn.gd`): the game runs headless at about 100× speed and the bot fights 5000 rounds from random weights on random arenas and fighters: against the hand-written bot, against an older copy of itself (self-play), and against seven scripted player styles (masher, kicker, turtle, jumper, rusher, grabber, mixed). Three seeds were trained, the best one ships as `ai/net.json` with its learning curve and the evaluation below (80 rounds per rival, learning off):

  | Rival | Untrained network | Trained network | Hand-written bot (1.13) |
  |---|---|---|---|
  | hand-written bot | 46 % | **79 %** | — |
  | masher | 89 % | **96 %** | 74 % |
  | kicker | 71 % | **99 %** | 74 % |
  | jumper | 91 % | **96 %** | 95 % |
  | rusher | 83 % | **95 %** | 73 % |
  | grabber | 61 % | **91 %** | 73 % |
  | mixed | 79 % | **95 %** | 84 % |
  | turtle | 100 % | **100 %** | 100 % |

  Rounds won by the bot. Retrain: `godot --headless --path . -s tools/train_nn.gd -- rounds=5000 fresh eval=80 seed=5`.
- **Multiplayer:** the bot's network weights travel with the bot model. The host checks the guest's weights (layer sizes, finite clamped numbers), averages them with its own and sends the result back.
- Tests: `tools/nn_test.gd` (gradient check, XOR, save/load, broken weights refused, inputs, masks, short-term memory avoids a repeated mistake, learning, tactics, weights in the bot model, a real fight).

## Clash, grab escape, a Special for every fighter, Aquarius (1.15.0)
- **Clash** (`scripts/specials.gd`): when two punches or kicks meet face to face (both fighters on the ground, both mid-swing), the fight can freeze into a tap duel. The screen splits into a **blue** half (player 1) and a **red** half (player 2 or the bot); the split slides towards whoever is losing. For 3 seconds both sides tap: on a phone, taps on your own half; on a keyboard or gamepad, presses of Punch, Kick or Block. **Whoever taps less loses 15 HP** and is thrown back; a tie pushes both apart. The bot taps 5, 7 or 9 times a second by difficulty. At most one clash every 12 s, none in co-op or against bosses.
- **Shove out of a grab:** during the seize and the wind-up of the punch, **Block** pushes the grabber away. Nobody is hurt; the grabber skids back smoothly, staggers for half a second and cannot grab again for 4 s. On a phone the pad stays up during a grab you are caught in, and a hint shows. Bots shove free too, more often on Hard.
- **Every fighter has their own Special** (full energy bar), no two alike:

  | Fighter | Special |
  |---|---|
  | Fox | Fire tail: a burning dash, the enemy keeps burning (2 HP every 0.5 s for 2 s) |
  | Fang | Howl: stuns whoever is in front (dazed, stars) |
  | Crane | Dive: up high, then a diving kick at the enemy |
  | Boulder | Earthquake: a crack runs along the ground both ways (jump it), unblockable |
  | Spark | Ball lightning: a slow glowing ball |
  | Warden | Counter stance: a blow that lands in the first 0.85 s is answered at once (16), also swats projectiles |
  | Hammer | Boomerang club: thrown, flies out and comes back |
  | Phantom | Behind you: vanishes, appears behind the enemy and strikes, unblockable |
  | Boiler | Boiling steam: a cloud that scalds and slows for 3 s |
  | Blade | Instant cut: dashes through the enemy, the cut opens a moment later |
  | Tiger | Claws: three quick swipes |
  | Mantis | Sickle sweep: knocks the enemy off its feet (jump it) |
  | Volt | Call of thunder: two lightning strikes on the enemy's spot (marked) |
  | Knight | Shield charge: a long charge that throws the enemy far |
  | Gunner / Sentry | Turret (Gunner fires bursts, Sentry fires rockets) |
  | Panda | Rolling panda: rolls into the enemy like a ball |
  | Raven | Flock: five crows fly at the enemy |
  | Chrysanthemum | Living golems (unchanged) |
  | Aquarius | Water form (below) |

- **Aquarius** (Водолей, free, id 19). *Grab:* water wraps the enemy and **freezes it in a block of ice** (1.5 s, 0.8 s for a boss); Aquarius melts, flows round behind it, rises and **strikes from behind** (14, unblockable), the ice shatters. *Special:* he **turns into water** — a puddle that wanders over the arena on its own for 4 s, flows under the enemy's feet (splash, 3 damage and a slow once a second), then **gathers back into a body from the feet up**. Special again reforms early. A blow that reaches the puddle splashes it and Aquarius reforms at once, taking the damage. He has his own finisher (water column, ice pillar, shatter).
- **The puddle dodges by itself, with a trained network** (`ai/water.json`, inputs 12 → hidden 16 → 3 outputs: flow left / stay / flow right, a decision every 0.12 s). Trained by `tools/train_water.gd`: in real headless fights a hard bot with a random fighter attacks the puddle again and again; Q-learning with a replay memory (struck = −1, every step alive +0.03), the best network kept by regular checks. 6000 forms, about 6 minutes. Share of water forms that got struck (300 forms each, same attackers):

  | Puddle | Struck | Damage per form |
  |---|---|---|
  | stands still | 86 % | 9.1 |
  | flows at random | 87 % | 8.8 |
  | untrained network | 62 % | 6.4 |
  | **trained network** | **28 %** | **2.6** |

  In play it keeps learning gently from every form (same rule, small steps, only while the game runs). Retrain: `godot --headless --path . -s tools/train_water.gd -- forms=6000 eval=300 fresh`.
- Tests: `tools/spec_test.gd` (every Special lands, the guard counter, Sentry's rockets, a clash starts from two punches, the faster tapper wins and the loser drops exactly 15, an idle player loses to the bot, the grab push, bots escaping on Hard, Aquarius's freeze, flow behind and backstab, the water form wanders and reforms, a kick on the puddle ends it).

## Bot or AI: the opponent switch (1.16.0)
- **Main menu → Opponent: Bot / AI.**
  - **Bot** has two levels, **Easy** and **Medium**.
  - **AI** has no levels: press it and the opponent fights at full strength with the network trained the longest.
  - A line under the settings says what the chosen opponent was trained on.
  - Old saves set to Hard start on the AI.
- **Each opponent has its own network and its own memory** (`scripts/ai.gd`, `LEVELS`):

  | Opponent | Network | Trained on | Reflexes (reaction, blocks, mistakes) | Memory file |
  |---|---|---|---|---|
  | Bot Easy | `ai/net_easy.json` | **600 fights** | slow, blocks rarely, 30 % random answers | `user://bot_memory_easy.json` |
  | Bot Medium | `ai/net_medium.json` | **800 fights** | medium, 12 % random answers | `user://bot_memory_medium.json` |
  | AI | `ai/net.json` | **4 000 000 fights** (1.21.0; 1.20.0: 1 605 000, before: 5000) | fast, blocks and punishes, 4 % random answers | `user://bot_memory.json` |

- **Training.** All three were trained from random weights by `tools/train_nn.gd` in the 1.15 game (own Specials, clash, grab escape, Aquarius). Opponents: the hand-written bot, an older copy of itself, and seven scripted player styles.
  - Easy and Medium learned with their own reflexes.
  - The AI learned with Medium's 12 % exploration and plays with its own fast reflexes. Learning with its own 4 % exploration gave a weaker network: 60 % vs the hand-written bot instead of 69 %.
  - Three AI runs with different seeds ended close together: 82–83 % on average against the styles. The best one against the hand-written bot is shipped.
- **Results** (rounds won, evaluated with learning off, 60–80 rounds per rival, each opponent with its own reflexes):

  | Opponent | vs the hand-written bot (same reflexes) | vs the 7 player styles, average | untrained, same test |
  |---|---|---|---|
  | Bot Easy (600) | 61 % | 70 % | 49 % / 54 % |
  | Bot Medium (800) | 57 % | 80 % | 44 % / 62 % |
  | **AI (5000)** | **69 %** | **84 %** | 51 % / 76 % |

  Retrain:
  - Easy: `godot --headless --path . -s tools/train_nn.gd -- rounds=600 fresh eval=60 diff=0 level=easy out=res://ai/net_easy.json`
  - Medium: the same with `rounds=800 diff=1 level=medium out=res://ai/net_medium.json`
  - AI: `rounds=5000 eval=80 diff=2 train_diff=1 level=ai out=res://ai/net.json seed=5`
- **Updates:** when the game ships a newly trained network, the weights a player's opponent learned from an older one are replaced; the player model (habits) is kept.
- **Multiplayer:** bot sharing carries the level. Networks of different levels are not averaged together.
- Test: `tools/foe_test.gd`. It checks:
  - three networks with 600 / 800 / 4 000 000 fights;
  - the switch, levels and memory files;
  - the menu row fading for the AI;
  - no mixing of levels over LAN.

## Godot 4.8 and the Godot splash screen (1.17.0)
- The project runs on **Godot 4.8** (was 4.3). It opened without changes; Godot 4.8 adds a `.uid` file next to each script and shader, and they are kept in git.
- **Boot splash:** the standard "Godot Engine" logo on Godot's grey, shown for at least 1.5 s at start (`application/boot_splash/minimum_display_time`).
- **Android:** built with the 4.8 templates, target API 36 (Android 16), minimum API 24. Exporting needs Android SDK **build-tools 36.1.0** and **platforms;android-36**; the release workflow installs them.
- The release workflow downloads Godot 4.8 and checks its SHA-512 sums.
- `build.sh` and local builds need Godot 4.8 and its export templates.
- Every test passes on 4.8 (`nn`, `smoke`, `flow`, `feature`, `sea`, `boss`, `arena`, `lose`, `roster`, `fin`, `extra`, `new`, `spec`, `foe`), and so do the four LAN modes (duel, `old`, co-op, host leaving).

## Start-up screen with the bouncing ball (1.18.0)
- The game now starts on `scenes/boot.tscn` (`scripts/boot.gd`). It redraws the **"Circle Jump"** splash from [godot-awesome-splash](https://github.com/duongvituan/godot-awesome-splash) by duongvituan (MIT) without the addon.
- **While the game loads, a white ball keeps bouncing** on a black screen, squashing on the ground and stretching in the air. A faint line at the bottom shows the real progress.
- **Loading is real:**
  - the main scene with every script, shader and data file is loaded on a worker thread (`ResourceLoader.load_threaded_request`);
  - every sound is synthesised in slices per frame (`Sfx.load_step`), so matches later start without waiting for sounds.
- **The Godot logo never shows before everything is in memory.** Godot's own boot image is switched off (black screen only).
- When everything is loaded and the ball touches the ground:
  1. the ball makes one big jump while the letters **GODOT** pop up from the middle;
  2. it hops once more and bursts into the Godot logo (a ring flies out);
  3. the letters dip, **"Game engine"** fades in, and the game's menu takes over (about 3.3 s).
- Assets in `splash/`:
  - the Godot logo (by Andrea Calabró, CC BY 4.0, as shipped with godot-awesome-splash);
  - the fonts Lilita One and Roboto Condensed Light (SIL Open Font License; license texts next to them);
  - the MIT license of godot-awesome-splash.
- Test: `tools/boot_test.gd`. Loading is slowed down there with extra sound jobs. It checks that:
  - the ball bounces until everything is loaded;
  - the logo is never drawn before that;
  - the final animation plays in full;
  - the game's main scene takes over.

## Updates from GitHub inside the game (1.19.0)
- **`scripts/updater.gd`** (autoload `Updater`) watches the GitHub releases of this repository. It checks at start-up and then every 20 minutes for a newer `vX.Y.Z` release with a `dust-and-steel-X.Y.Z.apk` asset.
- **At start-up** (`scripts/boot.gd`), if a newer version is out:
  - it is downloaded right on the start-up screen;
  - a bar shows the percentage and megabytes, and the ball keeps bouncing until the file is in;
  - after 3 s a tap lets the player in early, and the download goes on in the background.
- **Integrity before installing.** The downloaded file must match:
  - the size GitHub reports;
  - the ZIP header of an APK;
  - the **SHA-256 digest GitHub publishes for the asset**.

  A file that fails is deleted and never installed. Only a file that passes goes to Android's package installer, which also refuses an APK signed with another key.
- **Integrity of the installed game.** At start-up the SHA-256 of the installed APK is compared with the digest of the official release of the same version. The screen says "verified" or "differs from the official build". Local builds signed with another key always differ.
- **Permissions at start-up** (once per version):
  - installing packages, which is needed to update;
  - access to all files, as requested. The updater itself does not need it, and Google Play would not accept it.

  Both open Android's settings screens.
- **Notification during play.** If a new version comes out while the game runs, the menu shows a card: "New version X", with the changelog in three groups (**Added / Fixed / Coming next**) and **Download / Later**.
  - The download runs in the background. During a fight only a **small plate** at the top shows "Update X is downloading · 40%".
  - When the file is downloaded and verified, the menu offers **Install**. During a fight the plate says it installs after the fight.
  - On desktop and web, Download opens the release page instead.
  - It is an in-game notification: an Android system notification would need a native plugin.
- **Changelog:** `CHANGELOG.md` has a section per version (`## 1.19.0` → `### Добавлено / Исправлено / Будет`). The release workflow puts that section into the GitHub release, and the game parses the release notes into the three groups.
- APK permissions added: `REQUEST_INSTALL_PACKAGES`, `MANAGE_EXTERNAL_STORAGE`.
- Test: `tools/update_test.gd` against `tools/update_server.py`, a stand-in for GitHub that streams a fake APK slowly. It checks:
  - version comparison and changelog parsing;
  - every integrity check;
  - the start-up download: bar, bouncing ball, verification, installer, game;
  - the menu card with all three groups;
  - the background download with the plate during a fight;
  - Install;
  - a tampered file rejected and deleted.

  Run: `python3 tools/update_server.py 8765 & godot --headless --fixed-fps 60 --path . -s tools/update_test.gd -- port=8765`

## Checking duel flow

Use a test profile. The game stores settings and match history as it plays.
From the Godot project folder, run the following checks with a fixed simulation rate.

~~~sh
godot --headless --fixed-fps 60 --path . -s tools/flow_test.gd
godot --headless --fixed-fps 60 --path . -s tools/arena_test.gd
~~~

The flow test checks bot spacing, pause, wall knockouts, boss timeouts, map data and repeated language switches. The arena test uses a stationary opponent to isolate collisions. For the two-process LAN test, pass the same arena ID to both copies to force a particular vote, for example `-- host grotto` and `-- guest ip grotto`.

## The AI trained on 1.6 million fights (1.20.0)
- **`tools/train_long.sh`** keeps training the AI's network from the shipped one, in chunks of 100 000 rounds, on every CPU core (4 copies of the game that average their weights every 100 rounds), and resumes after a restart. `GODOT=… TARGET=4000000 DIR=train_run tools/train_long.sh`; a file `train_run/STOP` stops it.
- **Varied rivals every round** (`tools/train_nn.gd vary`): the hand-written bot at a random level, older copies of the network (a pool of 8), the seven player styles, and random "personas" with their own reaction time, range, kicks, grabs, jumps, blocks and mood swings in the middle of a round. The network itself also plays with different reflexes round to round.
- **Learning rate** goes down as training goes on: `0.002 / sqrt(1 + rounds / 50000)`.
- **Picking a network:** after each chunk it plays 250 rounds against each of 9 rivals with learning off; the best one is kept. A candidate is then re-checked on rounds it was not picked on (`eval_seed=777`, 400 per rival) before it ships. With only 60 rounds per rival, a network that looked 1.8 % better turned out 1 % weaker.
- **Result** (rounds won, 400 rounds per rival, eval_seed 777):

  | Rival | AI 5000 | **AI 1 605 000** |
  |---|---|---|
  | hand-written bot | 61 % | **65 %** |
  | masher | 76 % | **82 %** |
  | turtle | 86 % | **88 %** |
  | mixed | 85 % | **87 %** |
  | grabber | 89 % | **90 %** |
  | jumper | 99 % | 99 % |
  | rusher | 87 % | 86 % |
  | persona | 80 % | 78 % |
  | kicker | 74 % | 73 % |
  | **average** | **81.9 %** | **83.1 %** |

- **Honest note:** the score stayed flat around 82 % from 5000 to 1.3 million rounds and only then moved up. The network is small (2078 weights); the gain is real but modest. Training goes on toward 4 million rounds; a better network replaces this one only if it wins the re-check.
- `ai/net.json` `meta.curve` holds the score after every chunk; `meta.before_net` / `meta.after_net` the table above.

## The AI trained on 4 million fights (1.21.0)
- The long run reached **4 000 000 rounds** (about 24 hours of training on 4 cores, resumed after 3 container restarts). The network at 4 million replaces the 1 605 000 one.
- **Re-check** on rounds neither network was picked on (400 rounds per rival, two different sets):

  | Rival | 1 605 000 (seed 991) | **4 000 000 (seed 991)** | 1 605 000 (seed 777) | **4 000 000 (seed 777)** |
  |---|---|---|---|---|
  | hand-written bot | 61 % | **65 %** | 65 % | 64 % |
  | kicker | 75 % | **79 %** | 73 % | **77 %** |
  | persona | 77 % | **81 %** | 78 % | **80 %** |
  | masher | 80 % | **84 %** | 82 % | 80 % |
  | grabber | 92 % | 91 % | 90 % | 92 % |
  | mixed | 84 % | 85 % | 87 % | 85 % |
  | rusher | 88 % | 86 % | 86 % | 87 % |
  | turtle | 87 % | 87 % | 88 % | 87 % |
  | jumper | 99 % | 98 % | 99 % | 100 % |
  | **average** | **82.6 %** | **84.0 %** | **83.1 %** | **83.6 %** |

- **Honest note:** from 1.3 million rounds on the score stayed between 81 % and 85 % (one evaluation of 2250 rounds has about ±1.5 % of noise). The 4-million network is better than the 1.6-million one on both re-checks, by 0.5–1.4 %: a small gain. Against the 5000-round network of 1.16 it wins about 2 % more rounds on average and 3–4 % more against the hand-written bot. This network (2078 weights) looks close to its ceiling; a bigger jump would need a bigger network.
- `meta.curve` in `ai/net.json` has the score after each of the 43 chunks.

## Canyon dust on the start-up screen and a new icon (1.22.0)
- The start-up screen (`scripts/boot.gd`) has a little dust from the first arena, the Dusty canyon: 14 motes drift over the ground the way the canyon's 26 do, in the canyon's morning dust colour, and every landing of the ball kicks up a puff of soft clouds that fly out, slow down, swell and fade (the same clouds a landing fighter raises). The big final jump comes down with a bigger puff. The dust fades in with the ball and out with the logo.
- New icon (`icon.svg`): a sword with a steel blade, gold crossguard and pommel and a wrapped grip, stuck in the canyon ground at sunset, with dust where the blade goes in.
- `tools/boot_test.gd` passes.

## Eight hours of AI training

This branch continues the 4,000,000-round network from commit `a774c27` for **232,738 additional rounds**. The AI now loads 4,232,738 rounds of experience. Bot Easy and Bot Medium retain their original networks.

Two Godot 4.8 workers trained for 28,862 seconds of active wall time across 195 batches. The last batch ran 62 seconds beyond the eight-hour target. They varied reflexes, player styles, characters and arenas, faced frozen copies of their own network and averaged weights every 100 rounds per worker. Each round completed, including strikes that led to a clash. The time budget excludes breaks between batches and evaluation.

[Batch history](tools/results/eight-hours.jsonl) records elapsed time, cumulative rounds and a SHA-256 digest per checkpoint. [Evaluation results](tools/results/eight-hours.json) include both model digests, points and damage ratios. The checkpoint diagnostics in `meta.curve` describe the last batch. The sample counter follows the primary worker, while the round count includes both workers.

### Evaluation

Each network played 250 duels against each of nine rivals with weight updates off. Both runs used the same seed for each matchup at 60 Hz. A win scores one point, a draw scores half a point and a loss scores zero.

| Rival | Original | After training |
|---|---:|---:|
| classic | 170 | 167 |
| grabber | 242 | 241 |
| jumper | 250 | 250 |
| kicker | 244 | 246 |
| masher | 245 | 244 |
| mixed | 249 | 248 |
| persona | 245 | 246 |
| rusher | 240 | 245 |
| turtle | 250 | 250 |
| **Points out of 2,250** | **2135** | **2137** |
| **Score** | **94.89%** | **94.98%** |

The difference of two points on this set is too small to establish a reliable improvement. The AI gained five points against rushers and lost three against the classic bot. This test resets the matchup seed and short-term observations for each duel, so compare the two columns here separately from older release benchmarks.

### Reproduce the comparison

The comparison used the roster at commit `5c4c7e6`, before Deimas joined. Use that revision in a separate worktree to reproduce the seeded matchups.

Run from the Godot directory on Linux with Python 3.10+ and Godot 4.8 on PATH.

```sh
godot --headless --import
mkdir -p ../bench
git show a774c27:godot/ai/net.json > ../bench/base.json
for net in ../bench/base.json ai/net.json; do
  godot --headless --fixed-fps 60 -s tools/train_nn.gd -- eval_only fast diff=2 eval=250 eval_seed=97039 start_from="$PWD/$net" report="$PWD/../bench/score-$(basename "$net")"
done
```

### Run another training session

```sh
python3 tools/train_timed.py ../bench/run --base ../bench/base.json --hours 8
```

The number of rounds depends on the hardware. Omit `--base` to begin from the current game weights. Run the same command again to resume from `latest.json`. A file named `STOP` in the run directory pauses training after the next batch. Move that file away before resuming. The trainer writes `final.json` after reaching the time target and leaves the game files untouched.

## Vibration AI and the install fix (1.24.0)

### Vibration AI
- **`scripts/haptic_ai.gd`** is a small network (62 → 48 → 32 → 16) that turns a blow into a vibration. Inputs:
  - the item, one of 36: fist, kick, weapons, gloves, boots, thrown things, projectiles, hazards, medkit, magazine, a picked-up weapon;
  - the item's properties: mass, hardness, sharpness, ring, and its texture (thud, ring, crunch, buzz, prick, waves and others);
  - the situation, one of 6: hurt (you were hit), hit (you hit), block, near (an explosion nearby), pick (pick-up), break (a weapon broke);
  - damage, speed and distance.

  The output is 16 frames of 20 ms with the amplitude of each. Neighbouring frames of nearly the same strength merge into one pulse.
- **The teacher** (`teacher()`) holds the rules of a good vibration. The damage sets the strength, the mass sets the length, metal rings in bursts, snow crunches, lightning buzzes, a cactus pricks, a medkit beats in soft waves. A blow with bare hands keeps the patterns the game already had. The network learns these rules: it cannot be better than the teacher. Running a network instead of the rules keeps one smooth model for every item, situation and damage value, and new items only need their properties.
- **In the game** `Haptics.feel(item, role, damage, speed, distance)` is called for weapon hits and blocks, projectiles, explosions nearby, hazards, pick-ups and broken weapons (`scripts/game.gd`). A strong vibration has a higher priority than a weak one. The settings menu has an "AI vibration" switch; off, the old patterns play.
- **Trainer** `tools/train_haptic.gd`. Each epoch is 3000 random blows (item, situation, damage with the item's base damage, speed, distance) in batches of 32, Adam, the learning rate falls on a cosine curve over the time budget. After every epoch the network is measured on a fixed validation set (seed 777, 40 blows per item) that it never trains on:
  - **mse**, the error against the teacher;
  - **recog**, how often an item is recognised by its vibration alone (the nearest average vibration of an item), next to the teacher's own score;
  - **order**, how often a harder blow vibrates harder.

  The best epoch by mse is kept.
- **The 2-hour run.** Four variants trained in parallel, one per CPU core, 115 minutes each:

  | Variant | Network | Idea | Epochs | Best epoch | Val mse | Recog | Order |
  |---|---|---|---:|---:|---:|---:|---:|
  | 0 | 48·32 | plain | 2932 | 2846 | **0.000023** | 81.5 % | 1.00 |
  | 1 | 64·32 | curriculum: base damage first, noise at the end | 2329 | 1639 | 0.000042 | 80.7 % | 1.00 |
  | 2 | 32·24 | hard blows drawn more often | 4444 | 4002 | 0.000028 | 81.1 % | 1.00 |
  | 3 | 48·32 | noisy inputs | 2912 | 2377 | 0.000148 | 85.7 % | 1.00 |

  Variant 0 is in the game (`ai/haptic_net.json`, 5120 weights, 8,538,000 samples). The teacher itself recognises 82.5 % of items, so variant 0 is within 1 % of it. Variant 3's higher recognition comes from blurring the damage, which makes a kick feel wrong (its kick error is 0.0027, about 70 times that of variant 0), so it is not used. `meta.curve` keeps the scores per epoch.
- Run: `godot --headless --path . -s tools/train_haptic.gd -- minutes=115 variant=0 out=/tmp/hap.json`. Check a network: `-- eval_only start_from=/tmp/hap.json report=/tmp/r.json`.
- Test: `tools/haptic_test.gd` checks the training record, the error, recognition, all 108 item and situation pairs, that a bomb hits harder than a snowball, that a harder rock vibrates more, the in-fight hooks and the switch.

### Why updates did not install, and the fix
- **Two causes, each one enough for Android to refuse:**
  - **Different signature.** Releases 1.22 and 1.23 are signed with the temporary project key (`signing-temp/`). APKs built in other places were signed with another key. Android updates an app only with an APK signed by the same key.
  - **Lower version code.** CI used `15 + run number`, so 1.23.0 had code 22, lower than an earlier local build's 25. Android refuses a lower version code. Now the code comes from the version: `X.Y.Z` → `X·1000000 + Y·10000 + Z·100 + 99`, and a prerelease `-rc.N` uses `N` in place of 99. 1.24.0 is 1240099. This is in `.github/workflows/android-release.yml` and `export_presets.cfg`.
- **The game checks the signature before installing.** `scripts/apk_sign.gd` reads the certificate from the APK signing block (v3, v3.1, v2) of the downloaded file and of the installed game. If they differ, the updater goes to state `conflict` and never opens the installer. Instead:
  - `scripts/backup.gd` copies the progress (settings, Bunty, fighters, bot memory) to `Documents/DustAndSteel/save`; this needs access to all files, which the game asks for;
  - the verified APK is copied to `Download`;
  - the menu card explains: uninstall the game, install the file from Download.
- **After the reinstall** the start-up screen sees a fresh install with a backup and restores the progress once, then reloads the settings.
- `tools/update_test.gd` covers it with `tools/fixtures/signed_temp.apk`, a tiny APK signed with the temporary key: the certificate is read, a different installed key gives a conflict, the progress and the APK are copied, the installer stays closed and a fresh install gets its progress back.

## Adaptive multiplayer link, loading steps, the ship's button, MAXIMUM recharge, Hamilion's arenas (1.25.0)

### Snapshot link (`scripts/netcodec.gd`)
- The host runs the match and sends player 2 a snapshot every frame: the fighters, the fight state, the bots, the sea. The lobby has a **Link** switch. Player 2's choice is sent on connect and used for the match:
  - **Adaptive** (default):
    - **Deltas.** Every packet is a delta against the newest snapshot that player 2 confirmed. The confirmation (`ack`) rides on player 2's input packets. A delta lists changed keys three levels deep (snapshot → fighter → field) and removed keys.
    - **Compression.** A packet of 160 bytes or more is compressed with zstd when that makes it at most 85 % of its size.
    - **Keyframes.** A whole snapshot goes at the start, every 2 s, every 0.5 s when more than 5 % of packets are lost, and whenever the confirmed base is more than 30 snapshots old. A keyframe larger than one UDP datagram (1392 bytes) goes on the reliable channel: ENet resends its pieces rather than losing the whole frame.
    - **Link adaptation.** ENet's round trip and packet loss are read every frame. Over 10 % loss, over 160 ms or over 600 KB/s, only every second frame is sent, and its sounds ride with the next packet. Back under 4 % loss, 110 ms and 300 KB/s, the full rate returns.
    - **Rebuilding.** Player 2's phone keeps the last 64 rebuilt snapshots and patches each delta onto its base, without changing the base.
  - **Original:** every frame the whole snapshot, uncompressed.
- Measured in `tools/net_test.gd` (two processes on one machine, about 1100 snapshots):

  | Link | Bandwidth | Bytes sent | Smaller by |
  |---|---:|---:|---:|
  | adaptive | 198 KB/s | 722 KB for 11.5 MB of snapshots | 16× |
  | original | 1795 KB/s | 11.5 MB | 1× |

  The rebuild took 0.2–0.3 ms per frame. No delta arrived without its base.
- `tools/netcodec_test.gd` streams 900 snapshots of a real fight through the encoder and decoder with 0 %, 10 % and 30 % of packets (and acks) lost. Every shown snapshot equals the host's value by value. Adaptive packets averaged about 2 KB against 16.8 KB for the original ones (8.4× smaller in this single-process test), and the link drops to half rate and back.
- Devices on 1.24 or older keep the old format: the host sends whole snapshots to them, and the decoder reads an old host's snapshots.

### The match AI is the host's
At the handshake the host tells player 2 which AI runs the match (its level and how many fights trained it). The lobby shows it.

### Multiplayer loading steps
The ink loading screen lists the steps at the top left:
1. Assets, with a bar.
2. Player data: the nicknames, the fighters and the match AI, sent by the host after the map.
3. The map from the host.
4. The wait for the server's answer.

Player 2 confirms the map and the player data. It reports itself loaded only when all three are in. The host lifts the curtain for both.

### The ship waits for "Board!"
- The docked ship waits 6 s with a **Board!** button that counts down (key B). Player 1, player 2 or the bot can press it. The bot decides after 1.2–4.8 s and presses more often when it is losing.
- Nobody presses: the ship pulls up the gangplank and sails out of sight in 5 s. It does not come back in that match.

### Touch buttons in cutscenes
`game.pad_hidden()` fades the pad out and back in for:
- a grab you cannot push out of;
- a finisher;
- a boss entrance or summon;
- the voyage;
- the end of a round;
- a revival;
- an ultra you throw or watch.

The fighter an ultra is thrown at keeps the pad for the parry and the breaker.

### MAXIMUM recharges
After use it recharges over 25 s of fighting, 10 s longer after each further use. While recharging, the button is greyed with the seconds left.

### Hamilion's arenas
- Copying a boss, Hamilion takes the fight's backdrop to that boss's arena. Turning back into itself, it takes it to the next arena of a shuffled tour of all arenas. Beaten, it takes it home.
- The old arena is drawn on a second layer over the new one and fades out over 1.8 s.
- Only the picture changes. The fight keeps its own arena, hazards and sea.

### Deimas's forms have their own health
- A form (the copied rival, the fox, the raven) gets 60 % of that fighter's base health, between 40 and 80. Deimas's own health waits.
- Blows in the form wear the form down. At zero the form breaks: Deimas is back with the health he had, staggered but not knocked out. A form cannot be finished off.
- Hamilion's copies keep one health bar.

### Tests
- `tools/v125_test.gd`: the MAXIMUM recharge, the ship leaving and the bot boarding, the pad in cutscenes, Deimas's form health, Hamilion's arenas.
- `tools/netcodec_test.gd`: the codec on its own.
- `tools/net_test.gd`: both link modes (add `original` to the guest), the loading steps and the match AI.
- `tools/feature_test.gd`: the surprise boss deciding the match.

## Multiplayer for player 2, falls, the sore part, distance and 3D sound (1.26.0)

### Why player 2 lagged, and the new link
- **The cause.** Graphics ran at 60 fps all along. Player 2's phone drew the newest snapshot as it came, so every late packet froze the picture and the next one jumped. Its own fighter moved only after a full round trip. Each side also kept packets until its next frame.
- **Sending** (`scripts/net.gd`). Snapshots leave by the clock, 60, 30 or 20 a second depending on the link, and at once when a strike, a hit or the phase changes. ENet's throttle for unreliable packets is off and packets leave immediately. Sparks and numbers are sent once and moved by player 2's phone. Sounds repeat until confirmed.
- **Playback** (`scripts/netplay.gd`). Snapshots wait 18–160 ms, as long as the network's unevenness needs. Frames between two snapshots are blended. When the next one is late, the movement goes on for up to 120 ms.
- **Prediction.** Player 2's own fighter moves from its buttons at once by the host's rules. When the host's answer differs, the correction melts away over a few frames.
- **Measured** with `tools/net_bench.gd` through `tools/bad_wifi.py`, a simulated network on one machine, 14 s a run:

  | | 1.25.0 | 1.26.0 |
  |---|---:|---:|
  | uneven Wi-Fi: frozen frames of the walking opponent | 10.2 % | 0.2–1.3 % |
  | bad network: the same | 38.3 % | 0.1–0.9 % |
  | uneven Wi-Fi: press → own movement, median / p95 | 100 / 150 ms | 50 / 117 ms |
  | bad network: the same | 183 / 217 ms | 33 / 150 ms |
  | traffic on uneven Wi-Fi | 65 KB/s | 30 KB/s |

  Real phones and real Wi-Fi are not measured yet.
- Devices on 1.25 and 1.24 get the old format.
- Snapshots of the Canyon were refused by a check added after 1.25.0, which would have frozen player 2's picture there. Fixed before any release; `tools/v126_test.gd` now sends every arena.

### Health bars, the sore part, falls, costumes
- `game.bars` glides behind the real health and remembers the last blow (`red`) and how empty the bar is (`low`). `Render.bar_colors` mixes the colours.
- `Fighter.sore` counts damage by body part. At 20 HP or less the sorest part turns red (`sore_k`).
- `FALL_BY` and `TUMBLE_BY` in `scripts/game.gd` map combos and blows to falls and tumbles.
- `Fighter.dress` gives costumes to all fighters at once, by ids and Deimas's forms: no two look the same, and the one who is really that fighter keeps the first costume. Both devices work it out from the same snapshot.

### Multiplayer level
The host's lobby has Bot easy, Bot medium and AI. The level drives the co-op boss; a duel has no bot. The menu's own setting returns when the room closes.

### The bot's sense of distance (`scripts/spacing.gd`)
- **Input:** an occupancy grid of 16 places (28 px each) by 8 moments (0.05 s apart) with 4 layers: the opponent, the reach of its strike, walls and projectiles, and the opponent being open.
- **Network:** 1429 weights. Stem → Fused-MBConv → MBConv with squeeze-and-excitation → head. The blocks are those of EfficientNetV2 and the output is an occupancy grid, the idea of occupancy networks. It is not the published EfficientNetV2 model, which has over 20 million weights and is made for photographs.
- **Output:** for each place, how likely a strike lands there in the next 0.4 s and how likely the opponent can be hit from there.
- **Training:** `tools/train_spacing.py` on 271,127 pictures from 1000 fights recorded by `tools/train_nn.gd log=FILE`. Tested on 500 other fights (average precision, 1 is perfect):

  | | network | rule "in reach now" | average for the place |
  |---|---:|---:|---:|
  | where a strike will land | 0.645 | 0.420 | 0.271 |
  | where the opponent can be hit | 0.754 | 0.473 | 0.316 |

- **In the fight:** the bot steps back from a strike it can walk away from and blocks one it cannot, does not walk into a swing, and answers an opening at once. Easy, Medium and AI trust it to different degrees. Bosses do not use it.
- **Effect:** against the hardest rival, the hand-written bot, the AI won 68.2 % of 280 rounds with it and 65.7 % without it, and took 55.1 damage a round instead of 58.8. The difference is within the noise of the measurement: do not read it as a proven gain.
- It runs on another core ten times a second, about 3 ms an answer on the build machine.

### 3D sound (`native/`, `scripts/audio.gd`)
- `native/src/space.cpp` is a GDExtension built on parts of the [Amplitude Audio SDK](https://github.com/AmplitudeAudio/sdk) (Apache-2.0): its HRIR sphere, its summing FFT convolver and its reverb. The SDK's engine, mixer, sound banks and audio device are not used: Godot keeps the device, and the game's sounds are synthesised at start.
- Every sound stands between two of 15 fixed directions, each with the measured responses of a head (SADIE II, subject H12). A moving fighter never switches filters, and the cost does not grow with the number of sounds.
- Each arena has its own echo (`Sfx.ROOMS`). A soft limiter keeps a loud combo from crackling.
- Measured in `tools/space_test.gd`: a sound at the edge of the screen is 13 dB louder and 0.55 ms earlier in the near ear. 24 sounds at once cost 22 ms of one core per second of sound on the build machine.
- Build: `native/build.sh linux | arm64 | arm32 | mac` (the mac one is untested). Web, Windows and macOS have no library in the repository and use Godot's panning; Godot prints a message about the missing library there. Licences: `audio/NOTICE.txt`.

### Tests
- `tools/v126_test.gd`: bars, the sore part, falls, costumes, the multiplayer level, playback and prediction.
- `tools/space_test.gd`: the spacing model against the trainer's own numbers, the 3D sound.
- `tools/ads_test.gd`: when ads may appear, that a lost or failed ad never holds the game, the banner's place, and the "no ads" purchase (paid, cancelled, failed, refunded, offline, reinstalled).
