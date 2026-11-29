# Osaka Simulator on Windows 11

[Русская инструкция](README.ru.md)

This compatibility patch runs the original 32-bit Osaka Simulator executable on Windows 11 x64 using the system's Direct3D 8 runtime. It creates a playable copy from your installation.

## Install

Open PowerShell in this repository and give the script the folder containing `tsu_han.exe`, `tsu_han.cfg`, and the game's archive folders.

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -Launch
```

For later launches, double-click `local-game\tsu_han.exe`. The script copies `tsu_han.dat` if present. The new installation then saves its progress in its own folder.

Use a fresh destination for each configuration. For example, this creates a fullscreen 4K copy with a Russian title and startup messages.

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -OutputPath '.\local-game-4k' -Mode Fullscreen -Resolution UHD -Language Russian -Launch
```

- **Display.** `-Resolution HD` renders at 1280×720, `FullHD` at 1920×1080, `QHD` at 2560×1440, and `UHD` at 3840×2160. Each preset requests those exact pixels. The Windows manifest enables DPI awareness so desktop scaling does not enlarge the game window.
- **Display modes.** An explicitly sized window must fit in the primary desktop's work area. Use `-Mode Fullscreen` for a video mode exposed by your monitor and driver. With no explicit resolution, `Windowed` starts at 1280×720 and scales down if needed. `SafeWindow` uses the original 640×480 preset. For a custom resolution, use `-Width` and `-Height`.
- **Timing.** The default mode uses the game's built-in frame pacing. Use `-FrameRate 165` for the optional high-refresh mode or `-OriginalTiming` to compare with the old behavior.
- **Graphics.** Try `-Shaders Software` if hair or parts of the model are missing or turn blue. Shader behavior depends on the driver. The default keeps the original setting.
- **Language.** English and Russian cover the window title and the startup error messages. The in-game menus and TV graphics still use the Japanese text baked into the original textures. Russian startup messages require Windows ANSI code page 1251 or UTF-8. `-Language Original` preserves the original strings.

The script checks the SHA-256 of the original executable before applying the version-specific changes. This version supports `4212cc9306ff936868cd8290d9a1a4f3f2dddd5734c5c088fcb2257cef0e49a3`.

## 165 FPS

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -OutputPath '.\local-game-165' -Resolution HD -FrameRate 165 -Launch
```

The optional mode targets 165 rendered frames per second and keeps the original simulation timestep. Between simulation ticks it draws the current pose without interpolation, so animations still use the original update rate. To display 165 distinct refreshes per second, select 165 Hz or higher in Windows display settings and use a GPU that can keep up at the chosen resolution.

## Reverse-engineering notes

The executable imports `Direct3DCreate8`, `DirectInput8Create`, and the WinMM timer APIs. In the supplied installation, a third-party `d3d8.dll` sat next to the executable. The clean playable copy loads the Windows runtime.

The normal window and fullscreen code share two 32-bit resolution values at file offsets `0x47E13` and `0x47E63`. The original upper preset is 1280×1024. The configuration stores the **center** of the game window in `InitX` and `InitY`. Coordinates near zero put part of the window off-screen.

The rendering loop measures the previous frame with `timeGetTime`, compares it with the selected duration (16.67 ms in the fastest preset), and sleeps for any remaining time. A flag check at file offset `0x4F528` can skip this wait even when a frame completes early. The patch clears that branch and preserves the original timing table.

The 165 FPS option uses `QueryPerformanceCounter` for rendering and leaves the simulation's fixed step table intact. When the accumulator is below the next simulation step, the scene callback runs with a zero delta to draw the current state without advancing the game clock. The HD window measured 164.6–164.7 FPS. The test display ran at 144 Hz, so this measured the game's render loop rather than the display refresh.

On Windows 11 x64, the game rendered at 1280×720 and 1920×1080 windowed and at 2560×1440 fullscreen. A 3840×2160 diagnostic window initialized Direct3D at that size. The test display only exposed modes up to 2560×1440, so 3840×2160 fullscreen still needs verification on a 4K display. The patched HD window ran at about 60 FPS, as did the control once its frame pacing was active. Both display modes exited normally and updated the copied save.

This repository contains the patch code and translated strings. It requires an existing copy of the game.
