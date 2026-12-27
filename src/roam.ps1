# Walking, running, jumping onto windows, riding on them and falling off.

function Test-OverCat($m) {
  $px = $S.scale * $S.dpi
  $x = [Math]::Floor(($m.x - $S.x) / $px + $Wide / 2); $y = [Math]::Floor(($m.y - $S.y) / $px + $Feet + $S.lift)
  if (-not $S.bitmap -or $x -lt 0 -or $y -lt 0 -or $x -ge $Wide -or $y -ge $Tall) { return $false }
  $S.bitmap.GetPixel($x * 2, $y * 2).A -gt 100
}

# Positions of open windows, front to back. Titles and contents are never read.
function Get-Windows {
  $ae = [Windows.Automation.AutomationElement]
  $want = New-Object Windows.Automation.CacheRequest
  foreach ($p in $ae::BoundingRectangleProperty, $ae::ProcessIdProperty, $ae::ClassNameProperty) { $want.Add($p) }
  $on = $want.Activate()
  try { $all = $ae::RootElement.FindAll('Children', [Windows.Automation.Condition]::TrueCondition) } finally { $on.Dispose() }
  foreach ($e in $all) {
    $r = $e.Cached.BoundingRectangle
    if ($r.IsEmpty -or $r.Width -lt 60 -or $r.Height -lt 40 -or $e.Cached.ProcessId -eq $PID) { continue }
    if ($e.Cached.ClassName -in 'Progman', 'WorkerW', 'CEF-OSC-WIDGET') { continue }  # the desktop itself, NVIDIA overlay
    @{ left = $r.Left; top = $r.Top; right = $r.Right; bottom = $r.Bottom; element = $e }
  }
}

function Get-Room { ($Feet * $S.scale + 130) * $S.dpi }
function Get-Side { 165 * $S.dpi }  # keeps the speech bubble on the screen
function Limit-X([double]$x, $a) { [Math]::Max($a.X + (Get-Side), [Math]::Min($x, $a.Right - (Get-Side))) }

function Set-Pace([int]$ms) { $Timer.Interval = [TimeSpan]::FromMilliseconds($ms) }

function Start-Fall([double]$now) {
  $areas = @(Get-Areas)
  $a = Get-AreaAt $areas $S.x ($S.y - 40 * $S.scale * $S.dpi)
  $S.x = Limit-X $S.x $a
  $S.move = $null
  $S.perch = Get-Landing @(Get-Windows) $areas $S.x $S.y (Get-Room)
  $S.fall = @{ from = $S.y; floor = $(if ($S.perch) { $S.perch.top } else { $a.Bottom }); speed = 0.0; last = $now }
  Set-Pace 15
}

function Update-Fall([double]$now) {
  $f = $S.fall
  $dt = [Math]::Min(($now - $f.last) / 1000, 0.05)
  $f.last = $now
  $f.speed += 4200 * $dt
  $S.y = [Math]::Min($S.y + $f.speed * $dt, $f.floor)
  Move-Window
  if ($S.y -lt $f.floor) { return }
  $S.fall = $null
  Set-Pace 33
  if ($f.floor - $f.from -gt 20) { $S.landUntil = $now + 170 }
  if ($S.move) { $S.move.last = $now; Set-Pace 15 }
  # Jumping down by itself is no insult; being dropped is.
  $dropped = $S.dropped; $S.dropped = $false
  if ($dropped) { Show-Reaction (Invoke-Land $Cat $now ($f.floor - $f.from)) }
}

# Walk (or run) to $x. With $perch, finish with a leap onto that window.
function Start-Move([double]$x, $perch = $null, [bool]$fast = $false) {
  $now = Get-Now
  $S.act = $null; $S.left = $x -lt $S.x
  $S.move = @{ x = $x; perch = $perch; fast = $fast; hop = $null; leapt = $false; readyAt = $now + 220; walked = 0.0; last = $now; then = @() }
  Set-Pace 15
}

function Update-Move([double]$now) {
  $m = $S.move; $px = $S.scale * $S.dpi
  $dt = [Math]::Min(($now - $m.last) / 1000, 0.05)
  $m.last = $now
  if ($m.hop) {
    $h = $m.hop
    $t = [Math]::Min(($now - $h.at) / $h.ms, 1)
    $S.x = $h.x0 + ($h.x1 - $h.x0) * $t
    $S.y = $h.y0 + ($h.y1 - $h.y0) * $t - 4 * $h.height * $t * (1 - $t)
    Move-Window
    if ($t -lt 1) { return }
    $S.perch = $m.perch; $S.landUntil = $now + 170
    Stop-Move $now
    return
  }
  if ($now -lt $m.readyAt) { return }
  $togo = $m.x - $S.x
  if ([Math]::Abs($togo) -gt 1) { $S.left = $togo -lt 0; $Cat.face = if ($S.left) { 'left' } else { 'right' } }
  if ($m.leapt) {  # crouched long enough
    $rise = [Math]::Max(0, $S.y - $m.perch.top)
    $S.perch = $null
    $m.hop = @{ x0 = $S.x; y0 = $S.y; x1 = $m.x; y1 = $m.perch.top; height = 40 * $px + $rise * 0.25; ms = 420 + $rise * 0.35; at = $now }
    return
  }
  if ($m.perch -and [Math]::Abs($togo) -lt 260 * $S.dpi) {
    # Look again before leaping: the window may have moved or gone.
    $r = Get-PerchRect $m.perch
    if (-not $r -or [Math]::Abs($r.Top - $m.perch.top) -gt 3 -or $m.x -lt $r.Left -or $m.x -gt $r.Right) { Stop-Move $now; return }
    $m.leapt = $true; $m.readyAt = $now + 200
    return
  }
  if ([Math]::Abs($togo) -lt 1) {
    if ($m.then.Count) { $m.x = $m.then[0]; $m.then = @($m.then | Select-Object -Skip 1) } else { Stop-Move $now; if (-not $S.act) { Start-Act stand $now; $S.act.at -= 3400 } }  # stand for the last 0.7 seconds of that act, then sit
    return
  }
  $go = [Math]::Min($(if ($m.fast) { 330 } else { 62 }) * $px * $dt, [Math]::Abs($togo))
  $m.walked += $go / $px
  $S.x += [Math]::Sign($togo) * $go
  if ($S.perch) {
    if ($S.x -lt $S.perch.left + 15 -or $S.x -gt $S.perch.right - 15) {  # off the edge: jump down and carry on
      $S.perch = $null
      Start-Fall $now
      $S.move = $m
      return
    }
  } else { $S.y = (Get-AreaAt (Get-Areas) $S.x ($S.y - 40 * $px)).Bottom }
  Move-Window
}

function Stop-Move([double]$now) {
  $S.move = $null
  $S.nextWhim = $now + (Get-Random -Minimum 7000 -Maximum 24000)
  Set-Pace 33
}

function Get-PerchRect($perch) {
  try {
    $now = $perch.element.Current
    if ($now.IsOffscreen) { return }  # hidden or minimised
    $r = $now.BoundingRectangle
  } catch { return }  # closed
  if (-not $r.IsEmpty -and $r.Width -gt 60) { $r }
}

# Ride along when the window under the cat is dragged; fall if it goes away.
function Update-Perch([double]$now) {
  $p = $S.perch; $r = Get-PerchRect $p
  if ($r) {
    $dx = $r.Left - $p.left; $dy = $r.Top - $p.top
    $a = Get-AreaAt (Get-Areas) ($S.x + $dx) $r.Top
    if ($S.x + $dx -gt $r.Left + 10 -and $S.x + $dx -lt $r.Right - 10 -and $r.Top - $Feet * $S.scale * $S.dpi -ge $a.Y -and $r.Top -lt $a.Bottom - 20) {
      $p.left = $r.Left; $p.top = $r.Top; $p.right = $r.Right; $p.bottom = $r.Bottom
      if ($dx -or $dy) { $S.x += $dx; $S.y += $dy; Move-Window }
      return
    }
  }
  $S.perch = $null
  Start-Fall $now
}

function Start-Whim([string]$whim, [double]$now) {
  $areas = @(Get-Areas); $side = Get-Side
  if ($Acts[$whim]) { Start-Act $whim $now; $S.nextWhim = $now + (Get-Random -Minimum 9000 -Maximum 24000); return }
  Add-Mood $Cat energy $(if ($whim -eq 'zoom') { -8 } else { -2 })
  $S.act = $null
  switch ($whim) {
    'nap' { $Cat.asleep = $true; $Cat.napping = $true; $Cat.face = 'front' }
    'come' {
      $m = Get-Mouse
      $x = Limit-X $m.x (Get-AreaAt $areas $m.x $m.y)
      Start-Move $x $null ([Math]::Abs($x - $S.x) -gt 600 * $S.dpi)
    }
    'perch' {
      $spot = Get-Perches @(Get-Windows) $areas (Get-Room) $side | Where-Object { -not $S.perch -or $_.window.top -ne $S.perch.top } | Get-Random
      if ($spot) { Start-Move $spot.x $spot.window } else { Start-Whim stroll $now }
    }
    'zoom' {
      $a = Get-AreaAt $areas $S.x $S.y
      Start-Move ($a.X + $side) $null $true
      $S.move.then = @(($a.Right - $side), (Get-Random -Minimum ($a.X + $side) -Maximum ($a.Right - $side)))
    }
    default {
      # Usually potter about here; sometimes visit another monitor.
      $a = if ((Get-Random -Maximum 5) -eq 0) { $areas | Get-Random } else { Get-AreaAt $areas $S.x ($S.y - 40) }
      $x = Get-Random -Minimum ($a.X + $side) -Maximum ($a.Right - $side)
      if ([Math]::Abs($x - $S.x) -gt 450 * $S.dpi -and $S.x -gt $a.X -and $S.x -lt $a.Right) { $x = $S.x + 450 * $S.dpi * [Math]::Sign($x - $S.x) }
      Start-Move $x
    }
  }
}
