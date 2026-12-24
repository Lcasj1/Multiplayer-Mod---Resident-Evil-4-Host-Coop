# RE4 Coop for up to 4 players (4P v3, beta)

Source code of `RE4Coop-4P-v3.exe`, a separate version of the mod for up to 4 players. It is based on v104 of the 2-player
version. Everyone in the session needs this same exe: it does not connect to 4P v1, 4P v2 or the 2-player versions.

It passed simulations with 4 players and a connection test with 4 copies of the program on one PC. It has not been tested by
4 people in the real game yet. Back up your saves before trying it.

## Changes

- 4P v3: fixes the crash in random enemies that v107 fixed for 2 players: a Regenerador or Iron Maiden outside the island closed
  the game when it tried to walk back to its spot. The shuffle is the same, so campaigns started on 4P v2 can continue.
- 4P v2: random enemies and random guns for 4 players, protection against the black screen in cutscenes, and the menu says what
  is missing for each player.
- 4P v1: first version for 4 players, based on v96.

Not included: what changed in the 2-player version from v105 to v107 (ladders, crates, chests and item drops in sync, random
items, more mini-bosses, random guns only where the game has guns).

## How it differs from the 2-player version

- `src/Rede.cs` replaces `src/Receptor.cs`. One player hosts and the others join by IP over UDP port 27400. Players who can
  reach each other also exchange data directly. Data goes only to the PCs in the session.
- `scripts/coop_clone_multi.lua` draws one partner. The program writes it once for each player slot, as
  `coop_clone_j1.lua` to `coop_clone_j4.lua`.
- Each enemy is controlled by one player at a time. The host turns the random options on or off for everyone.

## Building the exe

Copy REFramework's `dinput8.dll` into `third_party/REFramework/` at the root of the repository (see the main README), then run
this in PowerShell, in this folder:

```
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

The exe is written to `4-players/dist/RE4Coop-4P-v3.exe`.
