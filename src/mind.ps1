# Sütlaç's mind: a small language model on this PC, plus a memory file.
# The model is loaded when you start chatting and unloaded when you stop.
Add-Type -AssemblyName System.Net.Http

$Root = Split-Path $PSScriptRoot
$MemoryFile = "$Root\memory.json"
$Runner = "$Root\runner\llama-server.exe"
$Model = "$Root\model\qwen3.5-2b-q4_k_m.gguf"
$UnloadAfter = 120000  # milliseconds of quiet
$GiveUpAfter = 45000

function New-Server { @{ process = $null; http = $null; url = ''; ready = $false; probe = $null; nextProbe = 0; lastUse = 0; task = $null } }

$Mind = New-Server
$Mind.ask = $null; $Mind.facts = @(); $Mind.history = @()

function Start-Server($h, [string]$arguments) {
  if ($h.process -and -not $h.process.HasExited) { return }
  Stop-Server $h
  $l = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0
  $l.Start(); $port = $l.LocalEndpoint.Port; $l.Stop()
  # Only this PC can reach it, and only with this one-time key.
  $key = [guid]::NewGuid().ToString('N')
  $i = New-Object Diagnostics.ProcessStartInfo $Runner
  $i.Arguments = "$arguments --host 127.0.0.1 --port $port -np 1 -t $([Math]::Min(6, [Environment]::ProcessorCount)) --no-webui --log-disable"
  $i.EnvironmentVariables['LLAMA_API_KEY'] = $key
  $i.UseShellExecute = $false; $i.CreateNoWindow = $true
  $h.process = [Diagnostics.Process]::Start($i)
  $h.process.PriorityClass = 'BelowNormal'
  $h.http = New-Object Net.Http.HttpClient
  $h.http.Timeout = [TimeSpan]::FromSeconds(60)
  $h.http.DefaultRequestHeaders.Authorization = New-Object Net.Http.Headers.AuthenticationHeaderValue 'Bearer', $key
  $h.url = "http://127.0.0.1:$port"
  $h.ready = $false; $h.probe = $null; $h.lastUse = Get-Now
}

function Stop-Server($h) {
  if ($h.process) { if (-not $h.process.HasExited) { $h.process.Kill() }; $h.process.Dispose() }
  if ($h.http) { $h.http.Dispose() }
  $h.process = $h.http = $h.probe = $h.task = $null; $h.ready = $false
}

function Update-Ready($h, [double]$now) {
  if ($h.ready) { return }
  if (-not $h.probe) {
    if ($now -gt $h.nextProbe) { $h.nextProbe = $now + 250; $h.probe = $h.http.GetAsync("$($h.url)/health") }
  } elseif ($h.probe.IsCompleted) {
    if ($h.probe.Status -eq 'RanToCompletion') { $h.ready = $h.probe.Result.IsSuccessStatusCode; $h.probe.Result.Dispose() }
    $h.probe = $null
  }
}

# Models left behind if Sütlaç crashed: ours, with no living parent.
function Clear-Orphans {
  $all = @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, ExecutablePath)
  $all | Where-Object { $_.ExecutablePath -eq $Runner -and $_.ParentProcessId -notin $all.ProcessId } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
}

function Start-Mind { Start-Server $Mind "-m `"$Model`" -c 2048 --reasoning-budget 0" }
function Stop-Mind { Stop-Server $Mind }

# Two ways of answering: chatting stays in character; a real question gets a straight, correct
# answer first. Asked to do both at once, a model this small jokes instead of answering.
function New-Request([string]$text, $cat) {
  $name = Get-HumanName $Mind.facts
  $who = if ($name) { " Your human is called $name. You are Sütlaç, they are $name. Call them $name." }
  if (Test-Question $text) {
    $system = [IO.File]::ReadAllText("$Root\prompts\helpful.txt").Trim() + $who
    $messages = @(@{ role = 'system'; content = $system }) + @($Mind.history | Select-Object -Last 4) + @(@{ role = 'user'; content = $text })
    return @{ messages = $messages; max_tokens = 130; temperature = 0.2; top_p = 0.9; chat_template_kwargs = @{ enable_thinking = $false } } | ConvertTo-Json -Depth 6 -Compress
  }
  $system = [IO.File]::ReadAllText("$Root\prompts\personality.txt").Trim() + " Right now you are $(Get-MoodWords $cat)."
  $system += $who
  $messages = @(@{ role = 'system'; content = $system })
  # Example exchanges: a line from the human, then the cat's answer.
  foreach ($pair in [IO.File]::ReadAllText("$Root\prompts\examples.txt").Trim() -split '(\r?\n){2,}') {
    $two = @($pair.Trim() -split '\r?\n')
    if ($two.Count -eq 2) { $messages += @{ role = 'user'; content = $two[0] }, @{ role = 'assistant'; content = $two[1] } }
  }
  $messages += @($Mind.history) + @(@{ role = 'user'; content = $text })
  @{ messages = $messages; max_tokens = 60; temperature = 0.6; top_p = 0.9; chat_template_kwargs = @{ enable_thinking = $false } } | ConvertTo-Json -Depth 6 -Compress
}

function Start-Ask([string]$text, $cat, [double]$now) {
  Start-Mind
  $Mind.ask = @{ text = $text; body = New-Request $text $cat; task = $null; at = $now }
}

# Called every tick; never waits. Returns a reaction once a reply is in.
function Update-Mind([double]$now, [bool]$keep) {
  if (-not $Mind.process) { return }
  $a = $Mind.ask
  if ($keep -or $a) { $Mind.lastUse = $now }
  if ($now - $Mind.lastUse -gt $UnloadAfter) { Stop-Mind; return }
  if ($Mind.process.HasExited -or ($a -and $now - $a.at -gt $GiveUpAfter)) {
    $why = if ($Mind.process.HasExited) { "model stopped, code $($Mind.process.ExitCode)" } else { 'model took too long' }
    Stop-Mind; $Mind.ask = $null
    Write-Log $why
    if ($a) { return @{ kind = 'lost' } }
    return
  }
  Update-Ready $Mind $now
  if (-not $Mind.ready) { return }
  if (-not $a) { return }
  if (-not $a.task) {
    $content = New-Object Net.Http.StringContent $a.body, ([Text.Encoding]::UTF8), 'application/json'
    $a.task = $Mind.http.PostAsync("$($Mind.url)/v1/chat/completions", $content)
    return
  }
  if (-not $a.task.IsCompleted) { return }
  $Mind.ask = $null
  try {
    $raw = $a.task.Result.Content.ReadAsStringAsync().Result
    if (-not $a.task.Result.IsSuccessStatusCode) { throw "model said $([int]$a.task.Result.StatusCode): $raw" }
    $said = ($raw | ConvertFrom-Json).choices[0].message.content
    $text = Format-Reply $said
    if (-not $text) { throw 'model said nothing' }
    $Mind.history = @(@($Mind.history) + @(@{ role = 'user'; content = $a.text }, @{ role = 'assistant'; content = $text }) | Select-Object -Last 8)
    @{ kind = 'answer'; text = $text }
  } catch { Write-Log $_; @{ kind = 'lost' } }
}

# ---- memory ----

function Add-Fact([string]$fact) {
  $Mind.facts = @(@($Mind.facts | Where-Object { $_ -and $_ -ne $fact }) + $fact | Select-Object -Last 15)
}

function Clear-Memory { $Mind.facts = @(); $Mind.history = @(); Save-Memory $Cat }

function Save-Memory($cat) {
  $o = [ordered]@{ facts = @($Mind.facts); history = @($Mind.history); affection = $cat.affection; hunger = $cat.hunger; energy = $cat.energy }
  $o | ConvertTo-Json -Depth 5 | Set-Content "$MemoryFile.new" -Encoding UTF8
  Move-Item "$MemoryFile.new" $MemoryFile -Force
}

function Restore-Memory($cat) {
  if (-not (Test-Path $MemoryFile)) { return }
  try {
    $o = Get-Content $MemoryFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $Mind.facts = @($o.facts | Where-Object { $_ })
    $Mind.history = @($o.history | Where-Object { $_ } | ForEach-Object { @{ role = $_.role; content = $_.content } })
    foreach ($n in 'affection', 'hunger', 'energy') { if ($null -ne $o.$n) { $cat[$n] = [double]$o.$n } }
  } catch { Write-Log $_ }
}
