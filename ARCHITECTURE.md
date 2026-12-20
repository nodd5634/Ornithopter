# 구현 결정

## 실행 환경

Windows 11 Pro 64비트, i7-13650HX, RTX 4060 Laptop 8188 MiB 및 Intel UHD, RAM 약 32 GB, FHD 144 Hz 디스플레이. 최초 확인 시 게임 엔진, .NET SDK, Blender가 경로에 없었다. Git과 Node, Python 3.12 및 NumPy를 사용할 수 있다.

## 엔진

[Godot 4.6.3 Standard](https://godotengine.org/download/archive/4.6.3-stable/)와 Forward+ Vulkan, GDScript, [Windows x86-64 릴리스 템플릿](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html)을 사용한다. Vulkan에서 그림자, HDR, GPU 파티클, 셰이더를 지원하고, 창 없이 동역학을 검증한 후 같은 게임 코드를 GPU로 실행·캡처·배포할 수 있다. Unity/Unreal은 이 환경에서 추가 설치 및 에디터 작업이 크고, Three.js는 독립 실행용 브라우저 런타임이 추가로 필요하다. 로컬 휴대형 도구는 .tools에 격리하며 게임 실행에 필요하지 않다.

## 좌표와 검증

단위는 m, s, kg다. Y가 위, 최초 전방은 −Z, 우측은 +X다. 결정적 고정 간격 동역학과 화면 표시를 분리한다. 접지와 화면이 같은 지형 데이터를 사용한다. 빌드와 시험 도구는 tools, 게임 소스는 game, 기록은 루트 문서와 artifacts에 둔다.
