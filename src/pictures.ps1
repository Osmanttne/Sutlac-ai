# Loads her animation frames, and finds the right one for each pose.

function ConvertTo-Image([IO.Stream]$stream) {
  $i = New-Object Windows.Media.Imaging.BitmapImage
  $i.BeginInit(); $i.CacheOption = 'OnLoad'; $i.StreamSource = $stream; $i.EndInit(); $i.Freeze()
  $i
}

# One frame of art\frames\<name>.png as @{ image; bitmap }. The files hold twice the
# on-screen detail; $flip turns the picture to face left.
function Get-Art([string]$name, [int]$i, [bool]$flip = $false) {
  $key = "$name $i $flip"
  if ($S.frames[$key]) { return $S.frames[$key] }
  if (-not $S.sheets[$name]) {
    $file = New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes("$Root\art\frames\$name.png"))
    $S.sheets[$name] = [Drawing.Image]::FromStream($file)
  }
  $w = $Wide * 2; $h = $Tall * 2
  $b = New-Object Drawing.Bitmap $w, $h
  $g = [Drawing.Graphics]::FromImage($b)
  $g.DrawImage($S.sheets[$name], (New-Object Drawing.Rectangle 0, 0, $w, $h), ($i * $w), 0, $w, $h, 'Pixel')
  $g.Dispose()
  if ($flip) { $b.RotateFlip('RotateNoneFlipX') }
  $m = New-Object IO.MemoryStream
  $b.Save($m, [Drawing.Imaging.ImageFormat]::Png); $m.Position = 0
  $S.frames[$key] = @{ image = ConvertTo-Image $m; bitmap = $b }
  $S.frames[$key]
}

$Views = @{ front = 'seat-front'; frontRight = 'seat-front-right'; right = 'seat-right'; back = 'seat-back'; left = 'seat-left'; frontLeft = 'seat-front-left' }
function Get-Seated([string]$face, [bool]$closed, [bool]$out) { Get-Art $Views[$face] ([int]$closed + 2 * [int]$out) }
