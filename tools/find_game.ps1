# Finds installed copies of Saints Row IV (Steam and Epic Games). Used by install.ps1 and uninstall.ps1.

function Get-EpicFolders {
  $dir = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests'
  if (-not (Test-Path -LiteralPath $dir)) { return }
  foreach ($f in Get-ChildItem -LiteralPath $dir -Filter *.item) {
    try { $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json; if ($j.InstallLocation) { ($j.InstallLocation -replace '/', '\').TrimEnd('\') } } catch {}
  }
}

function Get-SteamFolders {
  $roots = @()
  foreach ($k in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
    try { $p = (Get-ItemProperty $k -ErrorAction Stop); foreach ($n in 'SteamPath', 'InstallPath') { if ($p.$n) { $roots += ($p.$n -replace '/', '\') } } } catch {}
  }
  $libs = @()
  foreach ($r in ($roots | Select-Object -Unique)) {
    $libs += $r
    $vdf = [IO.Path]::Combine($r, 'steamapps\libraryfolders.vdf')
    if (Test-Path -LiteralPath $vdf) { foreach ($m in [regex]::Matches(([IO.File]::ReadAllText($vdf)), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') } }
  }
  foreach ($l in $libs) { [IO.Path]::Combine($l, 'steamapps\common\Saints Row IV') }
}

# Epic marks every folder it installs with .egstore.
function Test-EpicCopy([string]$Path) {
  return (Test-Path -LiteralPath (Join-Path $Path '.egstore')) -or (@(Get-EpicFolders) -contains $Path.TrimEnd('\'))
}

# Every known folder that holds $Marker (sr_hv.exe when installing, the manifest when removing).
function Get-GameFolders([string]$Marker) {
  $seen = @()
  foreach ($g in @(Get-SteamFolders) + @(Get-EpicFolders)) {
    if ($g -and $seen -notcontains $g -and (Test-Path -LiteralPath ([IO.Path]::Combine($g, $Marker)) -ErrorAction SilentlyContinue)) { $seen += $g }
  }
  return $seen
}

# One copy: use it. Several: ask. None: let the user pick the folder.
function Select-Game([string]$Marker) {
  $found = @(Get-GameFolders $Marker)
  if ($found.Count -eq 1) { return $found[0] }
  if ($found.Count -gt 1) {
    Write-Host '게임이 여러 곳에 있습니다.'
    for ($i = 0; $i -lt $found.Count; $i++) { $kind = 'Steam'; if (Test-EpicCopy $found[$i]) { $kind = '에픽게임즈' }; Write-Host "  $($i + 1). [$kind] $($found[$i])" }
    Write-Host '  0. 다른 폴더 직접 고르기'
    $n = 0
    if (-not [int]::TryParse((Read-Host '번호를 입력하세요'), [ref]$n) -or $n -lt 0 -or $n -gt $found.Count) { throw '번호를 잘못 입력했습니다. 다시 실행하세요.' }
    if ($n -eq 0) { return Read-GameFolder $Marker }
    return $found[$n - 1]
  }
  Write-Host '게임 폴더를 자동으로 찾지 못했습니다. 열리는 창에서 Saints Row IV 폴더(sr_hv.exe가 있는 곳)를 골라 주세요.'
  return Read-GameFolder $Marker
}

# Folder picker. A folder without $Marker is explained and asked again; cancelling returns nothing.
function Read-GameFolder([string]$Marker, [string]$Start) {
  Add-Type -AssemblyName System.Windows.Forms
  $why = 'Saints Row IV 게임 폴더가 아닌 것 같습니다.'
  if ($Marker -ne 'sr_hv.exe') { $why = '이 폴더에는 한국어 패치가 설치되어 있지 않습니다.' }
  $d = New-Object Windows.Forms.FolderBrowserDialog
  $d.Description = "Saints Row IV 게임 폴더(sr_hv.exe가 있는 곳)를 고르세요.`n예: D:\SteamLibrary\steamapps\common\Saints Row IV"
  $d.ShowNewFolderButton = $false; $d.SelectedPath = $Start
  $top = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
  try {
    while ($d.ShowDialog($top) -eq 'OK') {
      if (Test-Path -LiteralPath (Join-Path $d.SelectedPath $Marker)) { return $d.SelectedPath }
      $msg = "$why`n`n고른 폴더: $($d.SelectedPath)`n없는 파일: $Marker`n`n다시 고르시겠습니까?"
      if ([Windows.Forms.MessageBox]::Show($top, $msg, 'Saints Row IV 한국어 패치', 'RetryCancel', 'Warning') -ne 'Retry') { break }
    }
  } finally { $top.Dispose(); $d.Dispose() }
  return $null
}
