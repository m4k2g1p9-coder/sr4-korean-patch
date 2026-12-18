# Saints Row IV: Re-Elected (Steam) Korean patch installer.
# Builds the patch from your own game files, then copies it into the game folder as loose files.
param([string]$Game, [switch]$NoShortcut)
$ErrorActionPreference = 'Stop'

function Find-Game {
  $roots = @()
  foreach ($k in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
    try { $p = (Get-ItemProperty $k -ErrorAction Stop); foreach ($n in 'SteamPath', 'InstallPath') { if ($p.$n) { $roots += ($p.$n -replace '/', '\') } } } catch {}
  }
  $libs = @()
  foreach ($r in ($roots | Select-Object -Unique)) {
    $libs += $r
    $vdf = Join-Path $r 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) { foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') } }
  }
  foreach ($l in ($libs | Select-Object -Unique)) { $g = Join-Path $l 'steamapps\common\Saints Row IV'; if (Test-Path (Join-Path $g 'sr_hv.exe')) { return $g } }
  return $null
}

if (-not $Game) { $Game = Find-Game }
if (-not $Game -or -not (Test-Path (Join-Path $Game 'sr_hv.exe'))) { throw '게임 폴더를 찾지 못했습니다. install.ps1 -Game "<Saints Row IV 폴더>" 로 경로를 직접 지정하세요.' }
if (Get-Process sr_hv -ErrorAction SilentlyContinue) { throw '게임이 실행 중입니다. 게임을 끄고 다시 실행하세요.' }
"게임 폴더: $Game"

$build = Join-Path $Game '_korean_patch_build'
"패치를 만드는 중입니다 (몇 분 걸립니다)..."
& "$PSScriptRoot\tools\build.ps1" -Game $Game -PatchDir $build -Translation "$PSScriptRoot\translation"

$manifestPath = Join-Path $Game 'korean_patch_manifest.txt'
$old = @(); if (Test-Path $manifestPath) { $old = @(Get-Content $manifestPath) }
$files = Get-ChildItem $build -File
$conflict = @($files | Where-Object { (Test-Path (Join-Path $Game $_.Name)) -and ($old -notcontains $_.Name) })
if ($conflict.Count) { Remove-Item $build -Recurse -Force; throw "게임 폴더에 같은 이름의 파일이 이미 있습니다(다른 모드?): $($conflict.Name -join ', ')" }
foreach ($n in $old) { $p = Join-Path $Game $n; if (Test-Path $p) { Remove-Item $p } }
foreach ($f in $files) { Move-Item $f.FullName (Join-Path $Game $f.Name) -Force }
Remove-Item $build -Recurse -Force

# The game saves through Steam Cloud. Started outside the Steam client it cannot connect to Steam unless it knows its app id,
# and then every save fails with "not enough space". steam_appid.txt provides the id; the launcher makes sure Steam is running.
$extra = @('play_korean.bat')
$appId = Join-Path $Game 'steam_appid.txt'
if (-not (Test-Path $appId)) { [IO.File]::WriteAllText($appId, '206420', [Text.Encoding]::ASCII); $extra += 'steam_appid.txt' }
$bat = @"
@echo off
cd /d "%~dp0"
set SteamAppId=206420
set SteamGameId=206420
set SYS=%SystemRoot%\System32
set TRIES=0
"%SYS%\tasklist.exe" /FI "IMAGENAME eq steam.exe" 2>nul | "%SYS%\find.exe" /I "steam.exe" >nul
if errorlevel 1 start "" steam://open/main
:wait
"%SYS%\tasklist.exe" /FI "IMAGENAME eq steam.exe" 2>nul | "%SYS%\find.exe" /I "steam.exe" >nul
if errorlevel 1 goto notyet
"%SYS%\reg.exe" query "HKCU\Software\Valve\Steam\ActiveProcess" /v ActiveUser 2>nul | "%SYS%\findstr.exe" /R /C:"0x[1-9a-f]" >nul
if not errorlevel 1 goto play
:notyet
set /a TRIES+=1
if %TRIES% GEQ 60 goto nosteam
"%SYS%\ping.exe" -n 3 127.0.0.1 >nul
goto wait
:play
rem The game shows its logo videos in a titled window before going fullscreen. When the saved setting is fullscreen, ask for it from the start.
set FS=
"%SYS%\findstr.exe" /I /R /C:"^ *Fullscreen *= *true" "%~dp0display.ini" >nul 2>nul
if not errorlevel 1 set FS=-fullscreen
start "" "%~dp0sr_hv.exe" -localize_language JP %FS%
exit /b 0
:nosteam
start "Saints Row IV" cmd /k echo Steam is not logged in, so the game could not save. Log in to Steam and try again.
exit /b 1
"@
[IO.File]::WriteAllText((Join-Path $Game 'play_korean.bat'), (($bat -replace "`r`n", "`n") -replace "`n", "`r`n") + "`r`n", [Text.Encoding]::ASCII)
Copy-Item "$PSScriptRoot\uninstall.ps1" (Join-Path $Game 'korean_patch_uninstall.ps1') -Force
[IO.File]::WriteAllLines($manifestPath, [string[]](@($files | ForEach-Object Name) + $extra))

if (-not $NoShortcut) {
  $ws = New-Object -ComObject WScript.Shell
  $lnk = $ws.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Saints Row IV (Korean).lnk'))
  $lnk.TargetPath = Join-Path $Game 'play_korean.bat'; $lnk.Arguments = ''; $lnk.WorkingDirectory = $Game
  $lnk.IconLocation = (Join-Path $Game 'sr_hv.exe') + ',0'; $lnk.WindowStyle = 7; $lnk.Save()
}
"설치 완료: 파일 $($files.Count)개. 바탕화면의 'Saints Row IV (Korean)' 바로가기나 게임 폴더의 play_korean.bat 으로 실행하세요."
