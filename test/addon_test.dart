import 'dart:io';

import 'package:card_expense/expense.dart';
import 'package:card_expense/flavor.dart';
import 'package:card_expense/lab_screen.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/menu_screen.dart' show kMenuItemHeight;
import 'package:card_expense/photo_send.dart';
import 'package:card_expense/quiz.dart';
import 'package:card_expense/receipt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.2.12: 메인 왼쪽 위 '부가 / 기능' 버튼 → 부가기능 판(영수증 보내기·업무 Quiz). 제목은 앱 이름만 가운데.
void main() {
  Future<void> pumpHome(WidgetTester tester, {List<String> sharedPhotos = const []}) async {
    var photos = [...sharedPhotos];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (call) async {
        if (call.method == 'permissionStatus') return {'listener': true, 'sms': true, 'smsBlocked': false};
        if (call.method == 'takeSharedPhotos') {
          final out = photos;
          photos = [];
          return out;
        }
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
  }

  testWidgets('제목은 앱 이름만, 카드번호 없음', (tester) async {
    await pumpHome(tester);
    expect(find.text(kAppName), findsOneWidget);
    expect(find.textContaining('0000'), findsNothing);
  });

  testWidgets('부가기능 버튼은 왼쪽 위, 두 줄 글자', (tester) async {
    await pumpHome(tester);
    final btn = find.byKey(const ValueKey('addon_button'));
    expect(btn, findsOneWidget);
    expect(find.text('부가\n기능'), findsOneWidget);
    expect(tester.getCenter(btn).dx, lessThan(tester.getCenter(find.text(kAppName)).dx));
  });

  testWidgets('누르면 판 → 영수증 보내기 화면, 뒤로가면 판이 그대로', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('addon_button')));
    await tester.pumpAndSettle();
    expect(find.text('부가기능'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('addon_$kReceiptTitle')));
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptScreen), findsNothing);
    expect(find.byKey(const ValueKey('addon_$kPhotoSendTitle')), findsOneWidget);
    // 사진 압축하여 전송도 같고, 판에는 업무 Quiz 없음 (실험실에만, 2.3.2)
    expect(find.byKey(const ValueKey('addon_$kWorkQuizTitle')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('addon_$kPhotoSendTitle')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoSendScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('addon_$kReceiptTitle')), findsOneWidget);
  });

  testWidgets('갤러리 공유로 사진이 오면 사진 압축하여 전송 화면이 바로 열림', (tester) async {
    await pumpHome(tester, sharedPhotos: ['content://media/1']);
    await tester.pumpAndSettle();
    expect(find.byType(PhotoSendScreen), findsOneWidget);
  });

  test('공유 목록 이름은 기능 이름, 사진만 받음', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(m, contains('android:label="사진 압축 전송"'));
    expect(RegExp(r'<data android:mimeType="image/\*" />').allMatches(m).length, 2);
  });

  testWidgets('메뉴: 설명 있는 항목과 없는 항목 높이가 같다', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    double h(String t) => tester.getSize(find.ancestor(of: find.text(t), matching: find.byType(InkWell)).last).height;
    expect(h('결제내역'), h('권한 설정'));
    expect(h('실험실'), h('카드 문자 설정'));
    expect(h('실험실'), kMenuItemHeight);
  });
}
