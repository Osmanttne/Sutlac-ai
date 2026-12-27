# Listening, using sound files instead of the microphone.
param([string]$OutDir = "$env:TEMP\sutlac-hear")
. "$PSScriptRoot\common.ps1"
$S.nobodyHome = $false

function Get-Windows { }
function Start-Ask($text) { $script:asked = $text }  # the thinking model is tested in talk.ps1
function New-Clip([string]$name, [string]$text) {
  $f = "$OutDir\$name.wav"; $s = New-Object Speech.Synthesis.SpeechSynthesizer
  $s.SetOutputToWaveFile($f, (New-Object Speech.AudioFormat.SpeechAudioFormatInfo 16000, 'Sixteen', 'Mono'))
  $s.SelectVoice('Microsoft Zira Desktop')
  $s.Speak($text); $s.SpeakSsml("<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'><break time='2500ms'/></speak>")
  $s.Dispose(); $f
}
Start-Cat; $Timer.Start(); Open-Chat
function Hear($text, $limit = 30000, [bool]$clickAway = $false) {
  $script:clip++; $Ears.testFile = New-Clip "in$clip" $text
  $script:asked = $S.heard = $null; $S.saidAt = 0; $t = Get-Now
  Switch-Mic (Get-Now)
  if ($clickAway) { Wait-Ms 60; $o = New-Object Windows.Window -Property @{ Width = 200; Height = 100; Left = 50; Top = 50; WindowStartupLocation = 'Manual' }; $o.Show(); [void]$o.Activate(); Wait-Ms 60; $o.Close() }
  while ((-not ($S.heard -or $S.saidAt)) -and (Get-Now) - $t -lt $limit) { Wait-Ms 40 }
  "      said: $text`n        heard: $($S.heard)   [$([Math]::Round(((Get-Now) - $t) / 1000, 1))s]"
}
Hear 'What did you do today while I was at work?'; Check 'hears a question' ($asked -match 'what did you do today')
$Mind.ask = $null
Hear 'My favourite colour is dark green.'; Check 'remembers what it hears' (($Mind.facts -join ' ') -match 'green')
Hear 'Come here!'; Check 'obeys a spoken order' ($S.heard -match 'come here' -and ($S.move -or [Math]::Abs($S.x - $Fake.x) -lt 200))
Hear 'I finished my homework, and now I would like to play a game with you.'; Check 'hears a long sentence' ($asked -match 'homework.*play a game')
$Mind.ask = $null
Hear 'Do you like fish?' 12000 $true; Check 'still hears when you click another window' ($asked -match 'fish')
# The live preview: the clip arrives at speaking speed, as from a microphone.
$said = 'Do you think I should finish my homework today, or should we play a game together first?'
$pcm = [IO.File]::ReadAllBytes((New-Clip live $said)); $pcm = $pcm[46..($pcm.Length - 1)]
$engine = $Ears.engine; $Ears.testFile = 'live'; Open-Live; $Ears.engine = @{ AudioLevel = 30 }
$Ears.state = 'listening'; $Ears.at = Get-Now; $t = Get-Now; $sentBytes = 0; $seen = @(); $speech = $pcm.Length / 32 - 2500
while ((Get-Now) - $t -lt $speech) {
  $to = [Math]::Min($pcm.Length, 2 * [int](16 * ((Get-Now) - $t)))
  if ($to -gt $sentBytes) { Add-Sound ([byte[]]$pcm[$sentBytes..($to - 1)]); $sentBytes = $to }
  Wait-Ms 60
  $line = "$($Ears.words.sure) [$($Ears.words.guess)]"
  if ($line -ne ' []' -and ($seen.Count -eq 0 -or $seen[-1].line -ne $line)) { $seen += @{ line = $line; at = [int]((Get-Now) - $t) } }
}
"      live, over $([int]$speech) ms of speech:"; $seen | ForEach-Object { "        $($_.at) ms  $($_.line)" }
Check 'words appear while you are still speaking' ($seen.Count -ge 4 -and $seen[0].at -lt 2500 -and $seen[-1].line -match 'homework')
Save-Shot live
Close-Live; $Ears.state = ''; $Ears.engine = $engine; $Ears.testFile = $null
$Ears.process.Refresh(); "      ears memory: $([int]($Ears.process.WorkingSet64 / 1MB)) MB"
$Mind.ask = $null; $id = $Ears.process.Id; $Ears.lastUse = -1e9; Wait-Ms 300
Check 'ears unload when quiet' (-not (Get-Process -Id $id -ErrorAction SilentlyContinue))
Check 'no errors logged' (-not (Test-Path $LogFile))
if (Test-Path $LogFile) { Get-Content $LogFile -TotalCount 6 }
$Timer.Stop(); Stop-Mind; Stop-Voice; $Win.Close()
exit $script:bad
