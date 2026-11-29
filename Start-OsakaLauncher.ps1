#requires -Version 5.1
[CmdletBinding()]
param(
    [string] $GamePath,
    [ValidateSet('English', 'Russian')]
    [string] $Language = $(if ((Get-UICulture).TwoLetterISOLanguageName -eq 'ru') { 'Russian' } else { 'English' }),
    [string] $AtlasPath
)

$ErrorActionPreference = 'Stop'
if (!$PSBoundParameters.ContainsKey('GamePath')) {
    $GamePath = Split-Path -Parent $PSScriptRoot
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
. (Join-Path $PSScriptRoot 'SettingsTexture.ps1')

$translations = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'launcher-text.json') -Encoding UTF8 -Raw | ConvertFrom-Json
$languages = 'English', 'Russian'
$modes = 'Windowed', 'Fullscreen', 'SafeWindow'
$resolutions = 'HD', 'FullHD', 'QHD', 'UHD'
$cameraModes = 'Keep', 'Manual', 'Automatic'
$frameRates = 60, 72, 120, 144, 165

function New-ComboBox {
    param([object[]] $Items)
    $box = [Windows.Forms.ComboBox]::new()
    $box.DropDownStyle = 'DropDownList'
    $box.Dock = 'Fill'
    if ($Items.Count) {
        $box.Items.AddRange($Items)
        $box.SelectedIndex = 0
    }
    return $box
}

function Add-SettingRow {
    param([string] $Name, [int] $Row, [Windows.Forms.Control] $Control)
    $label = [Windows.Forms.Label]::new()
    $label.Dock = 'Fill'
    $label.TextAlign = 'MiddleLeft'
    $labels[$Name] = $label
    $layout.Controls.Add($label, 0, $Row)
    $layout.Controls.Add($Control, 1, $Row)
    $layout.SetColumnSpan($Control, 2)
}

function Set-ComboText {
    param([Windows.Forms.ComboBox] $Box, [object[]] $Items)
    $index = [Math]::Max(0, $Box.SelectedIndex)
    $Box.Items.Clear()
    $Box.Items.AddRange($Items)
    $Box.SelectedIndex = $index
}

function Select-SettingsAtlas {
    param([string] $Path, $Text)

    if ($Path -and (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return [Drawing.Bitmap]::new($Path)
    }
    if ($gameFolder.Text -and (Test-Path -LiteralPath $gameFolder.Text -PathType Container)) {
        $archivePath = Join-Path $gameFolder.Text 'model\texture02.bin'
        if (Test-Path -LiteralPath $archivePath -PathType Leaf) {
            return Read-SettingsAtlas -Archive ([IO.File]::ReadAllBytes($archivePath))
        }
    }

    $picker = [Windows.Forms.OpenFileDialog]::new()
    try {
        $picker.Title = $Text.pickAtlas
        $picker.Filter = 'PNG (*.png)|*.png'
        if ($picker.ShowDialog($form) -eq 'OK') { return [Drawing.Bitmap]::new($picker.FileName) }
    }
    finally {
        $picker.Dispose()
    }
}

function Show-SettingsAtlas {
    param([Drawing.Bitmap] $Atlas, $Text)

    $guide = [Windows.Forms.Form]::new()
    $preview = $null
    try {
        if (($atlas.Width -ne 512) -or ($atlas.Height -ne 512)) {
            throw $Text.wrongAtlas
        }
        $guide.Text = $Text.atlasTitle
        $guide.ClientSize = [Drawing.Size]::new(720, 756)
        $guide.MinimumSize = [Drawing.Size]::new(540, 590)
        $guide.StartPosition = 'CenterParent'
        $guide.AutoScaleMode = 'Dpi'

        $preview = [Drawing.Bitmap]::new($Atlas)
        Set-SettingsAtlasText -Bitmap $preview -Captions $Text.captions
        $picture = [Windows.Forms.PictureBox]::new()
        $picture.Image = $preview
        $picture.Dock = 'Fill'
        $picture.SizeMode = 'Zoom'
        $note = [Windows.Forms.Label]::new()
        $note.Text = $Text.atlasNote
        $note.Font = [Drawing.Font]::new('Segoe UI', 10)
        $note.TextAlign = 'MiddleCenter'
        $note.Dock = 'Bottom'
        $note.Height = 36

        $guide.Controls.Add($picture)
        $guide.Controls.Add($note)
        [void]$guide.ShowDialog($form)
    }
    finally {
        $guide.Dispose()
        if ($preview) { $preview.Dispose() }
        $Atlas.Dispose()
    }
}

$form = [Windows.Forms.Form]::new()
$form.Text = 'Osaka Simulator'
$form.StartPosition = 'CenterScreen'
$form.AutoScaleMode = 'Dpi'
$form.Font = [Drawing.Font]::new('Segoe UI', 11)
$form.ClientSize = [Drawing.Size]::new(640, 407)
$form.MinimumSize = [Drawing.Size]::new(615, 438)

$layout = [Windows.Forms.TableLayoutPanel]::new()
$layout.Dock = 'Fill'
$layout.Padding = [Windows.Forms.Padding]::new(16)
$layout.ColumnCount = 3
[void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute', 188))
[void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent', 100))
[void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute', 112))
$layout.RowCount = 9
for ($row = 0; $row -lt 8; $row++) {
    [void]$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute', 39))
}
[void]$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent', 100))
$form.Controls.Add($layout)

$labels = @{}
$languageBox = New-ComboBox @($translations.English.selfName, $translations.Russian.selfName)
$gameFolder = [Windows.Forms.TextBox]::new()
$gameFolder.Text = $GamePath
$gameFolder.Dock = 'Fill'
$modeBox = New-ComboBox $translations.$Language.modes
$resolutionBox = New-ComboBox @('1280 x 720 (HD)', '1920 x 1080 (Full HD)', '2560 x 1440 (QHD)', '3840 x 2160 (4K)')
$fpsBox = New-ComboBox @('60 FPS', '72 FPS', '120 FPS', '144 FPS', '165 FPS')
$cameraBox = New-ComboBox $translations.$Language.cameras
$smoothBox = [Windows.Forms.CheckBox]::new()
$smoothBox.Checked = $true
$smoothBox.Dock = 'Fill'

Add-SettingRow language 0 $languageBox
Add-SettingRow gameFolder 1 $gameFolder
$layout.SetColumnSpan($gameFolder, 1)
Add-SettingRow display 2 $modeBox
Add-SettingRow resolution 3 $resolutionBox
Add-SettingRow frameRate 4 $fpsBox
Add-SettingRow camera 5 $cameraBox
$layout.Controls.Add($smoothBox, 1, 6)
$layout.SetColumnSpan($smoothBox, 2)

$browse = [Windows.Forms.Button]::new()
$browse.Dock = 'Fill'
$layout.Controls.Add($browse, 2, 1)
$atlasButton = [Windows.Forms.Button]::new()
$atlasButton.Dock = 'Fill'
$layout.Controls.Add($atlasButton, 0, 7)
$layout.SetColumnSpan($atlasButton, 2)
$play = [Windows.Forms.Button]::new()
$play.Dock = 'Fill'
$layout.Controls.Add($play, 2, 7)
$form.AcceptButton = $play
$profileNote = [Windows.Forms.Label]::new()
$profileNote.Dock = 'Fill'
$profileNote.TextAlign = 'MiddleLeft'
$layout.Controls.Add($profileNote, 0, 8)
$layout.SetColumnSpan($profileNote, 3)

function Update-LauncherText {
    $selectedLanguage = $languages[$languageBox.SelectedIndex]
    $text = $translations.$selectedLanguage
    foreach ($name in $labels.Keys) { $labels[$name].Text = $text.$name }
    Set-ComboText $modeBox $text.modes
    Set-ComboText $cameraBox $text.cameras
    $browse.Text = $text.browse
    $play.Text = $text.play
    $atlasButton.Text = $text.atlas
    $smoothBox.Text = $text.smooth
    $profileNote.Text = $text.profileNote
}

$languageBox.Add_SelectedIndexChanged({ Update-LauncherText })
$modeBox.Add_SelectedIndexChanged({ $resolutionBox.Enabled = $modeBox.SelectedIndex -ne 2 })
$languageBox.SelectedIndex = [Array]::IndexOf($languages, $Language)
Update-LauncherText

$browse.Add_Click({
    $picker = [Windows.Forms.FolderBrowserDialog]::new()
    try {
        $selectedLanguage = $languages[$languageBox.SelectedIndex]
        $picker.Description = $translations.$selectedLanguage.pickGame
        $picker.SelectedPath = $gameFolder.Text
        if ($picker.ShowDialog($form) -eq 'OK') { $gameFolder.Text = $picker.SelectedPath }
    }
    finally {
        $picker.Dispose()
    }
})

$atlasButton.Add_Click({
    $selectedLanguage = $languages[$languageBox.SelectedIndex]
    $text = $translations.$selectedLanguage
    try {
        $selectedAtlas = Select-SettingsAtlas $AtlasPath $text
        if ($selectedAtlas) { Show-SettingsAtlas $selectedAtlas $text }
    }
    catch {
        [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, $text.atlasTitle)
    }
})

$play.Add_Click({
    $selectedLanguage = $languages[$languageBox.SelectedIndex]
    $text = $translations.$selectedLanguage
    try {
        if ([string]::IsNullOrWhiteSpace($gameFolder.Text) -or
            !(Test-Path -LiteralPath (Join-Path $gameFolder.Text 'tsu_han.exe') -PathType Leaf)) {
            throw $text.missingGame
        }
        $source = (Get-Item -LiteralPath $gameFolder.Text).FullName
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $sourceId = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($source.ToUpperInvariant()))).Replace('-', '').Substring(0, 16)
        }
        finally {
            $sha.Dispose()
        }

        $gameLanguage = $selectedLanguage
        $ansiCodePage = Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage' -Name 'ACP'
        if ($gameLanguage -eq 'Russian' -and $ansiCodePage -notin '1251', '65001') {
            $gameLanguage = 'English'
        }
        $install = @{
            GamePath = $source
            Mode = $modes[$modeBox.SelectedIndex]
            FrameRate = $frameRates[$fpsBox.SelectedIndex]
            CameraMode = $cameraModes[$cameraBox.SelectedIndex]
            SmoothCamera = $smoothBox.Checked
            Language = $gameLanguage
            TextureLanguage = $selectedLanguage
            Launch = $true
        }
        if ($install.Mode -ne 'SafeWindow') { $install.Resolution = $resolutions[$resolutionBox.SelectedIndex] }
        $name = @($sourceId, $install.Mode, $install.Resolution, $install.FrameRate, $install.CameraMode,
            [int]$install.SmoothCamera, $selectedLanguage) -join '-'
        $profiles = Join-Path $PSScriptRoot 'local-game-launcher'
        [void][IO.Directory]::CreateDirectory($profiles)
        $install.OutputPath = Join-Path $profiles $name
        $exe = Join-Path $install.OutputPath 'tsu_han.exe'
        if (Test-Path -LiteralPath $exe -PathType Leaf) {
            $running = Get-Process -Name 'tsu_han' -ErrorAction SilentlyContinue |
                Where-Object { $_.Path -eq $exe } | Select-Object -First 1
            if ($running) { return }
            Start-Process -FilePath $exe -WorkingDirectory $install.OutputPath -WindowStyle Normal
        }
        else {
            & (Join-Path $PSScriptRoot 'Install-OsakaWin11.ps1') @install | Out-Null
        }
    }
    catch {
        [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, $text.setupFailed)
    }
})

try {
    [void]$form.ShowDialog()
}
finally {
    $form.Dispose()
}
