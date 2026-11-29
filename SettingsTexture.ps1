function Read-SettingsAtlas {
    param([byte[]] $Archive)

    if (!('SettingsTextureCodec' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'SettingsTextureCodec.cs')
    }
    Add-Type -AssemblyName System.Drawing
    $size = [SettingsTextureCodec]::Size
    $pixels = [SettingsTextureCodec]::ReadPixels($Archive)
    $bitmap = [Drawing.Bitmap]::new($size, $size, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $data = $bitmap.LockBits([Drawing.Rectangle]::new(0, 0, $size, $size),
        'WriteOnly', [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        for ($row = 0; $row -lt $size; $row++) {
            $rowPointer = [IntPtr]::Add($data.Scan0, $row * $data.Stride)
            [Runtime.InteropServices.Marshal]::Copy($pixels, $row * $size * 4, $rowPointer, $size * 4)
        }
    }
    finally {
        $bitmap.UnlockBits($data)
    }
    return $bitmap
}

function Set-SettingsAtlasText {
    param([Drawing.Bitmap] $Bitmap, [string[]] $Captions)

    if ($Bitmap.Width -ne 512 -or $Bitmap.Height -ne 512) {
        throw 'The settings texture must be 512 x 512.'
    }
    # X, Y, width, height and foreground for each original label.
    # Colors for the backgrounds come from the copy of the game.
    $blocks = @(
        @(0,  22,  27, 35, 36, 'White'),
        @(1, 124,  42, 55, 25, 'Maroon'),
        @(2, 123,  82, 54, 23, 'Maroon'),
        @(3, 253,  42, 68, 25, 'Maroon'),
        @(4, 249,  81, 74, 25, 'Maroon'),
        @(5, 250, 131, 72, 23, 'Maroon'),
        @(6, 250, 162, 72, 24, 'Maroon'),
        @(7, 277, 192, 45, 22, 'Maroon'),
        @(8, 109, 228, 62, 17, 'Maroon'),
        @(9, 109, 247, 68, 18, 'Maroon'),
        @(10,427,  11, 62, 17, 'Maroon'),
        @(10,427,  51, 62, 17, 'Maroon'),
        @(11,429,  95, 61, 18, 'White'),
        @(11,429, 135, 61, 18, 'White'),
        @(12,429, 178, 61, 17, 'White'),
        @(12,429, 218, 61, 17, 'White'),
        @(13,331, 359,156, 25, 'Black'),
        @(14,327, 433,164, 52, 'Black'),
        @(15,180,  27, 15, 15, 'Maroon'),
        @(16,202,  27, 15, 15, 'Maroon'),
        @(17,224,  27, 15, 15, 'Maroon'),
        @(18,177,  67, 23, 16, 'Maroon'),
        @(19,201,  67, 25, 16, 'Maroon'),
        @(20,227,  67, 24, 16, 'Maroon'),
        @(21,324,  27, 17, 15, 'Maroon'),
        @(22,345,  27, 17, 15, 'Maroon'),
        @(24,403, 258, 30, 14, 'White'),
        @(24,460, 258, 35, 14, 'White'),
        @(24,403, 307, 29, 14, 'White'),
        @(23,400, 286, 36, 13, 'White'),
        @(23,460, 286, 36, 13, 'White'),
        @(23,460, 308, 37, 13, 'White')
    )

    $graphics = [Drawing.Graphics]::FromImage($Bitmap)
    $font = [Drawing.Font]::new('Segoe UI', 9, [Drawing.FontStyle]::Bold, [Drawing.GraphicsUnit]::Pixel)
    $smallFont = [Drawing.Font]::new('Segoe UI', 7, [Drawing.FontStyle]::Bold, [Drawing.GraphicsUnit]::Pixel)
    $format = [Drawing.StringFormat]::new()
    try {
        $format.Alignment = 'Center'
        $format.LineAlignment = 'Center'
        $graphics.TextRenderingHint = 'SingleBitPerPixelGridFit'
        foreach ($block in $blocks) {
            $bounds = [Drawing.RectangleF]::new($block[1], $block[2], $block[3], $block[4])
            $background = [Drawing.SolidBrush]::new($Bitmap.GetPixel($block[1] + 1, $block[2] + 1))
            try {
                $graphics.FillRectangle($background, $bounds)
            }
            finally {
                $background.Dispose()
            }
            $labelFont = if ($block[0] -eq 0 -or $block[0] -ge 15) { $smallFont } else { $font }
            $format.FormatFlags = if ($block[0] -eq 14) { 0 } else { [Drawing.StringFormatFlags]::NoWrap }
            $graphics.DrawString($Captions[$block[0]], $labelFont, [Drawing.Brushes]::($block[5]), $bounds, $format)
        }
    }
    finally {
        $format.Dispose()
        $smallFont.Dispose()
        $font.Dispose()
        $graphics.Dispose()
    }
}

function Update-SettingsTexture {
    param([string] $ArchivePath, [string] $Language)

    $translations = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'launcher-text.json') -Encoding UTF8 -Raw | ConvertFrom-Json
    $archive = [IO.File]::ReadAllBytes($ArchivePath)
    $bitmap = Read-SettingsAtlas -Archive $archive
    try {
        Set-SettingsAtlasText -Bitmap $bitmap -Captions $translations.$Language.captions
        $size = [SettingsTextureCodec]::Size
        $pixels = [byte[]]::new($size * $size * 4)
        $data = $bitmap.LockBits([Drawing.Rectangle]::new(0, 0, $size, $size),
            'ReadOnly', [Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            for ($row = 0; $row -lt $size; $row++) {
                $rowPointer = [IntPtr]::Add($data.Scan0, $row * $data.Stride)
                [Runtime.InteropServices.Marshal]::Copy($rowPointer, $pixels, $row * $size * 4, $size * 4)
            }
        }
        finally {
            $bitmap.UnlockBits($data)
        }
        [IO.File]::WriteAllBytes($ArchivePath, [SettingsTextureCodec]::ReplacePixels($archive, $pixels))
    }
    finally {
        $bitmap.Dispose()
    }
}
