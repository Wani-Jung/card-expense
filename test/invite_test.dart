import 'package:card_expense/expense.dart';
import 'package:card_expense/import_screen.dart';
import 'package:card_expense/layout.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/quiz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.1.8: 내역 칸 맨 위 문자 허용·카드번호 입력 유도, 요약표 쪽에서 당겨도 새로고침, 미분류 파란 칸 여백
void main() {
  late List<String> calls;

  Future<void> pumpHome(WidgetTester tester, {required bool? smsGranted, String digits = '0000', bool smsBlocked = false}) async {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'permissionStatus' => {'listener': true, 'sms': smsGranted, 'smsBlocked': smsBlocked},
          'readSmsInbox' => {'items': <Map<String, Object>>[], 'addrSamples': <String>[]},
          _ => null,
        };
      },
    );
    SharedPreferences.setMockInitialValues({
      'card_digits': digits,
      'sender_number': '1588-1600',
      'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      'quiz_last_day_v1': quizDay(DateTime.now()),
    });
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await Store.open();
    await tester.pumpWidget(CardExpenseApp(store: store));
    await tester.pumpAndSettle();
  }

  final smsInvite = find.byKey(const ValueKey('invite_sms'));
  final digitsInvite = find.byKey(const ValueKey('invite_digits'));

  testWidgets('문자 권한 꺼짐 → 내역 칸 맨 위 허용 유도, [허용하기]는 메뉴 거치지 않고 안내 → 권한 창', (tester) async {
    await pumpHome(tester, smsGranted: false);
    expect(smsInvite, findsOneWidget);
    expect(find.text(keepWords(kInviteSmsText)), findsOneWidget);
    // 요약표 아래(구분선 아래)에 있음
    expect(tester.getTopLeft(smsInvite).dy, greaterThan(tester.getTopLeft(find.text('수립')).dy));
    await tester.tap(find.text('허용하기'));
    await tester.pumpAndSettle();
    expect(find.text('카드 승인 문자 읽기 권한 안내'), findsOneWidget);
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
    expect(calls, contains('requestSmsPermission'));
  });

  testWidgets('영구 거부면 [허용하기] → 앱 정보 화면', (tester) async {
    await pumpHome(tester, smsGranted: false, smsBlocked: true);
    await tester.tap(find.text('허용하기'));
    await tester.pumpAndSettle();
    expect(calls, contains('openAppSettings'));
  });

  testWidgets('문자 권한 켜짐 → 유도 없음', (tester) async {
    await pumpHome(tester, smsGranted: true);
    expect(smsInvite, findsNothing);
    expect(digitsInvite, findsNothing);
  });

  testWidgets('카드번호가 없으면 입력 유도 (문자 유도보다 먼저) → [입력하기] 카드 문자 설정', (tester) async {
    await pumpHome(tester, smsGranted: false, digits: '');
    expect(digitsInvite, findsOneWidget);
    expect(smsInvite, findsNothing);
    await tester.tap(find.text('입력하기'));
    await tester.pumpAndSettle();
    expect(find.text('기본값으로'), findsOneWidget); // 카드 문자 설정 화면
  });

  testWidgets('요약표 쪽에서 아래로 당기면 화면이 따라 내려왔다 튕겨 올라가며 새로고침, 비스듬히 밀면 안 함', (tester) async {
    await pumpHome(tester, smsGranted: false);
    final y = tester.getTopLeft(find.text('수립')).dy;
    final now = DateTime.now();
    final title = '${now.year}년 ${now.month}월';
    final titleY = tester.getTopLeft(find.text(title)).dy;
    final inviteY = tester.getTopLeft(find.byKey(const ValueKey('invite_sms'))).dy;
    await tester.drag(find.text('수립'), const Offset(-80, 120));
    await tester.pumpAndSettle();
    expect(find.text(kRefreshNeedSmsTitle), findsNothing);
    // 2.1.9: 당기는 동안 화면이 같이 내려오고, 놓으면 제자리로 튕겨 올라가며 새로고침
    final g = await tester.startGesture(tester.getCenter(find.text('수립')));
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(0, 30));
      await tester.pump();
    }
    // 2.1.11: 월 줄·제목·요약표는 그대로, 구분선 아래 목록만 내려온다
    expect(tester.getTopLeft(find.byKey(const ValueKey('invite_sms'))).dy, greaterThan(inviteY + 40));
    expect(tester.getTopLeft(find.text('수립')).dy, y);
    expect(tester.getTopLeft(find.text(title)).dy, titleY);
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text(kRefreshNeedSmsTitle), findsOneWidget); // 새로고침이 돌았다 (권한 꺼짐 팝업)
    expect(tester.getTopLeft(find.byKey(const ValueKey('invite_sms'))).dy, inviteY);
  });

  testWidgets('미분류 파란 칸 위아래 여백 (2.1.10: 바깥 세로 10, 안 세로 18 — 예전 표 높이와 2.1.9 의 중간)', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 340, height: 200, child: PendingCover())))));
    final pads = tester.widgetList<Container>(find.descendant(of: find.byType(PendingCover), matching: find.byType(Container))).map((c) => c.padding).toList();
    expect(pads, contains(const EdgeInsets.symmetric(horizontal: 14, vertical: 10)));
    expect(pads, contains(const EdgeInsets.symmetric(horizontal: 12, vertical: 18)));
  });
}
