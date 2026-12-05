param([string]$Out)
Add-Type -AssemblyName System.Drawing
$S = 1600  # draw big, downscale to 400 for smooth edges
$bmp = New-Object System.Drawing.Bitmap $S, $S
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.InterpolationMode = 'HighQualityBicubic'
$g.TextRenderingHint = 'AntiAliasGridFit'
function C($a,$r,$gg,$b){ [System.Drawing.Color]::FromArgb($a,$r,$gg,$b) }
$cx = $S/2; $cy = $S/2

# background: dark radial glow
$g.Clear((C 255 18 12 8))
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddEllipse(-300, -300, $S+600, $S+600)
$pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush $path
$pgb.CenterColor = (C 255 70 46 22)
$pgb.SurroundColors = @((C 255 14 9 6))
$g.FillRectangle($pgb, 0, 0, $S, $S)

# XP ring: five colour segments around the lower 3/4 of a circle
$R = 640
$ringRect = New-Object System.Drawing.RectangleF ($cx-$R), ($cy-$R), (2*$R), (2*$R)
$track = New-Object System.Drawing.Pen (C 255 40 30 20), 92
$g.DrawEllipse($track, $ringRect)
$cols = @((C 255 150 40 200), (C 255 235 120 30), (C 255 70 200 70), (C 255 240 200 40), (C 255 50 120 230))
$start = 135; $sweepAll = 270; $gap = 6
$seg = ($sweepAll - $gap*4) / 5
for ($i=0; $i -lt 5; $i++) {
  $p = New-Object System.Drawing.Pen $cols[$i], 70
  $p.StartCap = 'Flat'; $p.EndCap = 'Flat'
  $g.DrawArc($p, $ringRect, [single]($start + $i*($seg+$gap)), [single]$seg)
}
# gold rims
$gold = New-Object System.Drawing.Pen (C 255 214 170 80), 18
$g.DrawEllipse($gold, ($cx-$R-58), ($cy-$R-58), (2*($R+58)), (2*($R+58)))
$g.DrawEllipse($gold, ($cx-$R+58), ($cy-$R+58), (2*($R-58)), (2*($R-58)))

# compass rose behind the mark
function Star($n, $rOut, $rIn, $rot, $brush) {
  $pts = New-Object 'System.Drawing.PointF[]' (2*$n)
  for ($k=0; $k -lt 2*$n; $k++) {
    $rr = if ($k % 2 -eq 0) { $rOut } else { $rIn }
    $a = ($rot + $k*180/$n - 90) * [Math]::PI/180
    $pts[$k] = New-Object System.Drawing.PointF ([single]($cx + $rr*[Math]::Cos($a))), ([single]($cy + $rr*[Math]::Sin($a)))
  }
  $g.FillPolygon($brush, $pts)
}
Star 4 470 70 45 (New-Object System.Drawing.SolidBrush (C 255 92 70 40))
Star 4 540 90 0  (New-Object System.Drawing.SolidBrush (C 255 150 116 60))

# quest "!" : yellow with dark outline
$fam = New-Object System.Drawing.FontFamily 'Georgia'
$gp = New-Object System.Drawing.Drawing2D.GraphicsPath
$sf = New-Object System.Drawing.StringFormat
$sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
$gp.AddString('!', $fam, [int][System.Drawing.FontStyle]::Bold, 860, (New-Object System.Drawing.RectangleF 0, 40, $S, $S), $sf)
$outline = New-Object System.Drawing.Pen (C 255 30 18 6), 60
$outline.LineJoin = 'Round'
$g.DrawPath($outline, $gp)
$lg = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.Point 0, 380), (New-Object System.Drawing.Point 0, 1240), (C 255 255 236 110), (C 255 232 160 20)
$g.FillPath($lg, $gp)

# downscale to 400x400
$small = New-Object System.Drawing.Bitmap 400, 400
$g2 = [System.Drawing.Graphics]::FromImage($small)
$g2.InterpolationMode = 'HighQualityBicubic'
$g2.SmoothingMode = 'AntiAlias'
$g2.PixelOffsetMode = 'HighQuality'
$g2.DrawImage($bmp, 0, 0, 400, 400)
$small.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
"saved $Out"
