# Behaviour, orders, memory and sums. No window and no model needed.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\src\brain.ps1"
Add-Type -AssemblyName System.Drawing
$script:bad = 0
function Check($name, $ok) { if ($ok) { "ok    $name" } else { "FAIL  $name"; $script:bad++ } }

Check 'looks toward the cursor' ((-900, -300, 0, 300, 900 | ForEach-Object { Get-Facing $_ '' }) -join ' ' -ceq 'left frontLeft front frontRight right')
Check 'no flicker at an edge' ((Get-Facing 120 front) -ceq 'front' -and (Get-Facing 120 frontRight) -ceq 'frontRight' -and (Get-Facing 140 front) -ceq 'frontRight')
Check 'turns all the way round' ((Get-Facing 900 left) -ceq 'right' -and (Get-Facing 0 back) -ceq 'front')

$c = New-Cat 0; $r = $null
for ($i = 0; $i -lt 6 -and -not $r; $i++) { $r = Update-Cursor $c (10 + $i * 50) 0 0 50 $true }
Check 'stroking purrs' ($r.kind -eq 'purr' -and $i -eq 6 -and (Test-EyesClosed $c 400))
$c = New-Cat 0
$r = 0..8 | ForEach-Object { Update-Cursor $c ($_ * 2000) 0 0 60 $true }
Check 'passing over does not purr' (-not $r)

$c = New-Cat 0
Update-Cat $c ($SleepAfter - 1); $a = $c.asleep; Update-Cat $c ($SleepAfter + 1)
Check 'dozes off when idle' (-not $a -and $c.asleep)
$r = Update-Cursor $c ($SleepAfter + 2) 900 0 5 $false
Check 'sleeps through distant movement' (-not $r -and $c.asleep)
$r = Update-Cursor $c ($SleepAfter + 3) 100 0 5 $false
Check 'wakes when approached' ($r.kind -eq 'wake' -and -not $c.asleep)

$c = New-Cat 0
Check 'small drop is fine' (-not (Invoke-Land $c 100 50))
Check 'big drop offends' ((Invoke-Land $c 100 800).kind -eq 'sulk')
[void](Update-Cursor $c 200 900 0 5 $false); $a = $c.face; Update-Cat $c 9000
Check 'sulks, then forgives' ($a -eq 'back' -and $c.face -eq 'front')

$same = 0; $last = ''
1..50 | ForEach-Object { $t = (Invoke-Poke $c 10000).text; if (-not $t -or $t -ceq $last) { $same++ }; $last = $t }
Check 'never repeats a line twice running' ($same -eq 0)

$l = New-Object Drawing.Rectangle 0, 0, 1920, 1032; $m = New-Object Drawing.Rectangle 1920, 0, 1920, 1032
Check 'finds the right monitor' ((Get-AreaAt @($l, $m) 100 500).X -eq 0 -and (Get-AreaAt @($l, $m) 2500 500).X -eq 1920 -and (Get-AreaAt @($l, $m) 5000 500).X -eq 1920)

$areas = @($l, $m)
function W($l, $t, $r, $b) { @{ left = $l; top = $t; right = $r; bottom = $b } }
$one = @(W 500 600 1200 900)
Check 'perches on a window' (@(Get-Perches $one $areas 300 150).Count -eq 1)
Check 'not on a maximised window' (@(Get-Perches @(W -8 -8 1928 1040) $areas 300 150).Count -eq 0)
Check 'not on a hidden edge' (@(Get-Perches @((W 0 0 1920 1032), (W 500 600 1200 900)) $areas 300 150).Count -eq 0)
Check 'lands on the window below' ((Get-Landing $one $areas 800 200 300).top -eq 600)
Check 'misses a window to the side' (-not (Get-Landing $one $areas 300 200 300))
Check 'ignores a window above' (-not (Get-Landing $one $areas 800 700 300))
$c = New-Cat 0; $c.energy = 5
Check 'naps when tired' ((Get-Whim $c 0.9 $true) -eq 'nap')
$c.asleep = $c.napping = $true; Update-Cat $c 60000; $a = $c.asleep; Update-Cat $c 300000
Check 'wakes when rested' ($a -and -not $c.asleep)

$orders = @{ 'Come here!' = 'come'; 'gel' = 'come'; 'Sütlaç, sit' = 'stay'; 'zoomies' = 'zoom'; 'go to sleep' = 'nap'; 'forget everything' = 'forget'; 'mama' = 'feed' }
Check 'understands orders' (-not ($orders.Keys | Where-Object { (Get-Order $_) -ne $orders[$_] }))
Check 'chat is not an order' (-not (Get-Order 'come up with a name for my game') -and -not (Get-Order 'I had to run today') -and -not (Get-Order 'do you sleep a lot'))
Check 'keeps lasting facts' ((Get-Fact 'My name is Deniz') -eq 'My name is Deniz' -and (Get-Fact 'remember that I have an exam') -eq 'I have an exam' -and (Get-Fact 'I love tea.'))
Check 'ignores ordinary chat' (-not (Get-Fact 'I am tired') -and -not (Get-Fact 'my cat, is that you?') -and -not (Get-Fact 'hello'))
$f = 'My name is Deniz', 'I love black tea', 'My exam is on Friday', 'I hate rain'
Check 'recalls a name' ((Get-Recall 'What is my name?' $f) -match '^Deniz\.')
Check 'recalls likes only' ((Get-Recall 'what do I like to drink?' $f) -ceq 'I remember: you love black tea.')
Check 'recalls a detail' ((Get-Recall 'When is my exam?' $f) -match 'your exam is on Friday')
Check 'admits not knowing' ((Get-Recall 'what is my name' @()) -match 'never told')
Check 'leaves other questions to the model' (-not (Get-Recall 'What is my problem?' $f) -and -not (Get-Recall 'What do you like?' $f))
Check 'notices danger' ((Test-InDanger 'I want to die') -and -not (Test-InDanger 'my phone died'))
$heart = [char]::ConvertFromUtf32(0x1F431)
Check 'tidies replies' ((Format-Reply "Hi  there! $heart") -ceq 'Hi there!' -and (Format-Reply 'I was asleep on the sofa. Then I went to look for the big') -ceq 'I was asleep on the sofa.')
Check 'long replies fit' ((Format-Reply ('purr and nap ' * 40)).Length -le 301)
$sums = @{ 'What is 17 times 6?' = '102.'; '12 + 7 * 2' = '26.'; 'what is 10 divided by 4?' = '2.5.'; '15% of 80' = '12.'; "what's (3 + 4) x 5" = '35.'; '95 minutes after 3:40' = '5:15.'; 'what is 1,200 * 3' = '3600.' }
Check 'does sums' (-not ($sums.Keys | Where-Object { (Get-Exact $_) -cne $sums[$_] }))
$d = [datetime]'2027-03-05 14:07'
Check 'knows the time and date' ((Get-Exact 'What time is it?' $d) -eq 'It is 14:07.' -and (Get-Exact 'what day is it' $d) -eq 'Today is Friday 5 March 2027.')
Check 'leaves the rest alone' (-not ('what is love?', 'what is 7', '1/0', 'my number is 5-6-7', 'what is the time complexity of quicksort?' | Where-Object { Get-Exact $_ }))
Check 'spots real questions' (-not ('Why is the sky blue?', 'who wrote Hamlet', 'Explain gravity', 'Can you help me with maths?', 'How do you boil an egg?' | Where-Object { -not (Test-Question $_) }))
Check 'spots small talk' (-not ('How are you?', 'What did you do today?', 'I am tired', 'Are you hungry?', 'I finished my project!', 'Hello!', 'What is your favourite food?' | Where-Object { Test-Question $_ }))
Check 'keeps code readable' ((Format-Reply 'Use `my_list[::-1]` or **reversed**.') -ceq 'Use my_list[::-1] or reversed.')
$Mind = @{ human = 'Deniz' }
Check 'knows the name from settings' ((Get-HumanName @()) -eq 'Deniz' -and (Get-Recall 'What is my name?' @()) -match '^Deniz' -and (Get-HumanName @('call me Ada')) -eq 'Ada')
Check 'knows who you are' ((Get-Recall 'Who is Deniz?' @()) -eq 'That is you, Deniz. My human.' -and -not (Get-Recall 'Who is Einstein?' @()))
Check 'knows her own name' ((Get-Recall 'What is your name?' @()) -match 'Sütlaç.*sewt-laach' -and (Get-Recall 'How do you pronounce your name?' @()) -match 'sewt-laach')
Check 'adds a name to short remarks' ((Add-Name 'Rude.' 'Deniz') -ceq 'Rude, Deniz.' -and (Add-Name 'Rude.' '') -ceq 'Rude.' -and (Add-Name 'Oh, it is you.' 'Deniz') -ceq 'Oh, it is you.')
Check 'mends her name' ((Repair-Name 'Hey, Suit Lodge, sit down in the ski lodge.') -ceq 'Hey, Sütlaç, sit down in the ski lodge.' -and (Repair-Name 'Hi, Suitlatch.') -ceq 'Hi, Sütlaç.')
Check 'obeys by name' ((Get-Order 'Sütlaç, come here.') -eq 'come')
exit $script:bad
