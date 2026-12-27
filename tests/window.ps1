# Clicking, petting, carrying, gestures, the talk menu and the meow.
param([string]$OutDir = "$env:TEMP\sutlac-test")
. "$PSScriptRoot\common.ps1"
$S.nobodyHome = $true
function Get-Windows { }  # results must not depend on what is open; roam.ps1 covers windows

Start-Cat; $Timer.Start()
$floor = @(Get-Areas)[0].Bottom
Check 'stands on the taskbar' ([Math]::Abs(($Win.Top + $Win.Height) * $S.dpi - $floor) -lt 1.5)
$S.nextTwitch = 1e9
Set-Fake -300 -200; Wait-Ms 200; Check 'watches the cursor' ($Cat.face -eq 'frontLeft'); Save-Shot 1-watch
Set-Fake 0 -60; Wait-Ms 150; Check 'mouse over the body counts' (Test-OverCat $Fake)
Set-Fake -60 -115; Check 'empty corner does not' (-not (Test-OverCat $Fake))
foreach ($i in 1..12) { Set-Fake $(if ($i % 2) { -18 } else { 18 }) -50; Wait-Ms 60 }
Wait-Ms 250; Check 'petting purrs' ($S.hushAt -and (Test-EyesClosed $Cat (Get-Now))); Save-Shot 2-purr
$shown = $S.saidAt; while ($Ui.Bubble.Visibility -ne 'Hidden' -and (Get-Now) - $shown -lt 8000) { Wait-Ms 50 }
$secs = [Math]::Round(((Get-Now) - $shown) / 1000, 1)
Check "bubble goes away after about 3 seconds ($secs)" ($secs -ge 3.1 -and $secs -lt 4.6)
$Fake.down = $true; Start-Press; Wait-Ms 80; $Fake.down = $false; Wait-Ms 150
Check 'click gets an answer' ($S.hushAt -gt 0); Save-Shot 3-poke
Check 'click opens the chat box' ($S.chatting -and $Ui.Entry.IsVisible)
Show-Reaction @{ kind = 'answer'; text = ('purr and nap ' * 23) }; $S.you = 'what did you do ' * 18; Wait-Ms 150; Save-Shot 3-long
$Ui.Bubble.UpdateLayout(); Check "longest reply fits ($([int]$Ui.Bubble.ActualHeight))" ($Ui.Bubble.ActualHeight -le $Headroom)
Close-Chat
$Fake.down = $true; Start-Press; Wait-Ms 60; $Fake.y -= 650; $Fake.x -= 300; Wait-Ms 200
Check 'can be carried' ($Cat.held -and [Math]::Abs($S.y - ($floor - 650)) -lt 2); Save-Shot 4-held
$Fake.down = $false; Wait-Ms 100; $t0 = Get-Now; while ($S.fall -and (Get-Now) - $t0 -lt 6000) { Wait-Ms 50 }
Wait-Ms 100
Check 'falls to the floor and sulks' ($S.y -eq $floor -and $Cat.face -eq 'back' -and -not $S.fall); Save-Shot 5-sulk
$Cat.lastMove = -1e9; $Cat.sulkUntil = 0; $S.hushAt = 1; Wait-Ms 700
Check 'falls asleep' ($Cat.asleep); Save-Shot 6-sleep
Switch-Size; Wait-Ms 150
Check 'big cat still on the floor' ($S.scale -eq 2 -and [Math]::Abs(($Win.Top + $Win.Height) * $S.dpi - $floor) -lt 1.5); Save-Shot 7-big
Switch-Size
$Cat.asleep = $false; $Cat.lastMove = Get-Now; $Cat.energy = 90; $S.act = $null; $S.wasAsleep = $false
foreach ($n in 'stretch', 'loaf', 'stand', 'sniff', 'reach', 'crouch', 'flick', 'ear') { Start-Act $n (Get-Now); Wait-Ms $(if ($n -eq 'ear') { 200 } else { 420 }); Check "gesture: $n" ($S.act.name -eq $n); Save-Shot "8-$n" }
Wait-Ms 500; Check 'gesture ends by itself' (-not $S.act)
Check 'silent until spoken to' ($Voice.meows -eq 0)
Open-Chat; Wait-Ms 250; Save-Shot 9-open
Send-Chat 'meow' (Get-Now); Wait-Ms 60; $early = $Voice.meows; Wait-Ms 900
Check 'one meow, after the answer is finished' ($early -eq 0 -and $Voice.meows -eq 1 -and $Ui.Line.Text -eq $S.said)
Wait-Ms 500; Check 'and only one' ($Voice.meows -eq 1); Save-Shot 9-answer
Show-Reaction @{ kind = 'answer'; text = 'I watched your screen flicker, then I curled up in your favorite chair until the sun went down.' } $true; Wait-Ms 1300; Save-Shot 9-typing; Wait-Ms 1800; Save-Shot 9-typed; $Voice.meows = 1
$S.you = 'Do you think I should finish my homework today?'; $Mind.ask = @{ at = 0 }; Wait-Ms 600; Save-Shot 9-thinking; $Mind.ask = $null
$Ears.engine = @{ AudioLevel = 38 }; $Ears.words = @{ sure = ''; guess = '' }; $Ears.state = 'listening'; Wait-Ms 300; Save-Shot 9-quiet
$Ears.words = @{ sure = 'Do you think I should finish my'; guess = 'homework today' }; Wait-Ms 300; Check 'shows your words while you speak' ($Ui.Line.IsVisible -and $S.shown -eq 'Do you think I should finish my |homework today'); Save-Shot 9-listening; $Ears.state = ''; $Ears.engine = $null
$Voice.silentTest = $false; $Voice.player = New-Object Windows.Media.MediaPlayer; $Voice.player.Volume = 0; $Voice.player.Open([Uri](Resolve-Path "$PSScriptRoot\..\art\sounds\meow.mp3").Path); Wait-Ms 500; Invoke-Meow; Wait-Ms 500
Check 'the meow file plays' ($Voice.player.Position.TotalMilliseconds -gt 100); $Voice.silentTest = $true; $Voice.meows = 1
Send-Chat 'be quiet' (Get-Now); Wait-Ms 1000; Check 'meow can be turned off' ($Voice.meows -eq 1 -and -not (Get-Content $SettingsFile -Raw | ConvertFrom-Json).meow)
Close-Chat
Check 'no errors logged' (-not (Test-Path $LogFile))
if (Test-Path $LogFile) { Get-Content $LogFile -TotalCount 4 }
$Timer.Stop(); $Win.Close()
exit $script:bad
