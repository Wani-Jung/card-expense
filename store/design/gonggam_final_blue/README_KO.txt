공감카드 관리 | 최종 1번 기본 블루 — Google Play / Android 전용

[디자인 잠금 — 반드시 준수]
사용자가 선택한 8종 비교판 첫 번째(기본 블루)만 사용. 안전모, 흰색 테두리, 파란 마그네틱 띠, 눈/입/볼터치, 카드 칩, 두 개의 흰색 강조선, 파란 물결 배경 및 색상·형태·배치 변경 금지. AI 재생성, 벡터 재해석, 색상 조정 금지. 이전 안전모 없는 아이콘 패키지는 폐기 대상이며 앱 코드/기능은 유지한다.

01_original: 8종 비교판 원본과 1번의 실제 247×234px 픽셀 추출본. 정사각형 버전은 가로세로 비율 유지 및 외곽 여백 처리만 적용. 이 시안의 독립 고해상도 원본은 없으므로 512px는 확대 리샘플링한 파일이지 신규 고해상도 원본이 아니다. 둥근 테두리 밖의 배경은 Play 규격에 맞게 외곽 픽셀 연장. 캐릭터 내부 픽셀은 원본 그대로 유지(리사이즈 제외).
02_google_play: play_icon_512.png (512×512 RGBA PNG, 1MB 이하), feature_graphic_1024x500.png (1024×500 RGB PNG). 배너는 앱 이름 및 공사감독 카드 관리라는 문구를 사용한 신규 편집물이며 로고는 동일 이미지 삽입. 실제 앱 기능 스크린샷은 앱이 제공되지 않아 미포함. Play Console에서 실제 스크린샷을 최소 2장 등록하고 해당 기기 유형 요건을 확인할 것. 홈 화면 비교 이미지는 앱 스크린샷이 아니므로 등록하지 말 것.
03_android: native Android res 디렉터리. 기존 프로젝트 구조에 맞춰 통합할 것. 일반 아이콘 mdpi~xxxhdpi, API26+ adaptive XML 및 레이어를 포함한다. 디자인이 움직이거나 재구성되지 않도록 완성본을 단일 배경 레이어로 잠그고 전경은 투명하게 둔 방식이다(독립적인 캐릭터 전경/배경 원본이 아님). Android 적응형 아이콘 마스크에 맞춘 외곽 패딩이 있으며 기기마다 표시 모양/크기는 달라질 수 있다. 테마 단색 아이콘은 원래 색상 보존 요구에 따라 제공하지 않음. 실제 기기 마스크에서 안전모/강조선 등이 잘리지 않는지 확인. 앱 소스/빌드 환경이 없어 실제 빌드 미실시.
04_preview: 사용자가 확인했던 8색 홈 화면 비교 및 최종 크기별 비교 이미지.

[개발 적용 예]
AndroidManifest.xml application 속성 android:icon="@mipmap/gonggam_launcher" 및 android:roundIcon="@mipmap/gonggam_launcher"를 프로젝트 구조에 맞춰 적용. 기존 런처 아이콘 리소스와 이름 충돌 여부 확인. Flutter/React Native 등은 해당 Android 리소스 위치에 반영. 기존 스플래시가 동일 런처 아이콘을 참조하는 경우 별도 교체가 불필요할 수 있음. 기존 앱 UI/기능 변경 금지.

공식 규격 참고:
https://support.google.com/googleplay/android-developer/answer/9866151
https://developer.android.com/develop/ui/compose/system/icon_design_adaptive
