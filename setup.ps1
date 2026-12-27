# Gets what is too big for GitHub: the program that runs the models, and the models themselves
# (about 2.3 GB). Then adds Sütlaç ai to the Start menu. Safe to run again: it skips what is there.
param([switch]$NoShortcut)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
Add-Type -AssemblyName System.IO.Compression

# Reads a zip file on the web as if it were on disk, fetching only the parts that are asked for.
class WebFile : IO.Stream {
  [string]$Url; [long]$Size; [long]$At = 0; [byte[]]$Block = @(); [long]$BlockAt = 0
  WebFile([string]$url) {
    $q = [Net.HttpWebRequest]::Create($url); $q.Method = 'HEAD'; $r = $q.GetResponse()
    $this.Url = $r.ResponseUri.AbsoluteUri; $this.Size = $r.ContentLength; $r.Close()
  }
  [bool] get_CanRead() { return $true }
  [bool] get_CanSeek() { return $true }
  [bool] get_CanWrite() { return $false }
  [long] get_Length() { return $this.Size }
  [long] get_Position() { return $this.At }
  [void] set_Position([long]$v) { $this.At = $v }
  [void] Flush() { }
  [void] SetLength([long]$v) { throw 'read only' }
  [void] Write([byte[]]$b, [int]$o, [int]$n) { throw 'read only' }
  [long] Seek([long]$to, [IO.SeekOrigin]$from) {
    if ($from -eq 'Begin') { $this.At = $to } elseif ($from -eq 'Current') { $this.At += $to } else { $this.At = $this.Size + $to }
    return $this.At
  }
  [int] Read([byte[]]$into, [int]$offset, [int]$count) {
    if ($this.At -ge $this.Size) { return 0 }
    if ($this.At -lt $this.BlockAt -or $this.At -ge $this.BlockAt + $this.Block.Length) {
      $q = [Net.HttpWebRequest]::Create($this.Url)
      $q.AddRange($this.At, [Math]::Min($this.At + 2MB, $this.Size) - 1)
      $r = $q.GetResponse(); if ([int]$r.StatusCode -ne 206) { $r.Close(); throw 'the server will not send part of a file' }
      $m = New-Object IO.MemoryStream; $r.GetResponseStream().CopyTo($m); $r.Close()
      $this.Block = $m.ToArray(); $this.BlockAt = $this.At
    }
    $start = [int]($this.At - $this.BlockAt); $n = [Math]::Min($count, $this.Block.Length - $start)
    [Array]::Copy($this.Block, $start, $into, $offset, $n); $this.At += $n
    return $n
  }
}

function Test-Hash([string]$file, [string]$want) { (Test-Path $file) -and (Get-FileHash $file -Algorithm SHA256).Hash -eq $want }

# ---- the program: llama-server from Ollama, processor-only files (46 MB of a 1.8 GB download) ----

$runner = "$PSScriptRoot\runner"
if (Test-Path "$runner\llama-server.exe") { 'Runner: already here' } else {
  'Runner: downloading 46 MB...'
  $new = "$PSScriptRoot\runner.new"
  if (Test-Path $new) { Remove-Item $new -Recurse }
  New-Item -ItemType Directory $new | Out-Null
  $zip = New-Object IO.Compression.ZipArchive ([WebFile]::new('https://github.com/ollama/ollama/releases/download/v0.40.26/ollama-windows-amd64.zip'))
  foreach ($e in $zip.Entries | Where-Object { $_.Name -and $_.FullName -match '^lib/ollama/[^/]+$' }) {
    $in = $e.Open(); $out = [IO.File]::Create("$new\$($e.Name)")
    try { $in.CopyTo($out) } finally { $out.Dispose(); $in.Dispose() }
  }
  # Every program file must carry Ollama's own valid signature.
  $files = @(Get-ChildItem $new -Include *.exe, *.dll -Recurse)
  $bad = @($files | Where-Object { $sign = Get-AuthenticodeSignature $_.FullName; $sign.Status -ne 'Valid' -or $sign.SignerCertificate.Subject -notmatch 'O=Ollama Inc' })
  if (-not $files -or $bad) { throw "Not signed by Ollama, so not used: $($bad.Name -join ', ')" }
  if (Test-Path $runner) { Remove-Item $runner -Recurse }
  Rename-Item $new 'runner'
}

# ---- the models, from Hugging Face ----

New-Item -ItemType Directory -Force "$PSScriptRoot\model" | Out-Null
$models = @(
  @{ what = 'Chat model (1.3 GB)'; file = 'qwen3.5-2b-q4_k_m.gguf'; from = 'unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q4_K_M.gguf'; hash = 'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223' }
  @{ what = 'Hearing model (0.8 GB)'; file = 'Qwen3-ASR-0.6B-Q8_0.gguf'; from = 'ggml-org/Qwen3-ASR-0.6B-GGUF/resolve/main/Qwen3-ASR-0.6B-Q8_0.gguf'; hash = '05c9e10cecb37f6fc0cac0e786195dba82f12c15021f0b8a09473dbf3b6f090d' }
  @{ what = 'Hearing model, part 2 (0.2 GB)'; file = 'mmproj-Qwen3-ASR-0.6B-Q8_0.gguf'; from = 'ggml-org/Qwen3-ASR-0.6B-GGUF/resolve/main/mmproj-Qwen3-ASR-0.6B-Q8_0.gguf'; hash = '3b5e371a03e7d14bc1b5a66f38ff3c5eec3a99b3f96deb72b3814da9adafb16d' }
)
foreach ($m in $models) {
  $file = "$PSScriptRoot\model\$($m.file)"
  if (Test-Hash $file $m.hash) { "$($m.what): already here"; continue }
  "$($m.what): downloading..."
  curl.exe -fL --retry 3 -C - --progress-bar -o "$file.part" "https://huggingface.co/$($m.from)"  # carries on where it stopped
  if ($LASTEXITCODE) { throw 'The download stopped. Run setup again to carry on.' }
  if (-not (Test-Hash "$file.part" $m.hash)) { Remove-Item "$file.part"; throw "$($m.file) did not arrive intact. Run setup again." }
  Move-Item "$file.part" $file -Force
}

# ---- Start menu ----

if (-not $NoShortcut) {
  $menu = [Environment]::GetFolderPath('Programs')
  $link = (New-Object -ComObject WScript.Shell).CreateShortcut("$menu\sutlac-ai.lnk")
  $link.TargetPath = "$PSHOME\powershell.exe"
  $link.Arguments = "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File `"$PSScriptRoot\sutlac.ps1`""
  $link.WorkingDirectory = $PSScriptRoot; $link.IconLocation = "$PSScriptRoot\art\sutlac.ico"; $link.WindowStyle = 7
  $link.Save()
  Move-Item "$menu\sutlac-ai.lnk" "$menu\Sütlaç ai.lnk" -Force  # the shortcut maker cannot write ü and ç itself
}
'Ready. Open "Sütlaç ai" from the Start menu.'
