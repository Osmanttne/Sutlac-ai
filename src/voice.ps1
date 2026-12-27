# Sütlaç's meow and ears. She meows once when she has finished answering, and listens only
# after you press the mic button. What you say is turned into text on this PC.
Add-Type -AssemblyName System.Speech

$EarModel = "$Root\model\Qwen3-ASR-0.6B-Q8_0.gguf"
$EarExtra = "$Root\model\mmproj-Qwen3-ASR-0.6B-Q8_0.gguf"
$Voice = @{ on = $true; player = $null; meows = 0 }
$Ears = New-Server
$Ears.state = ''; $Ears.engine = $null; $Ears.wav = $null; $Ears.at = 0; $Ears.testFile = $null
$Ears.live = $null; $Ears.words = @{ sure = ''; guess = '' }

function Invoke-Meow {
  if (-not $Voice.on) { return }
  $Voice.meows++
  if ($Voice.silentTest) { return }
  if (-not $Voice.player) { $Voice.player = New-Object Windows.Media.MediaPlayer; $Voice.player.Open([Uri]"$Root\art\sounds\meow.mp3") }
  $Voice.player.Stop(); $Voice.player.Play()
}

# ---- listening ----

# While you talk, a second tap on the microphone lets the speech model read the sentence so
# far, over and over, so the menu can show what she is making of it. Sound stays in memory.
function Open-Live {
  $Ears.words = @{ sure = ''; guess = '' }
  $Ears.live = @{ mic = $null; sound = (New-Object IO.MemoryStream); spoke = $false; sent = 0; last = ''; task = $null; stop = (New-Object Threading.CancellationTokenSource) }
  if ($Ears.testFile) { return }
  try {
    $a = New-Object -ComObject SAPI.SpMMAudioIn
    $f = $a.Format; $f.Type = 18; $a.Format = $f  # 16 kHz, 16 bit, mono
    $a.SetState(3); $Ears.live.mic = $a
  } catch { Write-Log $_ }  # dictation still works, only without the preview
}

function Close-Live {
  $l = $Ears.live; $Ears.live = $null
  if (-not $l) { return }
  $l.stop.Cancel()
  if ($l.mic) { try { $l.mic.SetState(0) } catch { }; [void][Runtime.InteropServices.Marshal]::ReleaseComObject($l.mic) }
}

function Add-Sound([byte[]]$bytes) {
  $l = $Ears.live
  if (-not $l.spoke -and $l.sound.Length -gt 48000) {  # nothing said yet: keep only the last half second
    $tail = $l.sound.ToArray(); $l.sound.SetLength(0); $l.sound.Write($tail, $tail.Length - 16000, 16000)
  }
  $l.sound.Write($bytes, 0, $bytes.Length)
}

function ConvertTo-Wav([byte[]]$pcm) {
  $m = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $m; $ascii = [Text.Encoding]::ASCII
  $w.Write($ascii.GetBytes('RIFF')); $w.Write([int](36 + $pcm.Length)); $w.Write($ascii.GetBytes('WAVEfmt ')); $w.Write([int]16)
  $w.Write([int16]1); $w.Write([int16]1); $w.Write([int]16000); $w.Write([int]32000); $w.Write([int16]2); $w.Write([int16]16)
  $w.Write($ascii.GetBytes('data')); $w.Write([int]$pcm.Length); $w.Write($pcm); $w.Flush()
  , $m.ToArray()
}

# Words that two readings in a row agree on are sure; the rest is still a guess.
function Get-Agreed([string]$before, [string]$now) {
  $a = @($before -split '\s+'); $b = @($now -split '\s+'); $n = 0
  while ($n -lt $a.Count -and $n -lt $b.Count -and ($a[$n] -replace '\W', '') -eq ($b[$n] -replace '\W', '')) { $n++ }
  @{ sure = ($b | Select-Object -First $n) -join ' '; guess = ($b | Select-Object -Skip $n) -join ' ' }
}

function Update-Live {
  $l = $Ears.live
  if (-not $l) { return }
  if ($l.mic) {
    $at = $l.mic.Status; $n = [int]([double]$at.CurrentDevicePosition - [double]$at.CurrentSeekPosition)
    if ($n -gt 0) { $bytes = $null; [void]$l.mic.Read([ref]$bytes, $n); Add-Sound $bytes }
  }
  if ($Ears.engine.AudioLevel -gt 5) { $l.spoke = $true }
  if ($l.task) {
    if (-not $l.task.IsCompleted) { return }
    $t = $l.task; $l.task = $null
    try { $text = Read-Words $t; if ($text) { $Ears.words = Get-Agreed $l.last $text; $l.last = $text } } catch { Write-Log $_ }
  }
  if ($Ears.ready -and $l.spoke -and $l.sound.Length -gt 16000 -and $l.sound.Length - $l.sent -gt 9600) {
    $l.sent = $l.sound.Length
    $l.task = Send-Sound (ConvertTo-Wav $l.sound.ToArray()) $l.stop.Token
  }
}

function Send-Sound([byte[]]$wav, $cancel = [Threading.CancellationToken]::None) {
  $form = New-Object Net.Http.MultipartFormDataContent
  $form.Add((New-Object Net.Http.ByteArrayContent (, $wav)), 'file', 'speech.wav')
  $form.Add((New-Object Net.Http.StringContent 'json'), 'response_format')
  # Exactly what was said, with a limit in case the model rambles.
  $form.Add((New-Object Net.Http.StringContent '0'), 'temperature')
  $form.Add((New-Object Net.Http.StringContent '160'), 'max_tokens')
  # Names she should expect to hear.
  $form.Add((New-Object Net.Http.StringContent ((@('Sütlaç', (Get-HumanName $Mind.facts)) | Where-Object { $_ }) -join ', ')), 'prompt')
  $Ears.http.PostAsync("$($Ears.url)/v1/audio/transcriptions", $form, $cancel)
}

function Read-Words($task) {
  $raw = [Text.Encoding]::UTF8.GetString($task.Result.Content.ReadAsByteArrayAsync().Result)
  if (-not $task.Result.IsSuccessStatusCode) { throw "speech model said $([int]$task.Result.StatusCode): $raw" }
  Repair-Name (($raw | ConvertFrom-Json).text -replace '^\s*language \w+', '' -replace '<[^>]*>', '').Trim()
}

# Windows notices when you start and stop talking; the speech model writes down what you said.
function Start-Listening([double]$now) {
  if ($Voice.player) { $Voice.player.Stop() }  # so she does not hear herself
  Start-Server $Ears "-m `"$EarModel`" --mmproj `"$EarExtra`" -c 2048"
  if (-not $Ears.engine) {
    $e = New-Object Speech.Recognition.SpeechRecognitionEngine
    $e.LoadGrammar((New-Object Speech.Recognition.DictationGrammar))
    $e.InitialSilenceTimeout = [TimeSpan]::FromSeconds(8)
    $e.EndSilenceTimeout = $e.EndSilenceTimeoutAmbiguous = [TimeSpan]::FromSeconds(1.2)
    foreach ($n in 'SpeechRecognized', 'SpeechRecognitionRejected', 'RecognizeCompleted') { Register-ObjectEvent $e $n -SourceIdentifier "ears-$n" }
    $Ears.engine = $e
  }
  Get-Event | Where-Object { $_.SourceIdentifier -like 'ears-*' } | Remove-Event
  $Ears.wav = $null
  if ($Ears.testFile) { $Ears.engine.SetInputToWaveFile($Ears.testFile) } else { $Ears.engine.SetInputToDefaultAudioDevice() }
  Open-Live
  $Ears.engine.RecognizeAsync('Single')
  $Ears.state = 'listening'; $Ears.at = $now; $Ears.loudest = 0
}

function Stop-Listening([bool]$drop) {
  if ($Ears.state -eq 'listening') { if ($drop) { $Ears.engine.RecognizeAsyncCancel() } else { $Ears.engine.RecognizeAsyncStop() } }
  if ($drop) { Close-Live; $Ears.state = ''; $Ears.wav = $null; $Ears.task = $null }
}

# Called every tick; never waits. Returns @{ text } when words arrive, @{ problem } if not.
function Update-Ears([double]$now) {
  if ($Ears.state) { $Ears.lastUse = $now }
  if (-not $Ears.process) { return }
  if (-not $Ears.state) { if ($now - $Ears.lastUse -gt $UnloadAfter) { Stop-Server $Ears }; return }
  if ($Ears.process.HasExited) { Stop-Listening $true; Stop-Server $Ears; Write-Log 'speech model stopped'; return @{ problem = 'My ears fell off. Try again.' } }
  Update-Ready $Ears $now
  if ($Ears.state -eq 'listening') {
    $Ears.loudest = [Math]::Max($Ears.loudest, $Ears.engine.AudioLevel)
    foreach ($ev in @(Get-Event | Where-Object { $_.SourceIdentifier -like 'ears-*' })) {
      Remove-Event -EventIdentifier $ev.EventIdentifier
      if ($ev.SourceIdentifier -eq 'ears-RecognizeCompleted') { $Ears.state = 'writing'; $Ears.at = $now; Close-Live }
      elseif ($ev.SourceEventArgs.Result.Audio) {
        $m = New-Object IO.MemoryStream
        $ev.SourceEventArgs.Result.Audio.WriteToWaveStream($m)
        $Ears.wav = $m.ToArray()
      }
    }
    Update-Live
    if ($now - $Ears.at -gt 30000) { $Ears.at = $now; Stop-Listening $false }
    return
  }
  if (-not $Ears.wav) { $Ears.state = ''; return @{ problem = $(if ($Ears.loudest) { 'I did not hear any words.' } else { 'Total silence. Is your microphone muted, or is Windows using a different one?' }) } }
  if ($now - $Ears.at -gt $GiveUpAfter) { Stop-Listening $true; return @{ problem = 'I was not listening. Again?' } }
  if (-not $Ears.ready) { return }
  if (-not $Ears.task) {
    $Ears.task = Send-Sound $Ears.wav
    return
  }
  if (-not $Ears.task.IsCompleted) { return }
  $t = $Ears.task; $Ears.task = $null; $Ears.wav = $null; $Ears.state = ''
  try {
    $text = Read-Words $t
    if ($text) { @{ text = $text } } else { @{ problem = 'I did not catch that.' } }
  } catch { Write-Log $_; @{ problem = 'I did not catch that.' } }
}

function Stop-Voice {
  if ($Voice.player) { $Voice.player.Close(); $Voice.player = $null }
  Stop-Listening $true; Stop-Server $Ears
  if ($Ears.engine) { $Ears.engine.Dispose(); $Ears.engine = $null }
}
