import 'package:card_expense/expense.dart';
import 'package:card_expense/feature_notice.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/quiz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.3.1: 처음 설치하면 '앱 주요 기능' 안내 한 번 (X·뒤로가기로 닫힘). 업데이트 사용자에겐 안 뜸
void main() {
  Future<SharedPreferences> pumpApp(WidgetTester tester, Map<String, Object> prefs) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (call) async => call.method == 'permissionStatus' ? {'listener': true, 'sms': true, 'smsBlocked': false} : null,
    );
    SharedPreferences.setMockInitialValues({
      'update_checked_at': DateTime.now().millisecondsSinceEpoch,
      'quiz_last_day_v1': quizDay(DateTime.now()),
      ...prefs,
    });
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await Store.open();
    await tester.pumpWidget(CardExpenseApp(store: store));
    await tester.pumpAndSettle();
    return SharedPreferences.getInstance();
  }

  testWidgets('처음 설치: 주요 기능 안내 → X 로 닫고 다시 안 뜸', (tester) async {
    final p = await pumpApp(tester, {});
    expect(find.byKey(const ValueKey('feature_notice')), findsOneWidget);
    expect(find.text('차량비/운영비 구분 관리'), findsOneWidget);
    expect(find.text('잔여 금액 확인'), findsOneWidget);
    expect(find.text('부가기능'), findsOneWidget);
    expect(find.text('· 결제 영수증 보내기'), findsOneWidget);
    expect(find.text('· 사진 용량 줄여 보내기'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('feature_notice_close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('feature_notice')), findsNothing);
    expect(featureNoticeSeen(p), isTrue);
  });

  testWidgets('뒤로가기로도 닫힘', (tester) async {
    await pumpApp(tester, {});
    expect(find.byKey(const ValueKey('feature_notice')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('feature_notice')), findsNothing);
  });

  testWidgets('업데이트로 들어온 기존 사용자(카드 설정 있음)에겐 안 뜸', (tester) async {
    await pumpApp(tester, {'card_digits': '0000', 'sender_number': '1588-1600'});
    expect(find.byKey(const ValueKey('feature_notice')), findsNothing);
  });
}
