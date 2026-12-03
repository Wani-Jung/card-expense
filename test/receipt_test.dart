// 2.2.0 실험실 '영수증 서명 보내기'
import 'dart:io';
import 'dart:typed_data';

import 'package:card_expense/receipt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('A4 배치', () {
    test('서명 위: 서명이 영수증 바로 위, 오른쪽 끝 맞춤, 왼쪽 여백 작게', () {
      final l = receiptLayout(imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100, signTop: true);
      expect(l.receipt.left, kReceiptLeft);
      expect(l.receipt.left, lessThan(40));
      expect(l.sign.bottom, lessThanOrEqualTo(l.receipt.top));
      expect(l.sign.right, closeTo(l.receipt.right, 0.01));
      expect(l.receipt.bottom, lessThanOrEqualTo(kA4Height - kReceiptBottom + 0.01));
      expect(l.receipt.width, lessThanOrEqualTo(kReceiptMaxWidth + 0.01));
    });

    test('서명 아래: 서명이 영수증 바로 아래, 페이지 안', () {
      final l = receiptLayout(imageWidth: 600, imageHeight: 3000, signWidth: 300, signHeight: 100, signTop: false);
      expect(l.sign.top, greaterThanOrEqualTo(l.receipt.bottom));
      expect(l.sign.bottom, lessThanOrEqualTo(kA4Height - kReceiptBottom + 0.01));
      expect(l.receipt.top, kReceiptTop);
    });

    test('서명 크기: 폭 150, 길쭉하면 높이 60 에 맞춤', () {
      final wide = receiptLayout(imageWidth: 600, imageHeight: 900, signWidth: 600, signHeight: 100, signTop: true);
      expect(wide.sign.width, closeTo(kSignWidth, 0.01));
      final tall = receiptLayout(imageWidth: 600, imageHeight: 900, signWidth: 100, signHeight: 100, signTop: true);
      expect(tall.sign.height, closeTo(kSignMaxHeight, 0.01));
    });

    test('가로로 넓은 사진도 페이지 안', () {
      final l = receiptLayout(imageWidth: 3000, imageHeight: 500, signWidth: 300, signHeight: 100, signTop: true);
      expect(l.receipt.right, lessThanOrEqualTo(kA4Width - kReceiptRight + 0.01));
    });
  });

  test('메일 주소·제목', () {
    expect(looksLikeMail('a@b.co'), isTrue);
    expect(looksLikeMail(' a@b.co '), isTrue);
    expect(looksLikeMail('ab.co'), isFalse);
    expect(looksLikeMail('a@b'), isFalse);
    expect(receiptMailSubject(DateTime(2026, 12, 3)), '영수증 2026.12.03');
  });

  test('저장소: 메일·서명 위치 기본값', () async {
    SharedPreferences.setMockInitialValues({});
    final s = ReceiptStore(await SharedPreferences.getInstance());
    expect(s.mail, '');
    expect(s.signTop, isTrue);
    await s.setMail('x@y.kr');
    await s.setSignTop(false);
    expect(s.mail, 'x@y.kr');
    expect(s.signTop, isFalse);
  });

  group('화면', () {
    late Directory tmp;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('receipt_test');
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    Future<Uint8List> png(WidgetTester t) async => (await t.runAsync(() => signaturePng([
              [const Offset(0, 0), const Offset(40, 20), const Offset(80, 0)],
            ])))!;

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump();
      }
    }

    testWidgets('서명이 없으면 처음 등록 안내', (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = ReceiptStore(await SharedPreferences.getInstance());
      await t.pumpWidget(MaterialApp(
        home: ReceiptScreen(store: store, filesDir: () async => tmp.path, cacheDir: () async => tmp.path),
      ));
      await settle(t);
      expect(find.byKey(const ValueKey('receipt_register_sign')), findsOneWidget);
      expect(find.byKey(const ValueKey('receipt_send')), findsNothing);
    });

    testWidgets('서명 있음 → 찍기 → 메일 앱으로 PDF', (t) async {
      final bytes = await png(t);
      File('${tmp.path}/$kSignFile').writeAsBytesSync(bytes);
      final shot = File('${tmp.path}/scan.png')..writeAsBytesSync(bytes);
      SharedPreferences.setMockInitialValues({'receipt_mail_v1': 'me@work.kr'});
      final store = ReceiptStore(await SharedPreferences.getInstance());
      String? sentPath, sentTo, sentSubject;
      await t.pumpWidget(MaterialApp(
        home: ReceiptScreen(
          store: store,
          filesDir: () async => tmp.path,
          cacheDir: () async => tmp.path,
          scan: () async => shot.path,
          now: () => DateTime(2026, 12, 3, 9),
          sendMail: ({required path, required to, required subject}) async {
            sentPath = path;
            sentTo = to;
            sentSubject = subject;
            return true;
          },
        ),
      ));
      await settle(t);
      expect(find.byKey(const ValueKey('receipt_register_sign')), findsNothing);
      expect(find.byKey(const ValueKey('receipt_sign_pos')), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('receipt_scan')));
      await settle(t);
      expect(find.byKey(const ValueKey('receipt_preview')), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('receipt_send')));
      await settle(t);
      await settle(t);
      expect(sentTo, 'me@work.kr');
      expect(sentSubject, '영수증 2026.12.03');
      expect(sentPath, endsWith('.pdf'));
      final pdf = File(sentPath!).readAsBytesSync();
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    });
  });
}
