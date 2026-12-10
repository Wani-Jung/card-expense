import 'package:card_expense/expense.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/menu_screen.dart';
import 'package:card_expense/photo_send.dart';
import 'package:card_expense/quiz.dart';
import 'package:card_expense/receipt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.3.7: 메뉴 '부가기능'(실험실 아래·개인정보처리방침 위) + 메뉴 검색
void main() {
  Future<void> openMenu(WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (call) async {
        if (call.method == 'permissionStatus') return {'listener': true, 'sms': true, 'smsBlocked': false};
        return null;
      },
    );
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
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
    await tester.tap(find.byTooltip('메뉴'));
    await tester.pumpAndSettle();
  }

  test('검색 일치: 띄어쓰기·대소문자 무시, 자음만 치면 초성', () {
    expect(menuSearchMatch('지난 문자 불러오기', '지난문자'), isTrue);
    expect(menuSearchMatch('업무 Quiz', 'quiz'), isTrue);
    expect(menuSearchMatch('결제 영수증 보내기', 'ㅇㅅㅈ'), isTrue);
    expect(menuSearchMatch('카드 문자 설정', 'ㅋㄷ'), isTrue);
    expect(menuSearchMatch('카드 문자 설정', 'ㅇㅅㅈ'), isFalse);
    expect(menuSearchMatch('카드 문자 설정', '영수증'), isFalse);
    expect(menuSearchMatch('카드 문자 설정', '  '), isFalse);
  });

  testWidgets('메뉴 부가기능은 실험실 아래·개인정보처리방침 위, 누르면 같은 판', (tester) async {
    await openMenu(tester);
    final lab = tester.getCenter(find.text('실험실')).dy;
    final addon = tester.getCenter(find.text('부가기능')).dy;
    final privacy = tester.getCenter(find.text('개인정보처리방침')).dy;
    expect(addon, greaterThan(lab));
    expect(addon, lessThan(privacy));
    await tester.tap(find.text('부가기능'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('addon_$kReceiptTitle')), findsOneWidget);
    expect(find.byKey(const ValueKey('addon_$kPhotoSendTitle')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('addon_$kPhotoSendTitle')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoSendScreen), findsOneWidget);
  });

  testWidgets('검색: 결과 줄에 있는 곳, 눌러서 열기, 없음 문구, 뒤로가기는 검색부터 닫기', (tester) async {
    await openMenu(tester);
    await tester.tap(find.byKey(const ValueKey('menu_search')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('menu_search_field'));
    expect(field, findsOneWidget);

    await tester.enterText(field, 'ㅋㄷ');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('menu_result_카드 문자 설정')), findsOneWidget);
    expect(find.text('실험실'), findsNothing);

    await tester.enterText(field, '없는메뉴');
    await tester.pumpAndSettle();
    expect(find.text(kMenuSearchEmpty), findsOneWidget);

    await tester.enterText(field, '영수증');
    await tester.pumpAndSettle();
    final hit = find.byKey(const ValueKey('menu_result_$kReceiptTitle'));
    expect(hit, findsOneWidget);
    expect(find.descendant(of: hit, matching: find.text('부가기능')), findsOneWidget);
    await tester.tap(hit);
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptScreen), findsOneWidget);

    // 영수증 화면 → 뒤로 = 검색 결과 그대로 → 뒤로 = 검색 닫힘(메뉴) → 뒤로 = 메인
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(hit, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.text('실험실'), findsOneWidget);
  });

  testWidgets('검색에서 미분류 알림 받기를 누르면 결제내역이 펼쳐짐', (tester) async {
    await openMenu(tester);
    await tester.tap(find.byKey(const ValueKey('menu_search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('menu_search_field')), '알림');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu_result_미분류 알림 받기')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('menu_search_field')), findsNothing);
    expect(find.text('지난 문자 불러오기'), findsOneWidget);
  });
}
