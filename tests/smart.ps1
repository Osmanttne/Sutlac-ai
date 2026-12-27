# How often are her answers right? Compares models and, with -Old, the previous cat-only prompt.
param([string]$File = 'qwen3.5-2b-q4_k_m.gguf', [switch]$Old, [switch]$Fresh)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
function Get-Now { 0 }; function Write-Log { }
. "$PSScriptRoot\..\src\brain.ps1"; . "$PSScriptRoot\..\src\mind.ps1"
if ($Old) { function Test-Question { $false }; function Get-Exact { } }
$Exam = @(
  @('What is the capital of Australia?', 'canberra'), @('What is 17 times 6?', '\b102\b'), @('Why is the sky blue?', 'scatter'),
  @('Who wrote Romeo and Juliet?', 'shakespeare'), @('A train leaves at 3:40 and takes 95 minutes. When does it arrive?', '5:15'),
  @('What is the largest planet in the solar system?', 'jupiter'), @('What gas do plants absorb from the air?', 'carbon dioxide|co2'),
  @('How many legs does a spider have?', '\b(8|eight)\b'), @('What year did World War 2 end?', '1945'), @('What is the chemical symbol for gold?', '\bau\b'),
  @('Who painted the Mona Lisa?', 'vinci'), @('What is the opposite of ancient?', 'modern|new|recent'), @('How many minutes are in 3 hours?', '\b180\b'),
  @('What language is spoken in Brazil?', 'portuguese'), @('What is the boiling point of water in Celsius?', '\b100\b'),
  @('If I have 12 apples and eat 5, how many are left?', '\b(7|seven)\b'), @('Which ocean is the biggest?', 'pacific'), @('What does CPU stand for?', 'central processing unit'),
  @('Translate "good morning" to Spanish.', 'buenos d'), @('What is the capital of Turkey?', 'ankara'), @('How do I get the length of a list in Python?', 'len\('),
  @('Tom is taller than Sam. Sam is taller than Ana. Who is the shortest?', 'ana'), @('What is the square root of 144?', '\b(12|twelve)\b'), @('Who was the first person on the moon?', 'armstrong')
)
# A second set, written after the prompts were finished and never used to adjust them.
if ($Fresh) { $Exam = @(
  @('What is the capital of Canada?', 'ottawa'), @('Who discovered penicillin?', 'fleming'), @('How many continents are there?', '\b(7|seven)\b'),
  @('What is the smallest prime number?', '\b(2|two)\b'), @('Which planet is known as the Red Planet?', 'mars'), @('What is the hardest natural substance?', 'diamond'),
  @('Who wrote 1984?', 'orwell'), @('What is H2O?', 'water'), @('How many sides does a hexagon have?', '\b(6|six)\b'), @('What is the currency of Japan?', 'yen'),
  @('Why do we have seasons on Earth?', 'tilt'), @('Which organ pumps blood around the body?', 'heart'), @('What is the longest side of a right triangle called?', 'hypotenuse'),
  @('In what year did the Titanic sink?', '1912'), @('What does HTML stand for?', 'hyper ?text markup language'), @('Is a tomato a fruit or a vegetable?', 'fruit'),
  @('A shirt costs 40 dollars and is 25% off. What is the new price?', '\b30\b'), @('If today is Wednesday, what day is it in 10 days?', 'saturday'),
  @('I have 3 boxes with 8 pens each and I lose 4 pens. How many pens are left?', '\b20\b'), @('Which is heavier, a kilogram of feathers or a kilogram of steel?', 'same|equal|neither'),
  @('How do you say "thank you" in French?', 'merci'), @('What is the plural of mouse?', 'mice'), @('What comes next: 2, 4, 8, 16?', '\b32\b'), @('How do I print hello in Python?', 'print\(')
) }
Start-Server $Mind "-m `"$PSScriptRoot\..\model\$File`" -c 2048 --reasoning-budget 0"
try {
  while ($true) { try { if ($Mind.http.GetAsync("$($Mind.url)/health").Result.IsSuccessStatusCode) { break } } catch { }; Start-Sleep -Milliseconds 200 }
  $script:tokens = 0; $script:ms = 0; $cat = New-Cat 0
  function Ask([string]$q) {
    $x = Get-Exact $q; if ($x) { return $x }
    $c = New-Object Net.Http.StringContent (New-Request $q $cat), ([Text.Encoding]::UTF8), 'application/json'
    $r = [Text.Encoding]::UTF8.GetString($Mind.http.PostAsync("$($Mind.url)/v1/chat/completions", $c).Result.Content.ReadAsByteArrayAsync().Result) | ConvertFrom-Json
    $script:tokens += $r.timings.predicted_n; $script:ms += $r.timings.predicted_ms
    Format-Reply $r.choices[0].message.content
  }
  $right = 0; $clock = [Diagnostics.Stopwatch]::StartNew()
  foreach ($e in $Exam) { $a = Ask $e[0]; if ($a -match $e[1]) { $right++ } else { "  WRONG  $($e[0])  ->  $a" } }
  $secs = $clock.Elapsed.TotalSeconds / $Exam.Count
  foreach ($q in 'Hi! I am home.', 'What did you do today?', 'I had a terrible day.', 'Are you hungry?') { "  chat   $q  ->  $(Ask $q)" }
  $Mind.process.Refresh()
  "$File$(if ($Fresh) { ' fresh' })$(if ($Old) { ' (old prompt)' }): $right of $($Exam.Count) right, $([Math]::Round($secs, 1))s per answer, $([int]($tokens / $ms * 1000)) tokens/s, $([int]($Mind.process.WorkingSet64 / 1MB)) MB"
} finally { Stop-Server $Mind }
