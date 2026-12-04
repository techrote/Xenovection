# Bounded contact sheets of exact native captures for remote human review.
# Original PNGs remain in the artifact. The base64 log transport permits review
# even when the separate development executor is unavailable.
[CmdletBinding()]
param([string]$Evidence = (Join-Path (Split-Path -Parent $PSScriptRoot) 'build/windows-evidence'))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$Ids = @('vortex_lattice','atmospheric_river','pressure_garden','dendritic_tide',
    'glass_mycelium','signal_prairie','colony_front','spectral_reef',
    'optical_bloom','fog_skeleton','defect_loom','luminous_estuary',
        'estuary_succession', 'membrane_cathedral', 'spectral_reefs', 'dormant_basin', 'vortex_orchard', 'breathing_expanse', 'lantern_marsh', 'scar_archipelago')
$Files = @($Ids | Where-Object { Test-Path (Join-Path $Evidence ("phenomena-$_" + '.png')) })
if ($Files.Count -eq 0) { Write-Host 'No completed renaissance captures to preview.'; exit 0 }
$Font = [System.Drawing.Font]::new('Segoe UI', 13)
$Brush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(200,230,235))
try {
    for ($Batch = 0; $Batch -lt $Files.Count; $Batch += 6) {
        $Rows = [Math]::Ceiling([Math]::Min(6, $Files.Count - $Batch) / 2.0)
        $Bitmap = [System.Drawing.Bitmap]::new(1000, [int](350 * $Rows))
        $Canvas = [System.Drawing.Graphics]::FromImage($Bitmap)
        try {
            $Canvas.Clear([System.Drawing.Color]::FromArgb(3,7,12))
            $Canvas.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            for ($Index = $Batch; $Index -lt [Math]::Min($Batch+6, $Files.Count); $Index++) {
                $Local = $Index - $Batch
                $X = 500 * ($Local % 2)
                $Y = 350 * [Math]::Floor($Local / 2)
                $InputImage = [System.Drawing.Image]::FromFile((Join-Path $Evidence ("phenomena-" + $Files[$Index] + '.png')))
                try {
                    $Canvas.DrawImage($InputImage, [int]$X, [int]$Y, 500, 325)
                    $Canvas.DrawString($Files[$Index].Replace('_',' '), $Font, $Brush, [single]($X+10), [single]($Y+326))
                } finally { $InputImage.Dispose() }
            }
            $Path = Join-Path $Evidence ("phenomena-preview-" + [int]($Batch/6) + '.png')
            $Bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
            Write-Host ('XENOVECTION_REVIEW_PREVIEW ' + [int]($Batch/6) + ' ' + [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($Path)))
        } finally {
            $Canvas.Dispose()
            $Bitmap.Dispose()
        }
    }
} finally {
    $Brush.Dispose()
    $Font.Dispose()
}
