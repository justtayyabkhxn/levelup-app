# Generates the Android launcher icons (legacy + adaptive + themed monochrome)
# and a 512px store icon from the winking pixel face.
# Run from the project root:  powershell -File tool/make_icon.ps1
Add-Type -AssemblyName System.Drawing

$orange = [System.Drawing.Color]::FromArgb(255, 255, 91, 20)
$ink    = [System.Drawing.Color]::FromArgb(255, 13, 13, 13)
$white  = [System.Drawing.Color]::White

# 9x9 face('wink','grin'): outline + eyes + grin
$face = @()
for ($i = 0; $i -lt 9; $i++) { $face += ,@($i,0); $face += ,@($i,8); $face += ,@(0,$i); $face += ,@(8,$i) }
$face += ,@(2,3); $face += ,@(5,3); $face += ,@(6,3); $face += ,@(7,3)
foreach ($x in 2..6) { $face += ,@($x,5) }
foreach ($x in 3..5) { $face += ,@($x,6) }

function New-Icon([int]$size, [double]$boxFrac, [bool]$fillBg, [bool]$withBox, $faceColor, [string]$path) {
  $bmp = New-Object System.Drawing.Bitmap $size, $size
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'None'; $g.PixelOffsetMode = 'Half'; $g.InterpolationMode = 'NearestNeighbor'
  $g.Clear([System.Drawing.Color]::Transparent)
  if ($fillBg) { $g.FillRectangle((New-Object System.Drawing.SolidBrush $orange), 0, 0, $size, $size) }
  $box = $size * $boxFrac            # ink square side
  $u = $box / 11                     # 9 face px + 1 px padding each side
  $ox = ($size - $box) / 2; $oy = $ox
  if ($withBox) { $g.FillRectangle((New-Object System.Drawing.SolidBrush $ink), [float]$ox, [float]$oy, [float]$box, [float]$box) }
  $b = New-Object System.Drawing.SolidBrush $faceColor
  foreach ($p in $face) {
    $g.FillRectangle($b, [float]($ox + ($p[0] + 1) * $u), [float]($oy + ($p[1] + 1) * $u), [float]($u + .5), [float]($u + .5))
  }
  # one blue pixel spark, top-right of the box
  if ($withBox) {
    $blue = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 46, 107, 255))
    $g.FillRectangle($blue, [float]($ox + $box - $u * .2), [float]($oy - $u * .8), [float]$u, [float]$u)
  }
  New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
}

$res = 'android/app/src/main/res'
$dens = @{ 'mdpi' = 1; 'hdpi' = 1.5; 'xhdpi' = 2; 'xxhdpi' = 3; 'xxxhdpi' = 4 }
foreach ($d in $dens.Keys) {
  $k = $dens[$d]
  New-Icon ([int](48 * $k))  0.62 $true  $true  $orange "$res/mipmap-$d/ic_launcher.png"
  New-Icon ([int](108 * $k)) 0.44 $false $true  $orange "$res/mipmap-$d/ic_launcher_foreground.png"
  New-Icon ([int](108 * $k)) 0.44 $false $false $white  "$res/mipmap-$d/ic_launcher_monochrome.png"
}
New-Icon 512 0.56 $true $true $orange 'assets/icon/icon-512.png'

New-Item -ItemType Directory -Force "$res/mipmap-anydpi-v26" | Out-Null
@'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
'@ | Set-Content -Encoding utf8 "$res/mipmap-anydpi-v26/ic_launcher.xml"
@'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#FF5B14</color>
</resources>
'@ | Set-Content -Encoding utf8 "$res/values/ic_launcher_colors.xml"
'icons written'
