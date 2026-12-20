# PROJECT ORNITHOPTER 1.1

Windows 64비트용 한국어 비행 시뮬레이터입니다. S–08 케스트럴에는 동체 양쪽에 앞·뒤 두 구동축이 있고, 한 축마다 위아래 날개가 한 쌍씩 달려 있습니다.

[실제 비행 영상](artifacts/paired/Ornithopter-1.1.mp4) · [기동 훈련 전체 영상](artifacts/paired/Training-1.1.mp4) · [화면 모음](artifacts/paired/screens/)

## 실행

[실행 폴더](dist/Ornithopter/)에서 [Ornithopter.exe](dist/Ornithopter/Ornithopter.exe)를 더블클릭하세요. [Windows 압축본](dist/PROJECT_ORNITHOPTER_Windows.zip)을 받았다면 먼저 전체를 압축 해제하세요. 같은 폴더의 `Ornithopter.pck`가 필요합니다. 엔진 설치나 온라인 로그인은 필요 없습니다.

- **03 기동 훈련**을 고르면 지상고 620 m에서 비행 중인 상태로 시작합니다. S자 회피 → 롤 → 상승 루프 → 반루프와 반롤 순서입니다. F4로 현재 단계에 다시 진입할 수 있습니다.
- **02 비행 훈련**에서 정지 비행과 이착륙부터 익힐 수 있습니다. 첫 이륙은 Space만 누르세요.
- **01 자유 비행**에서 V로 시점을 바꾸고 F2로 계기를 숨기면 날개의 움직임을 가까이 볼 수 있습니다. 자유 관찰에서 마우스로 기체 주위를 돌고 휠로 거리를 조절하세요.

## 조작

| 동작 | 기본 입력 |
|---|---|
| 전진, 감속 후 제한된 후진 | W, S |
| 좌우로 기울여 선회 | A, D |
| 기수 조정, 좌우 선회 | 마우스, Q와 E |
| 상승, 하강 | Space, Ctrl |
| 가속, 에어 브레이크 | Shift + W, Z |
| 연속 롤 | Shift + A 또는 D |
| 기수를 계속 들거나 내리기 | Shift + Space 또는 Ctrl |
| 접기와 재전개, 부분 전개 | F, B |
| 착륙 장치, 호버 보조, 수동 비행 | G, H, M |
| 시점, HUD, 운항 지도 | V, F2, Tab |
| 조작법과 키 재배치, 일시 정지 | F1, Esc |

**상승 루프**는 W로 시속 250 km 이상 가속한 다음 W + Shift + Space를 유지합니다. 높은 곳에서 시작하세요. 반대편 수평선이 보일 때 Space를 놓고 Shift + A 또는 D로 반 바퀴 굴리면 방향을 바꿀 수 있습니다.

속도가 붙은 뒤 W를 놓으면 활공합니다. 호버 보조는 저속에서 수평 이동을 감속합니다. 빠르게 멈추려면 Z를 유지하세요. 고도 보조가 켜져 있어도 뒤집힌 기체는 고도를 잃습니다. 낮게 선회할 때 날개 끝과 지면 사이의 여유를 확인하세요.

설정 → 비행 보조에서 최대 경사각을 35°~80°로 조절할 수 있습니다. 기본값은 68°입니다. **곡예 조합**을 끄면 Shift + 상승·하강으로 빠르게 수직 이동합니다. 기동 훈련에서는 해당 훈련에 필요한 보조와 곡예 조합을 임시로 사용합니다. 기존 기본 키 배치만 자동 갱신합니다. 사용자가 바꾼 키는 F1에서 확인하세요.

[전체 조작과 게임패드](docs/실행안내.txt) · [변경 기록](CHANGELOG.md) · [검증 결과](TEST_REPORT.md) · [알려진 한계](KNOWN_ISSUES.md)

## 개발 환경

Godot 4.6.3 Standard에서 `game/project.godot`을 엽니다. [구조 문서](ARCHITECTURE.md)에 좌표계, 비행 제어와 날개 구동의 관계를 기록했습니다. 엔진과 글꼴의 라이선스는 [licenses](licenses/)에 있습니다.

PowerShell에서 아래 명령으로 프로젝트를 실행할 수 있습니다. 별도 설치한 경우 첫 줄을 해당 Godot 실행 파일 경로로 바꾸세요.

```powershell
$godot = (Resolve-Path .tools/godot/Godot_v4.6.3-stable_win64_console.exe).Path
& $godot --path game
& $godot --headless --path game --script res://tests/aerobatics.gd
& $godot --headless --path game --script res://tests/drivetrain.gd
& $godot --headless --path game --script res://tests/school.gd
```
