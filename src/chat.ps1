# Opening and closing the chat, the mic button, and what happens to each thing you say.

function Open-Chat {
  $S.chatting = $true
  $S.act = $null
  $Ui.Ask.Visibility = 'Visible'; Show-Panel
  if (-not $S.nobodyHome) { Start-Mind }  # loads while you type
  [void]$Win.Activate(); [void]$Ui.Entry.Focus()
}

function Close-Chat {
  $S.chatting = $false
  $Ui.Entry.Text = ''; $S.you = ''; $Ui.Ask.Visibility = 'Collapsed'
  Stop-Listening $true
  $S.hushAt = (Get-Now) + $(if ($Mind.ask) { 60000 } else { 400 })
}

# The mic button: start listening, or finish early.
function Switch-Mic([double]$now) {
  if ($Ears.state -eq 'listening') { Stop-Listening $false; return }
  if ($Ears.state -or $Mind.ask) { return }
  if (-not $S.chatting) { Open-Chat }
  $S.typing = $null; $S.you = ''
  try { Start-Listening $now } catch {
    Write-Log $_; Stop-Listening $true
    Show-Reaction @{ kind = 'sulk'; text = 'I cannot find a microphone.' }
  }
}

function Update-Hearing([double]$now) {
  $heard = Update-Ears $now
  if (-not $heard) { return }
  $S.you = ''
  if ($heard.problem) { Show-Reaction @{ kind = 'answer'; text = $heard.problem }; return }
  $S.heard = $heard.text
  Send-Chat $heard.text $now
}

function Set-Meow([bool]$on) {
  $Voice.on = $on
  if ($S.meowItem) { $S.meowItem.Checked = $on }
  Save-Settings
}

function Send-Chat([string]$text, [double]$now) {
  $text = $text.Trim()
  if (-not $text -or $Mind.ask) { return }
  $Ui.Entry.Text = ''; $S.you = $text
  $Cat.lastMove = $now
  $order = Get-Order $text
  if ($order) {
    $Cat.asleep = $false; $Cat.napping = $false
    switch ($order) {
      'stay' { $S.wander = $false; $S.move = $null; if ($S.y -ne (Get-Ground)) { Start-Fall $now }; Save-Settings }
      'roam' { $S.wander = $true; Save-Settings; Start-Whim stroll $now }
      'feed' { Invoke-Feed $true; return }
      'forget' { Clear-Memory }
      'quiet' { Set-Meow $false }
      'aloud' { Set-Meow $true }
      'meow' { }
      default { Start-Whim $order $now }
    }
    Show-Reaction (Get-Line $Cat $(if ($order -eq 'perch') { 'roam' } elseif ($Acts[$order]) { 'posed' } else { $order })) $true
    return
  }
  $Cat.asleep = $false; $Cat.napping = $false
  if (Test-InDanger $text) {  # not a job for a tiny model playing a cat
    Show-Reaction @{ kind = 'curious'; text = 'I am staying right here with you. I am only a cat, so please call someone you trust or your local emergency number now.'; serious = $true } $true
    $S.hushAt = $now + 30000
    return
  }
  $known = Get-Exact $text
  if (-not $known) { $known = Get-Recall $text $Mind.facts }
  if ($known) { Show-Reaction @{ kind = 'answer'; text = $known } $true; return }
  $fact = Get-Fact $text
  if ($fact) { Add-Fact $fact; Save-Memory $Cat; Show-Reaction (Get-Line $Cat noted) $true; return }
  $S.typing = $null; Show-Panel
  $S.hushAt = $now + 60000
  Start-Ask $text $Cat $now
}

function Invoke-Feed([bool]$answer = $false) {
  Add-Mood $Cat hunger -60; Add-Mood $Cat affection 4
  $Cat.asleep = $false; $Cat.napping = $false
  Show-Reaction (Get-Line $Cat feed) $answer
}
