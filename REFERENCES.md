# 기체 설계 참고 자료

- 2026-12-23 제공된 최시우의 PROJECT ORNITHOPTER 2.3 소스를 통합했다. 원본은 이 프로젝트 1.1의 분기다. 절차적 코드·셰이더와 제공된 자작 thrum/groan 음원, 문자 기반 불러오기 스플래시를 사용한다. 음원 생성기는 `tools/thrum.py`다. 통합 범위와 수정 사항은 [소스 검토](docs/SIWOO_2.3_REVIEW.md)에 기록했다. 영화 음원·외부 모델은 포함하지 않는다.

- 사용자가 제공한 비행 해설 영상 「듄(Dune)에 등장한 오니솝터는 어떻게 하늘을 날까？」에서 상하 날개 한 쌍을 앞뒤로 배치한 구조, 저속과 순항에서의 구동 평면 전환, 접힘과 활공을 비교했다. 1.1 관찰 기록은 ARCHITECTURE.md에 있다.
- [George Hull의 제작 미술 자료](https://adg.org/directory/4674-george-hull/)의 지상 콘셉트와 [Patrice Vermette의 1·2편 프로덕션 디자인 인터뷰](https://www.pushing-pixels.org/2024/04/10/production-design-of-dune-interview-with-patrice-vermette.html)를 참고했다. 전방 다면 유리와 긴 후방 구조, 하중을 받는 다리, 분리된 기계식 관절을 강조한다. 2편 정찰기는 8익 주력기와 별도의 형태로 구분했다.
- [DNEG 제작진의 1편 날개와 촬영 해설](https://www.artofvfx.com/dune-paul-lambert-production-vfx-supervisor-tristan-myles-vfx-supervisor-vancouver-brian-connor-vfx-supervisor-montreal-robyn-luckham-animation-supervisor-dneg/)과 [2편 제작 사례](https://www.dneg.com/our-work/dune-part-two)를 참고했다. 지면에 멈춰 있는 기체와 비행 중 날개의 시각적 속도 차이, 먼지 속에서 식별되는 큰 윤곽, 캐노피 반사를 살린다.
- [Territory Studio의 계기 설계](https://territorystudio.com/project/dune/)는 조종석 정보의 색상과 밀도를 비교하는 용도로 참고했다.

위 자료는 형태·가동 방식과 화면 연출을 위한 참고다. 기체 길이와 질량, 날개 하중, 무장 위치, 실드 수치 등은 이 게임의 독자적인 설계값이다. 영화 프레임, 외부 모델, 음원, 텍스처, 영상은 패키지에 포함하지 않는다. 엔진과 글꼴 등의 고지는 licenses 폴더를 참조한다.
