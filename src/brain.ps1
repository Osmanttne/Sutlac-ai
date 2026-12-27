# Sütlaç's behaviour, with no drawing or window code, so it can be tested alone.
# Times are in milliseconds.

$SleepAfter  = 180000  # no mouse movement for this long: doze off
$WakeRadius  = 260
$PetDistance = 260     # pixels of stroking that earn a purr
$PetGap      = 900     # a longer pause than this starts the stroke again
$BigDrop     = 450

$Lines = @{
  poke = 'Miyav!', 'Yes? I was busy sitting.', 'Efendim?', 'Is it mama time?', 'You may continue.', 'Hmph.'
  purr = 'Mırrrr…', 'Mırıl mırıl…', 'A little to the left.', 'Aferin sana.'
  wake = '…I was not asleep.', 'Günaydın.', 'Five more minutes.'
  sulk = 'Rude.', 'We are not speaking.', 'Ayıp!'
  come = 'Geldim.', 'Fine, I am coming.', 'You called?'
  stay = 'I was staying anyway.', 'Tamam.', 'This spot is mine now.'
  roam = 'Freedom!', 'Off to inspect things.', 'Patrol time.'
  zoom = 'ZOOM!', 'Catch me!', 'Hop hop hop!'
  nap  = 'İyi geceler.', 'Finally.', 'Do not wake me.'
  feed = 'SÜTLAÇ! For me?', 'Mmm. More cinnamon.', 'Afiyet olsun… to me.'
  forget = 'Forget what? Exactly.', 'All gone. Who are you?'
  posed = 'Watch closely.', 'Like this?', 'Only because I wanted to.'
  aloud = 'You missed my voice.', 'As loud as I like, then.'
  quiet = 'Hmph. Silent treatment.', 'Fine. Not a sound.'
  meow = 'Miyav!', 'Miyaaav.'
  noted = 'Noted. Probably.', 'I will remember that.', 'Aklımda.'
  lost = 'I lost my train of thought.', 'Hm? I was staring at a wall.', 'My brain is napping. Ask me again.'
}

# Which way to look for a cursor $dx pixels to the right, without flickering at the edges.
function Get-Facing([double]$dx, [string]$current = 'front') {
  $order = 'left', 'frontLeft', 'front', 'frontRight', 'right'
  $lo = 0; $hi = 0; $at = 0
  foreach ($edge in -520, -110, 110, 520) {
    if ($dx - 25 -gt $edge) { $lo++ }  # only turn once 25px past the edge
    if ($dx + 25 -gt $edge) { $hi++ }
    if ($dx -gt $edge) { $at++ }
  }
  $now = [array]::IndexOf($order, $current)
  if ($now -lt 0) { return $order[$at] }
  $order[[Math]::Max($lo, [Math]::Min($hi, $now))]
}

function New-Cat([double]$now) {
  @{ face = 'front'; asleep = $false; held = $false; sulkUntil = 0; purrUntil = 0
     lastMove = $now; stroke = 0; lastStroke = 0; lastLine = ''
     napping = $false; affection = 60.0; hunger = 20.0; energy = 90.0; lastTick = $now }
}

function Get-Line($cat, [string]$kind) {
  $cat.lastLine = $Lines[$kind] | Where-Object { $_ -cne $cat.lastLine } | Get-Random
  @{ kind = $kind; text = $cat.lastLine }
}

# Cursor moved. $dx, $dy: offset from the cat's head. Returns a reaction or nothing.
function Update-Cursor($cat, [double]$now, [double]$dx, [double]$dy, [double]$moved, [bool]$over) {
  $cat.lastMove = $now
  if ($cat.held) { return }
  if ($cat.asleep) {
    if ([Math]::Sqrt($dx * $dx + $dy * $dy) -gt $WakeRadius) { return }
    $cat.asleep = $false; $cat.napping = $false
    return Get-Line $cat wake
  }
  if ($now -ge $cat.sulkUntil) { $cat.face = Get-Facing $dx $cat.face }
  if (-not $over) { return }
  if ($now - $cat.lastStroke -gt $PetGap) { $cat.stroke = 0 }
  $cat.lastStroke = $now
  $cat.stroke += [Math]::Min($moved, 60)
  if ($cat.stroke -lt $PetDistance) { return }
  $cat.stroke = 0
  $already = $now -lt $cat.purrUntil
  $cat.purrUntil = $now + 2500
  $cat.sulkUntil = 0  # petting is an apology
  Add-Mood $cat affection 2
  if ($already) { @{ kind = 'purr'; text = $null } } else { Get-Line $cat purr }
}

function Invoke-Poke($cat, [double]$now) {
  $cat.asleep = $false
  $cat.lastMove = $now
  Get-Line $cat $(if ($now -lt $cat.sulkUntil) { 'sulk' } else { 'poke' })
}

# Landed after falling $height pixels.
function Invoke-Land($cat, [double]$now, [double]$height) {
  $cat.lastMove = $now
  if ($height -lt $BigDrop) { return }
  $cat.sulkUntil = $now + 8000
  $cat.face = 'back'
  Add-Mood $cat affection -6
  Get-Line $cat sulk
}

function Update-Cat($cat, [double]$now) {
  $minutes = ($now - $cat.lastTick) / 60000
  $cat.lastTick = $now
  Add-Mood $cat hunger ($minutes / 6)  # hungry again after about ten hours
  Add-Mood $cat energy ($minutes * $(if ($cat.asleep) { 20 } else { 3 }))
  if ($cat.napping -and $cat.energy -ge 80) { $cat.napping = $false; $cat.asleep = $false; $cat.lastMove = $now }
  if (-not $cat.held -and -not $cat.asleep -and $now - $cat.lastMove -gt $SleepAfter) {
    $cat.asleep = $true; $cat.face = 'front'; $cat.sulkUntil = 0
  }
  if ($cat.face -eq 'back' -and $now -ge $cat.sulkUntil) { $cat.face = 'front' }
}

function Test-EyesClosed($cat, [double]$now) { $cat.asleep -or $now -lt $cat.purrUntil }

# The desktop area containing a point, or the nearest one.
function Get-AreaAt($areas, [double]$x, [double]$y) {
  $best = $null; $bestGap = [double]::MaxValue
  foreach ($a in $areas) {
    $gx = [Math]::Max([Math]::Max($a.X - $x, 0), $x - $a.Right)
    $gy = [Math]::Max([Math]::Max($a.Y - $y, 0), $y - $a.Bottom)
    $gap = $gx * $gx + $gy * $gy
    if ($gap -lt $bestGap) { $best = $a; $bestGap = $gap }
  }
  $best
}

function Add-Mood($cat, [string]$name, [double]$by) { $cat[$name] = [Math]::Max(0, [Math]::Min(100, $cat[$name] + $by)) }

function Get-MoodWords($cat) {
  $w = @()
  $w += if ($cat.hunger -gt 70) { 'very hungry' } elseif ($cat.hunger -gt 40) { 'a bit hungry' } else { 'well fed' }
  $w += if ($cat.energy -lt 30) { 'sleepy' } elseif ($cat.energy -gt 75) { 'playful' } else { 'relaxed' }
  $w += if ($cat.affection -lt 30) { 'annoyed with your human' } elseif ($cat.affection -gt 75) { 'full of love for your human' } else { 'fond of your human' }
  $w -join ', '
}

# ---- wandering ----
# Windows are given front to back as @{ left; top; right; bottom }.

# Is the top edge of $windows[$i] visible at $x?
function Test-EdgeVisible($windows, [int]$i, [double]$x) {
  for ($k = 0; $k -lt $i; $k++) {
    $w = $windows[$k]
    if ($x -ge $w.left -and $x -le $w.right -and $windows[$i].top -ge $w.top -and $windows[$i].top -le $w.bottom) { return $false }
  }
  $true
}

# Window tops the cat could sit on, with $room free above and $side clear at both ends.
function Get-Perches($windows, $areas, [double]$room, [double]$side) {
  for ($i = 0; $i -lt $windows.Count; $i++) {
    $w = $windows[$i]
    if ($w.right - $w.left -lt 2 * $side + 20) { continue }
    $x = Get-Random -Minimum ($w.left + $side) -Maximum ($w.right - $side)
    $a = Get-AreaAt $areas $x $w.top
    if ($x -lt $a.X + $side -or $x -gt $a.Right - $side) { continue }
    if ($w.top - $room -lt $a.Y -or $w.top -gt $a.Bottom - 80) { continue }
    if (Test-EdgeVisible $windows $i $x) { @{ window = $w; x = $x } }
  }
}

# The first thing under a cat falling from $y: a window top, or nothing for the floor.
function Get-Landing($windows, $areas, [double]$x, [double]$y, [double]$room) {
  $best = $null
  $a = Get-AreaAt $areas $x $y
  for ($i = 0; $i -lt $windows.Count; $i++) {
    $w = $windows[$i]
    if ($x -lt $w.left + 20 -or $x -gt $w.right - 20 -or $w.top -lt $y - 12) { continue }
    if ($w.top - $room -lt $a.Y -or $w.top -gt $a.Bottom - 80) { continue }
    if ((-not $best -or $w.top -lt $best.top) -and (Test-EdgeVisible $windows $i $x)) { $best = $w }
  }
  $best
}

# Little performances: frames of art\frames\<name>.png, milliseconds each, times through.
$Acts = @{
  stretch = @{ frames = 0..7; ms = 190; times = 2 }
  loaf    = @{ frames = 0..15; ms = 170; times = 5 }
  stand   = @{ frames = 0..7; ms = 170; times = 3 }
  sniff   = @{ frames = 0..7; ms = 170; times = 2 }
  reach   = @{ frames = 0..7; ms = 100; times = 3 }
  crouch  = @{ frames = 0..3; ms = 150; times = 4 }
  ear     = @{ frames = 1, 0, 1, 0; ms = 90; times = 1; front = $true }
  flick   = @{ frames = 0..3; ms = 120; times = 3; front = $true }
}

# Which frame of an act to show after $ms milliseconds; nothing once it is over.
function Get-ActFrame([string]$name, [double]$ms) {
  $a = $Acts[$name]; $i = [int][Math]::Floor($ms / $a.ms)
  if ($i -ge $a.frames.Count * $a.times) { return }
  $a.frames[$i % $a.frames.Count]
}

# Feet stay planted because the frame depends on distance walked, not on time.
function Get-Stride([double]$walked) { [int][Math]::Floor($walked / 52 * 16) % 16 }

# Running is a string of bounds: gather, then fly. Returns the frame and how high off the ground.
function Get-Bound([double]$walked) {
  $t = ($walked % 190) / 190
  if ($t -lt 0.22) { return @{ name = 'crouch'; up = 0 } }
  $u = ($t - 0.22) / 0.78
  @{ name = 'leap'; up = 88 * $u * (1 - $u) }
}

# What to do next, given a dice roll from 0 to 1.
function Get-Whim($cat, [double]$roll, [bool]$canPerch) {
  if ($cat.energy -lt 15) { return 'nap' }
  if ($roll -lt 0.05 -and $cat.energy -gt 60) { return 'zoom' }
  if ($roll -lt 0.20 -and $canPerch) { return 'perch' }
  if ($roll -lt 0.30) { return 'come' }
  if ($roll -lt 0.55) { return 'stroll' }
  'stretch', 'loaf', 'loaf', 'stand', 'sniff', 'reach', 'crouch', 'flick' | Get-Random
}

# ---- orders and memory ----

# Short messages that are plainly an order are obeyed directly, without the model.
function Get-Order([string]$text) {
  $t = ($text.ToLowerInvariant() -replace "[^\p{L}\p{M}' ]", ' ' -replace '\b(please|now|can you|lütfen|hadi|sütlaç|sutlac|kitty|cat)\b', ' ' -replace '\s+', ' ').Trim()
  switch -Regex ($t) {
    '^(come( (here|to me|over))?|(buraya )?gel( buraya)?)$' { return 'come' }
    '^(stay( (here|there|still))?|sit( down)?|stop|dur|otur|kal)$' { return 'stay' }
    '^(walk( around)?|wander( around)?|move( around)?|explore|gez|dolaş)$' { return 'roam' }
    '^(zoomies|zoom|run( around)?|koş)$' { return 'zoom' }
    '^(jump|climb|hop|zıpla)$' { return 'perch' }
    '^((go to )?sleep|(take a )?nap|good ?night|uyu|iyi geceler)$' { return 'nap' }
    '^(stretch|gerin)$' { return 'stretch' }
    '^(play|high five|(give me (your |a )?)?paw|wave|pati|oyna)$' { return 'reach' }
    '^(sniff( around)?|smell|kokla)$' { return 'sniff' }
    '^(stand( up)?|kalk)$' { return 'stand' }
    '^(hunt|pounce|sneak|crouch)$' { return 'crouch' }
    '^(lie down|lay down|loaf|yat)$' { return 'loaf' }
    '^(meow|miyav|miyavla)$' { return 'meow' }
    '^((be )?quiet|shush|hush|stop talking|sus|sessiz ol)$' { return 'quiet' }
    '^(talk( to me)?|speak( up)?|say something|konuş)$' { return 'aloud' }
    '^(eat|dinner( time)?|food|mama( time)?|feed)$' { return 'feed' }
    '^(forget (everything|me|it all)|her ?şeyi unut)$' { return 'forget' }
  }
}

# A lasting fact worth keeping, in the human's own words; nothing for ordinary chat.
function Get-Fact([string]$text) {
  $t = $text.Trim()
  if ($t.Length -gt 120 -or $t.EndsWith('?')) { return }
  if ($t -match '^(please )?(remember( that)?|unutma)[:,]? +(?<f>.{3,})$') { return $Matches.f }
  if ($t -match "^(my \p{L}+('s)? |i (really |also )?(like|love|hate|prefer|live|work|study) |call me |benim |adım )") { return $t }
}

# What the human is called: the latest "my name is ..." they told her, else the name in settings.json.
function Get-HumanName($facts) {
  $name = $Mind.human
  foreach ($f in $facts) { if ($f -match '^(my name is|call me|benim adım|adım) (?<n>[\p{L}'' -]{1,30})') { $name = $Matches.n.Trim() } }
  $name
}

# "Rude." -> "Rude, Ada."
function Add-Name([string]$line, [string]$name) {
  if (-not $name -or $line.Length -gt 24 -or $line -match "\b$([regex]::Escape($name))\b" -or $line -notmatch '^(?<w>[^,.!?\u2026]+)(?<end>[.!?\u2026]+)$') { return $line }
  "$($Matches.w), $name$($Matches.end)"
}

# Speech models have never met her, so they write "suit lodge" or "soot latch".
function Repair-Name([string]$text) {
  $text -replace '\b(suit|soot|sewt|sut|süt|sot|suet|sute|sit)[\s,-]*(lodge|latch|lach|lash|lotch|laatch|laach|laj|la[çc])\b', 'Sütlaç'
}

# "I love my job" -> "you love your job"
function ConvertTo-You([string]$fact) {
  $t = $fact.TrimEnd('.', '!', ' ') -replace '\bI am\b|\bI''m\b', 'you are' -replace '\bI\b', 'you' -replace '\bmy\b', 'your' -replace '\bme\b', 'you'
  $t.Substring(0, 1).ToLowerInvariant() + $t.Substring(1)
}

# Questions about what the human said before are answered from the facts, never by the model:
# it is too small to keep "you" and "I" apart. Returns nothing for any other question.
function Get-Recall([string]$text, $facts) {
  $t = $text.ToLowerInvariant().Trim(' ', '?', '!', '.') -replace '[\u2019]', "'"
  $facts = @($facts | Where-Object { $_ })
  if ($t -match "(how (do|would|should) (you|i|we) (say|pronounce|spell)|pronounce|say) (your name|s[üu]tla[çc])|your name pronounced") { return 'Sütlaç. You say it "sewt-laach", like the rice pudding.' }
  if ($t -match "(what's|what is|whats|do you know|tell me|say) your (own )?name|^who are you|^(what are you called)|(senin )?adın ne") { $n = Get-HumanName $facts; return "I am Sütlaç. You say it sewt-laach$(if ($n) { ", $n" })." }
  if ($t -match '^who is (?<who>.+)$' -and $Matches.who -eq (Get-HumanName $facts)) { return "That is you, $(Get-HumanName $facts). My human." }
  if ($t -match "(what's|what is|do you (know|remember)) my name|^who am i|(benim )?adım ne") {
    $n = Get-HumanName $facts
    return $(if ($n) { "$n. Obviously." } else { 'You never told me. I have been calling you "the human".' })
  }
  if ($t -match 'what do you (know|remember) about me|do you remember me') { $found = $facts }
  elseif ($t -match '^what (do|did) i (really |also )?(?<v>like|love|hate|prefer|study|work|live)\b') {
    $v = if ($Matches.v -in 'like', 'love') { 'like|love' } else { $Matches.v }
    $found = @($facts | Where-Object { $_ -match "^i (really |also )?($v)\b" })
  }
  elseif ($t -match "^(when|what|who|where)('s| is| are) my (?<x>.+)$") {
    $x = [regex]::Escape($Matches.x)
    $found = @($facts | Where-Object { $_ -match "\bmy $x\b" })
    if (-not $found) { return }
  }
  else { return }
  if (-not $found) { return 'You never told me. Tell me and I will remember.' }
  'I remember: ' + ((@($found | Select-Object -Last 3) | ForEach-Object { ConvertTo-You $_ }) -join ', and ') + '.'
}

# Is this a real question or task, rather than chatting with the cat about herself?
function Test-Question([string]$text) {
  $t = $text.ToLowerInvariant().Trim()
  if ($t -match "\b(explain|define|translate|calculate|solve|summari[sz]e|spell|convert|compare|recommend|suggest|give me|tell me (about|how|why|what)|write (me )?|help me)\b") { return $true }
  if ($t -notmatch "\?$" -and $t -notmatch "^(what|who|whose|when|where|which|why|how|is|are|was|were|does|do|did|can|could|should|will)\b") { return $false }
  if ($t -match "^(how|what) (about|do) you\b|^(how are|are|do|did|will|would|have|were) you\b|\b(your|you)\b" -and $t -notmatch "\b(can|could|do) you (help|explain|tell|know (how|what|why|when|where|who))\b|\bhow do you\b") { return $false }
  $true
}

# Sums, the clock and the calendar are worked out, not guessed. Returns nothing for anything else.
function Get-Exact([string]$text, [datetime]$date = (Get-Date)) {
  $en = [Globalization.CultureInfo]::InvariantCulture
  $t = ($text.ToLowerInvariant() -replace '[?!=]+\s*$', '' -replace '(\d),(?=\d{3}\b)', '$1' -replace "^(hey |hi )?(s[üu]tla[çc],? )?(what's|what is|whats|how much is|calculate|work out|solve|compute)\s+", '').Trim()
  if ($t -match '^(the )?(current )?time( is it)?( now| right now)?$|^what time is it( now| right now)?$') { return "It is $($date.ToString('HH:mm', $en))." }
  if ($t -match "^(the |today's )?(current )?(date|day)( is it)?( today| now)?$|^(today|today's date)$|^what (day|date) is (it|today)( today)?$") { return "Today is $($date.ToString('dddd d MMMM yyyy', $en))." }
  if ($t -match '^(?<p>\d+(\.\d+)?) ?(%|percent) of (?<n>\d+(\.\d+)?)$') { return "$(Format-Number ([decimal]$Matches.p * [decimal]$Matches.n / 100))." }
  if ($t -match '^(?<n>\d+) ?(?<u>minutes?|mins?|hours?|hrs?) (after|from|past) (?<h>\d{1,2}):(?<m>\d\d) ?(?<ap>am|pm)?$' -and [int]$Matches.h -lt 24 -and [int]$Matches.m -lt 60) {
    $at = [datetime]::Today.AddHours([int]$Matches.h).AddMinutes([int]$Matches.m)
    $at = if ($Matches.u -like 'h*') { $at.AddHours([int]$Matches.n) } else { $at.AddMinutes([int]$Matches.n) }
    return "$($at.ToString('H:mm', $en))."
  }
  $s = $t -replace '\b(multiplied by|times|x)\b', '*' -replace '(?<=\d) ?[x×] ?(?=\d)', '*' -replace '\b(divided by|over)\b|÷', '/' -replace '\bplus\b', '+' -replace '\bminus\b', '-' -replace '\s', ''
  if ($s.Length -gt 60 -or $s -notmatch '^[-(]*\d+(\.\d+)?\)*([-+*/][-(]*\d+(\.\d+)?\)*)+$') { return }
  # Only digits, brackets and + - * / get this far. DataTable does sums and nothing else.
  try { "$(Format-Number ([decimal](New-Object Data.DataTable).Compute(($s -replace '(?<![\d.])(\d+)(?![\d.])', '$1.0'), '')))." } catch { }
}
function Format-Number([decimal]$n) { [Math]::Round($n, 4).ToString('0.####', [Globalization.CultureInfo]::InvariantCulture) }

function Test-InDanger([string]$text) { $text -match "\b(kill myself|suicid\w*|end my life|hurt myself|self.?harm|want to die|intihar)\b|kendimi öldür" }

# Tidy a model reply for the speech bubble: plain characters, whole sentences.
function Format-Reply([string]$text) {
  $t = ($text -replace '[\uD800-\uDFFF\u2600-\u27BF\uFE0F\u200D]', '' -replace '\*\*|```\w*|`|(?m)^#+ ', '' -replace '\s+', ' ').Trim()
  if ($t.Length -gt 300) { $t = $t.Substring(0, 300) -replace '\s+\S*$', '' }  # what fits in the bubble
  if ($t.Length -gt 40 -and $t -notmatch '[.!?…~)"]$') {
    $end = $t.LastIndexOfAny([char[]]'.!?…')
    $t = if ($end -gt 15) { $t.Substring(0, $end + 1) } else { "$t…" }
  }
  $t
}
