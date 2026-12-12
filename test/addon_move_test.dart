import 'dart:convert';

import 'package:card_expense/budget.dart';
import 'package:card_expense/expense.dart';
import 'package:card_expense/main.dart';
import 'package:card_expense/quiz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.3.10 이스터에그: 운영비 잔여 빈칸을 빠르게 5번 → 부가기능 버튼을 옮길지 묻는 팝업
void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (_) async => null,
    );
  });

  final button = find.byKey(const ValueKey('addon_button'));
  final cell = find.byKey(const ValueKey('ops_remain_cell'));
  final popup = find.byKey(const ValueKey('addon_move'));

  Future<Store> pump(WidgetTester tester, {bool pending = false, bool moved = false}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    Map<String, Object?> item(String id, String? cat, int amount) => {
      'id': id,
      'amount': amount,
      'dateTime': DateTime(now.year, now.month, 1).toIso8601String(),
      'merchant': '가게$id',
      'isCancel': false,
      'raw': '',
      'category': ?cat,
    };
    SharedPreferences.setMockInitialValues({
      'card_digits': '0000',
      'sender_number': '1588-1600',
      'update_checked_at': now.millisecondsSinceEpoch,
      'quiz_last_day_v1': quizDay(now),
      'notif_asked_v1': true,
      'addon_in_table_v1': moved,
      'budgets_v1': jsonEncode({
        Budgets.keyOf(now): {'total': 175000, 'car': 175000},
      }),
      'expenses_v1': jsonEncode([item('a', kCar, 90000), item('b', kOps, 40000), if (pending) item('c', null, 1000)]),
    });
    final store = await Store.open();
    await tester.pumpWidget(CardExpenseApp(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  /// 칸 왼쪽 끝 쪽을 누른다 (옮긴 뒤엔 가운데에 버튼이 있음)
  Future<void> taps(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.tapAt(tester.getRect(cell).centerLeft + const Offset(12, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('5번 → 묻기 → 취소/옮기기 → 부가기능 열림 → 5번 → 되돌리기', (tester) async {
    final store = await pump(tester);
    final home = tester.getRect(button);
    final table = tester.getRect(find.byType(Table));

    await taps(tester, 4);
    expect(popup, findsNothing);
    await taps(tester, 1);
    expect(popup, findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(store.addonInTable, isFalse);
    expect(tester.getRect(button), home);

    await taps(tester, 5);
    await tester.tap(find.text('옮기기'));
    await tester.pumpAndSettle();
    expect(store.addonInTable, isTrue);
    expect(button, findsOneWidget);
    expect(tester.getRect(button).size, home.size); // 크기·터치 영역 그대로
    expect((tester.getCenter(button) - tester.getCenter(cell)).distance, lessThan(1));
    expect(tester.getRect(find.byType(Table)), table); // 표 크기도 그대로

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('부가기능'), findsOneWidget);
    await tester.tapAt(const Offset(180, 40));
    await tester.pumpAndSettle();

    await taps(tester, 5);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(store.addonInTable, isFalse);
    expect(tester.getRect(button), home);
  });

  testWidgets('다시 켜도 옮긴 자리 그대로', (tester) async {
    await pump(tester, moved: true);
    expect((tester.getCenter(button) - tester.getCenter(cell)).distance, lessThan(1));
  });

  testWidgets('미분류로 표가 가려지면 왼쪽 위에 보임', (tester) async {
    await pump(tester, moved: true, pending: true);
    expect(button.hitTestable(), findsOneWidget);
    expect(tester.getRect(button).top, lessThan(48));
  });
}
