#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $GamePath,

    [string] $OutputPath,

    [ValidateSet('Windowed', 'Fullscreen', 'SafeWindow')]
    [string] $Mode = 'Windowed',

    [ValidateSet('HD', 'FullHD', 'QHD', 'UHD')]
    [string] $Resolution = 'HD',

    [ValidateRange(640, 3840)]
    [int] $Width = 1280,

    [ValidateRange(480, 2160)]
    [int] $Height = 720,

    [ValidateSet('Keep', 'Hardware', 'Software')]
    [string] $Shaders = 'Keep',

    [ValidateSet('English', 'Russian', 'Original')]
    [string] $Language = 'English',

    [ValidateSet('Original', 'English', 'Russian')]
    [string] $TextureLanguage = 'Original',

    [ValidateSet('60', '72', '120', '144', '165')]
    [int] $FrameRate = 60,

    [ValidateSet('Keep', 'Manual', 'Automatic')]
    [string] $CameraMode = 'Keep',

    [switch] $SmoothCamera,
    [switch] $OriginalTiming,
    [switch] $Launch
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (!$PSBoundParameters.ContainsKey('OutputPath')) {
    $OutputPath = Join-Path $PSScriptRoot 'local-game'
}

function Set-CheckedBytes {
    param([byte[]] $Image, [int] $Offset, [byte[]] $Expected, [byte[]] $Replacement)

    if ($Offset -lt 0 -or $Expected.Length -ne $Replacement.Length -or
        $Offset + $Expected.Length -gt $Image.Length) {
        throw ('Invalid patch at file offset 0x{0:X}.' -f $Offset)
    }

    for ($index = 0; $index -lt $Expected.Length; $index++) {
        if ($Image[$Offset + $index] -ne $Expected[$index]) {
            throw ('Unexpected bytes at file offset 0x{0:X}.' -f ($Offset + $index))
        }
    }

    [Array]::Copy($Replacement, 0, $Image, $Offset, $Replacement.Length)
}

function Set-GameText {
    param([int] $Offset, [int] $Capacity, [string] $Text)

    $bytes = $languageEncoding.GetBytes($Text)
    if ($bytes.Length -ge $Capacity) {
        throw ('The translation at file offset 0x{0:X} does not fit.' -f $Offset)
    }

    [Array]::Clear($image, $Offset, $Capacity)
    [Array]::Copy($bytes, 0, $image, $Offset, $bytes.Length)
}

$game = (Get-Item -LiteralPath $GamePath).FullName
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$parent = Split-Path -Parent $output
if (!(Test-Path -LiteralPath $parent -PathType Container) -or (Test-Path -LiteralPath $output)) {
    throw 'Choose a new output folder whose parent already exists.'
}

$exe = Join-Path $game 'tsu_han.exe'
$configPath = Join-Path $game 'tsu_han.cfg'
$save = Join-Path $game 'tsu_han.dat'
$supportedHash = '4212CC9306FF936868CD8290D9A1A4F3F2DDDD5734C5C088FCB2257CEF0E49A3'
$image = [IO.File]::ReadAllBytes($exe)
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $hash = [BitConverter]::ToString($sha.ComputeHash($image)).Replace('-', '')
}
finally {
    $sha.Dispose()
}
if ($hash -ne $supportedHash) {
    throw "Unsupported tsu_han.exe build. SHA-256: $hash"
}

$presets = @{
    HD = 1280, 720
    FullHD = 1920, 1080
    QHD = 2560, 1440
    UHD = 3840, 2160
}
$explicitPreset = $PSBoundParameters.ContainsKey('Resolution')
$customSize = $PSBoundParameters.ContainsKey('Width') -or $PSBoundParameters.ContainsKey('Height')
if ($explicitPreset -and $customSize) {
    throw 'Choose either a resolution preset or a custom width and height.'
}
if ($Mode -eq 'SafeWindow' -and ($explicitPreset -or $customSize)) {
    throw 'SafeWindow always uses 640 x 480. Pick Windowed or Fullscreen to set a resolution.'
}
if (!$customSize) {
    $Width, $Height = $presets[$Resolution]
}

Add-Type -AssemblyName System.Windows.Forms
if (!('OsakaDisplay' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class OsakaDisplay
{
    [DllImport("user32.dll")]
    public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);

    // DEVMODEW holds physical display pixels, independent of desktop DPI.
    [StructLayout(LayoutKind.Explicit, Size = 220)]
    private struct DisplayMode
    {
        [FieldOffset(68)] public ushort Size;
        [FieldOffset(168)] public int BitsPerPixel;
        [FieldOffset(172)] public int Width;
        [FieldOffset(176)] public int Height;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplaySettings(string deviceName, int index, ref DisplayMode mode);

    public static bool SupportsFullscreen(string deviceName, int width, int height)
    {
        var mode = new DisplayMode { Size = 220 };
        for (var index = 0; EnumDisplaySettings(deviceName, index, ref mode); index++)
        {
            if (mode.Width == width && mode.Height == height && mode.BitsPerPixel == 32)
                return true;
        }
        return false;
    }
}
'@
}
$previousDpiContext = [OsakaDisplay]::SetThreadDpiAwarenessContext([IntPtr](-4))
try {
    $screen = [Windows.Forms.Screen]::PrimaryScreen
    $desktop = $screen.WorkingArea
}
finally {
    if ($previousDpiContext -ne [IntPtr]::Zero) {
        [void][OsakaDisplay]::SetThreadDpiAwarenessContext($previousDpiContext)
    }
}
$settings = [ordered]@{
    WindowConfig = 2
    WindowMode = 1
    InitX = $desktop.Left + [int]($desktop.Width / 2)
    InitY = $desktop.Top + [int]($desktop.Height / 2)
    ClearMode = 0
}

switch ($Mode) {
    'Windowed' {
        $scale = [Math]::Min(1.0, [Math]::Min($desktop.Width / $Width, $desktop.Height / $Height))
        if ($scale -lt 1 -and ($explicitPreset -or $customSize)) {
            throw "A $Width x $Height window would exceed the desktop work area. Try Fullscreen or a smaller resolution."
        }
        $Width = [int][Math]::Floor($Width * $scale)
        $Height = [int][Math]::Floor($Height * $scale)
    }
    'Fullscreen' {
        $settings.WindowMode = 2
        if ($Launch -and ![OsakaDisplay]::SupportsFullscreen($screen.DeviceName, $Width, $Height)) {
            throw "The primary display does not expose a $Width x $Height fullscreen mode. Choose a supported resolution."
        }
    }
    'SafeWindow' {
        $settings.WindowConfig = 0
    }
}

if ($Mode -ne 'SafeWindow') {
    # The regular window and fullscreen paths share the 1280 x 1024 selector entry.
    Set-CheckedBytes $image 0x47E13 ([BitConverter]::GetBytes(1280)) ([BitConverter]::GetBytes($Width))
    Set-CheckedBytes $image 0x47E63 ([BitConverter]::GetBytes(1024)) ([BitConverter]::GetBytes($Height))
}

if (!$OriginalTiming) {
    # Always use the game's timing table when a frame finishes early.
    Set-CheckedBytes $image 0x4F528 @(0x74, 0x17) @(0x90, 0x90)
}
if ($FrameRate -gt 60) {
    if ($OriginalTiming) {
        throw "The $FrameRate FPS preset uses its own frame pacing. Remove OriginalTiming to enable it."
    }
    . (Join-Path $PSScriptRoot 'Install-HighRefreshPatch.ps1')
    Install-HighRefreshPatch -Image $image -FrameRate $FrameRate
}
if ($SmoothCamera) {
    . (Join-Path $PSScriptRoot 'Install-CameraPatch.ps1')
    $image = Install-CameraPatch -Image $image -HighRefresh:($FrameRate -gt 60)
}
if ($CameraMode -ne 'Keep') {
    $settings.CameraMode = [int]($CameraMode -eq 'Automatic')
}
if ($Shaders -eq 'Hardware') {
    $settings.ShaderMode = 0
}
if ($Shaders -eq 'Software') {
    $settings.ShaderMode = 1
}

if ($Language -eq 'English') {
    $languageEncoding = [Text.Encoding]::ASCII
    Set-GameText 0xCAC20 20 'Osaka Simulator'
    Set-GameText 0xCA958 60 'Startup failed. The game will reset its configuration.'
    Set-GameText 0xCA994 12 'Start error'
    Set-GameText 0xCA9A0 176 'Game files could not be loaded. Use a complete installation of Osaka Simulator.'
}
if ($Language -eq 'Russian') {
    # The game uses the Windows ANSI API for these strings.
    $ansi = Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage' -Name 'ACP'
    if ($ansi -notin '1251', '65001') {
        throw 'Russian game dialogs require Windows ANSI code page 1251 or UTF-8. Use English with the current code page.'
    }
    $languageEncoding = [Text.Encoding]::GetEncoding([int]$ansi)
    $translation = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ru.json') -Encoding UTF8 -Raw | ConvertFrom-Json
    Set-GameText 0xCAC20 20 $translation.title
    Set-GameText 0xCA958 60 $translation.resetConfig
    Set-GameText 0xCA994 12 $translation.startupError
    Set-GameText 0xCA9A0 176 $translation.missingFiles
}

# The original config contains CP932 comments. A one-byte encoding keeps every
# untouched byte intact while we replace ASCII numbers.
$byteEncoding = [Text.Encoding]::GetEncoding(28591)
$config = $byteEncoding.GetString([IO.File]::ReadAllBytes($configPath))
foreach ($key in $settings.Keys) {
    $expression = [regex]::new("(?m)(^//[ \t]+$key(?=[( \t\r\n])[^\r\n]*\r?\n)[ \t]*-?\d+[ \t]*(?=\r?$)")
    if ($expression.Matches($config).Count -ne 1) {
        throw "Expected one $key entry in tsu_han.cfg."
    }
    $value = $settings[$key]
    $config = $expression.Replace($config, { param($match) $match.Groups[1].Value + $value })
}

$archiveFolders = 'animation', 'clipper', 'model', 'sound'
$archives = @{}
foreach ($folder in $archiveFolders) {
    $archives[$folder] = @(Get-ChildItem -LiteralPath (Join-Path $game $folder) -File -Filter '*.bin')
    if ($archives[$folder].Count -eq 0) {
        throw "Game archives are missing from $folder."
    }
}

# Keep the installation invisible until all files have been copied successfully.
$stage = [IO.Path]::GetFullPath((Join-Path $parent ('.osaka-stage-' + [Guid]::NewGuid().ToString('N'))))
if ([IO.Path]::GetDirectoryName($stage) -ne [IO.Path]::GetFullPath($parent)) {
    throw 'The staging folder must be inside the output parent.'
}
[void][IO.Directory]::CreateDirectory($stage)
try {
    [IO.File]::WriteAllBytes((Join-Path $stage 'tsu_han.exe'), $image)
    [IO.File]::Copy((Join-Path $PSScriptRoot 'tsu_han.exe.manifest'), (Join-Path $stage 'tsu_han.exe.manifest'))
    [IO.File]::WriteAllBytes((Join-Path $stage 'tsu_han.cfg'), $byteEncoding.GetBytes($config))
    if ([IO.File]::Exists($save)) {
        [IO.File]::Copy($save, (Join-Path $stage 'tsu_han.dat'))
    }
    foreach ($folder in $archiveFolders) {
        $destination = Join-Path $stage $folder
        [void][IO.Directory]::CreateDirectory($destination)
        foreach ($archive in $archives[$folder]) {
            [IO.File]::Copy($archive.FullName, (Join-Path $destination $archive.Name))
        }
    }
    if ($TextureLanguage -ne 'Original') {
        . (Join-Path $PSScriptRoot 'SettingsTexture.ps1')
        Update-SettingsTexture -ArchivePath (Join-Path $stage 'model\texture02.bin') -Language $TextureLanguage
    }
    [IO.Directory]::Move($stage, $output)
}
finally {
    if ([IO.Directory]::Exists($stage)) {
        # This path is built from the resolved output parent and a local GUID.
        [IO.Directory]::Delete($stage, $true)
    }
}

$patchedExe = Join-Path $output 'tsu_han.exe'
Write-Output $patchedExe
if ($Launch) {
    Start-Process -FilePath $patchedExe -WorkingDirectory $output -WindowStyle Normal
}
