# RE4 Coop for 2 players (v118, .dll version)

Online co-op for 2 players in Resident Evil 4 (2023, Steam). This version has no program to run: players extract a zip into the game
folder, open the game and press F10.

What is in the zip:

| File in the game folder | What it is | Where it comes from |
|---|---|---|
| `dinput8.dll` | REFramework, not modified | official build `nightly-01474` of [praydog/REFramework](https://github.com/praydog/REFramework), SHA-256 `605F8AC29AAE51686626062502355369E9801D6A8DC1637775EF0DAEE369A4BF` |
| `reframework/plugins/re4_coop_2p.dll` | the network part | [`plugin`](plugin) |
| `reframework/autorun/*.lua` | the co-op itself, as readable scripts | [`scripts`](scripts) |
| text files and `modinfo.ini` | instructions and licenses | [`package`](package) |

## What the plugin does

`re4_coop_2p.dll` is a REFramework plugin. The scripts hand it the data of this player, it sends that to the partner, and hands
theirs back.

- **Network.** Only for the co-op session: UDP port 27400 when joining by IP, or a Steam peer-to-peer connection through the
  `steam_api64.dll` that the game itself already uses. Data goes only to the two players in the session. The mod has no server.
- **Nothing hidden.** It does not touch the game's memory or code, installs nothing, downloads nothing, does not update itself,
  starts no program, and is not packed or obfuscated.
- **Files.** It writes only inside the game's `reframework` folder: the exchange files, options and log in `reframework/data/coop`,
  and a copy of two Windows fonts for the name tag. Files left by other versions of this mod go to `reframework/coop_guardados`.

| Source file | What is in it |
|---|---|
| [`plugin.cpp`](plugin/src/plugin.cpp) | start, and the loop between the scripts and the network |
| [`net.cpp`](plugin/src/net.cpp) | the connection by IP or Steam: joining, ping, packets in pieces when a network drops large ones |
| [`steam.cpp`](plugin/src/steam.cpp) | Steam room, invites and connection |
| [`channel.cpp`](plugin/src/channel.cpp) | the two files shared with the scripts |
| [`status.cpp`](plugin/src/status.cpp) | what the F10 menu shows when something is missing |

## Building

On Ubuntu 24.04 (or WSL), from the root of the repository:

```
sudo apt install g++-mingw-w64-x86-64-posix cmake
cmake -S 2-players/plugin -B build -DCMAKE_TOOLCHAIN_FILE=mingw-w64.cmake -DCMAKE_BUILD_TYPE=Release
cmake --build build
python3 2-players/package/make_zip.py build/re4_coop_2p.dll dinput8.dll RE4Coop-v118-dll.zip
```

This gives the same `re4_coop_2p.dll` that players download, byte for byte. The hash is in
[`package/re4_coop_2p.dll.sha256`](package/re4_coop_2p.dll.sha256), and the "2-players plugin" workflow of this repository builds it
in public and checks it at every change. `dinput8.dll` is the one from REFramework's `RE4.zip`.

## Compatibility

Both players need v118, either this .dll version or `RE4Coop-v118.exe`; the two connect to each other. It does not connect to v116 or
older, nor to the 4-player versions. The 2-player and the 4-player .dll do not run in the same game: the one installed last is used.

## The program version

[`exe-version`](exe-version) has the source of `RE4Coop-v118.exe`, the console program that did the same job from outside the game. It
uses the scripts of this folder, except for the three in `exe-version/scripts`. To build it, copy REFramework's `dinput8.dll` into
`third_party/REFramework/` at the root of the repository and run in `2-players/exe-version`:

```
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

Back up your saves before playing.

The list of changes of every version is in the [main README](../README.md#changes).

## Credits and licenses

- [REFramework](https://github.com/praydog/REFramework) by praydog, MIT License: `plugin/third_party/reframework/LICENSE.txt`.
- Enemy spawn table in `scripts/coop_aleatorio.lua` from [BioRand for RE4R](https://github.com/biorand/re4r), MIT License,
  Copyright (c) 2024 Ted John. The license text is at the top of that file.
- Mod by Kovacs, made with the help of AI. Permissions: see the mod page on Nexus Mods. Not affiliated with Capcom.
