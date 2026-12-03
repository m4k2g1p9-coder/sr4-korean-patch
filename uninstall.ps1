# Removes the Korean patch: deletes only the files listed in korean_patch_manifest.txt.
# Works both from the downloaded folder (finds the game) and as korean_patch_uninstall.ps1 inside the game folder.
param([string]$Game)
$ErrorActionPreference = 'Stop'
if (-not $Game) {
  if (Test-Path (Join-Path $PSScriptRoot 'korean_patch_manifest.txt')) { $Game = $PSScriptRoot }
  else {
    $libs = @()
    foreach ($k in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
      try { $p = (Get-ItemProperty $k -ErrorAction Stop); foreach ($n in 'SteamPath', 'InstallPath') { if ($p.$n) { $r = ($p.$n -replace '/', '\'); $libs += $r
              $vdf = Join-Path $r 'steamapps\libraryfolders.vdf'
              if (Test-Path $vdf) { foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') } } } } } catch {}
    }
    foreach ($l in ($libs | Select-Object -Unique)) { $g = Join-Path $l 'steamapps\common\Saints Row IV'; if (Test-Path (Join-Path $g 'korean_patch_manifest.txt')) { $Game = $g; break } }
  }
}
if (-not $Game -or -not (Test-Path (Join-Path $Game 'korean_patch_manifest.txt'))) { throw '설치된 한국어 패치를 찾지 못했습니다. uninstall.ps1 -Game "<Saints Row IV 폴더>" 로 지정하세요.' }
if (Get-Process sr_hv -ErrorAction SilentlyContinue) { throw '게임이 실행 중입니다. 게임을 끄고 다시 실행하세요.' }
$manifest = Join-Path $Game 'korean_patch_manifest.txt'
foreach ($n in (Get-Content $manifest)) { if ($n) { $p = Join-Path $Game $n; if (Test-Path $p) { Remove-Item $p } } }
Remove-Item $manifest
$lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Saints Row IV (Korean).lnk'; if (Test-Path $lnk) { Remove-Item $lnk }
$self = Join-Path $Game 'korean_patch_uninstall.ps1'; if (Test-Path $self) { Remove-Item $self }
'한국어 패치를 제거했습니다.'
