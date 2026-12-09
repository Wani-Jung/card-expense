import 'package:flutter/services.dart';

class RawSms {
  final String body;
  final DateTime receivedAt;

  /// (지난 문자 불러오기) 발신번호가 맞아서 찾은 문자인지. 진단에만 쓴다
  final bool bySender;
  RawSms(this.body, this.receivedAt, {this.bySender = false});
}

/// 문자함 불러오기 결과: 카드 승인·취소 후보 문자와 진단용 주소 형식.
/// 문자함 전체를 몇 건 봤는지는 받지도, 어디에 보여 주지도 않는다 (REQ-66 B).
class InboxScan {
  /// SMS·MMS·RCS 후보 저장소 모두 같은 조건: '승인'·'취소'가 있고 (발신번호 일치 또는 카드번호+승인·취소)
  final List<RawSms> items;

  /// 진단용: 찾은 문자의 저장소별 주소 형식 몇 개 ('sms: 15881600' 처럼)
  final List<String> addrSamples;
  const InboxScan(this.items, [this.addrSamples = const []]);
}

class PermStatus {
  /// 알림 접근(메시지 앱 알림 읽기). 이 앱은 상태바 알림을 띄우지 않으므로 알림 표시 권한은 없다.
  final bool listener;

  /// 문자 권한 (상태를 못 읽었으면 null).
  final bool? sms;

  /// 문자 권한을 영구 거부해서 다시 요청 창이 안 뜨는 상태 (앱 정보 화면에서 켜야 함)
  final bool smsBlocked;
  const PermStatus({this.listener = true, this.sms, this.smsBlocked = false});
}

/// MainActivity.kt 와 주고받는 채널.
class Native {
  static const _ch = MethodChannel('card_expense/native');

  static void setHandler(Future<void> Function(String method) handler) =>
      _ch.setMethodCallHandler((call) => handler(call.method));

  static Future<void> setSettings(String digits, String sender) =>
      _ch.invokeMethod('setSettings', {'digits': digits, 'sender': sender});

  static List<RawSms> _toRaw(List? list) => (list ?? [])
      .cast<Map>()
      .map((m) => RawSms(
            m['body'] as String,
            DateTime.fromMillisecondsSinceEpoch((m['ts'] as num).toInt()),
            bySender: m['bySender'] == true,
          ))
      .toList();

  /// 앱이 꺼져 있는 동안 알림 감지·SMS 리시버가 쌓아 둔 문자를 가져온다. 가져가면 비워진다.
  static Future<List<RawSms>> drainInbox() async =>
      _toRaw(await _ch.invokeListMethod<Map>('drainInbox'));

  /// 메시지 앱에서 공유받은 텍스트. 가져가면 비워진다.
  static Future<List<String>> takeShared() async =>
      await _ch.invokeListMethod<String>('takeShared') ?? [];

  /// 문자함(SMS + MMS + RCS 후보)에서 [from] 이상 [to] 미만 기간의 카드 승인·취소 후보 문자를 읽는다.
  static Future<InboxScan> readSmsInbox(DateTime from, DateTime to) async {
    final m = await _ch.invokeMapMethod<String, dynamic>(
          'readSmsInbox',
          {'from': from.millisecondsSinceEpoch, 'to': to.millisecondsSinceEpoch},
        ) ??
        {};
    return InboxScan(
      _toRaw(m['items'] as List?),
      ((m['addrSamples'] as List?) ?? const []).map((e) => '$e').toList(),
    );
  }

  static Future<PermStatus> permissionStatus() async {
    final m = await _ch.invokeMapMethod<String, bool>('permissionStatus') ?? {};
    return PermStatus(
      listener: m['listener'] ?? false,
      sms: m['sms'],
      smsBlocked: m['smsBlocked'] ?? false,
    );
  }

  /// 권한 설정 > '앱에서 사용' 스위치를 네이티브(알림 감지·SMS 수신)에 알린다
  static Future<void> setUsage({required bool listener, required bool sms}) =>
      _ch.invokeMethod('setUsage', {'listener': listener, 'sms': sms});

  static Future<void> requestSmsPermission() => _ch.invokeMethod('requestSmsPermission');
  static Future<void> openNotificationAccessSettings() =>
      _ch.invokeMethod('openNotificationAccessSettings');
  static Future<void> openAppSettings() => _ch.invokeMethod('openAppSettings');

  /// (스토어판 '버전 정보', REQ-64) Play 인앱 업데이트 확인: {status: available|latest|error, versionCode?}
  static Future<Map<String, dynamic>> playUpdateCheck() async =>
      await _ch.invokeMapMethod<String, dynamic>('playUpdateCheck') ?? const {'status': 'error'};

  /// Play 유연한 업데이트 시작. 못 하면 false
  static Future<bool> playUpdateStart() async => await _ch.invokeMethod<bool>('playUpdateStart') ?? false;

  /// Play 스토어 앱의 이 앱 페이지
  static Future<void> openPlayStore() => _ch.invokeMethod('openPlayStore');

  /// 미분류 알림: 미분류 내역의 미분류 시작 시각([times])·승인 일시([dates], 같은 순서, 이번 달·지난달 판정용)와
  /// 스위치를 네이티브에 넘긴다 (앱이 꺼져 있어도 판정하도록)
  static Future<void> syncReminder(List<int> times, {required List<int> dates, required bool enabled}) =>
      _ch.invokeMethod('syncReminder', {'times': times, 'dates': dates, 'enabled': enabled});

  /// 알림을 눌러 앱이 열렸으면 열 화면 ('unclassified'). 가져가면 비워진다.
  static Future<String?> takeOpenTarget() => _ch.invokeMethod<String>('takeOpenTarget');

  /// 시스템 알림 허용 여부
  static Future<bool> notificationsEnabled() async => await _ch.invokeMethod<bool>('notificationsEnabled') ?? true;

  /// 알림 권한 요청 (안드로이드 13 이상만 창이 뜬다). 결과 = 허용 여부
  static Future<bool> requestNotificationPermission() async =>
      await _ch.invokeMethod<bool>('requestNotificationPermission') ?? true;

  /// 앱 전용 캐시 폴더 (공유 이미지 임시 파일용, 저장소 권한 필요 없음). 못 받으면 null
  static Future<String?> cacheDir() async {
    try {
      return await _ch.invokeMethod<String>('cacheDir');
    } catch (_) {
      return null;
    }
  }

  /// 앱 전용 저장 폴더 (등록한 서명 이미지, 2.2.0). 못 받으면 null
  static Future<String?> filesDir() async {
    try {
      return await _ch.invokeMethod<String>('filesDir');
    } catch (_) {
      return null;
    }
  }

  /// 영수증 스캔 (2.2.0): Play 서비스 문서 스캐너(촬영 또는 갤러리 → 자동 자르기). JPEG 경로, 취소하면 null.
  /// 스캐너를 못 쓰는 폰이면 예외
  static Future<String?> scanReceipt() => _ch.invokeMethod<String>('scanReceipt');

  /// 만든 PDF 를 메일 앱으로 (받는 사람·제목·첨부 채움). 열었으면 true
  static Future<bool> sendReceiptMail({required String path, required String to, required String subject}) async =>
      await _ch.invokeMethod<bool>('sendReceiptMail', {'path': path, 'to': to, 'subject': subject}) ?? false;

  // ---- 부가기능 > 사진 줄여 보내기 (2.2.12) ----

  /// 갤러리에서 사진 여러 장 고르기. content uri 목록, 취소면 빈 목록
  static Future<List<String>> pickPhotos() async =>
      (await _ch.invokeMethod<List<Object?>>('pickPhotos'))?.whereType<String>().toList() ?? const [];

  /// 갤러리에서 '공유 → 사진 줄여 보내기'로 받은 사진 (가져가면 비움)
  static Future<List<String>> takeSharedPhotos() async =>
      (await _ch.invokeMethod<List<Object?>>('takeSharedPhotos'))?.whereType<String>().toList() ?? const [];

  /// 고른 사진을 긴 변 1280·품질 60 JPEG 로 (네이티브 [PhotoShrink]). 사진마다 map 하나, 실패는 'error'
  static Future<List<Map<String, Object?>>> shrinkPhotos(List<String> uris) async =>
      (await _ch.invokeMethod<List<Object?>>('shrinkPhotos', {'uris': uris}))
          ?.map((e) => Map<String, Object?>.from(e as Map))
          .toList() ??
      const [];

  /// '원본으로 보내기'로 바꾼 사진의 원본을 앱 캐시에 복사한 경로
  static Future<String?> copyOriginalPhoto(String uri, String base) =>
      _ch.invokeMethod<String>('copyOriginalPhoto', {'uri': uri, 'base': base});

  /// 사진 파일들을 ZIP 하나로 묶어 그 경로 (2.3.1)
  static Future<String?> zipPhotos(List<String> paths, String name) =>
      _ch.invokeMethod<String>('zipPhotos', {'paths': paths, 'name': name});

  /// 파일 여러 개를 메일 앱으로 (받는 사람·제목·본문·첨부). 열었으면 true
  static Future<bool> sendFilesMail({
    required List<String> paths,
    required String to,
    required String subject,
    String? body,
    String mime = 'image/*',
  }) async =>
      await _ch.invokeMethod<bool>(
          'sendFilesMail', {'paths': paths, 'to': to, 'subject': subject, 'body': body, 'mime': mime}) ??
      false;
}
