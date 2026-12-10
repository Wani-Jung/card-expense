// 2.2.0 실험실 '영수증 서명 보내기' → 2.2.9 메뉴 > 결제내역 '결제 영수증 보내기'
import 'dart:io';
import 'dart:typed_data';

import 'package:card_expense/layout.dart';
import 'package:card_expense/receipt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('A4 배치', () {
    test('기본 자리: 서명이 영수증 바로 위, 오른쪽 끝 맞춤, 왼쪽 여백 작게', () {
      final l = receiptLayout(imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100);
      expect(l.receipt.left, kReceiptLeft);
      expect(l.receipt.left, lessThan(40));
      expect(l.sign.bottom, lessThanOrEqualTo(l.receipt.top));
      expect(l.sign.right, closeTo(l.receipt.right, 0.01));
      expect(l.receipt.bottom, lessThanOrEqualTo(kA4Height - kReceiptBottom + 0.01));
      expect(l.receipt.width, lessThanOrEqualTo(kReceiptMaxWidth + 0.01));
    });

    test('옮긴 자리: 영수증 오른쪽 위 기준, 페이지 밖으로는 안 나감 (2.2.5)', () {
      final base = receiptLayout(imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100);
      final moved = receiptLayout(
          imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100, signOffset: const Offset(-200, 300));
      expect(moved.receipt, base.receipt);
      expect(moved.sign.left, closeTo(base.receipt.right - 200, 0.01));
      expect(moved.sign.top, closeTo(base.receipt.top + 300, 0.01));
      expect(signOffsetOf(moved.receipt, moved.sign), const Offset(-200, 300));
      final out = receiptLayout(
          imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100, signOffset: const Offset(5000, 5000));
      expect(out.sign.right, closeTo(kA4Width, 0.01));
      expect(out.sign.bottom, closeTo(kA4Height, 0.01));
    });

    test('서명 배율 (2.2.6): 크기만 바뀌고 영수증은 그대로, 기본 자리는 영수증 바로 위', () {
      final base = receiptLayout(imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100);
      final big = receiptLayout(imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100, signScale: 1.5);
      expect(big.receipt, base.receipt);
      expect(big.sign.width, closeTo(base.sign.width * 1.5, 0.01));
      expect(big.sign.bottom, closeTo(base.receipt.top - kSignGap, 0.01));
      expect(big.sign.top, greaterThanOrEqualTo(0));
      final tiny = receiptLayout(imageWidth: 600, imageHeight: 1500, signWidth: 300, signHeight: 100, signScale: 0.1);
      expect(tiny.sign.width, closeTo(base.sign.width * kSignScaleMin, 0.01));
    });

    test('서명 크기: 폭 150, 길쭉하면 높이 60 에 맞춤', () {
      final wide = receiptLayout(imageWidth: 600, imageHeight: 900, signWidth: 600, signHeight: 100);
      expect(wide.sign.width, closeTo(kSignWidth, 0.01));
      final tall = receiptLayout(imageWidth: 600, imageHeight: 900, signWidth: 100, signHeight: 100);
      expect(tall.sign.height, closeTo(kSignMaxHeight, 0.01));
    });

    test('가로로 넓은 사진도 페이지 안', () {
      final l = receiptLayout(imageWidth: 3000, imageHeight: 500, signWidth: 300, signHeight: 100);
      expect(l.receipt.right, lessThanOrEqualTo(kA4Width - kReceiptRight + 0.01));
    });
  });

  test('지우개: 둘레 점을 빼고 끊긴 곳에서 획을 나눈다 (2.2.7)', () {
    final line = [for (var x = 0.0; x <= 100; x += 10) Offset(x, 0)];
    final out = eraseStrokes([line], const Offset(50, 0), 12);
    expect(out.length, 2);
    expect(out[0].last.dx, lessThan(40));
    expect(out[1].first.dx, greaterThan(60));
    expect(eraseStrokes([line], const Offset(50, 500), 12).single.length, line.length);
  });

  test('스캐너 오류 안내 (2.2.2)', () {
    expect(scanErrorText('MODULE_DOWNLOADING', 'x'), contains('내려받는 중'));
    expect(scanErrorText('SCAN_FAILED', 'boom'), '영수증 스캐너를 열 수 없습니다\n(boom)');
    expect(scanErrorText('SCAN_FAILED', 'a' * 300).length, lessThan(200));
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
    expect(s.signOffset, isNull);
    await s.setMail('x@y.kr');
    await s.setSignOffset(const Offset(-10, 20));
    expect(s.mail, 'x@y.kr');
    expect(s.signOffset, const Offset(-10, 20));
    expect(s.signScale, 1);
    await s.setSignScale(1.4);
    expect(s.signScale, 1.4);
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

    testWidgets('서명이 없어도 영수증 찍기가 먼저, 찍은 뒤에 서명 등록', (t) async {
      final bytes = await png(t);
      final shot = File('${tmp.path}/scan.png')..writeAsBytesSync(bytes);
      SharedPreferences.setMockInitialValues({});
      final store = ReceiptStore(await SharedPreferences.getInstance());
      await t.pumpWidget(MaterialApp(
        home: ReceiptScreen(
          store: store,
          filesDir: () async => tmp.path,
          cacheDir: () async => tmp.path,
          scan: () async => shot.path,
        ),
      ));
      await settle(t);
      expect(find.text(kReceiptTitle), findsOneWidget);
      expect(find.text('영수증 찍기 · 사진 고르기'), findsOneWidget);
      expect(find.byKey(const ValueKey('receipt_register_sign')), findsNothing);
      expect(find.byKey(const ValueKey('receipt_send')), findsNothing);

      await t.tap(find.byKey(const ValueKey('receipt_scan')));
      await settle(t);
      expect(find.text('서명 자리'), findsOneWidget);
      expect(find.byKey(const ValueKey('receipt_register_sign')), findsOneWidget);
      expect(find.byKey(const ValueKey('receipt_send')), findsNothing);
      expect(find.text('다시 찍기'), findsOneWidget);
    });

    testWidgets('서명 있음 → 찍기 → 메일 앱으로 PDF', (t) async {
      final bytes = await png(t);
      File('${tmp.path}/$kSignFile').writeAsBytesSync(bytes);
      final shot = File('${tmp.path}/scan.png')..writeAsBytesSync(bytes);
      SharedPreferences.setMockInitialValues({'receipt_mail_v1': 'me@work.kr'});
      final store = ReceiptStore(await SharedPreferences.getInstance());
      String? sentPath, sentTo, sentSubject;
      await t.pumpWidget(MaterialApp(
        home: Builder(builder: (c) => Scaffold(body: TextButton(
          onPressed: () => Navigator.of(c).push(PageRouteBuilder(transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero, pageBuilder: (_, _, _) => ReceiptScreen(
          store: store,
          filesDir: () async => tmp.path,
          cacheDir: () async => tmp.path,
          scan: () async => shot.path,
          now: () => DateTime(2026, 12, 3, 9),
          sendMail: ({required paths, required to, required subject, body}) async {
            sentPath = paths.single;
            sentTo = to;
            sentSubject = subject;
            return true;
          },
        ))),
          child: const Text('lab'),
        ))),
      ));
      await t.tap(find.text('lab'));
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(find.byKey(const ValueKey('receipt_send')), findsNothing);
      // 2.3.4: 받는 메일은 맨 위 칸(기본값 = 마지막에 보낸 주소), 빈 미리보기를 눌러도 찍기 안 열림
      expect(mailField(t).controller!.text, 'me@work.kr');
      expect(t.getTopLeft(find.byKey(const ValueKey('mail_field'))).dy,
          lessThan(t.getTopLeft(find.byKey(const ValueKey('receipt_preview'))).dy));
      expect(find.text(kReceiptEmptyText), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('receipt_preview')));
      await settle(t);
      expect(find.text(kReceiptEmptyText), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('receipt_scan')));
      await settle(t);
      expect(find.byKey(const ValueKey('receipt_register_sign')), findsNothing);
      expect(find.text('서명 자리'), findsNothing);

      // 서명을 끌어 아래로 옮기면 자리가 저장된다 (목록은 안 움직임)
      expect(find.text(keepWords('서명을 손가락으로 끌어서 원하는 곳에 옮길 수 있습니다')), findsOneWidget);
      final before = t.getRect(find.byKey(const ValueKey('receipt_sign')));
      await t.drag(find.byKey(const ValueKey('receipt_sign')), const Offset(-30, 80));
      await t.pump();
      final after = t.getRect(find.byKey(const ValueKey('receipt_sign')));
      expect(after.top, greaterThan(before.top + 40));
      expect(after.left, lessThan(before.left - 10));
      expect(store.signOffset, isNotNull);
      expect(store.signOffset!.dy, greaterThan(0));

      // [+] 로 서명 크게 → 크기 저장, 가운데는 그대로
      final c0 = t.getRect(find.byKey(const ValueKey('receipt_sign')));
      await t.tap(find.byKey(const ValueKey('sign_bigger')));
      await t.pump();
      final c1 = t.getRect(find.byKey(const ValueKey('receipt_sign')));
      expect(c1.width, greaterThan(c0.width));
      expect((c1.center - c0.center).distance, lessThan(1.5));
      expect(store.signScale, closeTo(1.1, 0.001));

      await t.tap(find.byKey(const ValueKey('receipt_send')));
      await t.pumpAndSettle();
      // 2.3.8: 다음 영수증이 있는지 묻는다 → 바로 보내기
      expect(find.text('다음 영수증도 있나요?'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('receipt_send_now')));
      await settle(t);
      await settle(t);
      expect(sentTo, 'me@work.kr');
      expect(sentSubject, '[공감카드 관리] 영수증 2026.12.03');
      expect(sentPath, endsWith('.pdf'));
      final pdf = File(sentPath!).readAsBytesSync();
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
      // 메일 앱으로 넘긴 뒤엔 영수증 화면이 닫히고 실험실로 (2.2.7)
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(ReceiptScreen), findsNothing);
      expect(find.text('lab'), findsOneWidget);
    });

    testWidgets('서명 등록 칸: 정사각형 + 예시 (2.2.5)', (t) async {
      await t.pumpWidget(const MaterialApp(home: SignatureScreen()));
      final pad = t.getSize(find.byKey(const ValueKey('sign_pad')));
      expect(pad.width, closeTo(pad.height, 1));
      expect(find.text('(예: 한★공 홍길동)'), findsOneWidget);
      // 예시는 안내 문장 바로 아래, 흰 칸보다 위 (2.2.6)
      final ex = t.getRect(find.byKey(const ValueKey('sign_example')));
      expect(ex.bottom, lessThan(t.getRect(find.byKey(const ValueKey('sign_pad'))).top));

      // 쓰기 → 지우개로 지우기 → 되돌리기 (2.2.7)
      final box = t.getRect(find.byKey(const ValueKey('sign_pad')));
      final undo = find.byKey(const ValueKey('sign_undo'));
      TextButton btn(Finder f) => t.widget<TextButton>(f);
      expect(btn(undo).onPressed, isNull);
      await t.dragFrom(box.center - const Offset(80, 0), const Offset(160, 0));
      await t.pump();
      expect(btn(undo).onPressed, isNotNull);
      final save = find.widgetWithText(FilledButton, '저장');
      expect(t.widget<FilledButton>(save).onPressed, isNotNull);
      await t.tap(find.byKey(const ValueKey('sign_eraser')));
      await t.pump();
      for (final dx in <double>[-80, -40, 0, 40, 80]) {
        await t.dragFrom(box.center + Offset(dx, -30), const Offset(0, 60));
        await t.pump();
      }
      expect(t.widget<FilledButton>(save).onPressed, isNull); // 다 지워짐
      await t.tap(undo);
      await t.pump();
      expect(t.widget<FilledButton>(save).onPressed, isNotNull); // 한 번 되돌리면 일부 살아남
      expect(find.text(keepWords('아래 흰 칸에 영수증에 쓰던 서명을 써 주십시오.')), findsOneWidget);
    });
  });
}

TextField mailField(WidgetTester t) => t.widget<TextField>(find.byKey(const ValueKey('mail_field')));
