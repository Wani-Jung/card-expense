import 'package:card_expense/expense.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/quiz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.1.7: 문자 권한 켜짐 + 불러오기를 한 번도 안 했고 + 문자함에 넣을 카드 문자가 있을 때만
/// 메인 내역 부분에 [지난 문자 불러오기] 버튼. 건수는 안 보이고, 자동으로 넣지도 않는다.
void main() {
  String sms(int won, String day, String shop) => '[Web발신] NH기업0000승인 공용카드 $won원 체크 $day 12:00 $shop';

  Future<void> pumpHome(WidgetTester tester, {required bool smsGranted, bool imported = false, bool inboxHasCard = true}) async {
    final now = DateTime.now();
    final day = '${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';
    final items = inboxHasCard
        ? [
            {'body': sms(12000, day, 'TT식당'), 'ts': DateTime(now.year, now.month, now.day, 12).millisecondsSinceEpoch, 'bySender': true},
          ]
        : <Map<String, Object>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (call) async => switch (call.method) {
        'permissionStatus' => {'listener': false, 'sms': smsGranted, 'smsBlocked': false},
        'readSmsInbox' => {'items': items, 'addrSamples': <String>[]},
        _ => null,
      },
    );
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
      'sender_number': '1588-1600',
      'update_checked_at': now.millisecondsSinceEpoch,
      'quiz_last_day_v1': quizDay(now),
      if (imported) 'sms_imported_v1': true,
    });
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = await Store.open();
    await tester.pumpWidget(CardExpenseApp(store: store));
    await tester.pumpAndSettle();
  }

  final button = find.byKey(const ValueKey('import_hint'));

  testWidgets('권한 켜짐 + 불러오기 안 함 + 넣을 문자 있음 → 버튼 (자동으로 넣지 않음, 건수 없음)', (tester) async {
    await pumpHome(tester, smsGranted: true);
    expect(button, findsOneWidget);
    expect(find.text('지난 문자 불러오기'), findsOneWidget);
    expect(find.text('TT식당'), findsNothing); // 자동으로 안 넣음
    expect(find.textContaining('1건'), findsNothing);
  });

  testWidgets('넣을 문자가 없으면 버튼 없음', (tester) async {
    await pumpHome(tester, smsGranted: true, inboxHasCard: false);
    expect(button, findsNothing);
  });

  testWidgets('불러오기를 한 적 있으면 버튼 없음', (tester) async {
    await pumpHome(tester, smsGranted: true, imported: true);
    expect(button, findsNothing);
  });

  testWidgets('문자 권한이 꺼져 있으면 버튼 없음', (tester) async {
    await pumpHome(tester, smsGranted: false);
    expect(button, findsNothing);
  });
}
