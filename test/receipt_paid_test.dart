// 결제 영수증 보내기 (2.3.8): 결제내역에서 고르기 → 파일 이름 '영수증(차량비)_…', 여러 장 모아 한 메일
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
      pay('b', DateTime(2026, 12, 9, 12), 12000, 'OO식당', cat: kOps),
      pay('c', DateTime(2026, 12, 9, 13), 12000, 'OO식당', cancel: true),
      pay('d', DateTime(2026, 12, 8), 5000, 'OO마트', cat: kIgnored),
      pay('e', DateTime(2026, 9, 1), 7000, '오래된곳'),
    ], now);
    expect(list.map((e) => e.id), ['b', 'a']);
  });

  test('파일 이름: 분류에 따라 영수증(차량비)/영수증(운영비)/영수증', () {
    final car = pay('a', DateTime(2026, 12, 9, 12, 30), 45000, 'OO주유소 강남/점', cat: kCar);
    final ops = pay('b', DateTime(2026, 12, 9), 12000, 'OO식당', cat: kOps);
    final none = pay('c', DateTime(2026, 12, 9), 3000, 'OO편의점');
    expect(receiptFileName(now, paid: car), '영수증(차량비)_20261209_45000원_OO주유소강남_점.pdf');
    expect(receiptFileName(now, paid: ops), '영수증(운영비)_20261209_12000원_OO식당.pdf');
    expect(receiptFileName(now, paid: none), '영수증_20261209_3000원_OO편의점.pdf');
    expect(receiptFileName(now), startsWith('영수증_20261210_'));
    expect(receiptNamePart('가' * 30).length, 20);
    expect(uniqueReceiptName('a.pdf', ['a.pdf', 'a_2.pdf']), 'a_3.pdf');
  });

  test('메일 제목·본문: 1건 / 여러 건', () {
    final car = pay('a', DateTime(2026, 12, 1), 45000, 'OO주유소', cat: kCar);
    final ops = pay('b', DateTime(2026, 12, 9), 12000, 'OO식당', cat: kOps);
    expect(receiptSubjectFor(now, [car]), '[공감카드 관리] 영수증(차량비) 2026.12.01 OO주유소 45,000원');
    expect(receiptSubjectFor(now, [null]), '[공감카드 관리] 영수증 2026.12.10');
    expect(receiptSubjectFor(now, [ops, car]), '[공감카드 관리] 영수증 2건 · 합계 57,000원 (12.01~12.09)');
    expect(receiptSubjectFor(now, [car, car]), '[공감카드 관리] 영수증 2건 · 합계 90,000원 (12.01)');
    expect(receiptSubjectFor(now, [car, null]), '[공감카드 관리] 영수증 2건 (2026.12.10)');
    final body = receiptMailBody([car, null]);
    expect(body, contains('1. 차량비 · 12.01 OO주유소 45,000원'));
    expect(body, contains('2. 영수증'));
    expect(body, endsWith('공감카드 관리 앱으로 보냄'));
  });

  testWidgets('결제 고르기 → 이어서 찍기 → 두 번째 → 바로 보내기 = 한 메일에 두 개', (t) async {
    final tmp = Directory.systemTemp.createTempSync('receipt_paid');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final bytes = (await t.runAsync(() => signaturePng([
          [const Offset(0, 0), const Offset(40, 20), const Offset(80, 0)],
        ])))!;
    File('${tmp.path}/$kSignFile').writeAsBytesSync(bytes);
    final shot = File('${tmp.path}/scan.png')..writeAsBytesSync(bytes);
    SharedPreferences.setMockInitialValues({'receipt_mail_v1': 'me@work.kr'});
    final store = ReceiptStore(await SharedPreferences.getInstance());
    List<String>? sentPaths;
    String? sentSubject, sentBody;
    var scans = 0;
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump();
      }
    }

    Future<void> pick(String id) async {
      final row = find.byKey(const ValueKey('receipt_pick_paid'));
      await t.ensureVisible(row);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.text('어느 결제의 영수증인가요?'), findsOneWidget);
      await t.tap(find.byKey(ValueKey('receipt_paid_$id')));
      await t.pumpAndSettle();
    }

    Future<void> tapKey(String k) async {
      await t.ensureVisible(find.byKey(ValueKey(k)));
      await t.tap(find.byKey(ValueKey(k)));
    }

    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(c).push(MaterialPageRoute(
              builder: (_) => ReceiptScreen(
                store: store,
                filesDir: () async => tmp.path,
                cacheDir: () async => tmp.path,
                scan: () async {
                  scans++;
                  return shot.path;
                },
                now: () => now,
                payments: [
                  pay('b', DateTime(2026, 12, 9, 12, 5), 12000, 'OO식당', cat: kOps),
                  pay('a', DateTime(2026, 12, 1, 9), 45000, 'OO주유소', cat: kCar),
                ],
                sendMail: ({required paths, required to, required subject, body}) async {
                  sentPaths = paths;
                  sentSubject = subject;
                  sentBody = body;
                  return true;
                },
              ),
            )),
            child: const Text('home'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('home'));
    await t.pump(const Duration(seconds: 1));
    await settle();
    expect(find.byKey(const ValueKey('receipt_pick_paid')), findsNothing); // 찍기 전엔 없음
    await tapKey('receipt_scan');
    await settle();
    // 고르는 줄은 [메일로 보내기] 바로 위
    expect(t.getRect(find.byKey(const ValueKey('receipt_pick_paid'))).bottom,
        lessThan(t.getRect(find.byKey(const ValueKey('receipt_send'))).top));
    expect(find.text('$kReceiptPickLabel $kReceiptPickHint', findRichText: true), findsOneWidget);
    expect(kReceiptPickLabel, '파일제목 설정');
    expect(kReceiptPickHint, '(내역에서 고르기)');
    await pick('a');
    expect(find.text('45,000원 · 12.01 09:00'), findsOneWidget);

    // 첫 영수증 마치기 → 이어서 찍기 (스캐너가 바로 다시 열림)
    await tapKey('receipt_send');
    await t.pumpAndSettle();
    expect(find.text('다음 영수증도 있나요?'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('receipt_more')));
    await settle();
    await settle();
    expect(scans, 2);
    expect(find.byKey(const ValueKey('receipt_done')), findsOneWidget);
    expect(find.text('영수증(차량비)_20261201_45000원_OO주유소.pdf'), findsOneWidget);
    // 새 영수증이라 고른 결제는 풀려 있음
    expect(find.byKey(const ValueKey('receipt_clear_paid')), findsNothing);

    // 나가려 하면 확인 → 취소
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.maybePop();
    await t.pumpAndSettle();
    expect(find.text('모은 영수증 1건을 보내지 않고 나갈까요?'), findsOneWidget);
    await t.tap(find.text('취소'));
    await t.pumpAndSettle();
    expect(find.byType(ReceiptScreen), findsOneWidget);

    await pick('b');
    await tapKey('receipt_send');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('receipt_send_now')));
    await settle();
    await settle();
    expect(sentPaths!.map((p) => p.split('/').last),
        ['영수증(차량비)_20261201_45000원_OO주유소.pdf', '영수증(운영비)_20261209_12000원_OO식당.pdf']);
    expect(sentSubject, '[공감카드 관리] 영수증 2건 · 합계 57,000원 (12.01~12.09)');
    expect(sentBody, contains('2. 운영비 · 12.09 OO식당 12,000원'));
    await t.pumpAndSettle();
    expect(find.byType(ReceiptScreen), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('이어서 찍기를 취소하면 [담은 영수증 n건 보내기]', (t) async {
    final tmp = Directory.systemTemp.createTempSync('receipt_paid2');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final bytes = (await t.runAsync(() => signaturePng([
          [const Offset(0, 0), const Offset(40, 20), const Offset(80, 0)],
        ])))!;
    File('${tmp.path}/$kSignFile').writeAsBytesSync(bytes);
    final shot = File('${tmp.path}/scan.png')..writeAsBytesSync(bytes);
    SharedPreferences.setMockInitialValues({'receipt_mail_v1': 'me@work.kr'});
    final store = ReceiptStore(await SharedPreferences.getInstance());
    var scans = 0;
    List<String>? sent;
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
        scan: () async => ++scans == 1 ? shot.path : null,
        now: () => now,
        sendMail: ({required paths, required to, required subject, body}) async {
          sent = paths;
          return true;
        },
      ),
    ));
    await settle();
    await t.tap(find.byKey(const ValueKey('receipt_scan')));
    await settle();
    await t.ensureVisible(find.byKey(const ValueKey('receipt_send')));
    await t.tap(find.byKey(const ValueKey('receipt_send')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('receipt_more')));
    await settle();
    await settle();
    expect(find.text('담은 영수증 1건 보내기'), findsOneWidget);
    expect(find.text('영수증 더 찍기'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('receipt_send_all')));
    await t.tap(find.byKey(const ValueKey('receipt_send_all')));
    await settle();
    expect(sent, hasLength(1));
  });
}
