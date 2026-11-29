# Osaka Simulator on Windows 11

[Русская инструкция](README.ru.md)

This compatibility patch runs the original 32-bit Osaka Simulator executable on Windows 11 x64 using the system's Direct3D 8 runtime. It creates a playable copy from your installation.

## Install

Open PowerShell in this repository and give the script the folder containing `tsu_han.exe`, `tsu_han.cfg`, and the game's archive folders.

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -Launch
```

For later launches, double-click `local-game\tsu_han.exe`. The script copies `tsu_han.dat` if present. The new installation then saves its progress in its own folder.

Use a fresh destination for each configuration. For example, this creates a fullscreen copy with a Russian title and startup messages.

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -OutputPath '.\local-game-russian' -Mode Fullscreen -Language Russian -Launch
```

- **Display.** `Windowed` defaults to 1280×720 and fits the result inside the primary display's work area. `Fullscreen` requests the selected video mode. `SafeWindow` uses the stock 640×480 preset. Use `-Width` and `-Height` to set a different resolution.
- **Timing.** The patch enables the game's built-in frame pacing on all frames. Use `-OriginalTiming` for a comparison with the original behavior.
- **Graphics.** Try `-Shaders Software` if hair or parts of the model are missing or turn blue. Shader behavior depends on the driver. The default keeps the original setting.
- **Language.** English and Russian cover the window title and the startup error messages. The in-game menus and TV graphics still use the Japanese text baked into the original textures. Russian startup messages require Windows ANSI code page 1251 or UTF-8. `-Language Original` preserves the original strings.

The script checks the SHA-256 of the original executable before applying the version-specific changes. This version supports `4212cc9306ff936868cd8290d9a1a4f3f2dddd5734c5c088fcb2257cef0e49a3`.

## Reverse-engineering notes

The executable imports `Direct3DCreate8`, `DirectInput8Create`, and the WinMM timer APIs. In the supplied installation, a third-party `d3d8.dll` sat next to the executable. The clean playable copy loads the Windows runtime.

The normal window and fullscreen code share two 32-bit resolution values at file offsets `0x47E13` and `0x47E63`. The original upper preset is 1280×1024. The configuration stores the **center** of the game window in `InitX` and `InitY`. Coordinates near zero put part of the window off-screen.

The rendering loop measures the previous frame with `timeGetTime`, compares it with the selected duration (16.67 ms in the fastest preset), and sleeps for any remaining time. A flag check at file offset `0x4F528` can skip this wait even when a frame completes early. The patch clears that branch and preserves the original timing table.

The tested Windows 11 x64 system rendered the scene at 1280×720 in both display modes. The patched window ran at about 60 FPS, as did the control once its frame pacing was active. Both display modes exited normally and updated the copied save.

This repository contains the patch code and translated strings. It requires an existing copy of the game.
