# 구현 결정

## 실행 환경

Windows 11 Pro 64비트, i7-13650HX, RTX 4060 Laptop 8188 MiB 및 Intel UHD, RAM 약 32 GB, FHD 144 Hz 디스플레이. 최초 확인 시 게임 엔진, .NET SDK, Blender가 경로에 없었다. Git과 Node, Python 3.12 및 NumPy를 사용할 수 있다.

## 엔진

[Godot 4.6.3 Standard](https://godotengine.org/download/archive/4.6.3-stable/)와 Forward+ Vulkan, GDScript, [Windows x86-64 릴리스 템플릿](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html)을 사용한다. Vulkan에서 그림자, HDR, GPU 파티클, 셰이더를 지원하고, 창 없이 동역학을 검증한 후 같은 게임 코드를 GPU로 실행·캡처·배포할 수 있다. Unity/Unreal은 이 환경에서 추가 설치 및 에디터 작업이 크고, Three.js는 독립 실행용 브라우저 런타임이 추가로 필요하다. 로컬 휴대형 도구는 .tools에 격리하며 게임 실행에 필요하지 않다.

## 좌표와 검증

단위는 m, s, kg다. Y가 위, 최초 전방은 −Z, 우측은 +X다. 결정적 고정 간격 동역학과 화면 표시를 분리한다. 접지와 화면이 같은 지형 데이터를 사용한다. 빌드와 시험 도구는 tools, 게임 소스는 game, 기록은 루트 문서와 artifacts에 둔다.

## 런타임

- flight.gd는 동체 좌표계 벡터, 각속도, 중량, 동압 양력, 날갯짓 보충 양력과 항력, 지면 효과를 120Hz로 적분한다. 물리 엔진의 강체 대신 제한된 자유도를 갖는 게임용 적분기를 사용한다.
- tools/terrain.py에서 4096², 6 m 간격 지표를 생성한다. land.bin의 RG는 1/32 m 높이, B는 기반암 노출, A는 음영이다. 7단계 격자는 셰이더로 공통 높이를 읽고 외곽 표본을 다음 단계 격자에 맞춘다. 256 m 바위 구역을 MultiMesh로 묶고 인근만 유지한다.
- fabricator.gd가 로프트, 판재, 튜브, 단면을 합쳐 부품별 메시를 만든다. UV는 금속도와 거칠기, 발광 부호를 전달한다. 날개는 가동부 8개와 속도 연동 잔상을 가지며 cockpit.gd는 조종석 시점의 별도 내측 골조와 36 Hz 계기 화면을 그린다.
- controls.gd는 물리 키 이벤트, 마우스 변위, 패드 아날로그 축을 command.gd 수요값으로 통합한다. profile.gd는 유효 범위와 중복 키를 검증하고 임시 파일을 써서 설정을 교체한다. 자동 실행에는 일반 저장 경로를 사용하지 않는다.
- sortie.gd는 한 번의 비행 상태다. main.gd가 시뮬레이션과 시점을 조정한다. 화면 기준 좌표는 1600×900이고 별도 내부 뷰포트 크기를 지정할 수 있다.

## 모드와 표현 계층

- battle.gd, course.gd, burrow.gd는 헤드리스로 동작한다. 발사체는 이전 점과 새 점 사이의 구간을 검사한다. 적은 접근, 이탈, 재선회 상태와 고도 추종을 가지며 시야를 검사한 뒤 공격한다. 생존은 손상과 제한 시간이 있는 10개 고리 경로다.
- conflict_view.gd와 world_events.gd가 표적, 탄, 광선, 실드, 거대 생물과 중계 고리를 표현한다. plumes.gd는 최대 672개의 인스턴스를 재사용한다. 사막의 생물은 중심선을 따라 움직이는 머리와 34마디의 외골격이다.
- tools/sound.py에서 NumPy/SciPy 신호 합성과 자체 작곡으로 음원 37개를 생성한다. FFmpeg를 통해 Vorbis로 변환한다. soundscape.gd는 외부 기계음과 실내 경보를 분리해 청취 시점에 따라 저역 통과 필터를 적용한다. 장치의 시스템 음량은 변경하지 않는다.
