# Films the real app on a drawn desktop, for the README. Saves PNG frames to $OutDir;
# tools/make-gif.cjs turns them into docs/demo.gif. Nothing on your screen is captured.
param([string]$OutDir = "$env:TEMP\sutlac-demo")
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\sutlac.ps1"
New-Item -ItemType Directory -Force $OutDir | Out-Null
Remove-Item "$OutDir\*" -ErrorAction SilentlyContinue
$SettingsFile = "$OutDir\settings.json"; $MemoryFile = "$OutDir\memory.json"; $LogFile = "$OutDir\demo.log"
$Voice.silentTest = $true; $S.wander = $false
$W = 800; $H = 560; $Floor = 522
$Shelf = @{ Left = 400; Top = 378; Right = 772; Bottom = 500; Width = 372 }
$Demo = @{ now = 1000.0; frame = 0; x = 700; y = 60; down = $false; caption = ''; note = 0 }

# The film has its own clock, mouse, screen and one window.
function Get-Now { $Demo.now }
function Get-Mouse { @{ x = $Demo.x; y = $Demo.y; down = $Demo.down } }
function Get-Areas { New-Object Drawing.Rectangle 0, 0, $W, $Floor }
function Get-Windows { @{ left = $Shelf.Left; top = $Shelf.Top; right = $Shelf.Right; bottom = $Shelf.Bottom } }
function Get-PerchRect { [pscustomobject]$Shelf | Add-Member IsEmpty $false -PassThru }
function Move-Window { $Win.Left = -4000; $Win.Top = 0 }
function Move-Home { $S.x = 175; $S.y = $Floor }

function Wait-Real($ms) {
  $f = New-Object Windows.Threading.DispatcherFrame
  $t = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds($ms) }
  $t.Add_Tick({ $t.Stop(); $f.Continue = $false }.GetNewClosure()); $t.Start(); [Windows.Threading.Dispatcher]::PushFrame($f)
}
function Brush($c) { $b = (New-Object Windows.Media.BrushConverter).ConvertFromString($c); $b.Freeze(); $b }
$Colour = @{}; foreach ($c in '#232838', '#2F3650', '#171A24', '#F3F1EE', '#E3DFDA', '#CFC9C2', '#FFB27A', '#FFFFFF', '#E9E9EE', '#8D93A8') { $Colour[$c] = Brush $c }
$Edge = New-Object Windows.Media.Pen (Brush '#14151A'), 1.2
$Arrow = [Windows.Media.Geometry]::Parse('M0,0 L0,17 L4,13.4 L6.6,19.4 L9.2,18.3 L6.7,12.5 L12,12.2 Z')
$Face = New-Object Windows.Media.Typeface 'Segoe UI Semibold'
function Text($s, $size, $c) { New-Object Windows.Media.FormattedText $s, ([Globalization.CultureInfo]::InvariantCulture), 'LeftToRight', $Face, $size, $Colour[$c], 1.0 }

function Save-Frame {
  $cat = New-Object Windows.Media.Imaging.RenderTargetBitmap $Stage, ([int]$Win.Height), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
  $Ui.Stage.UpdateLayout(); $cat.Render($Ui.Stage)
  $v = New-Object Windows.Media.DrawingVisual; $d = $v.RenderOpen()
  $rect = { param($x, $y, $w, $h) New-Object Windows.Rect $x, $y, $w, $h }
  $d.DrawRectangle($Colour['#232838'], $null, (& $rect 0 0 $W $H))
  $d.DrawEllipse($Colour['#2F3650'], $null, (New-Object Windows.Point 640, 620), 420, 330)
  # one plain window for her to sit on
  $d.DrawRoundedRectangle($Colour['#F3F1EE'], $null, (& $rect $Shelf.Left $Shelf.Top $Shelf.Width 122), 8, 8)
  $d.DrawRoundedRectangle($Colour['#E3DFDA'], $null, (& $rect $Shelf.Left $Shelf.Top $Shelf.Width 24), 8, 8)
  foreach ($i in 0..2) { $d.DrawEllipse($Colour['#CFC9C2'], $null, (New-Object Windows.Point ($Shelf.Left + 16 + 14 * $i), ($Shelf.Top + 12)), 4, 4); $d.DrawRoundedRectangle($Colour['#E3DFDA'], $null, (& $rect ($Shelf.Left + 22) ($Shelf.Top + 44 + 22 * $i) (310, 270, 180)[$i] 8), 4, 4) }
  $d.DrawRectangle($Colour['#171A24'], $null, (& $rect 0 $Floor $W ($H - $Floor)))
  $d.DrawImage($cat, (& $rect ([Math]::Round($S.x - $Stage / 2)) ([Math]::Round($S.y - $Win.Height)) $Stage $Win.Height))
  if ($Demo.now -lt $Demo.note) { $d.DrawText((Text ([string][char]0x266A + ' meow') 17 '#FFB27A'), (New-Object Windows.Point ($S.x + 52), ($S.y - 112 - ($Demo.note - $Demo.now) * -0.008))) }
  $d.PushTransform((New-Object Windows.Media.TranslateTransform $Demo.x, $Demo.y)); $d.DrawGeometry($Colour['#FFFFFF'], $Edge, $Arrow); $d.Pop()
  $d.DrawEllipse($Colour['#FFB27A'], $null, (New-Object Windows.Point 24, ($Floor + 19)), 3.5, 3.5)
  $d.DrawText((Text $Demo.caption 15 '#E9E9EE'), (New-Object Windows.Point 38, ($Floor + 8)))
  $t = Text 'S' 15 '#8D93A8'; $d.DrawText((Text "Sütlaç ai" 13 '#8D93A8'), (New-Object Windows.Point ($W - 76), ($Floor + 10)))
  $d.Close()
  $r = New-Object Windows.Media.Imaging.RenderTargetBitmap $W, $H, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32); $r.Render($v)
  $e = New-Object Windows.Media.Imaging.PngBitmapEncoder; $e.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($r))
  $f = [IO.File]::Create(('{0}\{1:d4}.png' -f $OutDir, $Demo.frame)); $e.Save($f); $f.Dispose(); $Demo.frame++
}
function Step { foreach ($i in 1, 2) { $Demo.now += 40; $m = $Voice.meows; Update-All; if ($Voice.meows -gt $m) { $Demo.note = $Demo.now + 1500 } }; Wait-Real 25; Save-Frame }  # 12.5 frames a second
function Film([int]$frames, [scriptblock]$each) { for ($k = 0; $k -lt $frames; $k++) { if ($each) { & $each $k }; Step } }
function Point-At($x, $y, [int]$frames) { $x0 = $Demo.x; $y0 = $Demo.y; for ($k = 1; $k -le $frames; $k++) { $t = $k / $frames; $t = $t * $t * (3 - 2 * $t); $Demo.x = $x0 + ($x - $x0) * $t; $Demo.y = $y0 + ($y - $y0) * $t; Step } }
function Wait-Answer {
  Film 12
  while ($Mind.ask -and -not ($Mind.ask.task -and $Mind.ask.task.IsCompleted)) { $hold = $Demo.now; [void](Update-Mind $hold $true); $Mind.nextProbe = 0; Wait-Real 60 }  # thinking time is cut
  Film 3; while ($S.typing) { Step }
}

Start-Cat; $S.nextTwitch = $S.nextBlink = 1e9
Start-Mind
$S.cursor = Get-Mouse
$Demo.caption = 'She wanders around your desktop'
Film 4; Start-Move 372; while ($S.move) { Step }
$Demo.caption = 'She sits on your windows'
$S.act = $null; Start-Move 580 (Get-Windows); while ($S.move) { Step }
Film 6
$Demo.caption = 'Pet her and she melts'
Point-At 560 ($Shelf.Top - 74) 7
Film 13 { param($k) $Demo.x = 580 + 26 * [Math]::Sin($k * 1.25) }
Film 12
$Demo.caption = 'Click to chat. The AI runs on your own PC'
$S.purrUntil = 0; $Ui.Bubble.Visibility = 'Hidden'; $S.hushAt = 0; Point-At 590 ($Shelf.Top - 50) 3
$S.chatting = $true; $S.hushAt = 1e12; Set-Line 'Efendim?' '' 'Transparent'; $Ui.Ask.Visibility = 'Visible'; Show-Panel
Film 6
$q = 'What did you do today?'
Film ([int]($q.Length / 2)) { param($k) $Ui.Entry.Text = $q.Substring(0, [Math]::Min($q.Length, 2 * $k + 2)) }
Film 3; Send-Chat $q (Get-Now); $S.hushAt = 1e12; Wait-Answer; $S.hushAt = 1e12
"answer 1: $($S.said)"; Film 22
$Demo.caption = 'Or talk to her and watch your words appear'
Point-At 703 ($Shelf.Top - 155) 6
$real = ${function:Update-Ears}; function Update-Ears { }
$S.you = ''; $Ears.engine = @{ AudioLevel = 0 }; $Ears.words = @{ sure = ''; guess = '' }; $Ears.state = 'listening'
# The microphone is acted out, at the pace the real one shows words.
$steps = @{ 9 = @('', 'I finished'); 16 = @('I finished', 'my project'); 24 = @('I finished my project', 'and I am'); 32 = @('I finished my project and I am', 'so happy!') }
Film 40 { param($k) if ($steps[$k]) { $Ears.words = @{ sure = $steps[$k][0]; guess = $steps[$k][1] } }; $Ears.engine.AudioLevel = 12 + 30 * [Math]::Abs([Math]::Sin($k * 0.9) * [Math]::Sin($k * 0.31 + 0.4)) }
$Ears.state = ''; $Ears.engine = $null
Send-Chat 'I finished my project and I am so happy!' (Get-Now); $S.hushAt = 1e12; Wait-Answer; $S.hushAt = 1e12
"answer 2: $($S.said)"; Film 22
$Demo.caption = 'Then it is time for a stretch and a nap'
$S.chatting = $false; $Ui.Ask.Visibility = 'Collapsed'; $Ui.Bubble.Visibility = 'Hidden'; $S.hushAt = 0
$S.left = $false; Start-Act stretch (Get-Now); Point-At 760 120 18
$S.act = $null; Start-Act loaf (Get-Now); Film 14
$Cat.asleep = $true; Film 30
"frames: $($Demo.frame)"
if (Test-Path $LogFile) { Get-Content $LogFile }
Stop-Mind; $Win.Close()
