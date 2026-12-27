# Walking, perching and riding on a window of its own.
param([string]$OutDir = "$env:TEMP\sutlac-roam")
. "$PSScriptRoot\common.ps1"
$S.nobodyHome = $true

$Real = (Get-Command Get-Windows).ScriptBlock
$Shelf = New-Object Windows.Window -Property @{ Title = 'shelf'; Left = 700; Top = 600; Width = 600; Height = 250; Topmost = $true; ShowActivated = $false; WindowStartupLocation = 'Manual' }
$Shelf.Show()
Start-Cat; $Timer.Start(); Wait-Ms 200
Check 'real window list works' (@(& $Real).Count -gt 0)
$el = [Windows.Automation.AutomationElement]::FromHandle((New-Object Windows.Interop.WindowInteropHelper $Shelf).Handle)
function Get-Windows { $r = $el.Current.BoundingRectangle; if (-not $r.IsEmpty -and -not $el.Current.IsOffscreen) { @{ left = $r.Left; top = $r.Top; right = $r.Right; bottom = $r.Bottom; element = $el } } }
function Wait-Still { $t = Get-Now; while (($S.move -or $S.fall) -and (Get-Now) - $t -lt 15000) { Wait-Ms 50 } }
$floor = @(Get-Areas)[0].Bottom
$x = $S.x - 200; Start-Move $x; Wait-Ms 400
$seen = @{}; $slip = 0
foreach ($i in 1..30) { $seen["$($S.frames.Keys | Where-Object { $S.frames[$_].bitmap -eq $S.bitmap })"] = 1; Wait-Ms 30 }
Check "steps through walking frames ($($seen.Count))" ($seen.Count -ge 7 -and -not ($seen.Keys | Where-Object { $_ -notlike 'walk * True' }))
Check 'faces the way it walks' ($Cat.face -eq 'left')
Wait-Still; Check 'walks to a spot on the taskbar' ([Math]::Abs($S.x - $x) -lt 5 -and $S.y -eq $floor)
Start-Whim perch (Get-Now); Wait-Still
Check 'jumps onto a window' ($S.perch -and $S.y -eq $S.perch.top -and $S.y -lt 700)
$x = $S.x; $y = $S.y
foreach ($i in 1..10) { $Shelf.Left += 12; $Shelf.Top += 4; Wait-Ms 40 }; Wait-Ms 200
Check 'rides along when it is dragged' ([Math]::Abs($S.x - $x - 120 * $S.dpi) -lt 3 -and [Math]::Abs($S.y - $y - 40 * $S.dpi) -lt 3)
$Shelf.Hide(); Wait-Ms 200; Wait-Still
Check 'falls when it closes, without sulking' (-not $S.perch -and $S.y -eq $floor -and $Cat.face -ne 'back')
$Shelf.Show(); Wait-Ms 100; $S.x = 1100; $S.y = 420; $S.dropped = $true; Start-Fall (Get-Now); Wait-Still
Check 'can be dropped onto a window' ($S.perch -and $S.y -eq $S.perch.top)
Start-Move 560; Wait-Still
Check 'walks off the edge and carries on' (-not $S.perch -and $S.y -eq $floor -and [Math]::Abs($S.x - 560) -lt 5)
Start-Move 700 $null $true; Wait-Ms 330; Check 'runs in bounds' ($S.move.fast -and ($S.bitmap -eq (Get-Art leap 0 $S.left).bitmap -or $S.bitmap -eq (Get-Art crouch 0 $S.left).bitmap)); Wait-Still
$S.act = $null; $S.wander = $true; $S.nextWhim = 0; $S.hushAt = 0; $Cat.sulkUntil = 0; Wait-Ms 150
Check 'wanders by itself' ([bool]$S.move -or $S.act -or $Cat.asleep)
$S.wander = $false; $S.move = $null
Check 'no errors logged' (-not (Test-Path $LogFile))
if (Test-Path $LogFile) { Get-Content $LogFile -TotalCount 4 }
$Timer.Stop(); $Shelf.Close(); $Win.Close()
exit $script:bad
