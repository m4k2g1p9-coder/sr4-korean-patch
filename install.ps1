# Saints Row IV: Re-Elected (Steam / Epic Games / other) Korean patch installer.
# Builds the patch from your own game files, then copies it into the game folder as loose files.
param([string]$Game, [switch]$NoShortcut)
$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\tools\find_game.ps1"
if (-not $Game) { $Game = Select-Game 'sr_hv.exe' }
if (-not $Game) { throw '게임 폴더를 고르지 않아 설치를 멈췄습니다.' }
$Game = $Game.Trim('"').TrimEnd('\')  # -Game "C:\path\" arrives with a stray quote
foreach ($need in 'sr_hv.exe', 'packfiles\pc\cache') { if (-not (Test-Path -LiteralPath (Join-Path $Game $need))) { throw "이 폴더에는 $need 이(가) 없습니다. Saints Row IV 폴더가 맞는지 확인하세요: $Game" } }
$epic = Test-EpicCopy $Game
if (Get-Process sr_hv -ErrorAction SilentlyContinue) { throw '게임이 실행 중입니다. 게임을 끄고 다시 실행하세요.' }
# Steam installs games only under steamapps\common. Anything that is neither that nor Epic (GOG, a copied folder) gets no Steam files.
$full = (Get-Item -LiteralPath $Game).FullName.TrimEnd('\')
$steam = -not $epic -and ($full -match '\\steamapps\\common\\' -or @(Get-SteamFolders) -contains $full)
$kind = '스팀·에픽이 아닌 판'; if ($steam) { $kind = 'Steam판' }; if ($epic) { $kind = '에픽게임즈판' }
"게임 폴더: $Game ($kind)"
try { $probe = Join-Path $Game '_korean_patch_write_test'; [IO.File]::WriteAllText($probe, ''); Remove-Item -LiteralPath $probe } catch { throw '게임 폴더에 파일을 쓸 수 없습니다. install.bat을 오른쪽 클릭해 "관리자 권한으로 실행"을 눌러 주세요.' }

$build = Join-Path $Game '_korean_patch_build'
"패치를 만드는 중입니다 (몇 분 걸립니다)..."
& "$PSScriptRoot\tools\build.ps1" -Game $Game -PatchDir $build -Translation "$PSScriptRoot\translation"

$manifestPath = Join-Path $Game 'korean_patch_manifest.txt'
$old = @(); if (Test-Path -LiteralPath $manifestPath) { $old = @(Get-Content -LiteralPath $manifestPath) }
$files = @(Get-ChildItem -LiteralPath $build -File)
if (-not $files.Count) { throw '패치 파일이 만들어지지 않아 설치를 멈췄습니다.' }
$conflict = @($files | Where-Object { (Test-Path -LiteralPath (Join-Path $Game $_.Name)) -and ($old -notcontains $_.Name) })
if ($conflict.Count) { Remove-Item -LiteralPath $build -Recurse -Force; throw "게임 폴더에 같은 이름의 파일이 이미 있습니다(다른 모드?): $($conflict.Name -join ', ')" }
foreach ($n in $old) { $p = Join-Path $Game $n; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p } }
foreach ($f in $files) { Move-Item -LiteralPath $f.FullName (Join-Path $Game $f.Name) -Force }
Remove-Item -LiteralPath $build -Recurse -Force

$lnkPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Saints Row IV (Korean).lnk'
if ($epic) {
  # No Steam here: no app id and no launcher that waits for Steam. The Epic launcher starts the game and passes the language option.
  Copy-Item -LiteralPath "$PSScriptRoot\uninstall.ps1" (Join-Path $Game 'korean_patch_uninstall.ps1') -Force
  [IO.File]::WriteAllLines($manifestPath, [string[]]@($files | ForEach-Object Name))
  if (Test-Path -LiteralPath $lnkPath) { if ((New-Object -ComObject WScript.Shell).CreateShortcut($lnkPath).TargetPath -eq (Join-Path $Game 'play_korean.bat')) { Remove-Item -LiteralPath $lnkPath } }
  "설치 완료: 파일 $($files.Count)개."
  ''
  '한국어로 실행하려면 에픽게임즈 런처에 실행 옵션을 한 번만 넣어 주세요.'
  '  1. 라이브러리에서 Saints Row IV의 점 세 개(...) > 관리 > 실행 옵션을 켭니다.'
  '     (이 항목이 없으면 런처 설정 > Saints Row IV > 추가 명령줄 인수)'
  '  2. 아래 값을 그대로 넣습니다.'
  ''
  '     -localize_language JP -fullscreen'
  ''
  '  3. 에픽게임즈 런처에서 평소처럼 게임을 실행합니다.'
  return
}

if ($steam) {
# The game saves through Steam Cloud. Started outside the Steam client it cannot connect to Steam unless it knows its app id,
# and then every save fails with "not enough space". steam_appid.txt provides the id; the launcher makes sure Steam is running.
$extra = @('play_korean.bat')
$appId = Join-Path $Game 'steam_appid.txt'
if (-not (Test-Path -LiteralPath $appId)) { [IO.File]::WriteAllText($appId, '206420', [Text.Encoding]::ASCII); $extra += 'steam_appid.txt' }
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
} else {
# Not Steam: no app id and nothing to wait for. Start the game directly.
$extra = @('play_korean.bat')
$bat = @"
@echo off
cd /d "%~dp0"
start "" "%~dp0sr_hv.exe" -localize_language JP -fullscreen
"@
}
[IO.File]::WriteAllText((Join-Path $Game 'play_korean.bat'), (($bat -replace "`r`n", "`n") -replace "`n", "`r`n") + "`r`n", [Text.Encoding]::ASCII)
Copy-Item -LiteralPath "$PSScriptRoot\uninstall.ps1" (Join-Path $Game 'korean_patch_uninstall.ps1') -Force
[IO.File]::WriteAllLines($manifestPath, [string[]](@($files | ForEach-Object Name) + $extra))

if (-not $NoShortcut) {
  $ws = New-Object -ComObject WScript.Shell
  $lnk = $ws.CreateShortcut($lnkPath)
  $lnk.TargetPath = Join-Path $Game 'play_korean.bat'; $lnk.Arguments = ''; $lnk.WorkingDirectory = $Game
  $lnk.IconLocation = (Join-Path $Game 'sr_hv.exe') + ',0'; $lnk.WindowStyle = 7; $lnk.Save()
}
"설치 완료: 파일 $($files.Count)개. 바탕화면의 'Saints Row IV (Korean)' 바로가기나 게임 폴더의 play_korean.bat 으로 실행하세요."
