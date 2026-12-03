
# WorkManager(미분류 알림): Room 은 WorkDatabase_Impl 을 리플렉션으로 기본 생성자 호출해 만든다.
# room-runtime 규칙은 "-keep class * extends RoomDatabase" 뿐이라 R8 전체 모드에서 생성자가 지워지고,
# 앱 시작(InitializationProvider) 때 NoSuchMethodException 으로 바로 죽는다 (REQ-46).
-keep class * extends androidx.room.RoomDatabase { <init>(); }

# 영수증 문서 스캐너 (2.2.4): ML Kit 은 매니페스트 meta-data 이름으로 ComponentRegistrar 를 리플렉션 생성한다.
# R8 전체 모드가 CommonComponentRegistrar 의 생성자·인터페이스까지 지워(빈 클래스) 스캐너를 열 때
# NullPointerException(Objects.requireNonNull)이 났다 → ML Kit·컴포넌트 클래스를 통째로 남긴다.
-keep class com.google.mlkit.** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
