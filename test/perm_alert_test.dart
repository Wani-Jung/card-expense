import 'package:card_expense/expense.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/notice_dialog.dart';
import 'package:card_expense/quiz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.1.1·2.1.7: 문자 읽기 시스템 권한이 꺼져 있으면 메뉴 '권한 설정' 오른쪽과 권한 설정 화면 '문자 읽기' 제목 옆에 노란 느낌표.
/// 알림 감지(보조)만 꺼진 건 경고하지 않는다. 예전 '앱에서 사용' 스위치는 2.1.7 에서 없앰
void main() {
  Future<void> pumpHome(WidgetTester tester, {required bool smsGranted, bool listener = true, bool oldUseSmsOff = false, DateTime? permReturn, bool openMenu = true}) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (call) async => call.method == 'permissionStatus'
          ? {'listener': listener, 'sms': smsGranted, 'smsBlocked': false}
          : null,
    );
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
      'sender_number': '1588-1600',
      'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      'quiz_last_day_v1': quizDay(DateTime.now()),
      if (oldUseSmsOff) 'use_sms_v1': false,
      if (permReturn != null) 'perm_return_v1': permReturn.millisecondsSinceEpoch,
    });
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await Store.open();
    await tester.pumpWidget(CardExpenseApp(store: store));
    await tester.pumpAndSettle();
    if (!openMenu) return;
    await tester.tap(find.byTooltip('메뉴'));
    await tester.pumpAndSettle();
  }

  Finder rowOf(String title) => find.ancestor(of: find.text(title), matching: find.byType(ListTile)).first;

  testWidgets('문자 권한 없음: 메뉴 권한 설정에 노란 ! → 들어가면 문자 읽기에 노란 !', (tester) async {
    await pumpHome(tester, smsGranted: false);
    final badge = find.descendant(of: rowOf('권한 설정'), matching: find.byType(PermAlertBadge));
    expect(badge, findsOneWidget);
    final w = tester.widget<WarnBadge>(find.descendant(of: badge, matching: find.byType(WarnBadge)));
    expect(w.color, kPermAlert);
    // 다른 메뉴 항목에는 없음
    expect(find.byType(PermAlertBadge), findsOneWidget);

    await tester.tap(find.text('권한 설정'));
    await tester.pumpAndSettle();
    final sms = find.text('문자 읽기');
    expect(sms, findsOneWidget);
    final card = find.ancestor(of: sms, matching: find.byType(Card)).first;
    expect(find.descendant(of: card, matching: find.byType(PermAlertBadge)), findsOneWidget);
    // 알림 감지 카드엔 없음
    final listener = find.ancestor(of: find.text('알림 감지'), matching: find.byType(Card)).first;
    expect(find.descendant(of: listener, matching: find.byType(PermAlertBadge)), findsNothing);
    // 제목 바로 옆(오른쪽)
    expect(tester.getCenter(find.descendant(of: card, matching: find.byType(PermAlertBadge))).dx,
        greaterThan(tester.getCenter(sms).dx));
  });

  testWidgets('문자 권한 있음: 표시 없음', (tester) async {
    await pumpHome(tester, smsGranted: true);
    expect(find.byType(PermAlertBadge), findsNothing);
    await tester.tap(find.text('권한 설정'));
    await tester.pumpAndSettle();
    expect(find.byType(PermAlertBadge), findsNothing);
  });

  testWidgets('알림 감지만 꺼짐: 경고 없음, 메뉴 설명은 시스템 권한 그대로', (tester) async {
    await pumpHome(tester, smsGranted: true, listener: false);
    expect(find.byType(PermAlertBadge), findsNothing);
    expect(find.text('문자 읽기 ON · 알림 감지 OFF'), findsOneWidget);
  });

  testWidgets('예전에 앱에서 문자 읽기를 꺼 뒀어도(use_sms_v1=false) 권한이 있으면 켜짐으로', (tester) async {
    await pumpHome(tester, smsGranted: true, oldUseSmsOff: true);
    expect(find.byType(PermAlertBadge), findsNothing);
    expect(find.text('문자 읽기 ON · 알림 감지 ON'), findsOneWidget);
  });

  testWidgets('권한 설정에서 휴대폰 설정으로 나갔다가 앱이 다시 켜지면(권한 끄면 종료됨) 권한 설정 화면으로', (tester) async {
    await pumpHome(tester, smsGranted: false, permReturn: DateTime.now(), openMenu: false);
    expect(find.text('권한 설정'), findsWidgets);
    expect(find.text('문자 읽기'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(2));
    // 한 번 돌려보내면 지움
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('perm_return_v1'), isNull);
  });

  testWidgets('10분 넘게 지난 표시는 무시(메인 그대로)', (tester) async {
    await pumpHome(tester, smsGranted: false, permReturn: DateTime.now().subtract(const Duration(minutes: 30)), openMenu: false);
    expect(find.text('문자 읽기'), findsNothing);
  });
}
