# Shared by the tests that open the real window. They drive the cat with a pretend mouse, keep
# their own settings and memory, and save pictures of the window's own contents (never the desktop).
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
. "$PSScriptRoot\..\sutlac.ps1"
$SettingsFile = "$OutDir\settings.json"; $MemoryFile = "$OutDir\memory.json"; $LogFile = "$OutDir\test.log"
$S.wander = $false; $Voice.silentTest = $true
New-Item -ItemType Directory -Force $OutDir | Out-Null
Remove-Item $SettingsFile, $MemoryFile, $LogFile -ErrorAction SilentlyContinue
$script:bad = 0
function Check($name, $ok) { if ($ok) { "ok    $name" } else { "FAIL  $name"; $script:bad++ } }
$Fake = @{ x = 0; y = 0; down = $false }
function Get-Mouse { $Fake.Clone() }
function Wait-Ms($ms) {  # keep the window running for a while
  $f = New-Object Windows.Threading.DispatcherFrame
  $t = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds($ms) }
  $t.Add_Tick({ $t.Stop(); $f.Continue = $false }.GetNewClosure())
  $t.Start(); [Windows.Threading.Dispatcher]::PushFrame($f)
}
function Save-Shot($name) {
  $r = New-Object Windows.Media.Imaging.RenderTargetBitmap $Stage, ([int]$Win.Height), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
  $r.Render($Ui.Stage)
  $e = New-Object Windows.Media.Imaging.PngBitmapEncoder
  $e.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($r))
  $s = [IO.File]::Create("$OutDir\$name.png"); $e.Save($s); $s.Dispose()
}
function Set-Fake($dx, $dy) { $Fake.x = [int]($S.x + $dx); $Fake.y = [int]($S.y + $dy) }
