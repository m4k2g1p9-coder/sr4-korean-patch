# Removes the Korean patch: deletes only the files listed in korean_patch_manifest.txt.
# Works both from the downloaded folder (finds the game) and as korean_patch_uninstall.ps1 inside the game folder.
param([string]$Game)
$ErrorActionPreference = 'Stop'
if (-not $Game) {
  if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'korean_patch_manifest.txt')) { $Game = $PSScriptRoot }
  else { . "$PSScriptRoot\tools\find_game.ps1"; $Game = Select-Game 'korean_patch_manifest.txt' }
}
if ($Game) { $Game = $Game.Trim('"').TrimEnd('\') }
if (-not $Game -or -not (Test-Path -LiteralPath (Join-Path $Game 'korean_patch_manifest.txt'))) { throw '설치된 한국어 패치를 찾지 못했습니다. uninstall.ps1 -Game "<Saints Row IV 폴더>" 로 지정하세요.' }
if (Get-Process sr_hv -ErrorAction SilentlyContinue) { throw '게임이 실행 중입니다. 게임을 끄고 다시 실행하세요.' }
$manifest = Join-Path $Game 'korean_patch_manifest.txt'
foreach ($n in (Get-Content -LiteralPath $manifest)) { if ($n) { $p = Join-Path $Game $n; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p } } }
Remove-Item -LiteralPath $manifest
$lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Saints Row IV (Korean).lnk'; if ((Test-Path -LiteralPath $lnk) -and (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath -eq (Join-Path $Game 'play_korean.bat')) { Remove-Item -LiteralPath $lnk }
$self = Join-Path $Game 'korean_patch_uninstall.ps1'; if (Test-Path -LiteralPath $self) { Remove-Item -LiteralPath $self }
'한국어 패치를 제거했습니다. Steam이나 에픽게임즈 런처에 실행 옵션(-localize_language JP)을 넣었다면 그것도 지워 주세요.'
