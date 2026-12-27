# Real conversations with the real model.
param([string]$OutDir = "$env:TEMP\sutlac-talk")
. "$PSScriptRoot\common.ps1"
$S.nobodyHome = $false

function Get-Windows { }
Start-Cat; $Timer.Start()
function Say($text) {
  $script:asked++; $S.saidAt = 0; $t = Get-Now
  Send-Chat $text (Get-Now)
  while ((-not $S.saidAt -or $S.typing) -and (Get-Now) - $t -lt 40000) { Wait-Ms 40 }
  "      > $text`n        $($Ui.Line.Text)   [$([Math]::Round(((Get-Now) - $t) / 1000, 1))s]"
}
Open-Chat
Say 'My name is Deniz'
Say 'I love black tea'
Save-Shot reply
Say 'What is my name?'; Check 'remembers a name' ($Ui.Line.Text -match 'Deniz')
Say 'What do I like to drink?'; Check 'remembers a fact after the chat is gone' ($Ui.Line.Text -match 'tea')
Say 'Hi Sütlaç!'
Save-Shot reply2
Say 'I failed my exam and I feel sad.'
Say 'Nasılsın?'
Say 'What did you do today?'
Say 'Are you hungry?'
Check 'model runs without the graphics card' ($Mind.process -and -not $Mind.process.HasExited)
$Mind.process.Refresh(); "      model memory: $([int]($Mind.process.WorkingSet64 / 1MB)) MB"
$code = try { (Invoke-WebRequest "$($Mind.url)/v1/chat/completions" -Method Post -Body '{}' -ContentType 'application/json' -UseBasicParsing).StatusCode } catch { [int]$_.Exception.Response.StatusCode }
Check "other programs cannot use the model ($code)" ($code -eq 401)
Save-Memory $Cat; $Mind.facts = @(); Restore-Memory $Cat
Check 'memory survives a restart' ($Mind.facts -contains 'My name is Deniz')
$old = $Mind.process.Id; $Mind.process.Kill(); Wait-Ms 300
Check 'copes when the model crashes' (-not $Mind.process)
Remove-Item $LogFile -ErrorAction SilentlyContinue
Start-Mind; $id = $Mind.process.Id; Close-Chat; Wait-Ms 100; $Mind.lastUse = -1e9; Wait-Ms 500
Check 'unloads when quiet' (-not $Mind.process -and -not (Get-Process -Id $id -ErrorAction SilentlyContinue))
Say 'forget everything'; Check 'forgets on request' (-not $Mind.facts)
Check "one meow per answer ($($Voice.meows) for $asked)" ($Voice.meows -eq $asked)
Check 'no errors logged' (-not (Test-Path $LogFile))
if (Test-Path $LogFile) { Get-Content $LogFile -TotalCount 6 }
$Timer.Stop(); Stop-Mind; $Win.Close()
exit $script:bad
