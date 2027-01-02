# RE4 Coop for up to 4 players (4P v18, .dll version)

Online co-op for up to 4 players in Resident Evil 4 (2023, Steam). This version has no program to run: players extract a zip into
the game folder, open the game and press F10.

What is in the zip:

| File in the game folder | What it is | Where it comes from |
|---|---|---|
| `dinput8.dll` | REFramework, not modified | official build `nightly-01474` of [praydog/REFramework](https://github.com/praydog/REFramework), SHA-256 `605F8AC29AAE51686626062502355369E9801D6A8DC1637775EF0DAEE369A4BF` |
| `reframework/plugins/re4_coop_4p.dll` | the network part | [`plugin`](plugin) |
| `reframework/autorun/*.lua` | the co-op itself, as readable scripts | [`scripts`](scripts) |
| text files and `modinfo.ini` | instructions and licenses | [`package`](package) |

## What the plugin does

`re4_coop_4p.dll` is a REFramework plugin. The scripts hand it the data of this player, it sends that to the other players in the
session, and hands theirs back.

- **Network.** Only for the co-op session: UDP port 27400 when joining by IP, or a Steam peer-to-peer connection through the
  `steam_api64.dll` that the game itself already uses. Data goes only to the players in the session. The mod has no server.
- **Nothing hidden.** It does not touch the game's memory or code, installs nothing, downloads nothing, does not update itself,
  starts no program, and is not packed or obfuscated.
- **Files.** It writes only inside the game's `reframework` folder: the exchange files, options and log in `reframework/data/coop`,
  and a copy of two Windows fonts for the name tags. Scripts left by older versions of this mod go to `reframework/coop_guardados`.

| Source file | What is in it |
|---|---|
| [`plugin.cpp`](plugin/src/plugin.cpp) | start, and the loop between the scripts and the network |
| [`net.cpp`](plugin/src/net.cpp) | the session of up to 4 players: joining, passing packets on, ping, coming back after a drop |
| [`steam.cpp`](plugin/src/steam.cpp) | Steam room, invites and connection |
| [`channel.cpp`](plugin/src/channel.cpp) | the two files shared with the scripts |
| [`status.cpp`](plugin/src/status.cpp) | what the F10 menu shows when something is missing |

## Building

On Ubuntu 24.04 (or WSL), from the root of the repository:

```
sudo apt install g++-mingw-w64-x86-64-posix cmake
cmake -S 4-players/plugin -B build -DCMAKE_TOOLCHAIN_FILE=mingw-w64.cmake -DCMAKE_BUILD_TYPE=Release
cmake --build build
python3 4-players/package/make_zip.py build/re4_coop_4p.dll dinput8.dll RE4Coop-4P-v18-dll.zip
```

This gives the same `re4_coop_4p.dll` that players download, byte for byte. The hash is in
[`package/re4_coop_4p.dll.sha256`](package/re4_coop_4p.dll.sha256), and the "4-players plugin" workflow of this repository builds it
in public and checks it at every change. `dinput8.dll` is the one from REFramework's `RE4.zip`.

Visual Studio 2022 also builds the plugin (`cmake -S 4-players/plugin -B build -A x64`), with another hash.

## Compatibility

Everyone in the session needs 4P v18, either this .dll version or `RE4Coop-4P-v18.exe`; the two connect to each other. It does not
connect to 4P v17 or older, nor to the 2-player versions.

## The program version

[`exe-version`](exe-version) has the source of `RE4Coop-4P-v18.exe`, the console program that did the same job from outside the
game. It uses the scripts of this folder, except for the three in `exe-version/scripts`. To build it, copy REFramework's
`dinput8.dll` into `third_party/REFramework/` at the root of the repository and run in `4-players/exe-version`:

```
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

## State of the tests

- Checked in simulations with 4 players: the real plugin and the real network script, by IP and through a stand-in for Steam, .dll
  and program versions mixed, a player or the host closing the game and coming back, networks that drop large packets.
- Not checked yet: the .dll version in a real game with 2 or more PCs.
- Known problem: one player's game closed during a 4P v11 session. 4P v12 fixes the most likely cause; it still has to be confirmed in play.

Back up your saves before trying it.

## Changes

- 4P v18
  - Gore looks the same for everyone: heads, arms, legs, blood and wounds.
  - Ashley's section (Chapter 9): each player solves their own puzzles and uses their own elevators and keys; enemies stay the same for
    everyone. A player who is behind no longer gets stuck at the library elevator.
  - Fixed getting stuck in the church light puzzle when a friend finished it first. Same for other puzzles, cranks and levers.
  - Arriving late to a cutscene no longer leaves you unable to move or locked outside, and wave fights also start for who is a bit behind.
  - Enemies: dead ones no longer fall out of the map with their item; Mendez, El Gigante and Salazar are no longer moved by another
    player's game while they grab someone; protection against crashes in the Mendez chase and the boss fights.
  - Characters: the laser follows the gun with Ashley, Ada and Hunnigan; your friend's weapon sits correctly in the hand; Ada, Wesker, Krauser
    and HUNK no longer show up headless and in a T-pose; switching back to Leon no longer leaves the previous character frozen.
  - Fewer small stutters. Works with older REFramework builds and warns who has one; the one included in the zip is recommended.
  - Removed the "Show debug text" option from F10 > Display.
- 4P v17
  - If a friend uses a face or outfit mod you don't have, the game no longer rebuilds that part over and over: you see the normal look.
  - Less repeated work per frame, for the host and for guests.
  - Guests can also invite friends to the same Steam room.
  - The trapdoors in Luis's cabin and in the barn attic open for everyone, and the pipe-locked door on the island opens for each player.
  - Fixed: HUNK getting stuck in the neck break when an enemy grabs him, and enemies standing up and falling again after it; the
    flashlight staying in the hand after a dark area; bear traps, laser bombs and dead animals being different for who dropped and came
    back; joining the wrong player when the host briefly left the Steam room.
- 4P v16
  - Text chat: Y to write, Enter to send. The key can be changed or turned off in F10 > Players.
  - Simplified Chinese in the F10 menu.
  - Wesker rushes the enemy from a distance when he strikes, and HUNK's neck break plays in full.
  - Fixed a memory leak: old character models and their files stayed in memory until the game was closed.
  - More doors, levers and puzzles of the story are shared.
  - Krauser's fights, Saddler and the minecart ride wait for everyone and start together (F6 goes without waiting). Del Lago's sync is
    always on, and the boat fuel waits for everyone.
  - Fixed: crash when a friend picked up the item you were placing in your case; keys already used or sold coming back; enemies dying in the
    middle of your melee when a friend shoots them.
- 4P v15
  - Enemy difficulty: Hard, Very hard, Nightmare or your own values for health, damage and stagger, with separate values for bosses.
    The host picks it and it applies to everyone right away.
  - Ada's own accessories, with their effects (F10 > You). Needs Separate Ways.
  - HUNK's neck break, up close on common enemies. The animation is still being polished.
  - Drop items on the floor from the case, for anyone to pick up.
  - A heartbeat line under your friends' names shows their health.
  - Krauser (knife fight and final fight) and Saddler share health, position and phase.
  - Del Lago: the boat waits for everyone, all damage counts on the same health, and the fight ends for everyone at once.
  - Fixed: crash when a friend opened the village closet and killed the villager inside; dead enemies that kept spinning on the ground;
    nearby enemies that took too long to appear; Ashley's footsteps after a friend pulled her away; knife slashes of other characters
    that hit too hard.
  - If the game gets stuck on a black screen when you quit, it closes by itself after about 10 seconds.
  - Less work per frame for each connected player and for character swaps.
- 4P v13
  - An item you give to a friend falls on the floor and everyone sees it. Whoever picks it up first keeps it.
  - A small panel opens by itself next to the case to give ammo, healing items, gunpowder, resources and grenades.
  - Marker of each friend on the game's map, and a small square minimap that can be turned off or moved in F10 > Display.
  - Ashley has no distance limit any more: she goes with whoever called her last.
  - The notices about story items are no longer written on the screen. The list is in F10 > Game.
- 4P v12
  - Story keys, items, doors, levers and puzzles count for everyone, also for who joins later or loads an older save.
  - One Ashley for everyone. In the part where you play as her, one for each player.
  - Merchant requests count for everyone, and the snake no longer repeats its sound.
  - Crash fixes for random enemies, and for scenes that start with the case, the map or Esc open during online play without pause.
  - The menu says why the PCs do not connect, and players come back by themselves when the host opens the room again.
  - Leon's High hair shows for the others. Option to hide the other players in cutscenes.
- 4P v11, .dll version: the program became a plugin inside the game. In the scripts, only the menu messages about the program changed.
- 4P v11: characters no longer flicker when someone changes character or outfit; animations of another character no longer get
  stuck; who the enemies go after works again as in 4P v8, so a player who arrives late finds the enemies there; in fly mode the mouse
  turns the camera; cutscenes, elevators and cable cars wait up to 5 minutes for the others, with a countdown (F6 starts right away).
- 4P v10: enemies in sync when control passes from one player to another; kicks, melee and running of each character.
- 4P v9: final chapters in sync (crane wall, Krauser, Saddler, jet ski), gates, levers and padlocks shared, Hunnigan, outfits,
  online play without pause.
- 4P v8: the same seed for everyone when the host starts a new game.
- 4P v7: Steam rooms and invites, besides joining by IP.
- 4P v6: the second phase of the enemies is the same for everyone, and fewer healing items with random items on.
- 4P v5: lighter scripts and exchange with the game.
- 4P v4: everything from v105 to v107 (ladders, crates, chests and drops in sync, item sharing, random items, more mini-bosses).
- 4P v3: fixes a crash in random enemies (a Regenerador or Iron Maiden outside the island).
- 4P v2: random enemies and random guns for 4 players, and the menu says what is missing for each player.
- 4P v1: first version for 4 players.

## Credits and licenses

- [REFramework](https://github.com/praydog/REFramework) by praydog, MIT License: `plugin/third_party/reframework/LICENSE.txt`.
- [miniz](https://github.com/richgel999/miniz), MIT License: `plugin/third_party/miniz/LICENSE`.
- Enemy spawn table in `scripts/coop_aleatorio.lua` from [BioRand for RE4R](https://github.com/biorand/re4r), MIT License,
  Copyright (c) 2024 Ted John. The license text is at the top of that file.
- Mod by Kovacs, made with the help of AI. Permissions: see the mod page on Nexus Mods. Not affiliated with Capcom.
