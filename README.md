# PROJECT ORNITHOPTER

**v0.13.0 · Windows x64 통합 개발판**

시우의 2.3 기능을 기존 8익 비행·무장·정비·진단에 통합했습니다. 날개 잔상과 그림자, 잠행종, 먼지, 음향, 조종 보조와 입력 반응, 시네마틱 카메라와 불러오기 화면을 같은 소스에서 실행합니다. 편집할 파일은 `game/project.godot` 하나이며, 실행은 루트의 `오니솝터` 바로가기 또는 `dist/Ornithopter/Ornithopter.exe`입니다. 배포 ZIP은 `dist/PROJECT_ORNITHOPTER_Windows.zip`입니다. [통합 범위와 호환 처리](docs/SIWOO_2.3_REVIEW.md), [검증 결과](TEST_REPORT.md)를 참고하세요. 아래 이미지는 v0.12.0 때의 기능 예시입니다.

재빌드는 PowerShell에서 `./tools/build_windows.ps1`로 진행합니다. 최초에는 Godot 4.6.3이 `.tools/godot`에 필요하며 `-Godot <실행 파일 경로>`로 따로 지정할 수도 있습니다. 이 명령은 같은 `game`을 가져와 회귀 시험·Windows 내보내기·패키징을 하고 같은 실행 경로를 갱신합니다. 이전 ZIP은 `artifacts/previous`에 보존합니다.

사막 행성을 비행하는 오프라인 한국어 싱글플레이 시뮬레이터입니다. S–08 케스트럴은 좌우 앞뒤에 위아래 한 쌍씩 총 8개의 날개가 있습니다.

[Windows용 다운로드](https://github.com/nodd5634/Ornithopter/releases/download/v0.13.0/PROJECT_ORNITHOPTER_Windows.zip) · [전체 조작표](docs/실행안내.txt) · [검증 결과](TEST_REPORT.md) · [알려진 문제](KNOWN_ISSUES.md) · [참고 자료](REFERENCES.md)

![손상된 기체의 날개별 힘과 제어 할당](https://github.com/nodd5634/Ornithopter/releases/download/v0.12.0/physics.png)

## 첫 비행

1. Windows ZIP 전체를 풀고 `Ornithopter/Ornithopter.exe`를 실행하세요. `Ornithopter.pck`와 `flight.cfg`는 실행 파일 옆에 둡니다. 엔진 설치나 계정은 필요 없습니다.
2. **02 비행 훈련**에서 Space로 이륙하세요. 12단계 동안 호버, 측면 이동과 기울인 가속, 급강하, 재전개와 착륙을 연습합니다. 03 기동 훈련에는 S자 회피, 롤, 루프, 방향 반전이 있습니다.
3. **01 자유 비행**에서 M으로 지도를 열고 기지를 선택한 뒤 Space를 누르면 착륙장에서 시작할 수 있습니다. 직접 착륙할 때는 Z로 감속하고 G로 기어를 내린 뒤 Ctrl로 내려오세요.
4. 착륙장 중앙 28 m 안에서 기어를 내리고 1.5초간 정지하면 **Enter**로 정비합니다. 장착 위치는 ↑↓, 장비 변경은 ←→, 탈착은 Del, 저장은 Enter입니다. R로 전체 수리 및 보급, Tab으로 개별 수리 화면을 엽니다. 기체를 드래그하거나 휠로 확대하세요.
5. **07 손상 비행**에서 부위와 손상 정도를 정하고 Space로 출발하세요. 날개는 1·2·3으로 익면·관절·모터를 고릅니다. F4로 초기화합니다.

![정비 격납고](https://github.com/nodd5634/Ornithopter/releases/download/v0.12.0/hangar.png)

## 기본 조작

| 동작 | 키 |
|---|---|
| 전후 · 좌우 · 상승과 하강 | W/S · A/D · Space/Ctrl |
| 요와 피치 · 롤 | 마우스 또는 방향키 · Q/E |
| 최대 출력 · 제동 | Shift · Z |
| 제한을 풀고 롤 · 루프 | C + Q/E · 약 320 km/h에서 W + Shift + C + ↑ |
| 접기와 재전개 · 부분 전개 · 착륙 장치 | F · P · G |
| 호버 · 자세 안정화 · 수동 비행 | H · B · I |
| 실드 요청 · 플레어 | J · X |
| 주 무장 · 보조 무장 · 보조 전환 · 표적 선택 | 좌클릭 · 우클릭 · R · T |
| 시점 · HUD 숨기기 · 조작 설정 | V · F2 · F1 |
| 진단 · 지도 · 정지 | Tab · M · Esc |
| 물리 계측 · 프레임 정보 | F6 · F3 |

실드 요청은 토글입니다. 기본 상대 대기속도 108 m/s를 넘으면 차단되고 84 m/s 미만으로 감속하면 다시 켜집니다. 임계값은 실행 폴더의 `flight.cfg`에 있습니다. 무장실은 발사 요청 후 열립니다. 지상과 지상고 2 m 미만에서는 내부 무장이 잠깁니다. 실드와 레이저는 축전기를 공유합니다.

F6 계측에서 1~8로 날개를 선택합니다. 자유·손상·시네마틱에서는 −로 손상, Del로 파괴, F7로 엔진 제한, F8로 복구 및 재보급, F9로 손상 시나리오, Home으로 위치 초기화, PgUp/PgDn으로 고도를 바꿉니다. O는 날씨, K는 시간입니다.

## 개발 및 재현

Godot 4.6.3 stable Forward+와 일치하는 Windows 내보내기 템플릿이 필요합니다. 프로젝트는 `game/project.godot`입니다. 자작 지형 및 음원은 저장소에 포함합니다. PowerShell 7에서 엔진 경로를 지정해 실행할 수 있습니다.

```powershell
$gd = (Get-Command godot).Source
& $gd --headless --editor --path game --import
& $gd --path game
./tools/verify.ps1 -Godot $gd
New-Item -ItemType Directory -Force .work/r3/build/Ornithopter
& $gd --headless --path game --export-release "Windows Desktop" "$PWD/.work/r3/build/Ornithopter/Ornithopter.exe"
./tools/package_windows.ps1
./tools/check_windows.ps1
./tools/measure_windows.ps1
```

검증 과정 중 3D 창을 사용하는 항목에는 Vulkan GPU가 필요합니다. 개인 기록과 키 설정은 Godot 사용자 데이터 폴더의 `pilot.cfg`에 저장됩니다. 기존 사용자 지정 키를 우선합니다. 키가 다르면 F1에서 확인하세요.

이전 비행 빌드 [flight-1.1](https://github.com/nodd5634/Ornithopter/releases/tag/flight-1.1)의 버전 표기를 보존했습니다. 이 개발판부터 프리릴리스용 0.x 버전 체계를 사용합니다. 엔진과 글꼴 라이선스는 [licenses](licenses/)에 있습니다. 게임 코드와 자작 에셋의 별도 공개 이용 허가 조건은 지정되지 않았습니다.
