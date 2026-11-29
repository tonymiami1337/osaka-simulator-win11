# Osaka Simulator on Windows 11

[Русская инструкция](README.ru.md)

This compatibility patch runs the original 32-bit Osaka Simulator executable on Windows 11 x64 using the system's Direct3D 8 runtime. It creates a playable copy from your installation.

## Install

Open `OsakaLauncher.cmd` for the English and Russian launcher. Choose the original game folder, display mode, resolution, frame rate, and camera settings. The launcher offers a preview of the translated settings image and applies the selected language to the playable copy. Each launcher profile keeps its own save.

Open PowerShell in this repository and give the script the folder containing `tsu_han.exe`, `tsu_han.cfg`, and the game's archive folders.

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -Launch
```

For later launches, double-click `local-game\tsu_han.exe`. The script copies `tsu_han.dat` if present. The new installation then saves its progress in its own folder.

Use a fresh destination for each configuration. For example, this creates a fullscreen 4K copy with a Russian title and startup messages.

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -OutputPath '.\local-game-4k' -Mode Fullscreen -Resolution UHD -Language Russian -TextureLanguage Russian -Launch
```

- **Display.** `-Resolution HD` renders at 1280×720, `FullHD` at 1920×1080, `QHD` at 2560×1440, and `UHD` at 3840×2160. Each preset requests those exact pixels. The Windows manifest enables DPI awareness so desktop scaling does not enlarge the game window.
- **Display modes.** An explicitly sized window must fit in the primary desktop's work area. Use `-Mode Fullscreen` for a video mode exposed by your monitor and driver. With no explicit resolution, `Windowed` starts at 1280×720 and scales down if needed. `SafeWindow` uses the original 640×480 preset. For a custom resolution, use `-Width` and `-Height`.
- **Timing.** Choose 60, 72, 120, 144, or 165 FPS with `-FrameRate`. The default is 60 FPS. Use `-OriginalTiming` to compare the 60 FPS preset with the old behavior.
- **Graphics.** Try `-Shaders Software` if hair or parts of the model are missing or turn blue. Shader behavior depends on the driver. The default keeps the original setting.
- **Camera.** `-SmoothCamera` averages consecutive drag samples and fixes jumps from negative window coordinates. `-CameraMode Manual` enables manual camera control on startup.
- **Language.** `-Language` sets the window title and startup error messages. `-TextureLanguage English` or `Russian` translates the settings menu labels, buttons, and confirmation prompts. TV artwork and credits retain their original text. Russian startup messages require Windows ANSI code page 1251 or UTF-8. The launcher uses English startup messages on other code pages.

The script checks the SHA-256 of the original executable before applying the version-specific changes. This version supports `4212cc9306ff936868cd8290d9a1a4f3f2dddd5734c5c088fcb2257cef0e49a3`.

## Frame rate presets

```powershell
.\Install-OsakaWin11.ps1 -GamePath 'C:\Games\Osaka Simulator' -OutputPath '.\local-game-144' -Resolution HD -FrameRate 144 -Launch
```

The higher presets keep the original simulation timestep. Between simulation ticks, the game draws the current pose without interpolation. To see the full render rate, select a display refresh rate at least as high as the FPS target and use a GPU that can keep up at the chosen resolution.

## Reverse-engineering notes

The executable imports `Direct3DCreate8`, `DirectInput8Create`, and the WinMM timer APIs. In the supplied installation, a third-party `d3d8.dll` sat next to the executable. The clean playable copy loads the Windows runtime.

The normal window and fullscreen code share two 32-bit resolution values at file offsets `0x47E13` and `0x47E63`. The original upper preset is 1280×1024. The configuration stores the **center** of the game window in `InitX` and `InitY`. Coordinates near zero put part of the window off-screen.

The rendering loop measures the previous frame with `timeGetTime`, compares it with the selected duration (16.67 ms in the fastest preset), and sleeps for any remaining time. A flag check at file offset `0x4F528` can skip this wait even when a frame completes early. The patch clears that branch and preserves the original timing table.

The presets above 60 FPS use `QueryPerformanceCounter` to pace rendering and leave the simulation's fixed step table intact. When the accumulator is below the next simulation step, the scene callback runs with a zero delta to draw the current state without advancing the game clock.

The manual camera reads adjacent mouse deltas in its rotation routine. The optional patch distributes a drag across two updates and clears its previous sample when the button is released or the user switches to zoom. The same option decodes `WM_MOUSEMOVE` client coordinates as signed values so a drag that reaches past the top or left edge cannot wrap to a large positive coordinate.

Settings labels are drawn into the first 512×512 RLE TGA entry of `model/texture02.bin`, only in the installed copy. The patch verifies the original archive, writes localized text over the label regions, and preserves the archive size and following entries.

On Windows 11 x64, the game rendered at 1280×720 and 1920×1080 windowed and at 2560×1440 fullscreen. A 3840×2160 diagnostic window initialized Direct3D at that size. The test display only exposed modes up to 2560×1440, so 3840×2160 fullscreen still needs verification on a 4K display. The patched HD window ran at about 60 FPS, as did the control once its frame pacing was active. Both display modes exited normally and updated the copied save.

This repository contains the patch code, launcher, and translated strings. It requires an existing copy of the game.
