import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'budget.dart';
import 'quiz.dart';
import 'sms_parser.dart';
import 'vendor.dart';

/// 분류: null 이면 분류 대기.
const kCar = 'car';
const kOps = 'ops';
const kIgnored = 'ignored';

/// 무시 사유: 직접 무시(분류 대기·미분류의 [무시]) / 중복(확인 필요의 [하나 무시])
const kIgnoreManual = 'manual';
const kIgnoreDuplicate = 'duplicate';

/// 무시 사유: 취소로 상쇄 (확인 필요 > 승인 후 취소의 [확인했어요]). 원승인·취소 두 건이 함께
const kIgnoreOffset = 'offset';

class Expense {
  final String id;
  final int amount;
  final DateTime dateTime;
  final String merchant;
  final bool isCancel;
  final String raw;
  String? category;

  /// 무시한 이유 (category == kIgnored 일 때만). null 이면 '직접 무시'로 본다 (예전 데이터 포함).
  String? ignoreReason;

  /// '중복'으로 무시했을 때 남겨 둔 원본 내역 id
  String? dupOf;

  /// '취소로 상쇄'로 무시하기 전 카테고리. [되살리기] 하면 이걸로 돌린다.
  String? ignoredFrom;

  /// 미분류가 된 시각 (미분류 7일 알림). 지난 문자 불러오기·붙여넣기 등으로 넣은 때, 무시에서 되살린 때.
  /// null 이면 승인 일시부터 센다 (실시간으로 들어온 문자, 예전 데이터).
  DateTime? pendingSince;

  /// 미분류 기간을 세는 기준 시각
  DateTime get pendingFrom => pendingSince ?? dateTime;

  /// 날짜 이상(확인 필요 e): 들어온 그 시점에 한 번만 판정해 둔다 ('future' / 'old', 없으면 정상).
  /// 시간이 지났다고 나중에 다시 판정하지 않는다 (REQ-47). 필드가 없는 예전 데이터는 정상.
  String? dateIssue;

  Expense({
    required this.id,
    required this.amount,
    required this.dateTime,
    required this.merchant,
    required this.isCancel,
    required this.raw,
    this.category,
    this.ignoreReason,
    this.dupOf,
    this.ignoredFrom,
    this.pendingSince,
    this.dateIssue,
  });

  /// 확인 필요 > 중복 의심의 [하나 무시]로 무시한 건
  bool get ignoredAsDuplicate => category == kIgnored && ignoreReason == kIgnoreDuplicate;

  /// 승인 후 취소 묶음을 [확인했어요] 로 함께 무시한 건
  bool get ignoredAsOffset => category == kIgnored && ignoreReason == kIgnoreOffset;

  factory Expense.fromParsed(ParsedSms p) => Expense(
        id: p.id,
        amount: p.amount,
        dateTime: p.dateTime,
        merchant: p.merchant,
        isCancel: p.isCancel,
        raw: p.raw,
      );

  /// 합계에 더할 값. 승인취소는 음수.
  int get signedAmount => isCancel ? -amount : amount;

  bool inMonth(DateTime month) =>
      dateTime.year == month.year && dateTime.month == month.month;

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'dateTime': dateTime.toIso8601String(),
        'merchant': merchant,
        'isCancel': isCancel,
        'raw': raw,
        'category': category,
        if (ignoreReason != null) 'ignoreReason': ignoreReason,
        if (dupOf != null) 'dupOf': dupOf,
        if (ignoredFrom != null) 'ignoredFrom': ignoredFrom,
        if (pendingSince != null) 'pendingSince': pendingSince!.toIso8601String(),
        if (dateIssue != null) 'dateIssue': dateIssue,
      };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'] as String,
        amount: j['amount'] as int,
        dateTime: DateTime.parse(j['dateTime'] as String),
        merchant: j['merchant'] as String? ?? '',
        isCancel: j['isCancel'] as bool? ?? false,
        raw: j['raw'] as String? ?? '',
        category: j['category'] as String?,
        ignoreReason: j['ignoreReason'] as String?,
        dupOf: j['dupOf'] as String?,
        ignoredFrom: j['ignoredFrom'] as String?,
        pendingSince: j['pendingSince'] == null ? null : DateTime.parse(j['pendingSince'] as String),
        dateIssue: j['dateIssue'] as String?,
      );
}

/// v1.5.1 1회 정리: RCS JSON 본문 때문에 가맹점에 붙은 "\r\n", "}}}} 같은 찌꺼기를 지우고
/// 본문을 실제 텍스트로 바꾼다. 분류(차량비·운영비·대기·무시)는 그대로 둔다.
/// 정리 후 같은 승인 건(같은 id)이 둘 이상이면 하나만 남긴다 (분류된 것 > 대기 > 무시 순).
List<Expense> cleanupStoredItems(List<Expense> items) {
  int rank(String? c) => c == kCar || c == kOps ? 0 : (c == null ? 1 : 2);
  final byId = <String, Expense>{};
  for (final e in items) {
    // JSON·리터럴 줄바꿈이 든 본문만 다시 읽는다. 나머지는 가맹점만 정리
    // (예전 캡처 확인 화면에서 손으로 고친 금액·날짜를 덮어쓰지 않도록).
    final dirty = e.raw.trimLeft().startsWith('{') || e.raw.contains(r'\n') || e.raw.contains(r'\r');
    final raw = dirty ? normalizeBody(e.raw) : e.raw;
    // 원래 시각을 기준으로 다시 읽어서 연도는 그대로 유지한다
    final p = dirty ? parseSms(raw, cardDigits: '', receivedAt: e.dateTime, requireCard: false) : null;
    final fixed = Expense(
      id: p?.id ?? e.id,
      amount: p?.amount ?? e.amount,
      dateTime: p?.dateTime ?? e.dateTime,
      merchant: p?.merchant ?? cleanMerchant(e.merchant),
      isCancel: p?.isCancel ?? e.isCancel,
      raw: raw,
      category: e.category,
    );
    final prev = byId[fixed.id];
    if (prev == null || rank(fixed.category) < rank(prev.category)) byId[fixed.id] = fixed;
  }
  return byId.values.toList();
}

class Store {
  static const _kItems = 'expenses_v1';
  static const _kDigits = 'card_digits';
  static const _kSender = 'sender_number';
  static const _kBudgets = 'budgets_v1';
  static const _kUpdateChecked = 'update_checked_at';
  static const _kUpdateSkipped = 'update_skipped_tag';

  final SharedPreferences _prefs;
  Store._(this._prefs);

  static Future<Store> open() async => Store._(await SharedPreferences.getInstance());

  String? get cardDigits => _prefs.getString(_kDigits);
  String? get senderNumber => _prefs.getString(_kSender);

  /// 카드번호·발신번호 저장.
  Future<void> setSettings(String digits, String sender) async {
    await _prefs.setString(_kDigits, digits);
    await _prefs.setString(_kSender, sender);
  }

  /// v1.14 취소·재결제 1회 바로잡기를 했는지
  bool get cancelFixDone => _prefs.getBool('cancel_fix_v1') ?? false;
  Future<void> setCancelFixDone() => _prefs.setBool('cancel_fix_v1', true);

  /// 요약표 단위 (만원/천원/원, REQ-50). 기본 만원
  MoneyUnit get moneyUnit => MoneyUnit.byName(_prefs.getString('money_unit_v1'));
  Future<void> setMoneyUnit(MoneyUnit u) => _prefs.setString('money_unit_v1', u.name);

  /// 요약표 보기 기간 (1개월/홀짝/짝홀, REQ-54). 저장값이 없으면 1개월
  PeriodMode get periodMode =>
      PeriodMode.values.firstWhere((m) => m.name == _prefs.getString('period_mode_v1'), orElse: () => PeriodMode.single);
  Future<void> setPeriodMode(PeriodMode m) => _prefs.setString('period_mode_v1', m.name);

  /// 부가기능 버튼을 요약표 운영비 잔여 칸으로 옮겼는지 (2.3.10 이스터에그). 기본은 왼쪽 위
  bool get addonInTable => _prefs.getBool('addon_in_table_v1') ?? false;
  Future<void> setAddonInTable(bool v) => _prefs.setBool('addon_in_table_v1', v);

  /// 메뉴 > 내역 관리 '미분류 알림 받기'. 기본 켜짐
  bool get remindOn => _prefs.getBool('remind_unclassified_v1') ?? true;
  Future<void> setRemindOn(bool v) => _prefs.setBool('remind_unclassified_v1', v);

  /// 첫 실행 뒤 알림 권한을 물어봤는지 (한 번만 자동으로 묻는다)
  bool get notifAsked => _prefs.getBool('notif_asked_v1') ?? false;
  Future<void> setNotifAsked() => _prefs.setBool('notif_asked_v1', true);

  /// 문자함을 마지막으로 확인한 시점(2.1.7 앱 열 때 자동 확인 기준점). '지난 문자 불러오기'를 한 번도 안 했으면 null
  DateTime? get smsCheckedAt {
    final ms = _prefs.getInt('sms_checked_at_v1');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setSmsCheckedAt(DateTime t) => _prefs.setInt('sms_checked_at_v1', t.millisecondsSinceEpoch);

  /// '지난 문자 불러오기'(메뉴·처음 설정)를 한 번이라도 했는지 (2.1.7, 안 했으면 내역 부분에 불러오기 버튼을 보일 수 있음)
  /// 권한 설정 화면에서 휴대폰 설정으로 나간 시각 (2.1.7). 권한을 끄면 안드로이드가 앱을 종료시켜 다시 켜질 때 메인으로 가므로,
  /// 이게 남아 있으면(10분 안) 다시 권한 설정 화면을 연다. 정상으로 돌아오면 지운다
  DateTime? get permReturnAt {
    final ms = _prefs.getInt('perm_return_v1');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setPermReturn(bool on) =>
      on ? _prefs.setInt('perm_return_v1', DateTime.now().millisecondsSinceEpoch) : _prefs.remove('perm_return_v1');

  /// 첫 실행 뒤 문자 권한을 한 번 물어봤는지 (2.1.8: 처음 설정에서 불러오기를 건너뛰어도 한 번은 묻는다)
  bool get smsAsked => _prefs.getBool('sms_asked_v1') ?? false;
  Future<void> setSmsAsked() => _prefs.setBool('sms_asked_v1', true);

  bool get smsImported => _prefs.getBool('sms_imported_v1') ?? false;
  Future<void> setSmsImported() => _prefs.setBool('sms_imported_v1', true);


  /// 오늘의 안전 OX 저장 (같은 shared_preferences)
  QuizStore get quiz => QuizStore(_prefs);

  /// 실험실 퀴즈 등 따로 기록하는 기능용
  SharedPreferences get prefs => _prefs;

  static const _kVendors = 'vendor_book_v1';

  /// 업체 관리. 처음이면 기본 키워드가 들어간 상태로 시작한다.
  /// 기존 기기는 기본 키워드 세트가 새 버전이면 새 기본 키워드를 한 번 추가하고 저장한다.
  VendorBook loadVendors() {
    final s = _prefs.getString(_kVendors);
    if (s == null) return VendorBook.initial();
    final book = VendorBook.fromJson(jsonDecode(s) as Map<String, dynamic>);
    if (book.upgradeDefaults()) saveVendors(book);
    return book;
  }

  Future<void> saveVendors(VendorBook v) => _prefs.setString(_kVendors, jsonEncode(v.toJson()));

  Budgets loadBudgets() {
    final s = _prefs.getString(_kBudgets);
    return s == null ? Budgets({}) : Budgets.fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  Future<void> saveBudgets(Budgets b) => _prefs.setString(_kBudgets, jsonEncode(b.toJson()));

  /// 업데이트 자동 확인은 하루 한 번.
  DateTime? get updateCheckedAt {
    final ms = _prefs.getInt(_kUpdateChecked);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setUpdateCheckedAt(DateTime t) => _prefs.setInt(_kUpdateChecked, t.millisecondsSinceEpoch);

  /// '나중에'를 누른 버전. 자동 확인에서는 다시 띄우지 않는다.
  String? get updateSkippedTag => _prefs.getString(_kUpdateSkipped);
  Future<void> setUpdateSkippedTag(String tag) => _prefs.setString(_kUpdateSkipped, tag);

  static const _kCheckOk = 'check_ok_v1';
  static const _kCheckBannerClosed = 'check_banner_closed_v1';

  /// 확인 필요 내역에서 [이대로 맞아요] 한 키 (규칙|내역 id). 다시 표시하지 않는다.
  Set<String> get checkOk => (_prefs.getStringList(_kCheckOk) ?? const []).toSet();
  Future<void> addCheckOk(Iterable<String> keys) =>
      _prefs.setStringList(_kCheckOk, {...checkOk, ...keys}.toList());

  /// 메인 '확인이 필요한 내역' 줄을 닫을 때 있던 키. 이 밖의 새 건이 생기면 다시 보인다.
  Set<String> get checkBannerClosed => (_prefs.getStringList(_kCheckBannerClosed) ?? const []).toSet();
  Future<void> setCheckBannerClosed(Iterable<String> keys) =>
      _prefs.setStringList(_kCheckBannerClosed, keys.toList());

  static const _kCleanedV1 = 'merchant_cleanup_v1';

  List<Expense> loadItems() {
    final s = _prefs.getString(_kItems);
    if (s == null) return [];
    return (jsonDecode(s) as List)
        .map((e) => Expense.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// 앱 시작 시 1회: 저장된 내역의 가맹점·본문 찌꺼기 정리 ([cleanupStoredItems]).
  Future<void> migrate() async {
    if (_prefs.getBool(_kCleanedV1) ?? false) return;
    final items = loadItems();
    if (items.isNotEmpty) await saveItems(cleanupStoredItems(items));
    await _prefs.setBool(_kCleanedV1, true);
  }

  Future<void> saveItems(List<Expense> items) =>
      _prefs.setString(_kItems, jsonEncode(items.map((e) => e.toJson()).toList()));
}

String won(int n) {
  final neg = n < 0;
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${neg ? '-' : ''}$b원';
}

String two(int n) => n.toString().padLeft(2, '0');

String fmtDateTime(DateTime d) =>
    '${d.year}.${two(d.month)}.${two(d.day)} ${two(d.hour)}:${two(d.minute)}';

/// 짧은 일시 'MM.dd HH:mm' (메인 분류 대기 한 줄 카드)
String fmtShortDateTime(DateTime d) => '${two(d.month)}.${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
