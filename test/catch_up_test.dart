import 'dart:io';

import 'package:card_expense/expense.dart';
import 'package:card_expense/import_screen.dart';
import 'package:card_expense/sms_parser.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2.1.7 앱 열 때 자동 확인: 알림 감지가 끊겨 놓친 문자를, 마지막으로 문자함을 확인한 때부터 다시 훑어 채운다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String sms(int won, String day, String shop) => '[Web발신] NH기업0000승인 공용카드 $won원 체크 $day 12:00 $shop';
  Map<String, Object> item(String body, DateTime at) =>
      {'body': body, 'ts': at.millisecondsSinceEpoch, 'bySender': true};
  void mockInbox(List<Map<String, Object>> items) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('card_expense/native'),
      (call) async => call.method == 'readSmsInbox' ? {'items': items, 'addrSamples': <String>[]} : null,
    );
  }

  test('기준점: 읽은 끝과 지금 중 이른 쪽, 예전 기준점보다 뒤로 안 감', () {
    final now = DateTime(2026, 12, 10, 9);
    // 불러오기 기간이 오늘까지면 끝(내일 0시)보다 지금이 이르다
    expect(catchUpMarkAfter(null, DateTime(2026, 12, 11), now), now);
    // 옛 기간(3월까지)만 불러오면 그 끝이 기준점
    expect(catchUpMarkAfter(null, DateTime(2026, 4, 1), now), DateTime(2026, 4, 1));
    // 이미 더 최근까지 확인했으면 그대로
    expect(catchUpMarkAfter(DateTime(2026, 12, 5), DateTime(2026, 4, 1), now), DateTime(2026, 12, 5));
  });

  test('읽는 기간: 기준점 날짜 0시(그날 포함) ~ 지금, 기간 제한 없음', () {
    final r = catchUpRange(DateTime(2026, 12, 1, 18, 30), DateTime(2026, 12, 10, 9));
    expect(r.start, DateTime(2026, 12, 1));
    expect(r.end.isAfter(DateTime(2026, 12, 10, 9)), isTrue);
    // 몇 달 꺼져 있어도 처음부터 끝까지
    expect(catchUpRange(DateTime(2026, 3, 2, 10), DateTime(2026, 12, 10)).start, DateTime(2026, 3, 2));
  });

  test('불러오기를 한 번도 안 했거나, 문자 권한이 꺼져 있으면 안 함', () {
    final mark = DateTime(2026, 12, 1);
    expect(catchUpAllowed(mark: mark, smsGranted: true, digits: '0000'), isTrue);
    expect(catchUpAllowed(mark: null, smsGranted: true, digits: '0000'), isFalse);
    expect(catchUpAllowed(mark: mark, smsGranted: false, digits: '0000'), isFalse);
    expect(catchUpAllowed(mark: mark, smsGranted: null, digits: '0000'), isFalse);
    expect(catchUpAllowed(mark: mark, smsGranted: true, digits: ''), isFalse);
  });

  test('12/1 확인 → 12/2 결제(감지 못함) → 12/10 열면 12/2 건이 들어오고, 무시했던 건·이미 있는 건은 그대로', () async {
    final ignored = parseSms(sms(7000, '12/03', 'II카페'), cardDigits: '0000', receivedAt: DateTime(2026, 12, 3, 12))!;
    final kept = parseSms(sms(8000, '12/04', 'KK식당'), cardDigits: '0000', receivedAt: DateTime(2026, 12, 4, 12))!;
    final existing = <String, Expense>{
      ignored.id: Expense.fromParsed(ignored)..category = kIgnored,
      kept.id: Expense.fromParsed(kept)..category = kCar,
    };
    mockInbox([
      item(sms(50000, '12/02', 'OO주유소'), DateTime(2026, 12, 2, 12)),
      item(sms(7000, '12/03', 'II카페'), DateTime(2026, 12, 3, 12)),
      item(sms(8000, '12/04', 'KK식당'), DateTime(2026, 12, 4, 12)),
    ]);
    final r = catchUpRange(DateTime(2026, 12, 1, 18), DateTime(2026, 12, 10, 9));
    final p = await previewImportRange(r.start, r.end, digits: '0000', existing: existing);
    expect(p.report.fresh.map((e) => e.merchant), ['OO주유소']);
    expect(p.report.ignoredHits, hasLength(1)); // 넣지 않는다 (main 은 fresh 만 넣음)
    expect(p.end, r.end);
  });

  test('메인: 앱 열 때(설정에서 돌아올 때 포함)·권한 바뀐 뒤 자동 확인, 불러오기 뒤 기준점 저장, fresh 만 넣음', () {
    // 줄바꿈이 CRLF 로 바뀌어 있어도(윈도 체크아웃) 같게
    final main = File('lib/main.dart').readAsStringSync().replaceAll('\r\n', '\n');
    final resume = main.substring(main.indexOf('Future<void> _onResume()'));
    expect(resume.substring(0, resume.indexOf('}')), contains('_catchUpInbox()'));
    expect(main, contains("if (method == 'permissionsChanged') {"));
    expect(RegExp(r'_catchUpInbox\(\)').allMatches(main).length, greaterThanOrEqualTo(2));
    expect(RegExp(r'setSmsCheckedAt\(catchUpMarkAfter').allMatches(main).length, 3); // 처음 설정·메뉴 불러오기·자동 확인
    final body = main.substring(main.indexOf('Future<int> _catchUpInbox('));
    final fn = body.substring(0, body.indexOf('\n  }\n'));
    expect(fn, contains('_addParsed(p.report.fresh, fromStore: true)'));
    expect(fn.contains('ignoredHits'), isFalse); // 되살리기 창 없음
  });

  test('새로고침: 문자 권한 꺼짐 → 권한 팝업(아무것도 안 가져옴) / 불러오기 안 했음 → 불러오기 팝업 / 그 밖엔 마지막 확인 이후 전부', () {
    final main = File('lib/main.dart').readAsStringSync().replaceAll('\r\n', '\n');
    expect(RegExp(r'onRefresh: _pullRefresh').allMatches(main).length, 2);
    expect(main.contains('onRefresh: _onResume'), isFalse);
    final body = main.substring(main.indexOf('Future<void> _pullRefresh()'));
    final fn = body.substring(0, body.indexOf('\n  }\n'));
    expect(fn, contains('_catchUpInbox(quiet: true)'));
    expect(fn, contains('kRefreshNeedImportTitle'));
    expect(fn.contains('refreshRange'), isFalse); // 보고 있는 달만 읽는 안은 철회
    expect(fn, contains("if (_perms.sms != true"));
    expect(fn, contains('smsCheckedAt == null')); // 기준점 없으면 팝업
    expect(fn, contains('kRefreshNeedSmsTitle'));
    // 권한이 꺼져 있으면 알림 감지로 쌓인 것도 안 가져옴: 권한 확인이 _drain 보다 먼저, 팝업 뒤 return
    expect(fn.indexOf('_perms.sms != true'), lessThan(fn.indexOf('_drain()')));
    expect(kRefreshNeedImportBody, contains('이후의 카드 문자를 찾아 채웁니다'));
    expect(fn, contains('kRefreshNothing'));
  });

  test('기준점이 없으면 저장된 내역의 가장 최근 결제 일시로, 내역이 없으면 없음(앱 열 때 아무것도 안 함)', () {
    expect(seedMarkFrom([DateTime(2026, 11, 3), DateTime(2026, 11, 28, 18), DateTime(2026, 10, 1)]), DateTime(2026, 11, 28, 18));
    expect(seedMarkFrom(const []), isNull);
    final main = File('lib/main.dart').readAsStringSync().replaceAll('\r\n', '\n');
    final body = main.substring(main.indexOf('Future<int> _catchUpInbox('));
    expect(body.substring(0, 200), contains('await _seedMark();'));
  });
}
