# RE4Coop-Uninstall

Source code of `RE4Coop-Uninstall.exe`. It removes the RE4 Coop mod from the PC, in any version (2 players, 4 players or without
the exe): scripts, options, logs, leftover folders, the entries Windows created for the program and its firewall permission.

- It shows the full list first and only starts after you confirm.
- Saves, game files and other mods stay. Typing ALL also deletes REFramework and the mods that use it.
- A save with random enemies may crash without the mod. The program warns you and can keep a copy of that data.
- It does not use the internet.

Tested on Windows in test folders. Removing a real firewall permission has not been tested yet.

To build it, run this in PowerShell, in this folder:

```
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

The exe is written to `uninstaller/dist/RE4Coop-Uninstall.exe`.
