# Multiplayer Mod - Resident Evil 4 (RE4 Coop)

Online co-op for Resident Evil 4 (2023, Steam), made with REFramework: Lua scripts for the co-op and a small plugin for the network.
There is no program to run. Players extract a zip into the game folder, open the game and press F10.

Author: Kovacs. Each version is in its own folder:

- [`2-players`](2-players): the version for 2 players (v121), as a REFramework plugin (`re4_coop_2p.dll`), and the source of the program
  that did the same job before (`RE4Coop-v121.exe`).
- [`4-players`](4-players): the version for up to 4 players (4P v18), as a REFramework plugin (`re4_coop_4p.dll`), and as a program
  (`RE4Coop-4P-v18.exe`).
- [`uninstaller`](uninstaller): `RE4Coop-Uninstall.exe`, which removes the program versions of the mod from the PC.

The 2-player and the 4-player versions do not connect to each other. Older source, such as v107, is in the history of this repository.

## Changes

These are the changes of the 2-player version. Those of the 4-player version are in [its README](4-players/README.md#changes).

- v121
  - Gore looks the same for both: heads, arms, legs, blood and wounds.
  - Ashley's section (Chapter 9): each player solves their own puzzles and uses their own elevators and keys; enemies stay the same for
    both. A player who is behind no longer gets stuck at the library elevator.
  - Fixed getting stuck in the church light puzzle when your partner finished it first. Same for other puzzles, cranks and levers.
  - Arriving late to a cutscene no longer leaves you unable to move or locked outside, and wave fights also start for who is a bit behind.
  - Enemies: dead ones no longer fall out of the map with their item; Mendez, El Gigante and Salazar are no longer moved by another
    player's game while they grab someone; protection against crashes in the Mendez chase and the boss fights.
  - Characters: the laser follows the gun with Ashley, Ada and Hunnigan; your partner's weapon sits correctly in the hand; Ada, Wesker, Krauser
    and HUNK no longer show up headless and in a T-pose; switching back to Leon no longer leaves the previous character frozen.
  - Fewer small stutters. Works with older REFramework builds and warns who has one; the one included in the zip is recommended.
  - Removed the "Show debug text" option from F10 > Display.

- v120
  - If your partner uses a face or outfit mod you don't have, the game no longer rebuilds that part over and over: you see the normal look.
  - Less repeated work per frame, for the host and for the guest.
  - The trapdoors in Luis's cabin and in the barn attic open for both, and the pipe-locked door on the island opens for each player.
  - Fixed: HUNK getting stuck in the neck break when an enemy grabs him, and enemies standing up and falling again after it; the
    flashlight staying in the hand after a dark area; bear traps, laser bombs and dead animals being different for who dropped and came
    back; joining the wrong player when the host briefly left the Steam room.

- v119
  - Text chat: Y to write, Enter to send. The key can be changed or turned off in F10 > Partner.
  - Simplified Chinese in the F10 menu.
  - Wesker rushes the enemy from a distance when he strikes, and HUNK's neck break plays in full.
  - Fixed a memory leak: old character models and their files stayed in memory until the game was closed.
  - More doors, levers and puzzles of the story are shared.
  - Krauser's fights, Saddler and the minecart ride wait for both and start together (F6 goes without waiting). Del Lago's sync is
    always on, and the boat fuel waits for both.
  - Fixed: crash when your partner picked up the item you were placing in your case; keys already used or sold coming back; enemies dying in the
    middle of your melee when your partner shoots them.

- v118
  - Enemy difficulty: Hard, Very hard, Nightmare or your own values for health, damage and stagger, with separate values for bosses.
    The host picks it and it applies to both right away.
  - Ada's own accessories, with their effects (F10 > You). Needs Separate Ways.
  - HUNK's neck break, up close on common enemies. The animation is still being polished.
  - Drop items on the floor from the case, for anyone to pick up.
  - A heartbeat line under your partner's name shows the health.
  - Krauser (knife fight and final fight) and Saddler share health, position and phase.
  - Del Lago: the boat waits for both, all damage counts on the same health, and the fight ends for both at once.
  - Fixed: crash when your partner opened the village closet and killed the villager inside; dead enemies that kept spinning on the ground;
    nearby enemies that took too long to appear; Ashley's footsteps after your partner pulled her away; knife slashes of other characters
    that hit too hard.
  - If the game gets stuck on a black screen when you quit, it closes by itself after about 10 seconds.
  - Less work per frame for each connected player and for character swaps.

- v116
  - An item you give to your partner falls on the floor and both of you see it. Whoever picks it up first keeps it.
  - A small panel opens by itself next to the case to give ammo, healing items, gunpowder, resources and grenades.
  - Marker of the partner on the game's map, and a small square minimap that can be turned off or moved in F10 > Display.
  - Story keys, items, doors, levers and puzzles count for both, also for who joins later or loads an older save.
  - One Ashley for both players, at any distance: she goes with whoever called her last. In the part where you play as her, one each.
  - Merchant requests count for both, and the snake no longer repeats its sound.
  - Crash fixes for random enemies, and for scenes that start with the case, the map or Esc open during online play without pause.
  - Clicking Host no longer closes the Steam room, and the menu says why two PCs do not connect.
  - The notices about story items are no longer written on the screen. The list is in F10 > Game.
  - Leon's High hair shows for the partner. Option to hide the partner in cutscenes.

- v114, .dll version: the program became a plugin inside the game. In the scripts, only the menu messages about the program changed.

- v114: characters no longer flicker when someone changes character or outfit; animations of another character no longer get stuck;
  in fly mode the mouse turns the camera; cutscenes, elevators and cable cars wait up to 5 minutes for the partner, with a countdown
  (F6 starts right away).

- v113: enemies in sync when control passes from one player to the other; kicks, melee and running of each character.

- v112: final chapters in sync (crane wall, Krauser, Saddler), gates, levers and padlocks shared, Hunnigan, outfits, online play
  without pause.

- v111: the same seed for both players when the host starts a new game.

- v110: Steam rooms and invites, besides joining by IP.

- v109: the second phase of the enemies is the same for both players, and fewer healing items with random items on.

- v108: lighter scripts and exchange with the game.

- v107 (1.1.25): fixes a crash in random enemies: a Regenerador or Iron Maiden outside the island closed the game when it tried to
  walk back to its spot (v91 to v106). Saves already started keep working. Random guns on the map now appear only in the 4 places
  where the game itself has a gun; the other 26 spots go back to their item, or to a random one with random items on, and guns
  you already picked up stay with you. When both players pick up the same item at once, only one keeps it (the host). Sharing
  items is now an option, off by default, next to the random options in F10 > Enemies; ladders, crates and chests stay in sync.
  Checked in simulations, not yet in a two-player game. Both players need this version.

- v106 (1.1.24): a more intense random mode, for new games. Random enemies: more than twice the mini-bosses, in a wider mix, with
  Verdugo (can be turned off) and Iron Maiden now in the pool; a mini-boss that took a regular enemy's place always drops a prize.
  Random guns: 30 spots instead of 15, 17 guns instead of 15, ammo for a gun you already own, and shuffled shop prices. New option,
  random items: 274 ammo, herb, grenade, resource and money spots, 104 treasures swapped among themselves, and part of what crates
  and enemies drop. Keys and story items never change. The revive time is now 15, 30 or 60 seconds, next to the random options in
  F10 > Enemies, and the revive notice has a new look with a countdown both players see. Games started before keep their old
  enemies and guns. Checked in simulations, not yet in a two-player game. Both players need this version.

- v105 (1.1.23): ladders one of you knocks down or lets down, and crates, barrels and chests one of you breaks or opens, now do the
  same in the other's game. Crates and enemies drop the same item for both, decided by the host, and what one picks up is gone for
  the other (ammo, resources, herbs, sprays, grenades; money goes to both). Guns, keys and treasures stay one each. The host can turn
  it off in F10 > Game. Changing character now restarts the co-op by itself. Also a fix for a likely cause of crashes: sounds, muzzle
  flashes and hits are no longer requested on a partner body or gun the game already deleted. Checked in simulations, not yet in a
  two-player game. Both players need this version.

- v104 (1.1.22): with random guns on, a new game can now start with any of the 15 guns, shotguns and rifles included, with ammo
  for it in the case. Chicago Sweeper, Handcannon, rocket launchers and DLC guns stay out. Checked in simulations, not yet in a
  two-player game. Both players need this version.

- v103 (1.1.21): the menu (F10) and the program's window now say what is missing when two players don't connect: your partner is
  still on the title screen, their game is closed, the mod isn't running there, Radmin VPN is off, wrong IP, or no answer. Before,
  two connected PCs looked disconnected until both players were in the game. The program shows the game folder it uses, prefers
  the one Steam lists, notices when the game was opened first or from another folder, and tells you if REFramework is not the
  version tested with the mod (press T to swap it; the old file is kept). If a network drops large packets, the two programs
  switch to smaller ones by themselves. Checked in simulations, not yet in a two-player game. Both players need this version.

- v102 (1.1.20): random guns now also change the starting pistol (one of the other four pistols, in a new game) and the shop: the
  13 guns sold for pesetas swap places, so each one shows up at another gun's time and price. The spinel trades, upgrades and
  guns you already own stay the same. Checked in simulations, not yet in a two-player game. Both players need this version.

- v101 (1.1.19): after a game over. The mod waits one second before it touches the new body: it used to ask the game about a body
  that was still being built, and could lay the new character on the ground. Reviving works again after a game over (it could
  stay off until the next load). Your partner's body is rebuilt if the game deletes it while an area reloads. Checked in
  simulations, not yet in a two-player game. Both players need this version.

- v100 (1.1.18): random guns, off by default (F10 > Enemies, host only). 15 guns are shuffled over 15 places on the map: the four
  guns the campaign leaves on the ground and eleven spots that had a little ammo, gunpowder or money. Both players find the same
  gun in the same place and each picks up their own. Story items, the starting pistol, the merchant and enemy drops stay the
  same. Checked in simulations, not yet in a two-player game. Both players need this version.

- v99 (1.1.17): black screen at the village binoculars. Before a cutscene, the game waits with a black screen and everything
  paused until every actor of the scene exists; if a villager had not spawned, it waited forever. Now the binoculars only open
  the scene when it can play, and any other cutscene that uses map enemies ends by itself if it gets stuck like that. The log
  says which enemy is missing and why. Checked in simulations, not yet in a two-player game. Both players need this version.

- v98 (1.1.16): cutscenes. Ten enemies that eight cutscenes use as actors are no longer shuffled by random enemies (the village
  binoculars, the chainsaw man in the village, the cabin with Luis, and scenes in the castle, at the wharf and on the island).
  While you are in a cutscene, the mod no longer asks for enemies or story flags, and your partner's hits and kills wait for it
  to end. Checked in simulations, not yet in a two-player game. Both players need this version.

- v97 (1.1.15): random enemies for the player who joins. If the shuffle arrived with the area already open, that player could
  keep the regular enemies until the area loaded again. The game is now searched in two ways and checked again while you play.
  Checked in simulations, not yet in a two-player game. Both players need this version.

- v96 (1.1.14): the separate run for Ashley and Luis, added in v94, was taken out. Swapped characters move with Leon's
  animations again. The program also deletes the script that v94 and v95 left in the game folder. Nothing else changed.
  Both players need this version.

- v95 (1.1.13): waits that were counted in frames now follow the clock, so they last the same at 30 or 144 FPS: the fall of a
  killed enemy, removing it afterwards, the check that an animal really died, asking for a missing enemy, the partner's
  scope and the retries of a character swap. Your partner's muzzle flash copies the exact place the game uses on your own
  weapon of the same model. Checked in simulations, not yet in the real game with two players. Both players need this version.

- v94 (1.1.12): Ashley and Luis run their own way when you play as them (taken out in v96). A stored shot is no longer
  reused after the area changes. Your partner's outfit waits for slow disks instead of turning into yours. The game sends
  30 packets per second at any frame rate. The partner's pose is matched by joint name when the two bodies are different, as
  in Ashley's part. A swapped character no longer misses its arm and height fit right after loading. Boss mode works for
  both players when either one turns it on. No more error lines in the REFramework log while nobody is connected. Checked in
  simulations, not yet in the real game with two players. There was no v93 release. Both players need this version.

- v92 (1.1.11): bug fixes. Hosting now accepts data only from the partner who joined, and joining only from the host.
  Starting a new game resets the co-op state, so deaths from the previous game no longer kill enemies in the new one. A key
  from your partner is given again after a game over. Grenades and laser bombs no longer take health twice. The partner's
  muzzle flash is created on their weapon, never on yours. The partner's body is let go as soon as the area unloads. Fly
  mode turns off when a save loads. "Restart the co-op" no longer picks up a downed player. "Show health above enemies"
  works by itself and is off by default. The menu stops saying "Connected" a minute after the partner's game closes.
  Clicking the program's window no longer pauses the connection. The program finds Steam in any folder, remembers a folder
  you paste, and warns if it is already open or if the two players have different versions. Both players need this version.
  Checked in simulations, not yet in the real game with two players.

- v91 (1.1.10): random enemies: more mini-bosses, and regenerators can show up in every region, with less health in the
  village and the castle. Games started on an older version keep their enemies; the new mix needs a new game. Both players
  need this version. In a real game, only the first area was played, by one player; later chapters and two players on two
  PCs were checked in simulations only.

- v90 (1.1.9): Wesker and Salazar in the character swap (experimental). Salazar keeps his real size, so with long guns the
  support hand can sit a little off the weapon. Both players need this version.

- v89 (1.1.8): random enemies now cover every chapter, the village square included, and mini-bosses are swapped for other
  mini-bosses. Bosses, enemies that act in a scene and a few others stay as they are. A swapped enemy counts as the original
  one where the game counts kills by enemy type; before, the story could stop in those places. Both players need this
  version, and the new mix needs a new game.

- v88 (1.1.7): fixes random enemies being swapped over and over in a new game until the game refused (v87). Each enemy is now
  swapped once. A door that the story locks again now stays locked. Enemies that stand still far from both players no longer
  change sides on a bad connection. Both players need this version. Checked in simulations, not seen in the real game yet.

- v87 (1.1.6): enemies stay the same in both games: one game controls each enemy at a time, position and animation follow
  one timeline, and health and deaths are matched. Going down now uses Ashley's animation; only one-hit kills (chainsaw,
  garrador, crushing traps) are real deaths, and falling into a pit puts you down next to your partner. Friendly fire: the
  bullet stops at your partner, with blood and a flinch. Random enemies: waves are shuffled too, with more variety. Both
  players need this version. Most of what changed from v81 to v87 was checked in simulations and has not been played by
  two people on two PCs yet.

- v86 (1.1.5): fixes a crash with random enemies. A swapped enemy was created with the settings of the enemy it replaced;
  now the original leaves the game's list first, and the new one only appears once its own settings are in place. Enemies
  tied to a scripted moment keep their original type. Both players need this version.

- v85 (1.1.4): revive your partner: whoever runs out of health goes down, and the other one holds the interact button next
  to them; if time runs out, if both are down, or if one dies in a way that can't be revived, it is game over for both (the
  host can turn either off). Random enemies now recognize a new game properly and can also be turned on right after it
  starts; bosses are never part of the shuffle. The list of unlocked doors is kept per campaign. Data left on disk by an
  earlier session no longer counts as a connected partner.

- v84 (1.1.3): doors open for both players when one goes through, then close on the game's own timer; optional random
  enemies on a new game and optional friendly fire (both off by default, only the host can turn them on); each character
  uses their own voice when hit and when dying; the character no longer turns invisible after a swap (parts built while
  the game was still reading the file got stuck; they are now rebuilt, and Leon stays visible until the new body is ready).

- v83 (1.1.2): character swap: every weapon now sits in the hand where it should. The script used to read the weapon's
  original place from the weapon itself; if it had already been shifted (hidden and shown again, scripts reloaded), the
  shift was applied twice and the weapon floated above the hand. It now reads that place from the game's own table.

- v82 (1.1.1): character swap: while aiming, the support hand no longer sits about 7 cm off the weapon. The game
  itself moves Leon's left hand to the (already shifted) weapon, and the script was adding the shift a second time.
  It now reads how much the game is holding the hand on the weapon and discounts it.

- v81 (1.1.0): new F10 menu: bigger, 8 tabs, its own mouse pointer (no Insert window needed; game input is paused
  while it is open), Paste IP / last IP buttons, a notice when RE4Coop.exe is closed, and new options (menu
  color, size, background and mouse speed, name tag, partner sounds, distance line, restart the co-op, enemy
  options). Player name comes from Steam by default. Character swap: when aiming through the iron sight or scope,
  both hands go to the weapon. Pulling a partner (F5) holds Leon still until the area is loaded and there is
  floor, and he goes back if it never loads. `coop_limbo.lua`: falling off the map brings you back to the last
  solid spot. `coop_cutscene.lua`: skip vote (1/2) and an optional wait for the partner (off by default).
  `coop_idiomas.lua`: Spanish, French, German, Italian and Russian (AI translations, not reviewed by native
  speakers). The exe now carries file information and a standard asInvoker manifest (`src/app.manifest`).

- v80 (1.0.9): bosses are fully synced again (position and attacks follow the host), tuned so they
  do not shake or teleport: the host always controls a big boss (20000+ HP, not a common enemy), no teleport,
  smooth slide up to 12 m/s with height, longer animation blends. Del Lago (player on the boat) only shares
  health and death. Automatic reset: when a save is loaded, the co-op scripts clear their state by themselves
  (like REFramework's Reset scripts); the co-op door list still resets only on a new game.

- v79 (1.0.8): smoother enemies and bosses, lighter per frame. The bridge now replaces remote.json in one
  step (the game used to read it half written several times per second) and writes a small counter file, so the
  game parses the partner packet only when a new one arrives. local.json is written without indentation and the
  outfit list goes in 1 of 5 packets. Logs are written at most every 2 s. Enemies: damage from both players is
  added up (dd), animation speed is measured, prediction up to 14 m/s (dogs), height follows flying enemies,
  calmer owner switching, faster return to the partner animation, a real hit on enemies killed by the partner
  that kept acting (RPG soldiers), and big bosses (20000+ HP, not common enemies) only share health and death.

- v78 (1.0.7): character swap: the support (left) hand now reaches the weapon on two-handed weapons. The
  left arm is bent with a two-bone IK (and the shoulder moves forward up to 20 degrees when the arm is too
  short), so the hand sits where Leon's hand is relative to the weapon. Option in F10 to turn it off.

- v77 (1.0.6): character swap: arms and hands now copy Leon's pose directly, so weapons sit in the hand
  of Ashley, Ada and the others; "Open the arms" slider per character (Krauser starts at 8 degrees);
  weapon-in-hand X/Y/Z sliders per character; looking through a scope the weapon stays exactly where the
  game puts it, so the scope is no longer off-center.

- v76 (1.0.5): the co-op door list now clears by itself only when you start a new game (loading a
  save keeps it, so doors your partner opened stay open). The "Clear list" button in F10 is still there.

- v75 (1.0.4): a weapon you don't have now plays its own exact sound on the partner: the program
  sends the weapon's sound file name and the other PC loads that file (falls back to a similar
  weapon of yours if the file doesn't exist in that game). With the character look swap on,
  aiming with a scope no longer makes the view sink a little every time. Enemies follow the
  partner's game faster (stronger pull, prediction counts half the ping) and a dead enemy is no
  longer forced into the fall animation over and over (it spun on the ground). Partner's keys can
  be received automatically when Leon stands still for 1 s (F10 > Options). The co-op door list
  clears itself when you load a save or start a new game. The character look swap no longer
  turns you invisible while the new character loads, and a first failed load can be retried by
  clicking again (no Reset scripts needed).

- v74 (1.0.3): less delay on the partner's character: the partner packet is read every frame
  (it was every second frame), smoothing is time based and faster, and the partner's position is
  predicted from their speed (at most 0.1 s ahead; it can be turned off in F10 > Players). The
  program now sends each packet within about 1 ms (Windows timer set to 1 ms). Weapons you don't
  have (including DLC weapons) now make sound and muzzle flash on the partner, using the matching
  trigger of one of your weapons with the partner's sound event, or your weapon's sound when that
  event is not loaded in your game. With the character look swap on, Leon's voice is muted and,
  when that character's voice is loaded in the area, their own grunts play (options in
  F10 > Players). Thrown grenades now use the thrower's aim arc on the other PC too. The program
  also removes the leftover 4-8 player scripts (`coop_clone_j*.lua`).

- v73 (1.0.2): with the character look swap on, the lantern (Leon's and Ashley's) stays visible
  and keeps its light. Before, the swap hid it together with Leon's worn accessories, so some
  places stayed dark. Only worn accessories (such as Leon's glasses) are hidden now.

- v72 (1.0.1): in the part where you play as Ashley, she no longer turns invisible. The character
  look swap (`coop_troca.lua`) now only acts on Leon; before, it hid Ashley's own body pieces
  because they use the same meshes as the "Ashley" look. Snakes are no longer synced between the
  two games (`coop_inimigos.lua`), because killing one in both games left its sound looping.

## What it does

- Shows your partner's Leon in your game, with their outfit, weapon, movement, sounds and grenades.
- Keeps enemies in sync between both games (position, animations, damage and deaths), plus a boss mode.
- Shared doors, gates, levers, small keys, ladders, crates, chests, traps (bear traps, laser bombs) and animals.
- Revive: whoever runs out of health goes down and the partner can pick them up (on by default, the host can change it).
- Optional, off by default, chosen by the host: random enemies, items and guns on a new game, friendly fire, and sharing of items.
- Cutscenes, elevators and cable cars wait for both players, and the case, the map and the Esc menu do not stop the game.
- Character swap: Leon, Ashley, Luis, Ada, Krauser, HUNK, Wesker, Salazar or Hunnigan, with 32 outfits (DLC outfits need the DLC).
  Several of them have their own running, kicks and melee.
- In-game menu (F10) with Steam invites and Host / Join, partner name tag, "Pull partner" (F5) when someone gets stuck,
  fly mode for the host (F3) and language selection (7 languages: English, Portuguese, Spanish, French, German,
  Italian, Russian).

Each player runs their own story; the mod syncs what happens around both players.

## How it works

- `scripts/*.lua` run inside the game through REFramework (`reframework/autorun`). `posicao.lua` hands the local player's state to the
  plugin and reads the partner's state from it. The other `coop_*.lua` scripts add features (enemies, items, doors, sounds, menu and
  so on) and share data through the same packet.
- The plugin (`reframework/plugins`) sends that data to the partner and hands theirs back, by UDP port 27400 or through Steam's own
  connection. Host, Join and the Steam invites are in the F10 menu.

Game data goes only to the players in the session. The mod has no server.

## Building

The commands are in the README of each folder: [`2-players`](2-players/README.md#building) and [`4-players`](4-players/README.md#building).
The workflows of this repository build both plugins in public and check that they are the files players download.

## Installing and playing

1. Back up your saves and close the game. If you used an older version, close the RE4Coop window too.
2. Extract the zip into the game folder, where `re4.exe` is, and replace files if asked.
3. Open the game from Steam. Both players should be at the same chapter and the same part of the level.
4. Press F10. One player invites the other through Steam, or clicks Host and shares their IP; the other accepts the invite, or pastes the
   IP and clicks Join. Green at the top means connected.

Keys: F10 menu, F5 pull partner, F6 start a cutscene without waiting, F3 fly mode (host only).

To uninstall, see the list of files in the README that comes in the zip ([2 players](2-players/package/README.txt),
[4 players](4-players/package/README.txt)).

## Credits and licenses

- Enemy spawn table in `coop_aleatorio.lua` from BioRand for RE4R, MIT License, Copyright (c) 2024 Ted John. The
  license text is at the top of that file.
- REFramework by praydog, MIT License. The license text is in `third_party/REFramework/LICENSE.txt`.
- Resident Evil 4 is a trademark of Capcom. This mod is not affiliated with Capcom.
- Mod code by Kovacs. Permissions: see the mod page on Nexus Mods.
