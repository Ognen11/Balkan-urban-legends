param([string]$glob = "s_*.jpg", [int]$cols = 3, [int]$w = 640)
Add-Type -AssemblyName System.Drawing
$d = "$PSScriptRoot\renders"; $h = [int]($w * 9 / 16)
$f = @(Get-ChildItem "$d\$glob" | Sort-Object Name)
$b = New-Object Drawing.Bitmap ($w * $cols), ($h * [math]::Ceiling($f.Count / $cols)); $g = [Drawing.Graphics]::FromImage($b); $font = New-Object Drawing.Font 'Arial', 14; $i = 0
foreach ($x in $f) { $im = [Drawing.Image]::FromFile($x.FullName); $px = $w * ($i % $cols); $py = $h * [math]::Floor($i / $cols); $g.DrawImage($im, $px, $py, $w, $h); $g.DrawString($x.BaseName, $font, [Drawing.Brushes]::Yellow, $px + 5, $py + 25); $im.Dispose(); $i++ }
$b.Save("$d\big.jpg", [Drawing.Imaging.ImageFormat]::Jpeg)
"SHEET $($f.Count)"
