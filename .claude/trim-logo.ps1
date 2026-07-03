param(
  [string]$Src = "C:\Users\y.kononskyi\Desktop\Projects\10_CASHTIME\Landing\CLAUDE_Code\uploads\logo.png",
  [int]$TargetHeight = 240,
  [int]$AlphaThreshold = 20
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$orig = [System.Drawing.Bitmap]::FromFile($Src)
try {
  $ow = $orig.Width; $oh = $orig.Height

  # --- find opaque bounding box on a fast downscale ---
  $sw = 1200
  $sh = [int][Math]::Round($oh * ($sw / $ow))
  $small = New-Object System.Drawing.Bitmap $orig, $sw, $sh
  try {
    $rect = New-Object System.Drawing.Rectangle 0, 0, $sw, $sh
    $bd = $small.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $stride = $bd.Stride
    $buf = New-Object byte[] ($stride * $sh)
    [System.Runtime.InteropServices.Marshal]::Copy($bd.Scan0, $buf, 0, $buf.Length)
    $small.UnlockBits($bd)
  } finally { $small.Dispose() }

  $minX = $sw; $minY = $sh; $maxX = -1; $maxY = -1
  for ($y = 0; $y -lt $sh; $y++) {
    $row = $y * $stride
    for ($x = 0; $x -lt $sw; $x++) {
      $a = $buf[$row + $x * 4 + 3]
      if ($a -gt $AlphaThreshold) {
        if ($x -lt $minX) { $minX = $x }
        if ($x -gt $maxX) { $maxX = $x }
        if ($y -lt $minY) { $minY = $y }
        if ($y -gt $maxY) { $maxY = $y }
      }
    }
  }
  if ($maxX -lt 0) { throw "No opaque pixels found" }

  # map fractions back to original resolution, with a tiny safety pad
  $padFrac = 0.004
  $lF = [Math]::Max(0.0, ($minX / $sw) - $padFrac)
  $tF = [Math]::Max(0.0, ($minY / $sh) - $padFrac)
  $rF = [Math]::Min(1.0, (($maxX + 1) / $sw) + $padFrac)
  $bF = [Math]::Min(1.0, (($maxY + 1) / $sh) + $padFrac)

  $cx = [int][Math]::Floor($lF * $ow)
  $cy = [int][Math]::Floor($tF * $oh)
  $cw = [int][Math]::Ceiling(($rF - $lF) * $ow)
  $ch = [int][Math]::Ceiling(($bF - $tF) * $oh)
  if ($cx + $cw -gt $ow) { $cw = $ow - $cx }
  if ($cy + $ch -gt $oh) { $ch = $oh - $cy }

  # target size (retina): scale so height = TargetHeight
  $scale = $TargetHeight / $ch
  $tw = [int][Math]::Round($cw * $scale)
  $th = $TargetHeight

  $out = New-Object System.Drawing.Bitmap $tw, $th, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($out)
  try {
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $srcRect = New-Object System.Drawing.Rectangle $cx, $cy, $cw, $ch
    $dstRect = New-Object System.Drawing.Rectangle 0, 0, $tw, $th
    $g.DrawImage($orig, $dstRect, $srcRect, [System.Drawing.GraphicsUnit]::Pixel)
  } finally { $g.Dispose() }

  # backup original once, then overwrite
  $backup = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($Src), "logo-original.png")
  if (-not (Test-Path $backup)) { Copy-Item -LiteralPath $Src $backup }

  $orig.Dispose()
  $out.Save($Src, [System.Drawing.Imaging.ImageFormat]::Png)
  $out.Dispose()

  $newLen = (Get-Item $Src).Length
  Write-Host "Cropped box (orig px): x=$cx y=$cy w=$cw h=$ch"
  Write-Host "Output: ${tw}x${th}, $([Math]::Round($newLen/1024,1)) KB"
} finally {
  if ($orig) { $orig.Dispose() }
}
