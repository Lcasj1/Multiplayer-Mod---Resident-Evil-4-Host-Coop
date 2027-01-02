RE4 COOP - ONLINE CO-OP FOR 2 PLAYERS
Version v121 (.dll version), by Kovacs. For Resident Evil 4 (2023) on Steam.

There is no program to open any more. Everything runs inside the game.

INSTALL (both players)
1. Back up your saves.
2. Close the game. If you used an older version, close the RE4Coop window too. It is no longer needed.
3. Extract everything in this zip into the game folder, where re4.exe is. Say yes to replace files.
   In Steam: right-click the game > Manage > Browse local files.
4. Open the game from Steam and press F10. The co-op menu opens.

PLAY
1. Load a save. Both players should be at the same chapter and the same part of the level.
2. Through Steam: one player opens F10 > Connection and invites the other, who accepts the invite.
   By IP: one player clicks Host and shares the IP shown in the menu. The other pastes it and clicks Join.
   From different houses, use Steam or a VPN such as Radmin VPN.
3. Both players need this same version. RE4Coop-v121.exe also connects to it. Older versions and the 4-player version do not.
4. If a player's game closes, that player opens it again and joins again. If the host's game closes, the host clicks Host or
   opens the Steam room again, and the partner joins again automatically.

Keys: F10 menu, F5 pull your partner to you, F6 start a cutscene without waiting, F3 fly mode (host only), Y text chat (change it in F10 > Players).

WINDOWS FIREWALL
The first time, Windows may ask whether re4.exe can use the network. The question can be behind the game (Alt+Tab).
Allow private networks. This is only needed by who hosts by IP.

NETWORK
The mod uses the network only for the co-op session: UDP port 27400, or Steam's own connection. The game data goes only to the
two players in the session. There is no server of the mod, nothing is collected, nothing is downloaded and it does not update itself.

PROBLEMS
- The menu says to restart the game: close it and open it again. This happens once if the 4-player version was in the folder.
- F10 does nothing: check that dinput8.dll is in the game folder.
- The menu says the .dll is missing: check reframework\plugins\re4_coop_2p.dll. An antivirus may have removed it.
- Do not use it together with another multiplayer mod.
- Reporting a bug: say who was hosting, the chapter, and the seeds shown under the ping. The files in reframework\data\coop help.

UNINSTALL
Close the game and delete, from the game folder:
- reframework\plugins\re4_coop_2p.dll
- reframework\autorun\posicao.lua and every file there that starts with coop_
- reframework\data\coop (your options and the logs)
- reframework\fonts\coop_placa_b.ttf and coop_placa_sb.ttf
- reframework\coop_guardados, if it exists (files of other versions of this mod, moved there by it)
- modinfo.ini and the RE4Coop text files
- dinput8.dll, only if no other mod of yours uses REFramework

Source code: https://github.com/Lcasj1/Multiplayer-Mod---Resident-Evil-4-Host-Coop
Licenses of the parts made by others: RE4Coop-LICENSES.txt. Not affiliated with Capcom.
