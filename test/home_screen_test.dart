import 'dart:convert';

import 'package:card_expense/layout.dart';
import 'package:card_expense/expense.dart';
import 'package:card_expense/flavor.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/menu_screen.dart';
import 'package:card_expense/quiz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 메인 화면이 그려지는지 (표·◀ ▶), 넘김·제목 눌러 년·월 고르기가 동작하는지.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    // 네이티브 채널은 빈 응답
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (_) async => null,
    );
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
      'sender_number': '1588-1600',
      // 업데이트 확인(네트워크) 건너뛰기
      'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      // 오늘의 안전 OX 는 오늘 이미 판정한 것으로 (아래 퀴즈 테스트만 따로)
      'quiz_last_day_v1': quizDay(DateTime.now()),
    });
  });

  /// 문제 파일(asset) 읽기는 실제 비동기라 시트가 뜰 때까지 실제 시간으로 조금씩 기다린다
  Future<void> waitQuiz(WidgetTester tester, {int tries = 40}) async {
    for (var i = 0; i < tries; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      if (find.text('오늘의 안전 OX').evaluate().isNotEmpty) return;
    }
  }

  Future<void> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    // 하단 3버튼 내비게이션 바(48dp)
    tester.view.viewPadding = const FakeViewPadding(bottom: 144);
    addTearDown(tester.view.reset);
    final store = await Store.open();
    await tester.pumpWidget(CardExpenseApp(store: store));
    await tester.pumpAndSettle();
  }

  testWidgets('월 진행 표시줄 없음, ◀ ▶ 위치 고정, 제목 눌러 년·월 고르기 (2.3.3)', (tester) async {
    await pumpHome(tester);
    final now = DateTime.now();
    expect(find.text('${now.year}년 ${now.month}월'), findsOneWidget);
    expect(find.text('12'), findsNothing);

    final prev = tester.getTopLeft(find.byTooltip('이전'));
    final next = tester.getTopLeft(find.byTooltip('다음'));

    // 홀짝으로 바꾸고 합산 화면까지 넘겨도 화살표 위치 그대로
    await tester.tap(find.text('1개월 ▾'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('홀짝 ('));
    await tester.pumpAndSettle();
    expect(find.text('홀짝 ▾'), findsOneWidget);
    var sawCombined = false;
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('다음'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byTooltip('이전')), prev);
      expect(tester.getTopLeft(find.byTooltip('다음')), next);
      if (find.textContaining('월 합산').evaluate().isNotEmpty) sawCombined = true;
    }
    expect(sawCombined, isTrue);

    // 제목 터치 → 년·월 고르기 → 이전 해 7월 → 그 달 월 화면(1개월 보기처럼)
    await tester.tap(find.byKey(const ValueKey('month_title')));
    await tester.pumpAndSettle();
    final yearText = tester.widget<Text>(find.textContaining(RegExp(r'^\d{4}년$'))).data!;
    final y = int.parse(yearText.replaceAll('년', ''));
    await tester.tap(find.byTooltip('이전 해'));
    await tester.pumpAndSettle();
    expect(find.text('${y - 1}년'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pick_month_7')));
    await tester.pumpAndSettle();
    expect(find.text('${y - 1}년 7월'), findsOneWidget);
    // 바깥을 누르면 그대로
    await tester.tap(find.byKey(const ValueKey('month_title')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('${y - 1}년 7월'), findsOneWidget);
  });

  testWidgets('요약표 좌우 스와이프 = ◀ ▶, 짧게 밀면 그대로', (tester) async {
    await pumpHome(tester);
    final now = DateTime.now();
    final next = DateTime(now.year, now.month + 1);
    final prev = DateTime(now.year, now.month - 1);
    String t(DateTime d) => '${d.year}년 ${d.month}월';

    // 짧게(30px) 밀면 안 넘어감
    await tester.drag(find.text('수립'), const Offset(-30, 0));
    await tester.pumpAndSettle();
    expect(find.text(t(now)), findsOneWidget);
    // 세로로 더 크게 움직이면 안 넘어감
    await tester.drag(find.text('수립'), const Offset(-80, 120));
    await tester.pumpAndSettle();
    expect(find.text(t(now)), findsOneWidget);

    // 왼쪽으로 밀기 → 다음 달, 오른쪽 두 번 → 이전 달
    await tester.drag(find.text('수립'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.text(t(next)), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.drag(find.text('수립'), const Offset(200, 0));
      await tester.pumpAndSettle();
    }
    expect(find.text(t(prev)), findsOneWidget);
  });

  testWidgets('메뉴: 섹션 없이 7개 한 화면, 결제내역 펼침, 권한 설정', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byTooltip('메뉴'));
    await tester.pumpAndSettle();
    final titles = [
      '결제내역',
      '등록 업체·추천 키워드',
      '카드 문자 설정',
      '권한 설정',
      '실험실',
      '개인정보처리방침',
      isStoreChannel ? '버전 정보' : '업데이트 확인',
    ];
    for (final t in titles) {
      expect(find.text(t), findsOneWidget);
    }
    // 위에서 아래로 이 순서
    final ys = [for (final t in titles) tester.getTopLeft(find.text(t)).dy];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]), reason: titles[i]);
    }
    expect(find.text('설정'), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is ListTile && w.title is Text && (w.title! as Text).data == '안전 OX Quiz'),
      findsNothing,
    ); // 실험실 안으로 (REQ-47)
    for (final gone in ['결제내역 입력', '내역 관리', '사전입력사항', '내역 넣기', '정산', '업체 관리', '앱 정보', '이번 달 내역 복사', '현재 버전', '알림 접근 설정', '제작자']) {
      expect(find.text(gone), findsNothing);
    }
    // 스크롤 없이 마지막 항목이 하단 바(48dp) 위에 보임
    // 크레딧: 가운데 정렬, 하단 바(48dp) 위, 누르는 반응 없음
    final credit = find.text('Made by wani');
    expect(tester.getBottomLeft(credit).dy, lessThan(780 - 48));
    expect(tester.getCenter(credit).dx, closeTo(360 / 2, 1));
    expect(find.ancestor(of: credit, matching: find.byType(InkWell)), findsNothing);
    expect(find.ancestor(of: credit, matching: find.byType(ListTile)), findsNothing);
    // 2.1.1: 누르면 문의 안내 두 줄(가운데), 바깥을 누르면 닫힘
    await tester.tap(credit);
    await tester.pumpAndSettle();
    final msg = find.text(kContactMessage);
    expect(msg, findsOneWidget);
    expect(kContactMessage.split('\n'), ['문의사항, 개선요청은', '2210231로 쪽지 부탁드립니다.']);
    expect(tester.widget<Text>(msg).textAlign, TextAlign.center);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(msg, findsNothing);
    // 팝업 아래 작은 '오픈소스 라이선스' → 라이선스 화면, 뒤로가면 메뉴
    await tester.tap(credit);
    await tester.pumpAndSettle();
    await tester.tap(find.text(kLicenseLabel));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.text('메뉴'), findsOneWidget);
    expect(find.text('업무 Quiz'), findsNothing); // 2.2.12: 메뉴 설명 최소화 (실험실 설명 없음)
    expect(find.text('카드 0000 · 발신 1588-1600'), findsOneWidget);
    expect(find.text('문자 읽기 OFF · 알림 감지 OFF'), findsOneWidget); // 2.1.7: 시스템 권한 그대로, 문자 읽기 먼저

    // 확인 필요 0건이면 결제내역은 접힌 채 시작
    expect(find.text('미분류 내역'), findsNothing);
    await tester.tap(find.text('결제내역'));
    await tester.pumpAndSettle();
    expect(find.text('0건'), findsNWidgets(5)); // 합계 + 하위 4개 (확인한 내역 포함)
    expect(find.text('문자 캡처화면 업로드'), findsNothing); // REQ-47 캡처 제거
    // 2.1.1 순서: 지난 문자 불러오기(굵게) → 문자 붙여넣기 → 미분류 → 확인 필요 → 무시한 → 분류한 → 미분류 알림 받기
    final order = ['지난 문자 불러오기', '문자 붙여넣기', '미분류 내역', '확인 필요 내역', '무시한 내역', '분류한 내역', '미분류 알림 받기'];
    final oy = [for (final t in order) tester.getTopLeft(find.text(t)).dy];
    for (var i = 1; i < oy.length; i++) {
      expect(oy[i], greaterThan(oy[i - 1]), reason: order[i]);
    }
    expect(tester.widget<Text>(find.text('지난 문자 불러오기')).style?.fontWeight, FontWeight.bold);

    for (final (t, empty) in [('미분류 내역', '미분류 내역이 없습니다'), ('확인 필요 내역', '확인이 필요한 내역이 없습니다'), ('무시한 내역', '무시한 내역이 없습니다')]) {
      await tester.tap(find.text(t));
      await tester.pumpAndSettle();
      expect(find.text(empty), findsOneWidget);
      await tester.tap(find.byTooltip('뒤로'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('카드 문자 설정'));
    await tester.pumpAndSettle();
    expect(find.text('기본값으로'), findsOneWidget);
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();

    // 권한 설정 (2.1.7): 스위치 = 시스템 권한 그대로, 앱 안 '앱에서 사용' 스위치는 없음
    await tester.tap(find.text('권한 설정'));
    await tester.pumpAndSettle();
    expect(find.text('알림 감지'), findsOneWidget);
    expect(find.text('꺼짐'), findsNWidgets(2)); // 문자 읽기·알림 감지
    expect(find.text('앱에서 사용'), findsNothing);
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.text('문자 읽기 OFF · 알림 감지 OFF'), findsOneWidget);
  });

  testWidgets('무시한 내역에서 차량비 고르면 같은 업체 무시·대기 건 일괄 정리, 되돌리기', (tester) async {
    Map<String, Object?> item(String id, String merchant, String? cat, int day, [String? reason]) => {
      'id': id,
      'amount': 10000,
      'dateTime': DateTime(DateTime.now().year, DateTime.now().month, day, 12).toIso8601String(),
      'merchant': merchant,
      'isCancel': false,
      'raw': '',
      'category': cat,
      'ignoreReason': ?reason,
    };
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
      'sender_number': '1588-1600',
      'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      'expenses_v1': jsonEncode([
        item('a', '고야커피', 'ignored', 1),
        item('b', '고야커피', 'ignored', 2),
        item('c', '고야커피', null, 3),
        item('d', '고야커피', 'ignored', 4, 'duplicate'),
      ]),
    });
    await pumpHome(tester);
    final prefs = await SharedPreferences.getInstance();
    await tester.tap(find.byTooltip('메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('결제내역'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('무시한 내역'));
    await tester.pumpAndSettle();
    expect(find.text('직접 무시 (2건)'), findsOneWidget);

    await tester.tap(find.text('차량비').first);
    await tester.pumpAndSettle();
    expect(find.text('동일업체 무시·대기 내역 2건도\n차량비로 분류하시겠습니까?'), findsOneWidget);
    await tester.tap(find.text('모두 정리'));
    await tester.pumpAndSettle();
    // 직접 무시 2건 + 대기 1건이 차량비로, 중복으로 무시한 건은 그대로
    expect(find.text('직접 무시 (2건)'), findsNothing);
    expect(find.text('중복으로 무시 (1건)'), findsOneWidget);
    Map<String, String?> cats() => {
      for (final e in jsonDecode(prefs.getString('expenses_v1')!) as List)
        (e as Map)['id'] as String: e['category'] as String?,
    };
    expect(cats(), {'a': 'car', 'b': 'car', 'c': 'car', 'd': 'ignored'});

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(find.text('직접 무시 (2건)'), findsOneWidget);
    expect(cats(), {'a': 'ignored', 'b': 'ignored', 'c': null, 'd': 'ignored'});
  });

  testWidgets('오늘의 안전 OX(매일 퀴즈 켜짐): 그날 처음 열면 300ms 뒤 바텀시트, 답 고르면 결과, 같은 날 다시는 안 뜸', (tester) async {
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
      'sender_number': '1588-1600',
      'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      'quiz_daily_on_v1': true,
    });
    await pumpHome(tester);
    // 첫 프레임 직후에는 아직 없음
    expect(find.text('오늘의 안전 OX'), findsNothing);
    await tester.pump(const Duration(milliseconds: 350));
    await waitQuiz(tester);
    expect(find.text('오늘의 안전 OX'), findsOneWidget);
    expect(find.text('아래로 내리거나 ✕를 누르면 바로 닫힙니다'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('quiz_last_day_v1'), quizDay(DateTime.now()));

    await tester.tap(find.text('O'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^(정답입니다|오답입니다)')), findsOneWidget);
    expect(find.textContaining('근거: '), findsOneWidget);
    expect(find.text('아래로 내리거나 ✕를 누르면 바로 닫힙니다'), findsNothing);
    expect(prefs.getStringList('quiz_log_v1'), hasLength(1));
    // 답은 다시 못 바꿈
    await tester.tap(find.text('X'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(prefs.getStringList('quiz_log_v1'), hasLength(1));

    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('오늘의 안전 OX'), findsNothing);

    // 메뉴 '안전 OX' → 안전 OX 화면 → 한 문제 더 풀기 (오늘 푼 문제는 안 나옴)
    await tester.tap(find.byTooltip('메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('실험실'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('업무 Quiz'));
    await tester.pumpAndSettle();
    expect(find.textContaining('연속 1일 · 정답률 '), findsOneWidget);
    await tester.tap(find.text('안전 OX Quiz'));
    await tester.pumpAndSettle();
    expect(find.text('지난 문제 다시 보기'), findsOneWidget);
    expect(find.text('안전 OX 챌린지'), findsOneWidget);
    final firstId = (jsonDecode(prefs.getStringList('quiz_log_v1')!.single) as Map)['id'];
    await tester.tap(find.text('한 문제 더 풀기'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('X'));
    await tester.pumpAndSettle();
    expect(find.text('다음 문제'), findsOneWidget);
    expect(find.text('그만하기'), findsOneWidget);
    final log = prefs.getStringList('quiz_log_v1')!;
    expect(log, hasLength(2));
    final extra = jsonDecode(log.last) as Map;
    expect(extra['s'], 'extra');
    expect(extra['id'], isNot(firstId));
  });

  testWidgets('업데이트 확인을 눌러도 메뉴 화면에 그대로', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'card_expense',
      packageName: 'com.wani.card_expense',
      version: '1.17.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await pumpHome(tester);
    await tester.tap(find.byTooltip('메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('업데이트 확인'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    // 메인으로 돌아가지 않음
    expect(find.text('메뉴'), findsOneWidget);
    expect(find.text('결제내역'), findsOneWidget);
    // 결과(테스트에서는 네트워크 없음 → 실패)는 메뉴 위 공용 팝업으로 (REQ-64)
    expect(find.text('지금은 확인할 수 없습니다'), findsOneWidget);
  }, skip: isStoreChannel); // 스토어판은 '버전 정보' (req43·req64 테스트가 확인)

  testWidgets('오늘의 안전 OX: 새 스위치가 켜져 있으면 예전 키(quiz_enabled_v1=false)와 상관없이 뜸', (tester) async {
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
      'sender_number': '1588-1600',
      'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      'quiz_enabled_v1': false,
      'quiz_daily_on_v1': true,
    });
    await pumpHome(tester);
    await tester.pump(const Duration(milliseconds: 350));
    await waitQuiz(tester);
    expect(find.text('오늘의 안전 OX'), findsOneWidget);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
  });

  group('매일 OX 퀴즈 스위치 (기본 꺼짐)', () {
    testWidgets('기본 꺼짐: 키가 없으면(새 설치·업데이트 모두) 자동으로 안 뜨고 그날도 쓰지 않음', (tester) async {
      SharedPreferences.setMockInitialValues({
        'card_digits': '0000',
        'sender_number': '1588-1600',
        'update_checked_at': DateTime.now().millisecondsSinceEpoch,
        // 예전에 켜 둔 값이 있어도 새 키가 없으면 꺼짐
        'quiz_enabled_v1': true,
      });
      await pumpHome(tester);
      await tester.pump(const Duration(milliseconds: 350));
      await waitQuiz(tester, tries: 6);
      expect(find.text('오늘의 안전 OX'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('quiz_daily_on_v1'), isNull);
      expect(prefs.getString('quiz_last_day_v1'), isNull);
    });

    testWidgets('꺼져 있어도 메뉴에서 챌린지·연습 진입, 안전 OX Quiz 화면에서 켜면 저장', (tester) async {
      SharedPreferences.setMockInitialValues({
        'card_digits': '0000',
        'sender_number': '1588-1600',
        'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      });
      await pumpHome(tester);
      await tester.tap(find.byTooltip('메뉴'));
      await tester.pumpAndSettle();

      // 실험실 > 안전 OX Quiz → 챌린지 시작 화면
      await tester.tap(find.text('실험실'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('업무 Quiz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('안전 OX Quiz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('안전 OX 챌린지'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      expect(find.text('몇 문제에 도전하시겠습니까?'), findsOneWidget);
      await tester.tap(find.byTooltip('뒤로'));
      await tester.pumpAndSettle();

      // 안전 OX Quiz 화면 '점수 기록 지우기' 위 스위치로 켜기
      expect(find.text(keepWords('켜면 앱을 열 때 하루 한 번 안전 OX 퀴즈가 나옵니다.')), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
      await tester.tap(find.text('매일 OX 퀴즈'));
      await tester.pumpAndSettle();
      expect((await SharedPreferences.getInstance()).getBool('quiz_daily_on_v1'), isTrue);
    });
  });
}
