# Runs every test, one at a time because they share the keyboard focus. Leave the mouse alone meanwhile.
$failed = 0
foreach ($t in 'brain', 'window', 'roam', 'talk', 'hear') {
  "---- $t"
  powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File "$PSScriptRoot\$t.ps1"
  if ($LASTEXITCODE) { $failed++ }
}
if ($failed) { "$failed of 5 failed" } else { 'All passed' }
exit $failed
