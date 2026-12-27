# Sütlaç ai: a cat that lives on your taskbar.
# The window uses only what ships with Windows (PowerShell 5.1 + WPF); nothing is compiled.
# Chat runs a small model on this PC through runner\llama-server.exe (see src\mind.ps1).
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
. "$PSScriptRoot\src\brain.ps1"
. "$PSScriptRoot\src\mind.ps1"
. "$PSScriptRoot\src\voice.ps1"

$Wide = 216; $Tall = 128; $Feet = 122  # picture size on screen, and the row her paws stand on
$Stage = 440                            # window width
$Panel = 320                            # width of the chat panel
$SettingsFile = "$PSScriptRoot\settings.json"
$LogFile = "$PSScriptRoot\sutlac.log"
$Headroom = 400           # space above the cat for the speech bubble

$S = @{
  scale = 1; dpi = 1.0; x = 0.0; y = 0.0   # x, y: where the paws are, in screen pixels
  cursor = $null; press = $null; fall = $null
  move = $null; perch = $null; wander = $true; nextWhim = 15000; nextPerch = 0; nextSave = 60000
  chatting = $false; saidAt = 0
  act = $null; typing = $null; landUntil = 0; left = $false; bitmap = $null; nextTwitch = 6000
  blinkUntil = 0; nextBlink = 3000; nextZ = 0; nextFloor = 0; hushAt = 0
  state = ''; stateAt = 0; you = ''; youShown = ''; shown = ''; level = 0.0; ball = 252.0; threaded = ''  # the menu
  drawn = ''; frames = @{}; sheets = @{}; clock = [Diagnostics.Stopwatch]::StartNew()
}
$Cat = New-Cat 0

function Get-Now { $S.clock.Elapsed.TotalMilliseconds }
function Get-Mouse {
  $p = [Windows.Forms.Cursor]::Position
  @{ x = $p.X; y = $p.Y; down = [bool]([Windows.Forms.Control]::MouseButtons -band [Windows.Forms.MouseButtons]::Left) }
}
function Get-Areas { foreach ($s in [Windows.Forms.Screen]::AllScreens | Sort-Object { -not $_.Primary }) { $s.WorkingArea } }
function Write-Log($e) { "$(Get-Date -Format s) $e $($e.ScriptStackTrace)" | Add-Content $LogFile -Encoding UTF8 }

foreach ($part in 'pictures', 'window', 'roam', 'chat') { . "$PSScriptRoot\src\$part.ps1" }

# ---- every tick ----

function Get-Ground { if ($S.perch) { $S.perch.top } else { (Get-AreaAt (Get-Areas) $S.x ($S.y - 40)).Bottom } }

function Start-Press {
  if ($S.fall) { return }
  $S.move = $null; $S.act = $null; Set-Pace 33
  $m = Get-Mouse
  $S.press = @{ x = $m.x; y = $m.y; dx = $m.x - $S.x; dy = $m.y - $S.y }
}

function Update-Press($m, [double]$now) {
  $p = $S.press
  if (-not $m.down) {
    $S.press = $null
    if (-not $Cat.held) {
      if ($S.y -ne (Get-Ground)) { Start-Fall $now }  # clicked in mid-hop
      if ($S.chatting) { Close-Chat } else { Show-Reaction (Invoke-Poke $Cat $now); Open-Chat }
      return
    }
    $Cat.held = $false
    $S.dropped = $true
    Set-Dangle $false
    Start-Fall $now
    return
  }
  if (-not $Cat.held -and [Math]::Abs($m.x - $p.x) + [Math]::Abs($m.y - $p.y) -gt 6) {
    $Cat.held = $true; $Cat.asleep = $false; $Cat.napping = $false; $Cat.face = 'front'; $S.perch = $null
    Set-Dangle $true
  }
  if ($Cat.held) { $S.x = $m.x - $p.dx; $S.y = $m.y - $p.dy; Move-Window }
}

function Update-All {
  $now = Get-Now
  $m = Get-Mouse
  if ($S.fall) { Update-Fall $now }
  elseif ($S.press) { Update-Press $m $now }
  elseif ($S.move) { Update-Move $now }
  elseif (-not $S.cursor -or $m.x -ne $S.cursor.x -or $m.y -ne $S.cursor.y) {
    $moved = if ($S.cursor) { [Math]::Sqrt([Math]::Pow($m.x - $S.cursor.x, 2) + [Math]::Pow($m.y - $S.cursor.y, 2)) } else { 0 }
    Show-Reaction (Update-Cursor $Cat $now ($m.x - $S.x) ($m.y - $S.y + 90 * $S.scale * $S.dpi) $moved (Test-OverCat $m))
  }
  $S.cursor = $m
  Update-Cat $Cat $now
  if ($now -gt $S.nextBlink) { $S.blinkUntil = $now + 160; $S.nextBlink = $now + (Get-Random -Minimum 2500 -Maximum 7500) }
  if ($S.wasAsleep -and -not $Cat.asleep -and -not ($S.press -or $S.fall -or $S.move) -and -not $S.chatting) { Start-Act stretch $now }  # a proper stretch after a nap
  $S.wasAsleep = $Cat.asleep
  if ($Cat.asleep -and $now -gt $S.nextZ) { Show-Float 'z' '#B9A7FF' 26; $S.nextZ = $now + 2400 }
  if ($S.hushAt -and $now -gt $S.hushAt -and -not $S.chatting -and -not $S.typing) { $Ui.Bubble.Visibility = 'Hidden'; $S.hushAt = 0 }
  $still = -not ($S.press -or $S.fall -or $S.move)
  if ($still -and -not $S.act -and -not $Cat.asleep -and $Cat.face -eq 'front' -and $now -gt $S.nextTwitch) {
    $S.nextTwitch = $now + (Get-Random -Minimum 5000 -Maximum 14000)
    Start-Act $('ear', 'flick' | Get-Random) $now
  }
  if ($S.perch -and $now -gt $S.nextPerch -and -not ($S.press -or $S.fall -or ($S.move -and $S.move.hop))) {
    $S.nextPerch = $now + 60
    Update-Perch $now
  }
  elseif ($still -and $now -gt $S.nextFloor) {  # monitors and the taskbar can change under the cat
    $S.nextFloor = $now + 5000
    $a = Get-AreaAt (Get-Areas) $S.x ($S.y - 40)
    if (-not $S.perch -and ($S.y -ne $a.Bottom -or $S.x -lt $a.X -or $S.x -gt $a.Right)) { Start-Fall $now }
  }
  if ($S.wander -and $still -and $now -gt $S.nextWhim) {
    $S.nextWhim = $now + 5000
    if (-not ($Cat.asleep -or $S.act -or $S.chatting -or $S.hushAt -or $Mind.ask -or $now -lt $Cat.sulkUntil)) { Start-Whim (Get-Whim $Cat (Get-Random -Maximum 1.0) $true) $now }
  }
  Update-Hearing $now
  if ($S.chatting -and -not $Win.IsActive -and -not $S.press -and -not $Ears.state -and -not $Mind.ask -and $now -gt $S.hushAt) { Close-Chat }
  $reply = Update-Mind $now $S.chatting
  if ($reply) {
    if ($reply.kind -eq 'lost') { $reply = Get-Line $Cat lost }
    Show-Reaction $reply $true
  }
  if ($now -gt $S.nextSave) { $S.nextSave = $now + 60000; Save-Memory $Cat }
  Update-Panel $now
  Show-Frame $now
}

function Move-Home {
  $a = @(Get-Areas)[0]
  $S.fall = $S.move = $S.perch = $null; $S.x = $a.Right - 260 * $S.dpi; $S.y = $a.Bottom
  Move-Window
}

function Save-Settings { @{ scale = $S.scale; wander = $S.wander; meow = $Voice.on; human = $Mind.human } | ConvertTo-Json | Set-Content $SettingsFile -Encoding UTF8 }

function Switch-Size {
  $S.scale = 3 - $S.scale
  Save-Settings
  Set-Layout
}

function Start-Cat {
  if (Test-Path $SettingsFile) {
    $saved = Get-Content $SettingsFile -Raw | ConvertFrom-Json
    if ($saved.scale -eq 2) { $S.scale = 2 }
    if ($saved.wander -eq $false) { $S.wander = $false }
    if ($saved.human) { $Mind.human = [string]$saved.human }
    if ($saved.meow -eq $false) { $Voice.on = $false }
  }
  Restore-Memory $Cat
  # An invisible owner keeps the cat out of Alt+Tab.
  $script:Owner = New-Object Windows.Window -Property @{ WindowStyle = 'ToolWindow'; ShowInTaskbar = $false; ShowActivated = $false; Width = 0; Height = 0; Left = -32000; Top = -32000; WindowStartupLocation = 'Manual' }
  $Owner.Show(); $Win.Owner = $Owner; $Owner.Hide()
  Set-Layout
  $Win.Show()
  $S.dpi = [Windows.PresentationSource]::FromVisual($Win).CompositionTarget.TransformToDevice.M11
  Move-Home
  Show-Frame (Get-Now)
}

$Timer = New-Object Windows.Threading.DispatcherTimer
$Timer.Interval = [TimeSpan]::FromMilliseconds(33)
$Timer.Add_Tick({ try { if ($Win.IsVisible) { Update-All } } catch { Write-Log $_ } })
$Ui.Sprite.Add_MouseLeftButtonDown({ Start-Press })
$Ui.Entry.Add_KeyDown({
  param($from, $e)
  try {
    if ($e.Key -eq 'Return') { Send-Chat $Ui.Entry.Text (Get-Now) }
    if ($e.Key -eq 'Escape') { Close-Chat }
  } catch { Write-Log $_ }
})
$Ui.Mic.Add_Click({ try { Switch-Mic (Get-Now); [void]$Ui.Entry.Focus() } catch { Write-Log $_ } })
# Clicking elsewhere closes the chat, but never in the middle of a dictation or an answer.
$Win.Add_Deactivated({ if ($S.chatting -and -not $S.press -and -not $Ears.state -and -not $Mind.ask) { Close-Chat } })

if ($MyInvocation.InvocationName -eq '.') { return }  # loaded by the tests

$first = $false
$mutex = New-Object Threading.Mutex $true, 'Local\sutlac-ai', ([ref]$first)
if (-not $first) { return }
$tray = New-Object Windows.Forms.NotifyIcon
try {
  Clear-Orphans
  Start-Cat
  $menu = New-Object Windows.Forms.ContextMenuStrip
  [void]$menu.Items.Add('Show / hide Sütlaç', $null, { if ($Win.IsVisible) { $Win.Hide() } else { $Win.Show() } })
  [void]$menu.Items.Add('Small / big cat', $null, { Switch-Size })
  [void]$menu.Items.Add('Call Sütlaç home', $null, { $Win.Show(); Move-Home })
  [void]$menu.Items.Add('Speak to Sütlaç (microphone)', $null, { try { $Win.Show(); Switch-Mic (Get-Now) } catch { Write-Log $_ } })
  $S.meowItem = $menu.Items.Add('Meow after answering', $null, { Set-Meow (-not $Voice.on) })
  $S.meowItem.Checked = $Voice.on
  [void]$menu.Items.Add('Give Sütlaç some sütlaç', $null, { Invoke-Feed })
  [void]$menu.Items.Add('Wander / stay put', $null, { $S.wander = -not $S.wander; Save-Settings; Show-Reaction (Get-Line $Cat $(if ($S.wander) { 'roam' } else { 'stay' })) })
  [void]$menu.Items.Add('Quit', $null, { [Windows.Threading.Dispatcher]::ExitAllFrames() })
  $tray.Icon = New-Object Drawing.Icon "$PSScriptRoot\art\sutlac.ico", 16, 16
  $tray.Text = 'Sütlaç ai'; $tray.ContextMenuStrip = $menu; $tray.Visible = $true
  $Timer.Start()
  [Windows.Threading.Dispatcher]::Run()
} catch { Write-Log $_ } finally { Stop-Mind; Stop-Voice; Save-Memory $Cat; $tray.Dispose(); $mutex.ReleaseMutex() }
