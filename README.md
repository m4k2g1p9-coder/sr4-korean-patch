# Saints Row IV: Re-Elected 한국어 패치 (비공식)

Steam판 **Saints Row IV: Re-Elected**의 메뉴·UI·대사 자막을 한국어로 바꾸는 비공식 팬 패치입니다.

**[⬇ 다운로드 (sr4-korean-patch-v1.1.zip)](https://github.com/m4k2g1p9-coder/sr4-korean-patch/releases/latest/download/sr4-korean-patch-v1.1.zip)**

이 저장소에는 **번역문과 패치 빌더만** 들어 있습니다. 게임 데이터(폰트, 음성 등)는 들어 있지 않으며,
설치할 때 **자신이 가진 게임 파일**을 읽어서 패치 파일을 만들어 냅니다. 정품 게임이 설치되어 있어야 합니다.

## 설치

1. 위의 다운로드 링크(또는 오른쪽 Releases)에서 zip을 받아 압축을 풉니다.
2. 게임을 끈 상태에서 `install.bat`을 실행합니다.
3. 몇 분 기다리면 설치가 끝납니다. 게임 폴더에 약 630MB의 파일이 추가됩니다.

게임 폴더를 자동으로 찾지 못하면 PowerShell에서 직접 지정하세요.

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Game "D:\SteamLibrary\steamapps\common\Saints Row IV"
```

## 실행

한국어는 게임의 **일본어 자리**에 들어갑니다. 그래서 일본어 모드로 실행해야 한국어가 나옵니다.

- 바탕화면의 `Saints Row IV (Korean)` 바로가기, 또는
- 게임 폴더의 `play_korean.bat`

Steam이 꺼져 있으면 자동으로 켜고, 로그인될 때까지 기다렸다가 게임을 실행합니다. Steam에서 평소처럼 실행하면 영어로 나옵니다.

## "용량이 부족하여 저장할 수 없습니다"가 뜰 때

v1.0의 문제로, v1.1에서 수정했습니다. 디스크 용량과는 상관이 없습니다.
v1.0의 바로가기는 게임을 Steam과 연결하지 않은 채 실행해서, Steam 클라우드에 저장하는 세이브가 실패했습니다.

- v1.1을 받아 `install.bat`을 다시 실행하고, 새로 생긴 바로가기로 실행하세요. 먼저 제거할 필요는 없습니다.
- 다시 설치하지 않으려면 게임 폴더(`sr_hv.exe`가 있는 곳)에 `steam_appid.txt` 파일을 만들고 `206420`만 적어 저장하세요. Steam을 켠 상태에서 실행해야 합니다.

## 제거

`uninstall.bat`을 실행하거나, 게임 폴더의 `korean_patch_uninstall.ps1`을 실행합니다.
패치가 추가한 파일만 지우며, 게임 원본(`packfiles`)은 설치·제거 어느 쪽에서도 건드리지 않습니다.

## 알아 둘 점

- 패치가 설치된 상태에서 영어로 실행하면 일부 음성 자막이 빠질 수 있습니다.
  한국어 자막 자리를 만들려고 음성 파일 사본에서 다른 언어 자막을 지우기 때문입니다. 제거하면 원래대로 돌아옵니다.
- 자막 3줄은 자리가 모자라 한국어로 바뀌지 않습니다.
- 게임에 없는 한글 글자는 PC에 설치된 **맑은 고딕**으로 그려서 폰트에 추가합니다(Windows 기본 글꼴).
- 게임이 업데이트되면 다시 설치해야 할 수 있습니다.
- Windows 10/11, Windows PowerShell 5.1 기준입니다. 별도 프로그램 설치는 필요 없습니다.

## 폴더 구성

| 경로 | 내용 |
|---|---|
| `translation/01_영어_문자열표` | 메뉴·UI·DLC 문자열 번역 (원문 ID / 원문 / 한국어) |
| `translation/02_음성뱅크` | 음성 대사 자막 번역 |
| `translation/용어_말투_기준.md` | 고유명사 표기와 말투 기준 |
| `tools/build.ps1` | 패치 빌더 (게임 파일을 읽어 패치 파일 생성) |
| `tools/*.cs` | 팩파일·문자열표·폰트·음성뱅크 처리 코드 |
| `install.ps1`, `uninstall.ps1` | 설치·제거 |

번역을 고치려면 `translation`의 표에서 한국어 칸만 수정하고 다시 `install.bat`을 실행하면 됩니다.
1·2번째 칸(ID, 원문)은 바꾸지 마세요.

## 저작권

Saints Row IV와 관련 상표·게임 데이터의 권리는 각 권리자에게 있습니다.
이 패치는 비공식 팬 번역이며 권리자와 무관합니다.
