import 'dart:async';
import 'dart:io';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_update.dart';
import 'budget.dart';
import 'cancel_link.dart';
import 'category_badge.dart';
import 'check.dart';
import 'expense.dart';
import 'flavor.dart';
import 'ignored_screen.dart';
import 'disclosure.dart';
import 'import_screen.dart';
import 'ingest.dart';
import 'addon_sheet.dart';
import 'feature_notice.dart';
import 'photo_send.dart';
import 'lab_screen.dart';
import 'layout.dart';
import 'menu_screen.dart';
import 'money_input.dart';
import 'native.dart';
import 'notice_dialog.dart';
import 'onboarding_screen.dart';
import 'paste_screen.dart';
import 'permission_screen.dart';
import 'quiz.dart';
import 'quiz_screens.dart';
import 'receipt.dart';
import 'quiz_sheet.dart';
import 'review_screens.dart';
import 'demo.dart';
import 'rural_quiz.dart';
import 'rural_quiz_screens.dart';
import 'sms_parser.dart';
import 'snack.dart';
import 'update_check.dart';
import 'vendor.dart';
import 'vendor_screen.dart';

const kOverBg = Color(0xFFFFEBEE);
const kOverText = Color(0xFFC62828);
const kText = Color(0xFF1F1F1F);
const kSubText = Color(0xFF5F6368);

const kLine = Color(0xFFE0E0E0);
const kSubBg = Color(0xFFF5F5F5);

/// 구글 캘린더처럼 하얗고 깨끗한 무채색 테마. 색은 차량비/운영비 버튼과 골드 포인트에만.
ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: kInk,
    onPrimary: kOnInk,
    primaryContainer: Color(0xFFE5E8EB),
    onPrimaryContainer: kInk,
    secondary: kSubText,
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFF1F3F4),
    onSecondaryContainer: kText,
    surface: Colors.white,
    onSurface: kText,
    onSurfaceVariant: kSubText,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Colors.white,
    surfaceContainer: Colors.white,
    surfaceContainerHigh: Colors.white,
    surfaceContainerHighest: kSubBg,
    surfaceTint: Colors.transparent,
    outline: Color(0xFFBDBDBD),
    outlineVariant: kLine,
    error: kOverText,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    // 2.2.11 미니멀 모노: 연회색 바탕 + 테두리 없는 흰 카드·흰 목록 줄
    scaffoldBackgroundColor: kPageBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: kPageBg,
      foregroundColor: kText,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    // 목록 줄은 흰 띠 (회색 바탕 위)
    listTileTheme: const ListTileThemeData(tileColor: Colors.white),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    bottomSheetTheme:
        const BottomSheetThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    dividerTheme: const DividerThemeData(color: kLine),
    // 스낵바 버튼 글자: 어두운 바탕에서 잘 보이게 (REQ-47)
    snackBarTheme: const SnackBarThemeData(actionTextColor: kSnackAction),
    // 글자 버튼도 포인트 색(거의 검정)
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: kInk)),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
      foregroundColor: kInk,
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFDDE0E4)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    )),
    // 2.2.12: 켜진 스위치는 초록 (사용자: 권한 설정에서 켜짐이 검정이라 안 보임). 차량비 초록과 같은 색
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kSwitchOn : null),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kSwitchOn : const Color(0xFFC4C8CD)),
    ),
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 하단 내비게이션 바 뒤까지 그리고(투명), 목록 끝 여백은 listBottomPad 로 확보한다.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  ));
  await seedDemoIfEmpty(); // --dart-define=DEMO=true 일 때만 (스토어 스크린샷용 가짜 데이터, REQ-53)
  final store = await Store.open();
  await store.migrate();
  runApp(CardExpenseApp(store: store));
}

class CardExpenseApp extends StatefulWidget {
  final Store store;
  const CardExpenseApp({super.key, required this.store});

  @override
  State<CardExpenseApp> createState() => _CardExpenseAppState();
}

class _CardExpenseAppState extends State<CardExpenseApp> {
  late String? _digits = widget.store.cardDigits;
  late String? _sender = widget.store.senderNumber;

  /// 첫 실행 설정(카드번호 입력)부터 시작했는지. 그날은 퀴즈를 띄우지 않는다.
  late final bool _firstRun = _digits == null || _sender == null;

  /// 첫 실행 사용법 3단계를 보는 중 (업데이트로 들어온 기존 사용자는 카드 설정이 있어 안 뜬다)
  late bool _onboarding = _firstRun;

  /// 사용법 마지막 단계에서 고른 일 (메인이 뜨면 이어서)
  OnboardingAction _firstAction = OnboardingAction.none;

  /// 사용법 ① 이번 달 수립 (메인이 뜨기 전이라 저장소에 바로)
  Future<void> _saveFirstBudget(int? total, int? car) async {
    final b = widget.store.loadBudgets();
    final month = DateTime.now();
    b.setTotal(month, total);
    b.setCar(month, car);
    await widget.store.saveBudgets(b);
  }

  Future<void> _saveSettings(String digits, String sender) async {
    await widget.store.setSettings(digits, sender);
    await Native.setSettings(digits, sender);
    setState(() {
      _digits = digits;
      _sender = sender;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
      // 달력(날짜 고르기)·복사/붙여넣기 메뉴 같은 기본 문구를 한국어로 (2.1.11)
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(),
      // v1.0.0 에서 올라온 경우 카드번호만 있으므로 발신번호까지 받는다.
      home: _onboarding || _digits == null || _sender == null
          ? OnboardingScreen(
              unit: widget.store.moneyUnit,
              firstRun: true,
              intro: (ctx) => showFeatureNoticeOnce(ctx, widget.store.prefs),
              budget: widget.store.loadBudgets().forMonth(DateTime.now()),
              digits: _digits,
              sender: _sender,
              onBudget: _saveFirstBudget,
              onSettings: _saveSettings,
              previewImport: (start, end) => previewImportRange(
                start,
                end,
                digits: _digits ?? widget.store.cardDigits ?? '',
                existing: {for (final e in widget.store.loadItems()) e.id: e},
              ),
              applyImport: (p) async {
                final items = widget.store.loadItems();
                final n = addParsedTo(items, p.report.fresh, fromStore: true);
                if (n > 0) await widget.store.saveItems(items);
                if (p.end != null) {
                  await widget.store.setSmsCheckedAt(catchUpMarkAfter(widget.store.smsCheckedAt, p.end!, DateTime.now()));
                }
                await widget.store.setSmsImported();
                return n;
              },
              onDone: (a) => setState(() {
                _onboarding = false;
                _firstAction = a;
              }),
            )
          : HomeScreen(
              store: widget.store,
              digits: _digits!,
              sender: _sender!,
              onSaveSettings: _saveSettings,
              firstRun: _firstRun,
              firstAction: _firstAction,
            ),
    );
  }
}

// ------------------------------------------------------------------
// 설정: 카드번호 끝 4자리 + 발신번호
// ------------------------------------------------------------------
class SettingsScreen extends StatefulWidget {
  final Future<void> Function(String digits, String sender) onSaved;
  final String? initialDigits;
  final String? initialSender;
  const SettingsScreen({super.key, required this.onSaved, this.initialDigits, this.initialSender});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _digits = TextEditingController(text: widget.initialDigits ?? '');
  late final _sender = TextEditingController(text: widget.initialSender ?? kDefaultSender);

  bool get _valid => validCardSettings(_digits.text, _sender.text);

  @override
  Widget build(BuildContext context) {
    const label = TextStyle(fontSize: 17, fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: const Text('카드 문자 설정')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(24, 24, 24, listBottomPad(context)),
        children: [
          const Text('카드번호 끝 4자리', style: label),
          const SizedBox(height: 4),
          Text(keepWords(kDigitsHelp), style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 12),
          TextField(
            controller: _digits,
            autofocus: widget.initialDigits == null,
            keyboardType: TextInputType.number,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 28, letterSpacing: 10),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Row(children: [
            const Expanded(child: Text('발신번호', style: label)),
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => _sender.text = kDefaultSender),
              child: const Text('기본값으로'),
            ),
          ]),
          Text(keepWords(kSenderHelp), style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 12),
          TextField(
            controller: _sender,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]'))],
            style: const TextStyle(fontSize: 24),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _valid
                ? () async {
                    final nav = Navigator.of(context);
                    await widget.onSaved(_digits.text, _sender.text.trim());
                    if (nav.canPop()) nav.pop();
                  }
                : null,
            child: const Text('저장', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------
// 메인 화면
// ------------------------------------------------------------------
/// 붙여넣기·공유·불러오기 결과에서 되살릴 게 없고 '승인 문자 아님'만 있을 때 (REQ-59, [닫기] 하나)
NoticeDialog ingestResultDialog(String source, IngestReport r, int added, {bool revived = false}) => NoticeDialog(
      icon: const NoticeInfoIcon(),
      // 결과를 말하는 제목 + 항목별 한 줄 (REQ-67 14, 0건 줄은 뺌)
      title: added > 0 ? '분류 대기에 $added건 넣었습니다' : '넣을 승인 문자가 없습니다',
      body: [
        ...resultLines(fresh: added, dup: r.dup, rejected: r.rejected.length, done: true),
        if (revived && r.ignoredHits.isNotEmpty) '무시했던 문자 ${r.ignoredHits.length}건은 분류 대기로 되살렸습니다',
      ].join('\n'),
      okLabel: '닫기',
      child: rejectedList(r.rejected),
    );

/// '승인 문자 아님 n건 내용 보기' (접었다 펴는 원문 목록, 최대 50건)
Widget rejectedList(List<String> rejected) => ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('승인 문자 아님 ${rejected.length}건 내용 보기', style: const TextStyle(fontSize: 14)),
      children: [
        for (final t in rejected.take(50))
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(8),
            color: kSubBg,
            child: SelectableText(t, style: const TextStyle(fontSize: 12)),
          ),
        if (rejected.length > 50) Text('외 ${rejected.length - 50}건'),
      ],
    );

class HomeScreen extends StatefulWidget {
  final Store store;
  final String digits;
  final String sender;
  final Future<void> Function(String digits, String sender) onSaveSettings;

  /// 첫 실행 설정을 마치고 막 들어왔는지 (그날 퀴즈 건너뜀)
  final bool firstRun;

  /// 첫 실행 사용법 마지막 단계에서 고른 일 (지난 문자 불러오기 / 붙여넣기)
  final OnboardingAction firstAction;
  const HomeScreen({
    super.key,
    required this.store,
    required this.digits,
    required this.sender,
    required this.onSaveSettings,
    this.firstRun = false,
    this.firstAction = OnboardingAction.none,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final List<Expense> _items = widget.store.loadItems();
  late final Budgets _budgets = widget.store.loadBudgets();
  late final VendorBook _vendors = widget.store.loadVendors();
  /// 보기 기간 (기기에 저장, REQ-54). 홀짝·짝홀이면 이번 달이 속한 묶음의 두 달 합산 화면부터
  late PeriodMode _period = widget.store.periodMode;
  late PeriodView _view = _period == PeriodMode.single
      ? PeriodView(DateTime.now())
      : PeriodView(periodMonths(DateTime.now(), _period).first, combined: true);
  DateTime get _month => _view.month;

  /// 틀고정 영역(월 진행 표시줄·◀ ▶·요약표). 높이가 화면의 절반을 넘으면 고정을 푼다.
  final _fixedKey = GlobalKey();
  bool _freeze = true;

  /// 그린 뒤 고정 영역 높이를 재서, 화면([maxHeight])의 절반을 넘으면 전체 스크롤로 (바뀔 때만 다시 그림)
  void _checkFreeze(double maxHeight) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final h = _fixedKey.currentContext?.size?.height;
      if (!mounted || h == null || !maxHeight.isFinite) return;
      final freeze = h <= maxHeight / 2;
      if (freeze != _freeze) setState(() => _freeze = freeze);
    });
  }

  /// 요약표 전환 방향 (1: 다음 ▶·왼쪽으로 밀기, -1: 이전 ◀·오른쪽으로 밀기, 0: 모드 변경·달 선택)
  int _slideDir = 0;

  /// ◀ ▶ 와 요약표 스와이프 공통: 한 단계 넘기기
  void _step(int dir) => setState(() {
        _slideDir = dir;
        _view = stepView(_view, _period, dir);
      });

  /// 메인 상태가 바뀔 때마다 올라간다. 메뉴에서 연 미분류·확인 필요 화면이 이걸 듣고 다시 그린다.
  final _changes = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _changes.value++;
    _syncReminder();
  }

  /// 확인 필요 내역 (실수 의심 자동 검사)
  List<CheckIssue> get _issues =>
      findIssues(_items, _vendors, now: DateTime.now(), okKeys: widget.store.checkOk);
  PermStatus _perms = const PermStatus();

  /// 지난 문자 불러오기 화면이 열려 있는 동안 (두 번 눌러 두 번 열리지 않게)
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Native.setHandler((method) async {
      if (method == 'onNewSms') await _drain();
      if (method == 'onShared') await _takeShared();
      if (method == 'onSharedPhotos') await _takeSharedPhotos();
      if (method == 'permissionsChanged') {
        await _refreshPerms();
        await _catchUpInbox();
      }
      if (method == 'openTarget') await _openTarget();
    });
    // 네이티브 저장소가 비어 있을 수 있으니 시작할 때마다 맞춰 둔다.
    Native.setSettings(widget.digits, widget.sender);
    // 2.1.7: 예전 '앱에서 사용' 스위치는 없앴다. 꺼 뒀던 기기도 네이티브 쪽은 켜짐으로 맞춘다(시스템 권한만으로 결정)
    Native.setUsage(listener: true, sms: true);
    _fixCancelsOnce();
    _onResume();
    // 스토어판은 자체 업데이트를 쓰지 않는다 (컴파일 시점 상수라 스토어 빌드에는 업데이트 코드가 안 들어감)
    if (!isStoreChannel) _checkUpdate(manual: false);
    _scheduleDailyQuiz();
    // 실험실 법령 Quiz 부제('n문제 · 분야 n개')용 문제 파일 (내장, 화면에 안 보이게 미리)
    unawaited(RuralBank.load().then((b) => _ruralBank ??= b));
    _syncReminder();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await _reopenPermissions()) return;
      await _askSmsOnce();
      await _askNotificationOnce();
      await _openTarget();
      await _runGuideAction(widget.firstAction);
    });
  }

  // ---------------- 미분류 7일 알림 ----------------

  /// 시스템 알림 허용 여부 (앱으로 돌아올 때마다 다시 읽음)
  bool _notifGranted = true;
  String? _reminderSent;

  /// 미분류 내역 시각·스위치를 네이티브에 넘긴다. 바뀌었을 때만.
  void _syncReminder() {
    final pending = [for (final e in _items) if (e.category == null) e];
    final times = [for (final e in pending) e.pendingFrom.millisecondsSinceEpoch];
    final dates = [for (final e in pending) e.dateTime.millisecondsSinceEpoch];
    final on = widget.store.remindOn;
    final key = '$on|${times.join(',')}|${dates.join(',')}';
    if (key == _reminderSent) return;
    _reminderSent = key;
    Native.syncReminder(times, dates: dates, enabled: on);
  }

  /// 첫 실행 뒤 한 번만 알림 권한을 묻는다. 거부하면 스위치 OFF + 메뉴에 안내 한 줄.
  /// 첫 실행에서 문자 권한이 아직 없으면(처음 설정 3단계 불러오기를 건너뛴 경우 등) 한 번 묻는다 (2.1.8).
  /// 안내 화면 → [동의하고 계속]일 때만 권한 창. 미분류 알림 권한보다 먼저
  Future<void> _askSmsOnce() async {
    if (!widget.firstRun || widget.store.smsAsked) return;
    await _refreshPerms();
    if (_perms.sms == true || _perms.smsBlocked || !mounted) return;
    await widget.store.setSmsAsked();
    if (!mounted) return;
    await _enableSms();
  }

  /// 문자 권한 켜기 (2.1.8 메인 안내 버튼·첫 실행): 메뉴를 거치지 않고 바로 안내 화면 → 휴대폰 권한 창.
  /// 영구 거부라 창이 안 뜨면 앱 정보 화면으로
  Future<void> _enableSms() async {
    await requestSmsOrSettings(context);
    await _refreshPerms();
  }

  Future<void> _askNotificationOnce() async {
    if (!widget.store.remindOn || widget.store.notifAsked) return;
    await widget.store.setNotifAsked();
    await _setRemind(true);
  }

  /// '미분류 알림 받기' 스위치. 켤 때 권한을 묻고, 거부되면 OFF 로 둔다.
  Future<void> _setRemind(bool on) async {
    if (on) _notifGranted = await Native.requestNotificationPermission();
    await widget.store.setRemindOn(on && _notifGranted);
    if (mounted) setState(() {});
  }

  /// 미분류 알림을 눌러 열렸으면 미분류 내역 화면으로 (떠 있던 화면은 닫는다)
  /// 권한 설정에서 휴대폰 설정으로 나갔다가(권한을 끄면 앱이 종료됨) 다시 켜졌으면 메뉴 > 권한 설정으로 돌려보낸다 (2.1.7)
  /// 권한 설정에서 휴대폰 설정으로 나갔다가 다시 켜진 경우 (10분 안). 첫 화면부터 빈 화면으로 두고 메인이 잠깐 보이지 않게
  late bool _reopening = _shouldReopen();
  bool _shouldReopen() {
    final at = widget.store.permReturnAt;
    return at != null && DateTime.now().difference(at) <= const Duration(minutes: 10);
  }

  Future<bool> _reopenPermissions() async {
    final reopen = _reopening;
    if (widget.store.permReturnAt != null) await widget.store.setPermReturn(false);
    if (!reopen || !mounted) return false;
    // 메뉴·권한 설정을 애니메이션 없이 바로 쌓는다 (뒤로가기 → 메뉴 → 메인)
    _openMenu(instant: true);
    unawaited(_openPermissions(instant: true));
    setState(() => _reopening = false);
    return true;
  }

  Future<void> _openTarget() async {
    if (await Native.takeOpenTarget() != 'unclassified' || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    unawaited(_openUnclassified()); // 화면이 닫힐 때까지 채널 응답을 붙잡지 않게
  }

  // ---------------- 오늘의 안전 OX ----------------

  late final QuizStore _quiz = widget.store.quiz;
  QuizBank? _quizBank;
  Timer? _quizTimer;

  /// 열려 있는 퀴즈 시트 (닫히면 null). 자동 업데이트 창은 이게 닫힌 뒤에 띄운다.
  Future<void>? _quizSheet;

  /// 이번에 앱을 연 뒤 다른 팝업(업데이트 창 등)이 먼저 떴는지. 떴으면 그날 퀴즈는 건너뛴다.
  bool _popupShown = false;

  /// 메인이 다 그려진 뒤(첫 프레임 + 300ms) 하루 1회 판정. 앱 시작을 늦추지 않게 문제 파일도 그때 읽는다.
  void _scheduleDailyQuiz() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _quizTimer?.cancel();
      _quizTimer = Timer(const Duration(milliseconds: 300), _maybeDailyQuiz);
    });
  }

  Future<QuizBank> _bank() async => _quizBank ??= await _quiz.load();

  Future<void> _maybeDailyQuiz() async {
    if (!mounted || _quizSheet != null) return;
    final bank = await _bank();
    if (!mounted) return;
    final today = quizDay(DateTime.now());
    final d = decideQuiz(
      today: today,
      lastDay: _quiz.lastDay,
      enabled: _quiz.dailyOn,
      activeCount: bank.active.length,
      // 첫 실행 설정 직후, 다른 팝업이 먼저 떴거나 메인 위에 다른 화면·창이 있으면 그날은 건너뜀
      blocked: widget.firstRun || _popupShown || !(ModalRoute.of(context)?.isCurrent ?? true),
    );
    if (d == QuizDecision.show || d == QuizDecision.skipToday) await _quiz.setLastDay(today);
    if (d == QuizDecision.show) await _openQuiz();
    // 원격 문제 파일은 그 뒤 백그라운드로 (하루 1회, 3초, 실패는 조용히). 테스트에서는 안 함
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(_quiz.refresh(bank.version, now: DateTime.now()));
    }
  }

  /// 퀴즈 시트 띄우기 (하루 1회 자동 / 메뉴 '지금 한 문제 풀기')
  Future<void> _openQuiz() async {
    if (_quizSheet != null) return;
    // 오늘 이미 푼 문제(추가 문제·챌린지 포함)는 빼고
    final q = await _quiz.next(await _bank(), exclude: _quiz.solvedOn(quizDay(DateTime.now())));
    if (!mounted) return;
    if (q == null) {
      _toast('풀 수 있는 문제가 없습니다');
      return;
    }
    final sheet = showQuizSheet(context, q,
        onAnswer: (c) => _quiz.record(QuizRecord(quizDay(DateTime.now()), q.id, c, c == q.answer,
            src: kQuizDaily, at: DateTime.now().millisecondsSinceEpoch)));
    _quizSheet = sheet;
    await sheet;
    _quizSheet = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pullBackCtl?.dispose();
    _quizTimer?.cancel();
    _changes.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onResume();
      // 켜 둔 채 날이 바뀐 뒤 다시 열 때도 하루 1회 판정
      _popupShown = false;
      _scheduleDailyQuiz();
    }
  }

  /// v1.14 업데이트 후 1회: 취소 → 재결제가 '중복'으로 잘못 무시된 건 되살리기, 묶인 취소 분류 맞추기
  Future<void> _fixCancelsOnce() async {
    if (widget.store.cancelFixDone) return;
    final n = fixCancelRebuys(_items);
    if (n > 0) await widget.store.saveItems(_items);
    await widget.store.setCancelFixDone();
    if (n == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {});
      _toast('취소·재결제 내역 $n건을 바로잡았습니다');
    });
  }

  Future<void> _onResume() async {
    await _refreshPerms(); // 먼저: _drain 이 문자 권한을 본다
    await _drain();
    await _takeShared();
    await _takeSharedPhotos();
    await _refreshNotif();
    await _catchUpInbox();
    await _checkImportHint();
  }

  bool _catchingUp = false;

  /// 요약표 쪽 아래로 당기기 → 새로고침 (2.1.8)
  final _refreshKey = GlobalKey<RefreshIndicatorState>();
  Offset? _pullStart;

  /// 요약표 당기기: 지금 내려온 거리, 놓으면 0 으로 튕겨 올라감 (2.1.9)
  double _pullOffset = 0;
  // 처음 당길 때 만든다 (안 만든 채 dispose 에서 만들면 이미 떨어져 나간 위젯에서 찾아 오류)
  AnimationController? _pullBackCtl;
  AnimationController get _pullBack => _pullBackCtl ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(() {
      if (_pullFrom > 0) setState(() => _pullOffset = _pullFrom * (1 - Curves.easeOutBack.transform(_pullBack.value)).clamp(0.0, 1.0));
    });
  double _pullFrom = 0;
  void _releasePull() {
    if (_pullOffset <= 0) return;
    _pullFrom = _pullOffset;
    _pullBack.forward(from: 0).whenComplete(() {
      _pullFrom = 0;
      if (mounted) setState(() => _pullOffset = 0);
    });
  }

  /// 내역 부분 [지난 문자 불러오기] 버튼 (2.1.7): 문자 권한 켜짐 + 불러오기를 한 번도 안 했고 + 문자함에 넣을 카드 문자가 있을 때만.
  /// 있다는 사실·건수는 따로 알리지 않는다(버튼만)
  bool _importHint = false;
  Future<void> _checkImportHint() async {
    var show = false;
    if (!widget.store.smsImported && _perms.sms == true && widget.digits.isNotEmpty && !_importing) {
      try {
        show = await hasImportable(digits: widget.digits, existing: _byId);
      } catch (_) {}
    }
    if (mounted && show != _importHint) setState(() => _importHint = show);
  }

  /// 앱 열 때 자동 확인(2.1.7): 마지막 확인 이후 문자함을 훑어 놓친 승인 문자를 분류 대기에 넣는다.
  /// 규칙은 import_screen.dart '앱 열 때 자동 확인' 참고. 새로 넣은 게 있을 때만 스낵바
  /// 기준점이 없으면 저장된 내역의 가장 최근 결제 일시로 잡는다(문자 권한이 있을 때만). 내역이 없으면 그대로 null
  Future<void> _seedMark() async {
    if (widget.store.smsCheckedAt != null || _perms.sms != true) return;
    final seed = seedMarkFrom(_items.map((e) => e.dateTime));
    if (seed != null) await widget.store.setSmsCheckedAt(seed);
  }

  Future<int> _catchUpInbox({bool quiet = false}) async {
    final store = widget.store;
    await _seedMark();
    final mark = store.smsCheckedAt;
    if (_catchingUp || _importing) return 0;
    if (!catchUpAllowed(mark: mark, smsGranted: _perms.sms, digits: widget.digits)) return 0;
    _catchingUp = true;
    try {
      final now = DateTime.now();
      final r = catchUpRange(mark!, now);
      final p = await previewImportRange(r.start, r.end, digits: widget.digits, existing: _byId);
      final added = await _addParsed(p.report.fresh, fromStore: true);
      await store.setSmsCheckedAt(catchUpMarkAfter(mark, now, now));
      if (added > 0 && !quiet) _toast(importAddedMessage(added, 0));
      return added;
    } catch (_) {
      // 읽기 실패(권한이 막 꺼짐 등)면 기준점을 그대로 두고 다음에 다시
      return 0;
    } finally {
      _catchingUp = false;
    }
  }

  /// 메인 아래로 당겨 새로고침 (2.1.7). 문자 권한으로만 채운다(알림 감지 아님).
  /// - 문자 권한 꺼짐: 아무것도 안 가져오고 '문자 권한을 켜 주세요' 팝업 → [권한 켜기]면 안내 화면 → 권한 창 →
  ///   허용되면 바로 지난 문자 불러오기(기간 고르기). 이미 불러오기를 한 적 있으면 마지막 확인 이후를 채운다
  /// - 권한 켜짐 + 불러오기를 안 했음(기준점 없음): '지난 문자 불러오기를 먼저 해 주세요' 팝업 → [불러오기]
  /// - 권한 켜짐 + 기준점 있음: 마지막 확인 이후 전부 훑어 채우고 결과를 늘 스낵바로
  Future<void> _pullRefresh() async {
    await _refreshPerms();
    if (_importing || !mounted) return;
    if (_perms.sms != true) {
      // 팝업은 기다리지 않는다 (새로고침 표시가 팝업 뒤에서 계속 돌지 않게)
      unawaited(showDialog<void>(
        context: context,
        builder: (_) => NoticeDialog(
          icon: const NoticeInfoIcon(),
          title: kRefreshNeedSmsTitle,
          body: kRefreshNeedSmsBody,
          okLabel: '권한 켜기',
          cancelLabel: '닫기',
          onOk: () => unawaited(_enableSmsThenFill()),
        ),
      ));
      return;
    }
    await _drain();
    await _takeShared();
    await _refreshNotif();
    await _seedMark();
    if (widget.store.smsCheckedAt == null) {
      if (!mounted) return;
      // 팝업은 기다리지 않는다 (새로고침 표시가 팝업 뒤에서 계속 돌지 않게)
      unawaited(showDialog<void>(
        context: context,
        builder: (_) => NoticeDialog(
          icon: const NoticeInfoIcon(),
          title: kRefreshNeedImportTitle,
          body: kRefreshNeedImportBody,
          okLabel: '불러오기',
          cancelLabel: '닫기',
          onOk: () => unawaited(_importInbox()),
        ),
      ));
      return;
    }
    final added = await _catchUpInbox(quiet: true);
    _toast(added > 0 ? importAddedMessage(added, 0) : kRefreshNothing);
  }

  /// 새로고침 팝업 [권한 켜기]: 처음이면 권한 → 지난 문자 불러오기(메뉴와 같은 흐름), 불러온 적 있으면 권한 → 마지막 확인 이후 채우기
  Future<void> _enableSmsThenFill() async {
    if (widget.store.smsCheckedAt == null && _items.isEmpty) return _importInbox();
    if (!await ensureSmsForImport(context)) return;
    await _refreshPerms();
    final added = await _catchUpInbox(quiet: true);
    _toast(added > 0 ? importAddedMessage(added, 0) : kRefreshNothing);
  }



  Future<void> _refreshNotif() async {
    _notifGranted = await Native.notificationsEnabled();
    // 휴대폰 설정에서 알림을 끄면 스위치도 OFF (아직 안 물어본 첫 실행은 빼고)
    if (widget.store.remindOn && !_notifGranted && widget.store.notifAsked) {
      await widget.store.setRemindOn(false);
    }
    if (mounted) setState(() {});
  }

  Future<void> _refreshPerms() async {
    final p = await Native.permissionStatus();
    if (mounted) setState(() => _perms = p);
  }

  /// 알림 감지·SMS 리시버가 쌓아 둔 문자. 네이티브에서 이미 걸렀으므로 카드번호는 다시 보지 않는다.
  Future<void> _drain() async {
    final raws = await Native.drainInbox();
    // 2.1.7: 문자 권한이 없으면 알림 감지로 잡힌 것도 넣지 않는다(버림). 네이티브도 막지만, 권한을 끄기 전에 쌓인 것까지
    if (raws.isNotEmpty && _perms.sms == true) await _ingest(raws, requireCard: false);
  }

  /// 갤러리에서 '공유 → 사진 줄여 보내기' (2.2.12): 떠 있던 화면을 닫고 사진 화면을 열어 바로 줄인다
  Future<void> _takeSharedPhotos() async {
    final uris = await Native.takeSharedPhotos();
    if (uris.isEmpty || !mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    unawaited(Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PhotoSendScreen(store: PhotoStore(widget.store.prefs), initialUris: uris),
    )));
  }

  Future<void> _takeShared() async {
    final texts = await Native.takeShared();
    if (texts.isNotEmpty) await _addTexts(texts, '공유받은');
  }

  Map<String, Expense> get _byId => {for (final e in _items) e.id: e};

  IngestReport _classifyRaw(List<RawSms> raws, {bool requireCard = true}) =>
      classifyMessages(raws, digits: widget.digits, existing: _byId, requireCard: requireCard);

  /// 알림 감지 등에서 조용히 들어온 문자. 새 내역만 넣는다. 실시간 문자라 미분류 기간은 승인 일시부터 센다.
  Future<int> _ingest(List<RawSms> raws, {bool requireCard = true}) =>
      _addParsed(_classifyRaw(raws, requireCard: requireCard).fresh, realtime: true);

  /// 무시했던 내역을 다시 분류 대기로.
  Future<void> _revive(Iterable<String> ids) async {
    final byId = _byId;
    for (final id in ids) {
      final e = byId[id];
      if (e != null && e.category == kIgnored) _setCategory(e, null);
    }
    await widget.store.saveItems(_items);
    if (mounted) setState(() {});
  }

  /// 결과 알림. 되살릴 문자나 '승인 문자 아님' 조각이 있으면 공용 팝업으로, 아니면 스낵바로.
  /// 숫자는 항목별 한 줄씩 (REQ-66 C). [preview]: 지난 문자 불러오기면 중복 수(겹쳐 읽힌 것 뺌)·제목 길게 눌러 진단.
  Future<void> _showResult(String source, IngestReport r, int added, {bool revived = false, ImportPreview? preview}) async {
    if (!mounted) return;
    final dup = preview?.duplicates ?? r.dup;
    final canRevive = r.ignoredHits.isNotEmpty && !revived;
    if (!canRevive && r.rejected.isEmpty) {
      final lines = resultLines(fresh: added, dup: dup, done: true);
      _toast(lines.isEmpty ? '$source · 넣을 승인 문자가 없습니다' : [source, ...lines].join('\n'));
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (!canRevive) {
      // 확인 하나짜리 → 공용 안내 팝업 (REQ-59)
      await showDialog<void>(context: context, builder: (_) => ingestResultDialog(source, r, added, revived: revived));
      return;
    }
    var revive = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => NoticeDialog(
        icon: const NoticeInfoIcon(),
        title: '무시했던 문자가 ${r.ignoredHits.length}건 있습니다',
        body: [
          ...resultLines(fresh: added, dup: dup, ignored: r.ignoredHits.length, rejected: r.rejected.length, done: true),
          '',
          '무시했던 문자를 다시 분류 대기로 옮기시겠습니까?',
        ].join('\n'),
        okLabel: '다시 분류 대기로',
        onOk: () => revive = true,
        cancelLabel: '닫기',
        onTitleLongPress: preview == null
            ? null
            : () => showDialog<void>(context: ctx, builder: (_) => importDiagDialog(preview)),
        child: r.rejected.isEmpty ? null : rejectedList(r.rejected),
      ),
    );
    if (revive) {
      await _revive(r.ignoredHits.map((p) => p.id));
      _toast('${r.ignoredHits.length}건을 분류 대기로 되돌렸습니다');
    }
  }

  /// 파싱된 문자를 내역에 넣는다. 이미 있는 id 는 건너뛴다. 추가된 건수를 돌려준다.
  /// [realtime]: 실시간 문자(알림·수신). [fromStore]: 문자 저장소에서 불러온 문자.
  /// 둘 다 날짜를 시스템이 주므로 날짜 이상(확인 필요 e)으로 보지 않는다.
  Future<int> _addParsed(List<ParsedSms> list, {bool realtime = false, bool fromStore = false}) async {
    final added = addParsedTo(_items, list, realtime: realtime, fromStore: fromStore);
    if (added > 0) {
      await widget.store.saveItems(_items);
      if (mounted) setState(() {});
    }
    return added;
  }

  /// 공유로 받은 텍스트를 한 건씩 나눠 넣고 결과를 알려준다.
  Future<void> _addTexts(List<String> texts, String source) async {
    final r = _classifyRaw(splitToRaw(texts, DateTime.now()));
    final added = await _addParsed(r.fresh);
    await _showResult('$source 문자', r, added);
  }

  /// 분류·무시·대기로 되돌리기. 잘못 눌러도 바로 복구할 수 있게 5초 동안 [되돌리기]를 띄운다.
  ///
  /// [askBulk] (분류 대기에서 고를 때): 같은 가맹점의 다른 대기 건이 있으면 함께 정리할지 묻는다.
  /// 차량비/운영비로 고르면 그 가맹점을 '등록 업체'로 기억한다.
  /// [되돌리기] 한 번이면 같이 정리된 건과 등록 업체까지 전부 원래대로.
  ///
  /// 무시하면 사유도 저장한다 ([dupOf] 가 있으면 '중복', 없으면 '직접 무시'). 무시를 풀면 사유를 지운다.
  ///
  /// [bulkIgnored] (무시한 내역에서 고를 때): 일괄 정리에 같은 가맹점의 '직접 무시' 건도 넣는다.
  Future<void> _classify(Expense e, String? cat,
      {bool askBulk = false, bool bulkIgnored = false, String? dupOf}) async {
    if (e.category == cat) return;
    final isChoice = cat == kCar || cat == kOps;
    // 승인취소 묶음은 한 건씩 따로 분류·무시하지 않는다
    final pairs = pairsById(_items);
    List<Expense> withPartners(List<Expense> list) => {
          for (final t in list) ...[t, if (pairs[t.id] != null) pairs[t.id]!.partnerOf(t)],
        }.toList();
    var targets = withPartners([e]);
    if (askBulk && isChoice) {
      final others = sameVendorPending(_items, e, includeIgnored: bulkIgnored);
      if (others.isNotEmpty) {
        final all = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            content: Text(bulkClassifyMessage(others.length, cat!, ignored: bulkIgnored)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('이번 건만')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('모두 정리')),
            ],
          ),
        );
        if (all == null) return; // 창 밖을 눌러 닫으면 아무것도 안 함
        if (all) targets = withPartners([e, ...others]);
      }
    }

    final before = {for (final t in targets) t: (t.category, t.ignoreReason, t.dupOf, t.ignoredFrom)};
    final learns = isChoice && e.merchant.trim().isNotEmpty;
    final learnedBefore = learns ? _vendors.learn(e.merchant, cat!) : null;
    setState(() {
      for (final t in targets) {
        _setCategory(t, cat, dupOf: dupOf);
      }
    });
    await widget.store.saveItems(_items);
    if (learns) await widget.store.saveVendors(_vendors);
    if (!mounted) return;

    final what = switch (cat) {
      kCar => '차량비로 분류했습니다',
      kOps => '운영비로 분류했습니다',
      kIgnored => '무시했습니다',
      _ => '미분류로 되돌렸습니다',
    };
    final who = e.merchant.isEmpty ? won(e.signedAmount) : e.merchant;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(appSnackBar(
        content: Text(targets.length > 1 ? '$who ${targets.length}건 · $what' : '$who · $what'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () async {
            setState(() {
              before.forEach((t, b) {
                t
                  ..category = b.$1
                  ..ignoreReason = b.$2
                  ..dupOf = b.$3
                  ..ignoredFrom = b.$4;
              });
              if (learns) _vendors.restore(e.merchant, learnedBefore);
            });
            await widget.store.saveItems(_items);
            if (learns) await widget.store.saveVendors(_vendors);
          },
        ),
      ));
  }

  /// 카테고리 바꾸기 + 무시 사유 정리
  void _setCategory(Expense t, String? cat, {String? dupOf}) {
    if (cat == null && t.category == kIgnored) t.pendingSince = DateTime.now(); // 무시에서 되살림: 미분류 기간 새로
    t.category = cat;
    t.ignoreReason = cat == kIgnored ? (dupOf != null ? kIgnoreDuplicate : kIgnoreManual) : null;
    t.dupOf = cat == kIgnored ? dupOf : null;
    t.ignoredFrom = null;
  }

  /// 승인 후 취소 [확인했어요]: 묶음 두 건을 '취소로 상쇄'로 함께 무시 (합계는 원래 0)
  Future<void> _ignoreOffset(CheckIssue i) async {
    setState(() {
      for (final t in i.group) {
        t
          ..ignoredFrom = t.category
          ..category = kIgnored
          ..ignoreReason = kIgnoreOffset
          ..dupOf = null;
      }
    });
    await widget.store.saveItems(_items);
    _toast('${i.e.merchant.isEmpty ? won(i.e.amount) : i.e.merchant} · 승인·취소 2건을 무시 목록으로 옮겼습니다');
  }

  /// 무시한 내역의 되살리기 3종 공통: [targets] 를 분류 대기(= 미분류 내역)로 보내고 사유 필드를 지운다.
  /// [okKeys] (중복 쌍·취소 묶음)는 다시 확인 필요에 안 뜨게 기억 — [되돌리기] 해도 기억은 남는다.
  /// 스낵바 '미분류 내역으로 옮겼어요' + [보기](미분류 내역) + 5초 [되돌리기](원래 무시 상태·사유 그대로).
  Future<void> _reviveToPending(List<Expense> targets, {List<String> okKeys = const []}) async {
    final before = {for (final t in targets) t: (t.category, t.ignoreReason, t.dupOf, t.ignoredFrom)};
    if (okKeys.isNotEmpty) await widget.store.addCheckOk(okKeys);
    setState(() {
      for (final t in targets) {
        _setCategory(t, null);
      }
    });
    await widget.store.saveItems(_items);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(appSnackBar(
        content: Row(children: [
          Expanded(
            child: Text(targets.length > 1 ? '${targets.length}건을 미분류 내역으로 옮겼습니다' : '미분류 내역으로 옮겼습니다'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: kSnackAction),
            onPressed: () {
              messenger.hideCurrentSnackBar();
              _openUnclassified();
            },
            child: const Text('보기'),
          ),
        ]),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () async {
            setState(() {
              before.forEach((t, b) {
                t
                  ..category = b.$1
                  ..ignoreReason = b.$2
                  ..dupOf = b.$3
                  ..ignoredFrom = b.$4;
              });
            });
            await widget.store.saveItems(_items);
          },
        ),
      ));
  }

  /// 무시한 내역 '취소로 상쇄' [되살리기]: 묶음 두 건을 미분류로. 다시 승인 후 취소에 안 뜨게 기억
  Future<void> _reviveOffset(List<Expense> group) => _reviveToPending(group,
      okKeys: ['${CheckRule.cancelled.name}|${group.map((g) => g.id).join('+')}']);

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(appSnackBar(content: Text(msg)));
  }

  // ---------------- 지난 문자 불러오기 ----------------

  /// 메뉴 > 결제내역 입력 > 지난 문자 불러오기: 권한 확인 → 기간 고르기·미리보기 화면 → [불러오기]
  Future<void> _importInbox() async {
    if (_importing) return;
    _importing = true;
    try {
      await _importInboxFlow();
    } finally {
      _importing = false;
    }
  }

  Future<void> _importInboxFlow() async {
    if (_perms.sms != true) {
      // 안내 화면 → [동의하고 계속]일 때만 시스템 권한 창 → 허용되면 이어서 기간 고르는 화면 (REQ-69: 예전처럼
      // 권한을 처음 허용했다고 최근 1년을 미리보기 없이 불러오지 않는다). [나중에]·거부면 아무것도 안 함
      if (!await ensureSmsForImport(context)) return;
      await _refreshPerms();
      if (!mounted) return;
    }
    final picked = await Navigator.of(context).push<ImportPreview>(MaterialPageRoute(
      builder: (_) => ImportRangeScreen(preview: _previewRange),
    ));
    if (picked != null) await _applyImport(picked);
  }

  /// 기간 미리보기: 문자를 읽어 새·중복·무시했던 건수를 센다 (아직 넣지 않음)
  Future<ImportPreview> _previewRange(DateTime from, DateTime to) =>
      previewImportRange(from, to, digits: widget.digits, existing: _byId);

  /// 불러오기 결과 (REQ-61): 무시했던 문자가 있으면 되살리기 창, 새로 넣었으면 스낵바, 없으면 경우별 안내 팝업.
  /// 문자함에서 읽은 '승인 문자 아님'(같은 발신번호의 광고 등)은 사용자가 넣은 게 아니라 보여주지 않는다.
  Future<void> _applyImport(ImportPreview p) async {
    final r = p.report;
    final added = await _addParsed(r.fresh, fromStore: true);
    if (p.end != null) {
      await widget.store.setSmsCheckedAt(catchUpMarkAfter(widget.store.smsCheckedAt, p.end!, DateTime.now()));
    }
    await widget.store.setSmsImported();
    if (_importHint && mounted) setState(() => _importHint = false);
    if (!mounted) return;
    if (r.ignoredHits.isNotEmpty) {
      await _showResult(
        '지난 문자 불러오기',
        IngestReport(fresh: r.fresh, dup: r.dup, ignoredHits: r.ignoredHits, rejected: const []),
        added,
        preview: p,
      );
    } else if (r.fresh.isNotEmpty) {
      _toast(importAddedMessage(added, p.duplicates));
    } else {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await showDialog<void>(
        context: context,
        builder: (ctx) => importResultDialog(ctx, p, onCardSettings: _openSettings),
      );
    }
  }


  // ---------------- 업데이트 확인 ----------------

  /// 자동 확인은 하루 한 번, 실패하면 조용히 넘어간다. '나중에' 누른 버전은 자동으로는 다시 안 띄운다.
  Future<void> _checkUpdate({required bool manual}) async {
    final store = widget.store;
    if (!manual) {
      final last = store.updateCheckedAt;
      if (last != null && DateTime.now().difference(last) < const Duration(hours: 20)) return;
      await store.setUpdateCheckedAt(DateTime.now());
    }
    final current = (await PackageInfo.fromPlatform()).version;
    final latest = await fetchLatestTag();
    if (!mounted) return;
    if (manual) {
      // 메뉴에서 누른 확인: 결과 세 가지를 같은 모양 팝업으로 (REQ-64, 스토어판 '버전 정보'와 같음)
      final c = latest == null
          ? UpdateCheck(UpdateStatus.failed, current)
          : UpdateCheck(isNewerVersion(latest, current) ? UpdateStatus.available : UpdateStatus.latest, current, latest);
      // 팝업이 뜨면 메뉴 항목의 스피너는 멈추게 (닫힐 때까지 기다리지 않음)
      unawaited(showDialog<void>(
        context: context,
        builder: (_) => updateResultDialog(
          c,
          store: false,
          onUpdate: () => launchUrl(Uri.parse(latestApkUrl), mode: LaunchMode.externalApplication),
        ),
      ));
      return;
    }
    if (latest == null || !isNewerVersion(latest, current)) return;
    if (store.updateSkippedTag == latest) return;
    // 퀴즈 시트가 떠 있으면 닫힌 뒤에 (겹쳐 뜨지 않게)
    if (_quizSheet != null) await _quizSheet;
    if (!mounted) return;
    _popupShown = true;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('새 버전 $latest가 있습니다'),
        content: Text(keepWords('지금 버전 v$current\n[업데이트]를 누르면 브라우저에서 APK를 받습니다.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('나중에')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('업데이트')),
        ],
      ),
    );
    if (go == true) {
      await launchUrl(Uri.parse(latestApkUrl), mode: LaunchMode.externalApplication);
    } else if (go == false) {
      await store.setUpdateSkippedTag(latest);
    }
  }

  /// 스토어판 메뉴 '버전 정보' (REQ-64): Play 인앱 업데이트 확인 → 결과 팝업. 앱 시작 때 자동으로는 안 한다
  Future<void> _checkStoreUpdate() async {
    final c = await checkPlayUpdate((await PackageInfo.fromPlatform()).version);
    if (!mounted) return;
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => updateResultDialog(
        c,
        store: true,
        // 유연한 업데이트 흐름, 시작 못 하면 Play 스토어 앱 페이지
        onUpdate: () async {
          if (!await Native.playUpdateStart()) await Native.openPlayStore();
        },
        onStore: Native.openPlayStore,
      ),
    ));
  }

  // ---------------- 메뉴 동작 ----------------

  Future<void> _openPaste() async {
    final res = await Navigator.of(context).push<PasteResult>(MaterialPageRoute(
      builder: (_) => PasteScreen(
        digits: widget.digits,
        classify: (text) => _classifyRaw(splitToRaw([text], DateTime.now())),
        recommend: _vendors.recommend,
      ),
    ));
    if (res == null) return;
    final added = await _addParsed(res.report.fresh);
    if (res.revive) await _revive(res.report.ignoredHits.map((p) => p.id));
    await _showResult('붙여넣은 문자', res.report, added, revived: res.revive);
  }

  /// 사용법 마지막 단계의 버튼: 지난 문자 불러오기 / 문자 붙여넣기
  Future<void> _runGuideAction(OnboardingAction a) async {
    if (!mounted) return;
    if (a == OnboardingAction.importInbox) await _importInbox();
    if (a == OnboardingAction.paste) await _openPaste();
  }

  /// 법령 Quiz 기록 (법령마다 따로)
  late final Map<String, RuralStore> _laws = {
    for (final l in kLawQuizzes) l.group: RuralStore(widget.store.prefs, l),
  };
  RuralBank? _ruralBank;
  Future<RuralBank?> _loadLaw(LawQuiz l) async => (_ruralBank ??= await RuralBank.load())?.only(l.group);

  /// 메뉴 > 실험실 (안전 OX Quiz · 법령 Quiz 4종, 법령은 제목만)
  Future<void> _openLab() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => LabScreen(
          quizSummary: () => _quiz.menuText(quizDay(DateTime.now())),
          onQuiz: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => QuizHomeScreen(store: _quiz, bank: _bank),
              )),
          onLaw: (l) => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RuralQuizHomeScreen(store: _laws[l.group]!, bank: () => _loadLaw(l)),
              )),
        ),
      ));
  }

  /// 메뉴 > 결제 영수증 보내기 (2.2.9 실험실에서 옮김, 2.2.10 결제내역·등록 업체 사이)
  Future<void> _openReceipt() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ReceiptScreen(store: ReceiptStore(widget.store.prefs)),
      ));
  }

  /// 메인 왼쪽 위 '부가기능' 판 (2.2.12). 메뉴의 같은 항목도 그대로 둔다
  Future<void> _openAddons() => showAddonSheet(context, [
        AddonItem(Icons.forward_to_inbox_outlined, kReceiptTitle, _openReceipt),
        AddonItem(Icons.photo_size_select_large_outlined, kPhotoSendTitle, _openPhotoSend),
        AddonItem(Icons.lightbulb_outline, kWorkQuizTitle, _openWorkQuiz),
      ]);

  /// 부가기능 > 사진 줄여 보내기 (2.2.12)
  Future<void> _openPhotoSend() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PhotoSendScreen(store: PhotoStore(widget.store.prefs)),
      ));
  }

  /// 부가기능 > 업무 Quiz: 실험실을 거치지 않고 바로 퀴즈 목록
  Future<void> _openWorkQuiz() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WorkQuizScreen(
          quizSummary: () => _quiz.menuText(quizDay(DateTime.now())),
          onQuiz: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => QuizHomeScreen(store: _quiz, bank: _bank),
              )),
          onLaw: (l) => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RuralQuizHomeScreen(store: _laws[l.group]!, bank: () => _loadLaw(l)),
              )),
        ),
      ));
  }

  /// 애니메이션 없는 화면 전환 (권한 설정으로 돌아올 때)
  static Route<T> _instantRoute<T>(Widget page) => PageRouteBuilder<T>(
        pageBuilder: (_, _, _) => page,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );

  void _openMenu({bool instant = false}) {
    final page = MenuScreen(
        onImport: _importInbox,
        onPaste: _openPaste,
        onVendors: _openVendors,
        onSettings: _openSettings,
        cardSummary: () => '카드 ${widget.digits} · 발신 ${widget.sender}',
        onPermissions: () => _openPermissions(),
        permSummary: _permSummary,
        permAlert: () => permAlertOf(_perms),
        onLab: _openLab,
        onReceipt: _openReceipt,
        // 메뉴에 그대로 있고, 결과(스낵바·업데이트 창)도 메뉴 위에서
        onUpdate: isStoreChannel ? _checkStoreUpdate : () => _checkUpdate(manual: true),
        counts: () => (
          pending: _items.where((e) => e.category == null).length,
          check: _issues.length,
          ignored: _items.where((e) => e.category == kIgnored).length,
          confirmed: _items.where((e) => e.category == kCar || e.category == kOps).length,
        ),
        remindOn: () => widget.store.remindOn,
        remindBlocked: () => !widget.store.remindOn && !_notifGranted,
        onRemind: _setRemind,
        onUnclassified: _openUnclassified,
        onCheck: _openCheck,
        onIgnored: _openIgnored,
        onConfirmed: _openConfirmed,
      );
    Navigator.of(context).push(instant ? _instantRoute<void>(page) : MaterialPageRoute(builder: (_) => page));
  }

  Widget _smallButton(String cat, Recommendation? rec, VoidCallback onPressed, {String? label}) =>
      _CategoryButton.of(cat, rec, onPressed, small: true, label: label);

  /// 메뉴 > 미분류 내역. 메인 분류 대기와 같은 동작 (같은 업체 일괄 정리 팝업·되돌리기 포함).
  Future<void> _openUnclassified() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => UnclassifiedScreen(
          items: _items,
          changes: _changes,
          recommend: _vendors.recommend,
          onClassify: (e, cat) => _classify(e, cat, askBulk: cat != kIgnored),
          button: _smallButton,
          onIgnoreOld: _ignoreOldPending,
          // 2.1.2: 메인 분류 대기와 같은 한 줄 카드
          card: (e) => _PendingCard(
            key: ValueKey('pending_${e.id}'),
            e: e,
            rec: _vendors.recommend(e.merchant),
            onCar: () => _classify(e, kCar, askBulk: true),
            onOps: () => _classify(e, kOps, askBulk: true),
            onIgnore: () => _classify(e, kIgnored),
          ),
        ),
      ));

  /// 미분류 내역 [이번 달 이전 미분류 n건 한꺼번에 무시] (REQ-69 C): 확인창 → '직접 무시'로 옮김 → 5초 [되돌리기].
  /// 지우지 않으니 무시한 내역에서 되살릴 수 있다. 승인취소 묶음은 짝도 미분류면 같이.
  Future<void> _ignoreOldPending() async {
    final pairs = pairsById(_items);
    final old = pendingBeforeMonth(_items, DateTime.now());
    final targets = {
      for (final t in old) ...[
        t,
        if (pairs[t.id] != null && pairs[t.id]!.partnerOf(t).category == null) pairs[t.id]!.partnerOf(t),
      ],
    }.toList();
    if (targets.isEmpty) return;
    var go = false;
    await showDialog<void>(
      context: context,
      builder: (_) => NoticeDialog(
        icon: const NoticeInfoIcon(),
        title: ignoreOldTitle(targets.length),
        body: kIgnoreOldBody,
        okLabel: '모두 무시',
        onOk: () => go = true,
        cancelLabel: '취소',
      ),
    );
    if (!go || !mounted) return;
    setState(() {
      for (final t in targets) {
        _setCategory(t, kIgnored);
      }
    });
    await widget.store.saveItems(_items);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(appSnackBar(
        content: Text('${targets.length}건을 무시한 내역으로 옮겼습니다'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () async {
            setState(() {
              for (final t in targets) {
                t
                  ..category = null
                  ..ignoreReason = null
                  ..dupOf = null
                  ..ignoredFrom = null;
              }
            });
            await widget.store.saveItems(_items);
          },
        ),
      ));
  }

  /// 메뉴 > 확인 필요 내역.
  Future<void> _openCheck() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CheckScreen(
          issues: () => _issues,
          changes: _changes,
          onChange: (e, cat) => _classify(e, cat),
          onIgnoreDuplicate: (e, original) => _classify(e, kIgnored, dupOf: original.id),
          onConfirmCancel: _ignoreOffset,
          onOk: (i) async {
            // 중복 의심은 묶음 안 쌍을 전부 맞다고 기억
            await widget.store.addCheckOk(okKeysFor(i));
            if (mounted) setState(() {});
          },
          button: _smallButton,
        ),
      ));

  /// 메뉴 > 무시한 내역. 되살리면 메인 목록에도 바로 반영된다.
  Future<void> _openIgnored() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => IgnoredScreen(
        items: _items,
        recommend: _vendors.recommend,
        changes: _changes,
        // 메인 분류 대기와 같은 동작: 같은 업체 일괄 정리(직접 무시 건 포함)·등록 업체 기억·묶음 짝·되돌리기
        onChange: (e, cat) => _classify(e, cat, askBulk: cat != null, bulkIgnored: true),
        onReviveOffset: _reviveOffset,
        // [대기로 되돌리기]: 미분류로 (승인취소 묶음이면 짝도 같이)
        onRevive: (e) {
          final p = pairsById(_items)[e.id];
          final partner = p?.partnerOf(e);
          return _reviveToPending([e, if (partner != null && partner.category == kIgnored) partner]);
        },
        // [중복 아님 · 되살리기]: 미분류로, 그 쌍은 다시 중복 의심에 안 뜨게
        onReviveDuplicate: (e) =>
            _reviveToPending([e], okKeys: [if (e.dupOf != null) dupPairKey(e.id, e.dupOf!)]),
        carButton: (rec, onPressed) => _CategoryButton.of(kCar, rec, onPressed, small: true),
        opsButton: (rec, onPressed) => _CategoryButton.of(kOps, rec, onPressed, small: true),
      ),
    ));
    if (mounted) setState(() {});
  }

  Future<void> _openVendors() => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VendorScreen(
        book: _vendors,
        onChanged: () async {
          await widget.store.saveVendors(_vendors);
          if (mounted) setState(() {});
        },
      ),
    ));

  /// 메뉴 > 내역 관리 > 확인한 내역. 누르면 메인과 같은 편집 시트 (분류 변경·무시·미분류로, 묶음 짝까지)
  Future<void> _openConfirmed() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ConfirmedScreen(items: _items, changes: _changes, onTap: _editSheet),
      ));

  /// 메뉴 > 권한 설정
  Future<void> _openPermissions({bool instant = false}) {
    final page = PermissionScreen(
      perms: () => _perms,
      changes: _changes,
      refresh: _refreshPerms,
      returnMark: widget.store.setPermReturn,
    );
    return Navigator.of(context).push(instant ? _instantRoute<void>(page) : MaterialPageRoute(builder: (_) => page));
  }

  /// 메뉴 '권한 설정' 설명 (2.1.7): "문자 읽기 켜짐 · 알림 감지 꺼짐" — 시스템 권한 그대로, 문자 읽기가 먼저
  // 2.2.12: '문자 읽기 ON · 알림 감지 OFF' (사용자)
  String _permSummary() => [
        '문자 읽기 ${_perms.sms == true ? 'ON' : 'OFF'}',
        '알림 감지 ${_perms.listener ? 'ON' : 'OFF'}',
      ].join(' · ');


  // 메인 권한 배너(요약표 아래 '승인 문자 자동 감지를 위해 아래를 켜주세요')는 2.1.1 에서 없앴다:
  // 권한은 첫 실행 사전입력 3단계·불러오기·권한 설정에서 안내 화면과 함께 묻고, 상태는 메뉴 '권한 설정' 설명에 나온다.

  Future<void> _openSettings() => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettingsScreen(
        initialDigits: widget.digits,
        initialSender: widget.sender,
        onSaved: widget.onSaveSettings,
      ),
    ));

  /// 요약표 단위 (만원/천원/원, REQ-50)
  late MoneyUnit _unit = widget.store.moneyUnit;

  /// 수립 입력 (고른 단위. 만원은 소수점 둘째 자리까지, 천원·원은 정수). 빈칸으로 저장하면 지운다.
  Future<void> _editBudget(String label, int? current, void Function(int?) apply) async {
    final unit = _unit;
    final ctrl = TextEditingController(text: current == null ? '' : moneyInputText(current, unit));
    final input = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_month.month}월 $label 수립'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: unit == MoneyUnit.man),
          inputFormatters: [MoneyCommaFormatter(unit)],
          decoration: InputDecoration(
            suffixText: unit.label,
            // 두 줄로, 말줄임 없이 (REQ-67 2)
            helperMaxLines: 2,
            helperText: switch (unit) {
              MoneyUnit.man => '예) 34.25 → 342,500원\n비우면 지워집니다',
              MoneyUnit.thousand => '예) 343 → 343,000원\n비우면 지워집니다',
              MoneyUnit.won => '예) 342500 → 342,500원\n비우면 지워집니다',
            },
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('저장')),
        ],
      ),
    );
    if (input == null) return;
    try {
      final won = parseMoney(input, unit);
      setState(() => apply(won));
      await widget.store.saveBudgets(_budgets);
    } on FormatException catch (e) {
      _toast(e.message);
    }
  }

  // ---------------- 화면 ----------------

  @override
  Widget build(BuildContext context) {
    // 권한 설정으로 돌아가는 중이면 메인을 그리지 않는다 (잠깐 보였다 넘어가지 않게)
    if (_reopening) return const Scaffold();
    // 월 화면이면 그 달, 합산 화면이면 두 달 (표·분류 대기·내역 모두)
    final months = _view.months(_period);
    final (here: pending, others: otherPending) = pendingInView(_items, months);
    final combined = months.length > 1;
    final monthItems = _items
        .where((e) => months.any(e.inMonth) && (e.category == kCar || e.category == kOps))
        .toList()
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    final period = PeriodSummary.of(_budgets, _items, months);
    // 확인 필요 한 줄: 닫은 뒤에는 새 건이 생겼을 때만 다시
    final issues = _issues;
    final closed = widget.store.checkBannerClosed;
    final showCheck = issues.any((i) => !closed.contains(i.key));

    return Scaffold(
      appBar: AppBar(
        // 2.1.2: 메인 앱바를 조금 낮게 (기본 56) → 제목과 월 줄 사이가 덜 비어 보이게
        toolbarHeight: 48,
        centerTitle: true,
        // 2.2.12: 제목 옆 카드번호 끝 4자리 표시는 뺌 (사용자)
        title: const Text(kAppName),
        // 2.2.12: 왼쪽 위 '부가 / 기능' 버튼 → 부가기능 판 (영수증 보내기·업무 Quiz, 앞으로 하나씩 늘림)
        leading: AddonButton(onTap: _openAddons),
        actions: [
          IconButton(icon: const Icon(Icons.settings_outlined), tooltip: '메뉴', onPressed: _openMenu),
        ],
      ),
      // 틀고정: 위쪽(월 진행 표시줄·◀ ▶·요약표)은 고정, 그 아래(안내·분류 대기·내역)만 세로 스크롤.
      // 화면이 낮아 고정 영역이 절반을 넘으면 고정을 풀고 전체를 한 번에 스크롤한다 (잘림 방지).
      body: LayoutBuilder(builder: (context, box) {
        _checkFreeze(box.maxHeight);
        final fixed = KeyedSubtree(
          key: _fixedKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
              _MonthStrip(
                year: _month.year,
                selected: months,
                pair: _period == PeriodMode.single ? const [] : periodMonths(_month, _period),
                // 숫자를 누르면 그 달의 월 화면으로
                onPick: (m) => setState(() {
                  _slideDir = 0;
                  _view = PeriodView(DateTime(_month.year, m));
                }),
              ),
              _MonthHeader(
                title: _view.title(_period),
                onPrev: () => _step(-1),
                onNext: () => _step(1),
              ),
              // 표를 왼쪽으로 밀면 ▶, 오른쪽으로 밀면 ◀ 와 같다. 수립 칸 터치·보기 선택은 그대로
              // 2.1.11: 당길 때 요약표(단위 줄·표)도 그대로, 구분선 아래 목록만 따라 내려온다
              _SwipeArea(
                onSwipe: _step,
                child: _SlideSwitcher(
                  dir: _slideDir,
                  childKey: '${_period.name}|${_view.title(_period)}',
                  child: _BudgetTable(
                unit: _unit,
                pendingCount: pending.length,
                onUnit: (u) async {
                  setState(() => _unit = u);
                  await widget.store.setMoneyUnit(u);
                },
                budget: period.budget,
                usage: period.usage,
                mode: _period,
                modeLabel: periodModeShort(_period),
                // 1개월은 보고 있던 달의 월 화면, 홀짝·짝홀은 그 달이 속한 묶음의 두 달 합산 화면부터 (REQ-52)
                onMode: (m) => setState(() {
                  _slideDir = 0;
                  _period = m;
                  widget.store.setPeriodMode(m);
                  _view = m == PeriodMode.single
                      ? PeriodView(_view.month)
                      : PeriodView(periodMonths(_view.month, m).first, combined: true);
                }),
                // 수립은 각 달 화면에서만 입력 (합산 화면은 연필도 숨김)
                onEditTotal: combined
                    ? null
                    : () => _editBudget(
                        '합계', _budgets.forMonth(_month).total, (w) => _budgets.setTotal(_month, w)),
                onEditCar: combined
                    ? null
                    : () => _editBudget(
                        '차량비', _budgets.forMonth(_month).car, (w) => _budgets.setCar(_month, w)),
                  ),
                ),
              ),
          ]),
        );
        const line = Divider(height: 1, thickness: 1);
        final below = <Widget>[
          // 2.1.8: 카드번호가 없거나 문자 권한이 없으면 내역 칸 맨 위에 입력·허용 유도
          if (widget.digits.isEmpty)
            _InviteCard(
              key: const ValueKey('invite_digits'),
              icon: Icons.credit_card,
              text: kInviteDigitsText,
              button: '입력하기',
              onPressed: _openSettings,
            )
          else if (_perms.sms == false)
            _InviteCard(
              key: const ValueKey('invite_sms'),
              icon: Icons.sms_outlined,
              text: kInviteSmsText,
              button: '허용하기',
              onPressed: _enableSms,
            ),
          if (pending.isNotEmpty) ...[
            _SectionTitle('분류 대기 ${pending.length}건'),
            for (final e in pending)
              _PendingCard(
                key: ValueKey('pending_${e.id}'),
                e: e,
                rec: _vendors.recommend(e.merchant),
                onCar: () => _classify(e, kCar, askBulk: true),
                onOps: () => _classify(e, kOps, askBulk: true),
                onIgnore: () => _classify(e, kIgnored),
              ),
          ],
          if (otherPending > 0) _OtherPendingLine(count: otherPending, onTap: _openUnclassified),
          // 2.1.2: 다른 달 줄과 내역 사이 여백 줄임 (예전 12)
          if (pending.isNotEmpty || otherPending > 0) const SizedBox(height: 2),
          if (_importHint)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: OutlinedButton.icon(
                key: const ValueKey('import_hint'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                icon: const Icon(Icons.history),
                label: const Text('지난 문자 불러오기'),
                onPressed: _importInbox,
              ),
            ),
          if (showCheck)
            _CheckBanner(
              count: issues.length,
              onOpen: _openCheck,
              onClose: () async {
                await widget.store.setCheckBannerClosed(issues.map((i) => i.key));
                setState(() {});
              },
            ),
          if (monthItems.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                  child: Text(combined ? '이 기간 분류된 내역이 없습니다' : '이 달 분류된 내역이 없습니다',
                      style: const TextStyle(color: Colors.black45))),
            ),
          // 2.2.11: 분류된 내역은 흰 둥근 판 하나에 모아서 (회색 바탕 위)
          if (monthItems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              // Material 이어야 목록 줄 누름 효과가 보인다 (Container 바탕은 가림)
              child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Column(children: [
                for (final (i, e) in monthItems.indexed) ...[
                  // 합산 화면: 달이 바뀌는 지점에 작은 구분선
                  if (combined && (i == 0 || monthItems[i - 1].dateTime.month != e.dateTime.month))
                    _MonthDivider(e.dateTime.month),
                  _ExpenseTile(e: e, onTap: () => _editSheet(e)),
                ],
              ]),
              ),
              ),
            ),
        ];
        if (!_freeze) {
          return RefreshIndicator(
            onRefresh: _pullRefresh,
            child: ListView(
              padding: EdgeInsets.fromLTRB(12, 0, 12, listBottomPad(context)),
              children: [fixed, const SizedBox(height: 6), line, const SizedBox(height: 8), ...below],
            ),
          );
        }
        // 틀고정: 아래 목록은 휴대폰 하단 버튼(내비게이션 바) 위에서 끝난다 → 버튼 뒤로 카드가 깔리지 않게 (2.1.1)
        final navBar = MediaQuery.of(context).viewPadding.bottom;
        // 2.1.9: 요약표 쪽에서 당기면 손가락 따라 내려왔다가 놓으면 튕겨 올라가며 새로고침
        // 2.1.11: 월 줄·제목·요약표는 고정, 구분선 아래(구분선·목록)만 내려온다 (2.1.10 은 단위 줄부터 내려왔음)
        return Column(children: [
          // 2.1.2: 앱바와 월 줄 사이 여백 줄임 (예전 위 8)
          // 제스처 경쟁에 끼지 않는 Listener 로 손가락만 본다 (요약표 좌우 넘김·탭은 그대로)
          Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) => _pullStart = e.position,
            onPointerMove: (e) {
              final st = _pullStart;
              if (st == null) return;
              final d = e.position - st;
              // 거의 세로로 당길 때만 따라 내려옴 (비스듬히 밀면 좌우 넘김과 헷갈리지 않게)
              final next = d.dy > 0 && d.dy > d.dx.abs() * 2 ? (d.dy * 0.45).clamp(0.0, kPullMaxOffset) : 0.0;
              if (next != _pullOffset) setState(() => _pullOffset = next);
            },
            onPointerUp: (e) {
              final st = _pullStart;
              _pullStart = null;
              if (st == null) return;
              final d = e.position - st;
              if (d.dy > kPullToRefreshDistance && d.dy > d.dx.abs() * 2) _refreshKey.currentState?.show();
              _releasePull();
            },
            onPointerCancel: (_) {
              _pullStart = null;
              _releasePull();
            },
            child: Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 6), child: fixed),
          ),
          Transform.translate(offset: Offset(0, _pullOffset), child: line),
          Expanded(
            child: Transform.translate(
              offset: Offset(0, _pullOffset),
              child: Padding(
              padding: EdgeInsets.only(bottom: navBar),
              child: RefreshIndicator(
                key: _refreshKey,
                onRefresh: _pullRefresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  children: below,
                ),
              ),
            ),
            ),
          ),
        ]);
      }),
    );
  }

  /// 내역 편집 시트: [차량비] [운영비], [미분류로 되돌리기] [무시]. [삭제]는 두지 않는다 (v1.20 —
  /// 되돌릴 수 없고, 승인취소 묶음 한쪽만 지우면 묶음이 꼬이고, 지운 문자를 다시 불러오면 새 내역으로 들어오므로 [무시]를 쓴다)
  Future<void> _editSheet(Expense e) async {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: merchantText(e.merchant, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                const SizedBox(width: 8),
                Text(won(e.signedAmount), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ]),
              Text(fmtDateTime(e.dateTime), style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 8),
              _RawBox(e.raw),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: _CategoryButton(
                    label: '차량비',
                    bg: kCarColor,
                    fg: Colors.white,
                    onPressed: () {
                      Navigator.pop(ctx);
                      _classify(e, kCar);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _CategoryButton(
                    label: '운영비',
                    bg: kOpsColor,
                    fg: kOpsText,
                    onPressed: () {
                      Navigator.pop(ctx);
                      _classify(e, kOps);
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), padding: const EdgeInsets.symmetric(horizontal: 10)),
                    icon: const Icon(Icons.undo, size: 18),
                    // 좁은 화면에서도 한 줄 (REQ-67 3: '되돌리 / 기'로 끊기지 않게)
                    label: const FittedBox(fit: BoxFit.scaleDown, child: Text('미분류로 되돌리기', maxLines: 1)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _classify(e, null);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), padding: const EdgeInsets.symmetric(horizontal: 10)),
                    icon: const Icon(Icons.visibility_off_outlined, size: 18),
                    label: const Text('무시', maxLines: 1),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _classify(e, kIgnored);
                    },
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------
// 위젯 조각
// ------------------------------------------------------------------
/// 분류 대기 카드 아래(그 기간 대기가 없으면 그 자리) 작은 한 줄 → 메뉴의 미분류 내역 화면
class _OtherPendingLine extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _OtherPendingLine({required this.count, required this.onTap});
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 8, 2),
            child: Text('${otherPendingLabel(count)} ›', style: const TextStyle(fontSize: 13, color: Color(0xFF5F6368))),
          ),
        ),
      );
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );
}

/// 차량비/운영비 버튼. 추천이 있으면 추천 버튼에 작은 표시([badge])를 달고, 반대 버튼은 연하게([dim]).
/// 연한 버튼도 누르는 건 그대로 된다.
class _CategoryButton extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onPressed;
  final bool dim;
  final String? badge;
  final bool small;

  /// 메인 분류 대기 한 줄 카드용 (높이 40, 글자 15). 추천 표시는 [small] 아닌 것과 같이 버튼 위 말풍선
  final bool compact;
  const _CategoryButton({
    required this.label,
    required this.bg,
    required this.fg,
    required this.onPressed,
    this.dim = false,
    this.badge,
    this.small = false,
    this.compact = false,
  });

  /// [rec] 기준으로 [category] 버튼을 만든다.
  factory _CategoryButton.of(String category, Recommendation? rec, VoidCallback onPressed,
      {bool small = false, bool compact = false, String? label}) {
    final car = category == kCar;
    return _CategoryButton(
      label: label ?? categoryLabel(category),
      bg: car ? kCarColor : kOpsColor,
      fg: car ? Colors.white : kOpsText,
      onPressed: onPressed,
      dim: rec != null && rec.category != category,
      badge: rec != null && rec.category == category ? rec.badge : null,
      small: small,
      compact: compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final button = Opacity(
      opacity: dim ? 0.4 : 1,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          elevation: dim ? 0 : null,
          minimumSize: small
              ? const Size(0, 30)
              : compact
                  ? const Size.fromHeight(40)
                  : const Size.fromHeight(52),
          padding: small || compact ? const EdgeInsets.symmetric(horizontal: 6) : null,
          tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(small ? 4 : 6)),
          textStyle: TextStyle(fontSize: small ? 12 : (compact ? 15 : 18), fontWeight: FontWeight.bold),
        ),
        onPressed: onPressed,
        child: small && badge != null
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                Text(label),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                  child: Text(badge!,
                      style: TextStyle(
                          fontSize: 10, color: bg == kOpsColor ? kOpsText : bg, fontWeight: FontWeight.bold)),
                ),
              ])
            : Text(label),
      ),
    );
    if (badge == null || small) return button;
    final badgeColor = bg == kOpsColor ? kOpsText : bg;
    return Stack(
      clipBehavior: Clip.none,
      fit: small ? StackFit.loose : StackFit.passthrough,
      children: [
        button,
        Positioned(
          top: small ? -9 : (compact ? -9 : -10),
          right: compact ? -2 : 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: badgeColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(badge!, style: TextStyle(fontSize: 10, color: badgeColor, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }
}

class _RawBox extends StatelessWidget {
  final String raw;
  const _RawBox(this.raw);
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: kSubBg, borderRadius: BorderRadius.circular(6)),
        child: Text(raw, style: const TextStyle(fontSize: 12, color: Colors.black54)),
      );
}

class _PendingCard extends StatefulWidget {
  final Expense e;
  final Recommendation? rec;
  final VoidCallback onCar, onOps, onIgnore;
  const _PendingCard({
    super.key,
    required this.e,
    required this.rec,
    required this.onCar,
    required this.onOps,
    required this.onIgnore,
  });

  @override
  State<_PendingCard> createState() => _PendingCardState();
}

/// 한 줄 카드 (2.1.1): [가맹점 / 금액·일시] [차량비] [운영비] [무시]. 문자 원문은 안 보여 준다
/// (원문은 내역 편집 시트에서 볼 수 있음). 추천 표시는 버튼 위 말풍선.
/// 2.1.2: 왼쪽 글자 부분을 누르면 세 줄(가맹점 / 금액 / 날짜·시각)로 펼쳐져 잘린 글자가 다 보이고, 다시 누르면 접힌다.
class _PendingCardState extends State<_PendingCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    final amount = TextSpan(
      text: e.isCancel ? '취소 ${won(e.signedAmount)}' : won(e.amount),
      style: TextStyle(fontWeight: FontWeight.bold, color: e.isCancel ? Colors.red : kText),
    );
    const sub = TextStyle(color: Colors.black54);
    final info = _open
        ? Column(
            key: const ValueKey('pending_open'),
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(e.merchant, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text.rich(amount, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 2),
              Text(fmtShortDateTime(e.dateTime), style: sub.copyWith(fontSize: 13)),
            ],
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            merchantText(e.merchant, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(children: [amount, TextSpan(text: '  ${fmtShortDateTime(e.dateTime)}', style: sub)]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ]);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              key: ValueKey('pending_info_${e.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 150),
                alignment: Alignment.topLeft,
                child: info,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(width: 64, child: _CategoryButton.of(kCar, widget.rec, widget.onCar, compact: true)),
          const SizedBox(width: 6),
          SizedBox(width: 64, child: _CategoryButton.of(kOps, widget.rec, widget.onOps, compact: true)),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 40),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: widget.onIgnore,
            child: const Text('무시', style: TextStyle(color: kSubText)),
          ),
        ]),
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  final String title;
  final VoidCallback onPrev, onNext;
  const _MonthHeader({required this.title, required this.onPrev, required this.onNext});

  /// ◀ ▶ 는 좌우 끝 고정(48×48). 제목 길이가 바뀌어도 화살표는 안 움직이고, 길면 글자만 줄어든다.
  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData icon, VoidCallback onPressed, String tip) => SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            padding: EdgeInsets.zero,
            tooltip: tip,
            onPressed: onPressed,
            icon: Icon(icon, size: 36),
          ),
        );
    return Row(children: [
      arrow(Icons.arrow_left, onPrev, '이전'),
      Expanded(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title,
                maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ),
        ),
      ),
      arrow(Icons.arrow_right, onNext, '다음'),
    ]);
  }
}

/// 요약표 좌우 스와이프. 가로로 충분히(60px 이상 또는 빠른 플릭) 밀었고
/// 가로 움직임이 세로보다 확실히 클 때만 [onSwipe] (왼쪽으로 밀면 1, 오른쪽이면 -1).
/// 제스처 경쟁에 끼지 않는 Listener 라 표 안의 탭(수립 편집·보기 선택)과 목록 세로 스크롤은 그대로.
class _SwipeArea extends StatefulWidget {
  final void Function(int dir) onSwipe;
  final Widget child;
  const _SwipeArea({required this.onSwipe, required this.child});

  @override
  State<_SwipeArea> createState() => _SwipeAreaState();
}

class _SwipeAreaState extends State<_SwipeArea> {
  int? _pointer;
  Offset _start = Offset.zero;
  Duration _startAt = Duration.zero;

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final d = e.position - _start;
    final dt = (e.timeStamp - _startAt).inMicroseconds / 1e6;
    final speed = dt > 0 ? d.dx.abs() / dt : 0;
    final horizontal = d.dx.abs() > d.dy.abs() * 2;
    final far = d.dx.abs() >= 60;
    final flick = d.dx.abs() >= 24 && speed >= 600;
    if (horizontal && (far || flick)) widget.onSwipe(d.dx < 0 ? 1 : -1);
  }

  @override
  // 가로 드래그 인식기를 제스처 경쟁에 넣어, 가로로 먼저 움직이면 바깥 세로 스크롤이 같이 흔들리지 않게 한다.
  // 넘김 판단은 아래 Listener (가로 > 세로×2, 60px 또는 플릭) 그대로.
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) {},
        onHorizontalDragUpdate: (_) {},
        onHorizontalDragEnd: (_) {},
        child: _listener(),
      );

  Widget _listener() => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (_pointer != null) return;
          _pointer = e.pointer;
          _start = e.position;
          _startAt = e.timeStamp;
        },
        onPointerUp: _up,
        onPointerCancel: (e) {
          if (e.pointer == _pointer) _pointer = null;
        },
        child: widget.child,
      );
}

/// 요약표 넘김 전환: 밀린 방향으로 짧게(200ms) 슬라이드. [dir] 0 이면 페이드만.
class _SlideSwitcher extends StatelessWidget {
  final int dir;
  final String childKey;
  final Widget child;
  const _SlideSwitcher({required this.dir, required this.childKey, required this.child});

  @override
  Widget build(BuildContext context) {
    final key = ValueKey(childKey);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        transitionBuilder: (c, anim) {
          // 들어오는 표는 미는 방향 반대편에서, 나가는 표는 미는 방향으로
          final incoming = c.key == key;
          final from = Offset((incoming ? 0.35 : -0.35) * dir, 0);
          return FadeTransition(
            opacity: anim,
            child: SlideTransition(position: Tween(begin: from, end: Offset.zero).animate(anim), child: c),
          );
        },
        child: KeyedSubtree(key: key, child: child),
      ),
    );
  }
}

/// 메인 표 위 작은 한 줄 "확인이 필요한 내역 N건 ›" (닫기 가능)
class _CheckBanner extends StatelessWidget {
  final int count;
  final VoidCallback onOpen, onClose;
  const _CheckBanner({required this.count, required this.onOpen, required this.onClose});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onOpen,
            child: Row(children: [
              const SizedBox(width: 12),
              const Icon(Icons.error_outline, size: 16, color: kOverText),
              const SizedBox(width: 6),
              Expanded(
                child: Text('확인이 필요한 내역 $count건 ›',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kText)),
              ),
              IconButton(
                tooltip: '닫기',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 16, color: kSubText),
                onPressed: onClose,
              ),
            ]),
          ),
        ),
      );
}

/// 월 진행 표시줄 (1~12). 보는 달은 골드 동그라미, 홀짝·짝홀 묶음은 연회색 캡슐,
/// 오늘이 속한 실제 이번 달은 숫자 아래 점, 지난 달은 진한 회색·안 온 달은 연한 회색.
class _MonthStrip extends StatelessWidget {
  final int year;
  final List<DateTime> selected; // 골드 동그라미 (합산 화면이면 두 달)
  final List<DateTime> pair; // 연회색 캡슐 (홀짝·짝홀 묶음)
  final ValueChanged<int> onPick;
  const _MonthStrip({required this.year, required this.selected, required this.pair, required this.onPick});

  static const _capsule = Color(0xFFE1E4E8); // 2.2.11 회색 바탕에서도 보이게
  static const _future = Color(0xFFBDBDBD);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    bool inYear(DateTime d, int m) => d.year == year && d.month == m;
    final inPair = [for (var m = 1; m <= 12; m++) pair.any((d) => inYear(d, m))];

    Widget cell(int m) {
      final isSel = selected.any((d) => inYear(d, m));
      final isNow = now.year == year && now.month == m;
      final past = year < now.year || (year == now.year && m <= now.month);
      // 캡슐: 묶음 안에서 왼쪽 끝·오른쪽 끝만 둥글게 (연도를 넘는 묶음은 이 해에 한 달만 보이므로 양쪽 둥글게)
      BorderRadius? radius;
      if (inPair[m - 1]) {
        final left = m == 1 || !inPair[m - 2];
        final right = m == 12 || !inPair[m];
        radius = BorderRadius.horizontal(
          left: left ? const Radius.circular(15) : Radius.zero,
          right: right ? const Radius.circular(15) : Radius.zero,
        );
      }
      return Expanded(
        child: InkWell(
          onTap: () => onPick(m),
          customBorder: const CircleBorder(),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              height: 30,
              decoration: radius == null ? null : BoxDecoration(color: _capsule, borderRadius: radius),
              alignment: Alignment.center,
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: isSel ? const BoxDecoration(color: kInk, shape: BoxShape.circle) : null,
                child: Text(
                  '$m',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                    color: isSel ? Colors.white : (past ? kSubText : _future),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(color: isNow ? kSubText : null, shape: BoxShape.circle),
            ),
          ]),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [for (var m = 1; m <= 12; m++) cell(m)]),
    );
  }
}

/// 합산 화면 내역 목록에서 달이 바뀌는 지점의 작은 구분선.
class _MonthDivider extends StatelessWidget {
  final int month;
  const _MonthDivider(this.month);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
        child: Row(children: [
          Text('$month월', style: const TextStyle(fontSize: 12, color: kSubText, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          const Expanded(child: Divider(height: 1)),
        ]),
      );
}

/// 수립/사용/잔여 표 (단위: 만원·천원·원 중 고른 것, 참고용). 합계·차량비 수립은 터치해서 입력(연필 표시), 운영비 수립은 자동 계산.
/// 합계·차량비는 여유/주의(80%~)/초과 3단계로 색을 바꾸고, 운영비는 경고 없이 계획보다 더 썼을 때만 작게 알린다.
class _BudgetTable extends StatelessWidget {
  final MonthBudget budget;
  final MonthUsage usage;
  final PeriodMode mode;
  final String modeLabel;
  final ValueChanged<PeriodMode> onMode;
  final VoidCallback? onEditTotal, onEditCar; // null 이면 편집 불가 (합산 화면)

  /// 표시 단위 (표 위 '단위: 만원 ▾' 드롭다운, 기기에 저장)
  final MoneyUnit unit;
  final ValueChanged<MoneyUnit> onUnit;

  /// 보고 있는 기간의 미분류 건수. 1 이상이면 표 숫자를 가리고 분류 안내를 덮는다 (2.1.1)
  final int pendingCount;
  const _BudgetTable({
    required this.unit,
    this.pendingCount = 0,
    required this.onUnit,
    required this.budget,
    required this.usage,
    required this.mode,
    required this.modeLabel,
    required this.onMode,
    required this.onEditTotal,
    required this.onEditCar,
  });

  // 표 안에서는 초록=차량비, 노랑=운영비 전용. 잔여 열은 네이비 계열, 경고는 빨강 하나.
  static const _opsTitleText = Color(0xFF3E2C00);
  static const _navy = Color(0xFF1F3A68);
  static const _remainHeadBg = Color(0xFFE3E9F3);
  static const _remainBg = Color(0xFFF1F4F9);
  static const _red = Color(0xFFD93025);

  /// 표 칸. 높이를 고정해 둬야 행이 접히지 않는다. 수립 칸은 [onTap] 으로 터치 입력.
  Widget _cell(String text,
      {Color? bg, Color? fg, bool bold = false, double size = 16, VoidCallback? onTap, double hPad = 8}) {
    Widget child = Container(
      color: bg,
      constraints: const BoxConstraints(minHeight: 42),
      padding: EdgeInsets.symmetric(vertical: 9, horizontal: hPad),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text,
            style: TextStyle(
                fontSize: size, color: fg ?? kText, fontWeight: bold ? FontWeight.bold : FontWeight.w500)),
      ),
    );
    if (onTap == null) return child;
    // 숫자는 가운데 그대로, 연필은 칸 오른쪽 아래 구석에 겹쳐 둔다.
    child = Stack(children: [
      child,
      const Positioned(right: 3, bottom: 3, child: Icon(Icons.edit, size: 13, color: Colors.black38)),
    ]);
    return InkWell(onTap: onTap, child: child);
  }

  /// 합계·차량비 잔여 칸. 가장 눈에 띄게. 주의는 숫자만 빨강, 초과는 빨간 칸에 흰 글씨.
  /// 차량비는 언제나 자기 값 (REQ-48·49 의 합계 잔여 보정은 REQ-50 에서 철회).
  Widget _remain(int? plan, int? rem, {VoidCallback? onWarn}) {
    final level = remainLevel(plan, rem);
    final over = level == BudgetLevel.over;
    final cell = _cell(
      remainingIn(rem, unit),
      bg: over ? _red : _remainBg,
      fg: switch (level) {
        BudgetLevel.ok => _navy,
        BudgetLevel.warn => _red,
        BudgetLevel.over => Colors.white,
      },
      bold: true,
      size: 18,
      // 경고 아이콘이 있으면 좌우 여백을 넓혀 숫자가 아이콘과 겹치지 않게 (가운데는 그대로)
      hPad: onWarn == null ? 8 : 24,
    );
    if (onWarn == null) return cell;
    // 차량비 잔여 경고 (REQ-52): 칸 오른쪽 위 모서리에 주황 '!' 아이콘, 칸 어디를 눌러도 안내
    return InkWell(
      key: const ValueKey('car_remain_warn'),
      onTap: onWarn,
      child: Stack(children: [
        cell,
        const Positioned(
          right: 0,
          top: 0,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: EdgeInsets.only(top: 2, right: 2),
                child: WarnBadge(size: 19),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  /// 차량비 잔여 경고 팝업 (REQ-55: 공용 안내 팝업, 숫자 칸 두 개 + 줄 나눈 본문)
  void _showCarWarn(BuildContext context, int carRem, int totalRem) => showNoticeDialog(
        context,
        icon: const WarnBadge(size: 26),
        title: kCarRemainWarnTitle,
        stats: [
          NoticeStat('차량비 잔여', moneyWithUnit(carRem, unit)),
          NoticeStat('전체 잔여', totalRemainWithUnit(totalRem, unit), highlight: true),
        ],
        body: carRemainWarnMessage(carRem, totalRem, unit),
      );

  /// '단위: 만원 ▾' → 만원 / 천원 / 원
  Widget _unitButton() => PopupMenuButton<MoneyUnit>(
        initialValue: unit,
        onSelected: onUnit,
        tooltip: '단위',
        position: PopupMenuPosition.under,
        itemBuilder: (_) => [
          for (final u in MoneyUnit.values)
            PopupMenuItem(
              value: u,
              height: 40,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 24, child: u == unit ? const Icon(Icons.check, size: 18) : null),
                Text(u.label, style: const TextStyle(fontSize: 14)),
              ]),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text('단위: ${unit.label} ▾', style: const TextStyle(fontSize: 13, color: kSubText)),
        ),
      );

  /// 단위 옆 작은 ⓘ (만원·천원일 때만). 누르면 반올림 안내 (REQ-51, REQ-67 6: 글자 '(반올림)' 대신 아이콘)
  Widget _roundingButton(BuildContext context) => Tooltip(
        message: kRoundingTooltip,
        child: InkResponse(
          radius: 16,
          onTap: () => showNoticeDialog(
            context,
            icon: const NoticeInfoIcon(),
            title: kRoundingTitle,
            body: kRoundingNote,
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Icon(Icons.info_outline, size: 15, color: Color(0xFF9AA0A6), semanticLabel: kRoundingTooltip),
          ),
        ),
      );

  Widget _modeButton(BuildContext context) => PopupMenuButton<PeriodMode>(
        initialValue: mode,
        onSelected: onMode,
        tooltip: '보기 기간',
        position: PopupMenuPosition.under,
        itemBuilder: (_) => [
          for (final m in PeriodMode.values)
            PopupMenuItem(
              value: m,
              height: 40,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 24, child: m == mode ? const Icon(Icons.check, size: 18) : null),
                Flexible(
                  child: Text(periodModeLabel(m),
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                ),
              ]),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text('$modeLabel ▾',
              style: const TextStyle(fontSize: 13, color: kText, fontWeight: FontWeight.w600)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // 사용 칸은 초과일 때만 빨간 글씨 (주의 단계 색 없음)
    Widget used(int won, int? plan) => _cell(money(won, unit), fg: isOverBudget(won, plan) ? _red : null);
    final totalRem = remaining(budget.total, usage.total);
    final carRem = remaining(budget.car, usage.car);
    final carWarn = carRemainWarn(carRem, totalRem);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          _unitButton(),
          if (showsRounding(unit)) _roundingButton(context),
          const SizedBox(width: 4),
          _modeButton(context),
        ]),
        const SizedBox(height: 2),
        // 미분류가 남아 있으면 숫자가 틀린 채로 보이지 않게 표를 가리고 안내를 덮는다 (2.1.1, 크기는 그대로 둬서 화면이 안 출렁임)
        Stack(children: [
          // 2.1.9: 미분류가 있으면 표 자리를 비워 두지 않고 파란 안내만 (표 높이의 절반쯤으로 줄어 아래 미분류가 더 보임)
          Visibility(
            visible: pendingCount == 0,
            // 2.2.11: 바깥 테두리 없이 흰 둥근 판 + 안쪽 연한 줄만
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: Table(
          border: const TableBorder(
            horizontalInside: BorderSide(color: Color(0xFFECEEF0)),
            verticalInside: BorderSide(color: Color(0xFFECEEF0)),
          ),
          columnWidths: const {
            0: FlexColumnWidth(1.0),
            1: FlexColumnWidth(1.1),
            2: FlexColumnWidth(1.1),
            3: FlexColumnWidth(1.4),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(children: [
              _cell('', bg: kSubBg),
              _cell('수립', bg: kSubBg, bold: true),
              _cell('사용', bg: kSubBg, bold: true),
              _cell('잔여', bg: _remainHeadBg, fg: _navy, bold: true),
            ]),
            TableRow(children: [
              _cell('합계', bg: kSubBg, bold: true),
              _cell(moneyOrDash(budget.total, unit), onTap: onEditTotal),
              used(usage.total, budget.total),
              _remain(budget.total, totalRem),
            ]),
            TableRow(children: [
              _cell('차량비', bg: kCarColor, fg: Colors.white, bold: true),
              _cell(moneyOrDash(budget.car, unit), onTap: onEditCar),
              used(usage.car, budget.car),
              _remain(budget.car, carRem, onWarn: carWarn ? () => _showCarWarn(context, carRem!, totalRem!) : null),
            ]),
            TableRow(children: [
              _cell('운영비', bg: kOpsColor, fg: _opsTitleText, bold: true),
              // 자동 계산. 음수면 입력 오류(차량비 수립 > 합계 수립)
              _cell(moneyOrDash(budget.ops, unit),
                  bg: budget.opsInvalid ? kOverBg : null,
                  fg: budget.opsInvalid ? kOverText : kSubText,
                  bold: budget.opsInvalid),
              _cell(money(usage.ops, unit)), // 운영비는 항상 기본색
              _cell('', bg: Colors.white), // 운영비 잔여는 항상 빈 흰 칸
            ]),
          ],
              ),
            ),
          ),
          if (pendingCount > 0) const PendingCover(),
        ]),
        if (budget.opsInvalid)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('차량비 수립이 합계 수립보다 큽니다', style: TextStyle(fontSize: 12, color: kOverText)),
          ),
      ],
    );
  }
}

/// 요약표 자리에 덮는 안내 (2.1.1): 보고 있는 기간에 미분류가 있으면 표 대신
class PendingCover extends StatelessWidget {
  const PendingCover({super.key});

  static const color = Color(0xFF2F80ED); // 앱 아이콘과 같은 밝은 파랑

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
        // 2.1.8: 위아래 여백 줄여 아래 미분류 카드가 더 보이게 (예전 바깥 14, 안 세로 8)
        // 2.1.10: 표 높이 대신 글자 높이만 쓰니 너무 납작해서, 예전(표 높이)과 2.1.9 의 중간쯤으로 여백을 조금 줌
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Container(
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              kPendingCoverText,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600, height: 1.5),
            ),
          ),
        ),
      );
}

/// 내역 칸 맨 위 유도 카드 (2.1.8)
const kInviteSmsText = '문자 읽기를 허용하면\n카드 결제가 자동으로 기록됩니다';
const kInviteDigitsText = '카드번호 끝 4자리를 넣어야\n카드 문자를 찾을 수 있습니다';

/// 요약표 쪽에서 이만큼(논리 픽셀) 아래로 당기면 새로고침
const kPullToRefreshDistance = 80.0;

/// 요약표 당기기에서 화면이 최대로 내려오는 거리
const kPullMaxOffset = 110.0;

class _InviteCard extends StatelessWidget {
  final IconData icon;
  final String text, button;
  final VoidCallback onPressed;
  const _InviteCard({super.key, required this.icon, required this.text, required this.button, required this.onPressed});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF2FE),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Icon(icon, color: PendingCover.color),
          const SizedBox(width: 10),
          Expanded(child: Text(keepWords(text), style: const TextStyle(fontSize: 14, height: 1.4))),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PendingCover.color),
            onPressed: onPressed,
            child: Text(button),
          ),
        ]),
      );
}

const kPendingCoverText = '미분류 내역이 있습니다\n↓ 차량비 / 운영비로 구분해 주십시오 ↓';

/// 같은 가맹점 일괄 분류 확인 문구 (2.1.1: 가맹점 이름 없이 두 줄)
String bulkClassifyMessage(int n, String cat, {bool ignored = false}) =>
    '동일업체 ${ignored ? '무시·대기 ' : ''}내역 $n건도\n${categoryLabel(cat)}로 분류하시겠습니까?';

class _ExpenseTile extends StatelessWidget {
  final Expense e;
  final VoidCallback onTap;
  const _ExpenseTile({required this.e, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ignored = e.category == kIgnored;
    final d = e.dateTime;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: CategoryBadge(e.category),
      title: merchantText(e.merchant, style: TextStyle(color: ignored ? Colors.black38 : null)),
      subtitle: Text('${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}'
          '${e.isCancel ? ' · 승인취소' : ''}'),
      trailing: Text(
        won(e.signedAmount),
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: ignored ? Colors.black38 : (e.isCancel ? Colors.red : null),
          decoration: ignored ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }
}
