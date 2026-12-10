import 'dart:io';

import 'package:card_expense/layout.dart';
import 'package:card_expense/mail_field.dart';
import 'package:card_expense/photo_send.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2.2.12 부가기능 > 사진 줄여 보내기 (예전 예전 사진 앱 이관)
void main() {
  group('용량·문구', () {
    test('용량 글자: B / KB 소수1 / MB 소수2', () {
      expect(fmtBytes(512), '512 B');
      expect(fmtBytes(1536), '1.5 KB');
      expect(fmtBytes(4 * 1024 * 1024 + 123 * 1024), '4.12 MB');
    });

    PhotoItem item(String name, int orig, int size, {bool fallback = false, bool original = false}) => PhotoItem(
          uri: 'content://x/$name',
          path: '/c/$name',
          name: name,
          base: name,
          origSize: orig,
          size: size,
          fallback: fallback,
        )..useOriginal = original;

    test('보낼 용량: 줄인 것 / 원본 / 줄이지 못한 것', () {
      expect(item('a', 4000, 500).sendSize, 500);
      expect(item('a', 4000, 500, original: true).sendSize, 4000);
      expect(item('a', 3000, 3000, fallback: true).sendSize, 3000);
      // 폴백은 '원본'이 아니라 '미압축' 뱃지 (폴백을 먼저 본다)
      expect(item('a', 3000, 3000, fallback: true).canToggle, isFalse);
    });

    test('18MB 나누기: 순서대로 담다가 넘으면 새 통, 큰 한 장은 혼자', () {
      const mb = 1024 * 1024;
      final a = item('a', 10 * mb, 10 * mb), b = item('b', 7 * mb, 7 * mb), c = item('c', 2 * mb, 2 * mb);
      final big = item('big', 30 * mb, 30 * mb, fallback: true), d = item('d', 1 * mb, 1 * mb);
      expect(planMails([a, b]).map((m) => m.length), [2]); // 17MB 한 통
      expect(planMails([a, b, c]).map((m) => m.length), [2, 1]); // 19MB → 나눔
      expect(planMails([d, big, d]).map((m) => m.length), [1, 1, 1]);
      expect(planMails([]), isEmpty);
      expect(photoMailSubject(DateTime(2026, 12, 9), 2, part: 1, parts: 2), '사진 2026.12.09 (2장, 1/2)');
    });

    test('메일 본문 요약', () {
      final items = [
        item('scaled_1.jpg', 4 * 1024 * 1024, 512 * 1024),
        item('scaled_2.jpg', 4 * 1024 * 1024, 512 * 1024, original: true),
        item('raw_3.heic', 2 * 1024 * 1024, 2 * 1024 * 1024, fallback: true),
      ];
      final body = photoMailBody(items, ['scaled_1.jpg', 'original_2.jpg', 'raw_3.heic']);
      expect(body, contains('- 사진: 3장'));
      expect(body, contains('- 원본 용량: 10.00 MB'));
      expect(body, contains('- 보내는 용량: 6.50 MB'));
      expect(body, contains('· scaled_1.jpg : 4.00 MB → 512.0 KB'));
      expect(body, contains('· original_2.jpg : 4.00 MB (원본)'));
      expect(body, contains('· raw_3.heic : 2.00 MB (줄이지 못함)'));
      expect(photoMailSubject(DateTime(2026, 12, 9), 3), '사진 2026.12.09 (3장)');
    });
  });

  group('화면', () {
    late Directory tmp;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('photo_send');
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    Future<({List<Map<String, Object?>> sent, List<String> copied})> pump(
      WidgetTester tester, {
      Map<String, Object> prefs = const {},
      List<Map<String, Object?>>? shrinkResult,
      List<String> initialUris = const [],
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      // 폰 크기 (2.3.4 메일 칸이 위에 생겨 기본 800×600 에선 보내기 버튼이 화면 밖)
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final p = await SharedPreferences.getInstance();
      final sent = <Map<String, Object?>>[];
      final copied = <String>[];
      final f1 = File('${tmp.path}/scaled_1.jpg')..writeAsBytesSync([1, 2, 3]);
      final f2 = File('${tmp.path}/raw_2.heic')..writeAsBytesSync([1, 2, 3]);
      await tester.pumpWidget(MaterialApp(
        home: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute(
            builder: (_) => PhotoSendScreen(
              store: PhotoStore(p),
              pick: () async => ['content://a', 'content://b', 'content://c'],
              shrink: (uris) async =>
                  shrinkResult ??
                  [
                    {'uri': 'content://a', 'path': f1.path, 'name': 'scaled_1.jpg', 'base': '1', 'origSize': 4000000, 'size': 400000, 'fallback': false},
                    {'uri': 'content://b', 'path': f2.path, 'name': 'raw_2.heic', 'base': '2', 'origSize': 2000000, 'size': 2000000, 'fallback': true},
                    {'uri': 'content://c', 'error': 'decode'},
                  ],
              copyOriginal: (uri, base) async {
                copied.add(uri);
                return '${tmp.path}/original_$base.jpg';
              },
              sendMail: ({required paths, required to, required subject, body, mime = 'image/*'}) async {
                sent.add({'paths': paths, 'to': to, 'subject': subject, 'body': body, 'mime': mime});
                return true;
              },
              zip: (paths, name) async {
                copied.add('zip:${paths.length}');
                return '${tmp.path}/$name';
              },
              now: () => DateTime(2026, 12, 9),
              initialUris: initialUris,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return (sent: sent, copied: copied);
    }

    testWidgets('제목은 좁은 폰·큰 글씨에서도 잘리지 않고 한 줄 (2.3.6)', (tester) async {
      await pump(tester);
      // 좁은 폰(320dp) + 글자 크기 1.3배
      tester.view.physicalSize = const Size(960, 2000);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final title = find.text(kPhotoSendTitle);
      expect(title, findsOneWidget);
      // 제목이 앱바 안(뒤로 버튼 오른쪽~화면 끝)에 다 들어감
      expect(tester.getTopRight(title).dx, lessThanOrEqualTo(320));
      expect(find.ancestor(of: title, matching: find.byType(FittedBox)), findsOneWidget);
    });

    testWidgets('고르면 썸네일·요약·뱃지, 실패 장수 표시', (tester) async {
      await pump(tester);
      expect(find.text(kPhotoEmptyText), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('photo_pick')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('photo_thumb_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('photo_thumb_1')), findsOneWidget);
      expect(find.text('총 2장'), findsOneWidget);
      expect(find.text('미압축'), findsOneWidget);
      expect(find.text(keepWords('1장은 줄이지 못해 원본 크기로 담았습니다')), findsOneWidget);
      expect(find.text(keepWords('1장은 불러오지 못했습니다')), findsOneWidget);
    });

    testWidgets('썸네일 → 원본으로 바꾸고 보내기: 원본 복사본을 첨부, 받는 메일은 영수증 주소', (tester) async {
      final r = await pump(tester, prefs: {'receipt_mail_v1': 'me@company.com'});
      await tester.tap(find.byKey(const ValueKey('photo_pick')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('photo_thumb_0')));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('photo_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('줄여서 보내기'), findsOneWidget);
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();
      expect(find.text('원본'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('photo_send')));
      await tester.pumpAndSettle();
      expect(r.copied, ['content://a']);
      expect(r.sent, hasLength(1));
      expect(r.sent.single['to'], 'me@company.com');
      expect(r.sent.single['subject'], '사진 2026.12.09 (2장)');
      expect((r.sent.single['paths'] as List).map((p) => (p as String).split(RegExp(r'[\\/]')).last),
          ['original_1.jpg', 'raw_2.heic']);
      expect(find.text('메일 앱으로 넘겼습니다'), findsOneWidget);
    });

    testWidgets('미압축 사진은 원본 전환 버튼 없음, [빼기]로 빼기', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('photo_pick')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('photo_thumb_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('photo_toggle')), findsNothing);
      expect(find.textContaining('원본 그대로 보냅니다'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('photo_remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();
      expect(find.text('총 1장'), findsOneWidget);
    });

    testWidgets('18MB 넘으면 나눠서: 한 통씩 넘기고 남은 사진으로 다음 통', (tester) async {
      const mb = 1024 * 1024;
      final f = File('${tmp.path}/s.jpg')..writeAsBytesSync([1]);
      Map<String, Object?> m(String id, int size) =>
          {'uri': 'content://$id', 'path': f.path, 'name': 'scaled_$id.jpg', 'base': id, 'origSize': size, 'size': size, 'fallback': false};
      final r = await pump(tester,
          prefs: {'photo_mail_v1': 'me@company.com'}, shrinkResult: [m('1', 10 * mb), m('2', 7 * mb), m('3', 5 * mb)]);
      await tester.tap(find.byKey(const ValueKey('photo_pick')));
      await tester.pumpAndSettle();
      expect(find.text(keepWords('18MB가 넘어 메일 2통으로 나눠 보냅니다')), findsOneWidget);
      expect(find.text('메일로 보내기 (1/2)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('photo_send')));
      await tester.pumpAndSettle();
      expect(r.sent.single['subject'], '사진 2026.12.09 (2장, 1/2)');
      expect(find.text('총 1장'), findsOneWidget); // 넘긴 2장은 빠짐, 화면은 그대로
      expect(find.text('메일로 보내기 (2/2)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('photo_send')));
      await tester.pumpAndSettle();
      expect(r.sent.last['subject'], '사진 2026.12.09 (1장, 2/2)');
      expect(find.text('2통을 모두 메일 앱으로 넘겼습니다'), findsOneWidget);
    });

    testWidgets('갤러리에서 공유받아 열면 고르기 없이 바로 줄여 담는다', (tester) async {
      await pump(tester, initialUris: ['content://a', 'content://b', 'content://c']);
      expect(find.byKey(const ValueKey('photo_thumb_0')), findsOneWidget);
      expect(find.text('총 2장'), findsOneWidget);
    });

    testWidgets('ZIP 스위치를 켜면 2장 이상은 압축파일 하나로, 선택은 저장', (tester) async {
      final r = await pump(tester, prefs: {'receipt_mail_v1': 'me@company.com'});
      await tester.tap(find.byKey(const ValueKey('photo_pick')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('photo_zip')));
      await tester.tap(find.byKey(const ValueKey('photo_zip')));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('photo_zip_v1'), isTrue);
      expect(find.text('사진이 1장이면 그대로 보냅니다'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('photo_send')));
      await tester.tap(find.byKey(const ValueKey('photo_send')));
      await tester.pumpAndSettle();
      expect(r.copied, ['zip:2']);
      expect(r.sent.single['paths'], ['${tmp.path}/photos_20261209.zip']);
      expect(r.sent.single['mime'], 'application/zip');
      expect(r.sent.single['body'] as String, contains('- 압축파일: photos_20261209.zip 하나로 묶음'));
      expect(photoZipName(DateTime(2026, 12, 9), part: 2, parts: 3), 'photos_20261209_2.zip');
    });

    testWidgets('ZIP 이 켜져 있어도 1장이면 사진 그대로', (tester) async {
      final r = await pump(tester, prefs: {'receipt_mail_v1': 'me@company.com', 'photo_zip_v1': true}, initialUris: ['content://a']);
      // 기본 shrink 결과(2장)에서 한 장 빼기
      await tester.tap(find.byKey(const ValueKey('photo_thumb_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('빼기'));
      await tester.pumpAndSettle();
      if (find.text('닫기').evaluate().isNotEmpty) {
        await tester.tap(find.text('닫기'));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byKey(const ValueKey('photo_send')));
      await tester.tap(find.byKey(const ValueKey('photo_send')));
      await tester.pumpAndSettle();
      expect(r.copied, isEmpty);
      expect(r.sent.single['mime'], 'image/*');
    });

    testWidgets('받는 메일은 맨 위 칸: 비었으면 안내만, 넣고 보내면 다음엔 기본값·최근 목록', (tester) async {
      final r = await pump(tester);
      // 빈 칸을 눌러도 고르기는 안 열림 (2.3.4)
      await tester.tap(find.text(kPhotoEmptyText));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('photo_thumb_0')), findsNothing);
      // 메일 칸이 맨 위, 찍기·고르기 버튼은 빈 칸 아래 (2.3.5)
      expect(tester.getTopLeft(find.byKey(const ValueKey('mail_field'))).dy,
          lessThan(tester.getTopLeft(find.text(kPhotoEmptyText)).dy));
      expect(tester.getTopLeft(find.text(kPhotoEmptyText)).dy,
          lessThan(tester.getTopLeft(find.byKey(const ValueKey('photo_pick'))).dy));
      expect(find.text('사진 찍기 · 고르기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('photo_pick')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('photo_send')));
      await tester.tap(find.byKey(const ValueKey('photo_send')));
      await tester.pumpAndSettle();
      expect(r.sent, isEmpty);
      expect(find.text('맨 위에 받는 메일 주소를 넣어 주십시오'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('mail_field')), 'a@b.kr');
      await tester.ensureVisible(find.byKey(const ValueKey('photo_send')));
      await tester.tap(find.byKey(const ValueKey('photo_send')));
      await tester.pumpAndSettle();
      expect(r.sent.single['to'], 'a@b.kr');
      final prefs = await SharedPreferences.getInstance();
      expect(PhotoStore(prefs).mail, 'a@b.kr');
      expect(recentMails(prefs), ['a@b.kr']);
    });

    testWidgets('최근 보낸 주소 ▾ 로 고르고, X 로 목록에서 지우기', (tester) async {
      await pump(tester, prefs: {
        'photo_mail_v1': 'b@b.kr',
        kRecentMailKey: ['b@b.kr', 'a@a.kr'],
      });
      expect(find.text('b@b.kr'), findsOneWidget); // 기본값 = 마지막에 보낸 주소
      await tester.tap(find.byKey(const ValueKey('mail_recent')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('a@a.kr'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('mail_field'))).controller!.text, 'a@a.kr');
      await tester.tap(find.byKey(const ValueKey('mail_recent')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mail_forget_b@b.kr')));
      await tester.pumpAndSettle();
      expect(recentMails(await SharedPreferences.getInstance()), ['a@a.kr']);
    });
  });
}
