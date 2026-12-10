// 결제 영수증 보내기: 결제내역에서 고르면 파일 이름·메일 제목에 날짜·금액·가맹점 (2.3.8)
import 'dart:io';

import 'package:card_expense/expense.dart';
import 'package:card_expense/receipt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Expense pay(String id, DateTime d, int amount, String shop, {bool cancel = false, String? cat}) => Expense(
      id: id,
      amount: amount,
      dateTime: d,
      merchant: shop,
      isCancel: cancel,
      raw: '',
      category: cat,
    );

void main() {
  final now = DateTime(2026, 12, 10, 15);

  test('고를 수 있는 결제: 최근 60일 승인만, 취소·무시 빼고 최신순', () {
    final list = receiptPayments([
      pay('a', DateTime(2026, 12, 1, 9), 45000, 'OO주유소'),
      pay('b', DateTime(2026, 12, 9, 12), 12000, 'OO식당', cat: 'ops'),
      pay('c', DateTime(2026, 12, 9, 13), 12000, 'OO식당', cancel: true),
      pay('d', DateTime(2026, 12, 8), 5000, 'OO마트', cat: kIgnored),
      pay('e', DateTime(2026, 9, 1), 7000, '오래된곳'),
    ], now);
    expect(list.map((e) => e.id), ['b', 'a']);
  });

  test('파일 이름·제목', () {
    final p = pay('a', DateTime(2026, 12, 9, 12, 30), 45000, 'OO주유소 강남/점');
    expect(receiptFileName(now, paid: p), '영수증_20261209_45000원_OO주유소강남_점.pdf');
    expect(receiptSubjectFor(now, paid: p), '영수증 2026.12.09 OO주유소 강남/점 45,000원');
    expect(receiptFileName(now), startsWith('영수증_20261210_'));
    expect(receiptSubjectFor(now), '영수증 2026.12.10');
    expect(receiptNamePart('가' * 30).length, 20);
  });

  testWidgets('찍은 뒤 결제를 고르면 그 이름으로 메일, 다시 찍으면 초기화', (t) async {
    final tmp = Directory.systemTemp.createTempSync('receipt_paid');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final bytes = (await t.runAsync(() => signaturePng([
          [const Offset(0, 0), const Offset(40, 20), const Offset(80, 0)],
        ])))!;
    File('${tmp.path}/$kSignFile').writeAsBytesSync(bytes);
    final shot = File('${tmp.path}/scan.png')..writeAsBytesSync(bytes);
    SharedPreferences.setMockInitialValues({'receipt_mail_v1': 'me@work.kr'});
    final store = ReceiptStore(await SharedPreferences.getInstance());
    String? sentPath, sentSubject;
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump();
      }
    }

    await t.pumpWidget(MaterialApp(
      home: ReceiptScreen(
        store: store,
        filesDir: () async => tmp.path,
        cacheDir: () async => tmp.path,
        scan: () async => shot.path,
        now: () => now,
        payments: [
          pay('b', DateTime(2026, 12, 9, 12, 5), 12000, 'OO식당'),
          pay('a', DateTime(2026, 12, 1, 9), 45000, 'OO주유소'),
        ],
        sendMail: ({required path, required to, required subject}) async {
          sentPath = path;
          sentSubject = subject;
          return true;
        },
      ),
    ));
    await settle();
    // 찍기 전엔 고르는 줄 없음
    expect(find.byKey(const ValueKey('receipt_pick_paid')), findsNothing);
    await t.tap(find.byKey(const ValueKey('receipt_scan')));
    await settle();
    final row = find.byKey(const ValueKey('receipt_pick_paid'));
    expect(row, findsOneWidget);
    // 고르는 줄은 [메일로 보내기] 바로 위
    expect(t.getRect(row).bottom, lessThan(t.getRect(find.byKey(const ValueKey('receipt_send'))).top));

    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    expect(find.text('어느 결제의 영수증인가요?'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('receipt_paid_a')));
    await t.pumpAndSettle();
    expect(find.text('45,000원 · 12.01 09:00'), findsOneWidget);

    // 다시 찍으면 고른 결제가 풀린다
    await t.ensureVisible(find.text('다시 찍기'));
    await t.tap(find.text('다시 찍기'));
    await settle();
    expect(find.byKey(const ValueKey('receipt_clear_paid')), findsNothing);

    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('receipt_paid_b')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('receipt_send')));
    await t.tap(find.byKey(const ValueKey('receipt_send')));
    await settle();
    await settle();
    expect(sentSubject, '영수증 2026.12.09 OO식당 12,000원');
    expect(sentPath, endsWith('/영수증_20261209_12000원_OO식당.pdf'));
  });
}
