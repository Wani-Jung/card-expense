import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'disclosure.dart';
import 'expense.dart';
import 'ingest.dart';
import 'layout.dart';
import 'native.dart';
import 'notice_dialog.dart';
import 'sms_parser.dart';

/// 지난 문자 불러오기: 기간을 고르고 → 미리보기('이 기간 승인 문자 n건 (새 n · 중복 n)') → [불러오기].
/// SMS·MMS·RCS 후보 저장소 공통. 기간은 시작일 0시 ~ 종료일 다음 날 0시(미포함).
/// 메뉴의 [ImportRangeScreen] 과 사전입력사항 3단계(REQ-54)가 같은 [ImportRangePanel]·[previewImportRange] 를 쓴다.

/// 미리보기 결과 (아직 넣지 않은 상태). [불러오기]를 누르면 이걸 돌려준다.
class ImportPreview {
  final InboxScan scan;
  final IngestReport report;

  /// 서로 다른 승인 건 수. 같은 문자가 SMS 와 RCS 후보 저장소에서 겹쳐 읽혀도 한 건으로 센다.
  /// 없으면 분류 결과 합계.
  final int? unique;

  /// 진단용: 그중 발신번호가 맞아서 찾은 승인 건 수
  final int bySender;

  /// 읽은 기간의 끝(미포함). 불러오기를 하면 여기까지를 '확인한 시점'으로 기억한다(2.1.7 자동 확인 기준점)
  final DateTime? end;
  const ImportPreview(this.scan, this.report, {this.unique, this.bySender = 0, this.end});

  /// 기간 안의 승인 문자 (새 + 중복 + 무시했던)
  int get approvals => unique ?? report.fresh.length + report.dup + report.ignoredHits.length;

  /// 이미 들어와 있는 건 (겹쳐 읽힌 것 빼고)
  int get duplicates => approvals - report.fresh.length - report.ignoredHits.length;

  String get summary => [
    '새 ${report.fresh.length}',
    '중복 $duplicates',
    if (report.ignoredHits.isNotEmpty) '무시했던 ${report.ignoredHits.length}',
  ].join(' · ');
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// 기본 기간: 1년 전 ~ 오늘
({DateTime from, DateTime to}) defaultImportRange(DateTime now) =>
    (from: DateTime(now.year - 1, now.month, now.day), to: _day(now));

enum QuickRange {
  thisMonth('이번 달'),
  months3('최근 3개월'),
  year1('최근 1년');

  final String label;
  const QuickRange(this.label);

  /// 시작일·종료일 (둘 다 그날 포함)
  ({DateTime from, DateTime to}) range(DateTime now) {
    final today = _day(now);
    return switch (this) {
      thisMonth => (from: DateTime(now.year, now.month, 1), to: today),
      months3 => (from: DateTime(now.year, now.month - 3, now.day), to: today),
      year1 => defaultImportRange(now),
    };
  }
}

/// 고른 빠른 선택 표시 색 (2.2.11 포인트 색 [kInk], 예전 네이비)
const kQuickSelected = kInk;

/// 시작일·종료일이 이 빠른 선택의 기간과 같은지 (달력으로 직접 바꾸면 표시가 꺼짐)
bool quickSelected(QuickRange q, DateTime from, DateTime to, DateTime now) {
  final r = q.range(now);
  return _day(from) == r.from && _day(to) == r.to;
}

/// 기간이 잘못됐으면 이유, 괜찮으면 null. 1년보다 이른 시작일은 허용.
String? importRangeError(DateTime from, DateTime to, DateTime now) {
  final today = _day(now);
  if (_day(to).isAfter(today) || _day(from).isAfter(today)) return '미래 날짜는 고를 수 없습니다';
  if (_day(from).isAfter(_day(to))) return '시작일이 종료일보다 늦습니다';
  return null;
}

/// 네이티브 조회 범위 [from 0시, to 다음 날 0시)
({DateTime start, DateTime end}) importQueryRange(DateTime from, DateTime to) =>
    (start: _day(from), end: DateTime(to.year, to.month, to.day + 1));

/// 기간의 문자를 읽어 분류만 해 본다 (아직 넣지 않음). 메뉴·사전입력 공용.
/// [existing] 지금 저장된 내역 (id → 내역).
Future<ImportPreview> previewImportRange(
  DateTime start,
  DateTime end, {
  required String digits,
  required Map<String, Expense> existing,
}) async {
  final scan = inRangeOnly(await Native.readSmsInbox(start, end), start, end);
  return importPreviewOf(scan, digits: digits, existing: existing, end: end);
}

// ---------------- 앱 열 때 자동 확인 (2.1.7) ----------------
// 알림 감지가 끊겨 놓친 문자를 메우려고, 앱을 열 때(그리고 문자 읽기를 켰을 때) 문자함을 한 번 훑는다.
// - '지난 문자 불러오기'를 한 번이라도 한 사람만(기준점이 있어야). 처음엔 사용자가 기간을 직접 고른다(REQ-69)
// - 기준점 날짜 0시(그날 포함)부터 지금까지 전부. 기간 제한 없음(카드 승인 문자만이라 양이 적다)
// - 새 문자만 넣는다. 무시했던 문자는 그대로 두고 되살리기 창도 안 띄운다
// - 문자 권한이 켜져 있을 때만. 꺼져 있던 동안은 기준점이 멈춰 있다가 켜면(앱으로 돌아오면) 몰아서 채운다

/// 불러오기·자동 확인 뒤 새 기준점: 읽은 끝과 지금 중 이른 쪽. 예전 기준점보다 뒤로 가지는 않는다
DateTime catchUpMarkAfter(DateTime? old, DateTime readEnd, DateTime now) {
  final m = readEnd.isAfter(now) ? now : readEnd;
  return old != null && old.isAfter(m) ? old : m;
}

/// 자동 확인으로 읽을 기간: [기준점 날짜 0시, 지금+1분)
({DateTime start, DateTime end}) catchUpRange(DateTime mark, DateTime now) =>
    (start: _day(mark), end: now.add(const Duration(minutes: 1)));

/// 새로고침 결과 문구: 넣은 게 있으면 '분류 대기에 n건 넣었어요', 없으면 아래
const kRefreshNothing = '새 결제 문자가 없습니다';

/// 새로고침했는데 '지난 문자 불러오기'를 한 번도 안 했을 때 안내 팝업 (2.1.7)
const kRefreshNeedImportTitle = '지난 문자 불러오기를 먼저 해 주십시오';
const kRefreshNeedImportBody = '지난 문자 불러오기를 한 번 하면,\n그 뒤로는 새로고침할 때\n이후의 카드 문자를 찾아 채웁니다.';

/// 새로고침했는데 문자 권한이 꺼져 있을 때 안내 팝업 (2.1.7). [권한 켜기] → 안내 화면 → 권한 창 → 지난 문자 불러오기
const kRefreshNeedSmsTitle = '문자 권한을 켜 주십시오';
const kRefreshNeedSmsBody = '새로고침으로 카드 문자를 채우려면\n문자 읽기 권한이 필요합니다.';

/// 기준점이 없을 때 저장된 내역으로 잡는 기준점 (2.1.7): 가장 최근 결제 일시. 내역이 없으면 null(아무것도 안 함)
/// — 업데이트로 온 기존 사용자·불러오기 없이 실시간으로 한 건이라도 들어온 사용자도 그 뒤로는 빈틈 없이 채워지게
DateTime? seedMarkFrom(Iterable<DateTime> dates) {
  DateTime? latest;
  for (final d in dates) {
    if (latest == null || d.isAfter(latest)) latest = d;
  }
  return latest;
}

/// 불러오기 버튼을 보일지 (2.1.7): 문자 권한이 켜져 있고 불러오기를 한 번도 안 했을 때, 최근 1년(불러오기 기본 기간)
/// 문자함에 아직 안 들어온 카드 승인 문자가 있는지만 조용히 본다. 넣지 않고, 몇 건인지도 보여 주지 않는다
Future<bool> hasImportable({required String digits, required Map<String, Expense> existing, DateTime? now}) async {
  final r = defaultImportRange(now ?? DateTime.now());
  final q = importQueryRange(r.from, r.to);
  final p = await previewImportRange(q.start, q.end, digits: digits, existing: existing);
  return p.report.fresh.isNotEmpty;
}

/// 자동 확인을 해도 되는지
bool catchUpAllowed({required DateTime? mark, required bool? smsGranted, required String digits}) =>
    mark != null && smsGranted == true && digits.isNotEmpty;

/// 고른 기간 [start, end) 밖의 문자는 버린다 (REQ-69). 네이티브도 거르지만, 저장소마다 날짜 칸·단위가 달라
/// 혹시 넘어온 게 있어도 미리보기·불러오기 둘 다에 안 들어가게 한 번 더.
InboxScan inRangeOnly(InboxScan scan, DateTime start, DateTime end) {
  final kept = [
    for (final r in scan.items)
      if (!r.receivedAt.isBefore(start) && r.receivedAt.isBefore(end)) r,
  ];
  return kept.length == scan.items.length ? scan : InboxScan(kept, scan.addrSamples);
}

/// 읽어 온 문자를 분류한다 (REQ-59). 같은 문자가 SMS 와 RCS 후보 저장소 등에서 두 번 읽히면 **한 번만** 센다 —
/// 그래야 미리보기('새 n · 중복 n')와 불러온 뒤 결과 알림의 숫자가 같다. 중복은 이미 저장된 내역과 겹친 것만.
/// 승인 문자로 읽히는 건 승인 id 로, 아닌 건 본문으로 같은지 본다.
ImportPreview importPreviewOf(InboxScan scan, {required String digits, required Map<String, Expense> existing, DateTime? end}) {
  final seen = <String>{};
  final unique = <RawSms>[];
  final senderIds = <String>{}; // 발신번호로 찾은 승인 건 (어느 저장소에서든 한 번이라도)
  for (final r in scan.items) {
    final id = parseSms(r.body, cardDigits: digits, receivedAt: r.receivedAt)?.id;
    if (id != null && r.bySender) senderIds.add(id);
    if (seen.add(id ?? 'raw:${r.body.trim()}')) unique.add(r);
  }
  final report = classifyMessages(unique, digits: digits, existing: existing);
  return ImportPreview(
    scan,
    report,
    unique: report.fresh.length + report.dup + report.ignoredHits.length,
    bySender: senderIds.length,
    end: end,
  );
}

/// 사전입력 3단계용: 문자 권한이 없으면 안내 화면(disclosure) → 시스템 권한 창 → 결과를 기다린다.
/// 허용되면 true, [나중에]·거부·영구 거부면 false. (권한 창 결과는 앱이 다시 앞으로 올 때 확인한다)
Future<bool> ensureSmsForImport(
  BuildContext context, {
  Future<PermStatus> Function()? status,
  Future<bool> Function(BuildContext)? request,
}) async {
  final check = status ?? Native.permissionStatus;
  if ((await check()).sms == true) return true;
  if ((await check()).smsBlocked) return false;
  if (!context.mounted) return false;
  final resumed = Completer<void>();
  final listener = AppLifecycleListener(onResume: () {
    if (!resumed.isCompleted) resumed.complete();
  });
  try {
    if (!await (request ?? requestSmsWithDisclosure)(context)) return false;
    // 권한 창이 닫히면 앱이 다시 앞으로 온다. 혹시 신호를 놓쳐도 1분 뒤에는 상태만 보고 끝낸다
    for (var i = 0; i < 120 && !resumed.isCompleted; i++) {
      final st = await check();
      if (st.sms == true) return true;
      if (st.smsBlocked && i > 0) return false; // 창 없이 바로 거부로 끝남 (다시 묻지 않음)
      await Future.any([resumed.future, Future<void>.delayed(const Duration(milliseconds: 500))]);
    }
    return (await check()).sms == true;
  } finally {
    listener.dispose();
  }
}

/// 메뉴 > 결제내역 입력 > 지난 문자 불러오기 (기본 기간 최근 1년). [불러오기]를 누르면 미리보기를 돌려준다.
class ImportRangeScreen extends StatelessWidget {
  /// 기간의 문자를 읽어 분류만 해 본다 ([start, end) 밀리초 기준)
  final Future<ImportPreview> Function(DateTime start, DateTime end) preview;

  /// 테스트용 시계 (없으면 지금)
  final DateTime Function()? clock;
  const ImportRangeScreen({super.key, required this.preview, this.clock});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('지난 문자 불러오기')),
    body: ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, listBottomPad(context)),
      children: [
        ImportRangePanel(
          preview: preview,
          clock: clock,
          onConfirm: (r) => Navigator.pop(context, r),
          // 미리보기에 이미 '이미 있는 문자 n건'이 보이므로 넣을 게 없으면 결과 팝업 없이 닫는다 (REQ-66 C)
          onNothing: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

/// 기간 고르기(시작일·종료일 + 빠른 선택) → [이 기간 문자 확인] 미리보기 → [불러오기]/[확인].
/// 메뉴 화면과 사전입력 3단계가 같이 쓴다.
class ImportRangePanel extends StatefulWidget {
  final Future<ImportPreview> Function(DateTime start, DateTime end) preview;

  /// [불러오기]를 눌렀을 때 (새로 넣을·되살릴 게 없을 때 [onNothing] 이 없으면 [닫기]도 이걸 부른다)
  final void Function(ImportPreview result) onConfirm;

  /// 넣을 게 없을 때 [닫기] (메뉴 화면: 결과 팝업 없이 그냥 닫기). 없으면 [onConfirm]
  final VoidCallback? onNothing;

  /// 처음 기간 (없으면 최근 1년)
  final ({DateTime from, DateTime to}) Function(DateTime now)? initialRange;

  /// 미리보기 전에 할 일 (사전입력: 카드 설정 저장·문자 권한). false 면 미리보기를 하지 않는다
  final Future<bool> Function()? beforePreview;

  /// 위쪽 한 줄 설명을 보일지
  final bool showIntro;
  final DateTime Function()? clock;

  const ImportRangePanel({
    super.key,
    required this.preview,
    required this.onConfirm,
    this.onNothing,
    this.initialRange,
    this.beforePreview,
    this.showIntro = true,
    this.clock,
  });

  @override
  State<ImportRangePanel> createState() => _ImportRangePanelState();
}

class _ImportRangePanelState extends State<ImportRangePanel> {
  late DateTime _from, _to;
  DateTime _now() => (widget.clock ?? DateTime.now)();
  ImportPreview? _result;
  bool _loading = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    final r = (widget.initialRange ?? defaultImportRange)(_now());
    _from = r.from;
    _to = r.to;
  }

  void _set(DateTime from, DateTime to) => setState(() {
    _from = from;
    _to = to;
    _result = null; // 기간이 바뀌면 미리보기 다시
    _failure = null;
  });

  Future<void> _pick({required bool start}) async {
    final now = _now();
    final d = await showDatePicker(
      context: context,
      initialDate: start ? _from : _to,
      firstDate: DateTime(2000),
      lastDate: _day(now), // 미래 날짜는 고를 수 없게
      helpText: start ? '시작일' : '종료일',
      // 2.1.11: 앱 문구 한국어(main.dart locale ko)라 '2026년 12월'·요일 일~토·[취소][확인]. 글자 입력 모드(연필)는 숨김
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (d == null) return;
    start ? _set(d, _to) : _set(_from, d);
  }

  Future<void> _runPreview() async {
    final q = importQueryRange(_from, _to);
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      if (widget.beforePreview != null && !await widget.beforePreview!()) return;
      final r = await widget.preview(q.start, q.end);
      if (mounted) setState(() => _result = r);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _failure = e.code == 'NO_PERMISSION' ? '문자 권한을 먼저 허용해 주십시오' : '읽기 실패: ${e.message}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmt(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final now = _now();
    final error = importRangeError(_from, _to, now);
    final r = _result;
    Widget dateBox(String label, DateTime d, bool start) => Expanded(
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: () => _pick(start: start),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF5F6368))),
            const SizedBox(height: 2),
            Text(_fmt(d), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1F1F1F))),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showIntro) ...[
          Text(
            keepWords('고른 기간의 문자함(SMS·MMS·RCS)에서 카드 승인 문자만 찾습니다.'),
            style: const TextStyle(fontSize: 13, color: Color(0xFF5F6368)),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            dateBox('시작일', _from, true),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('~')),
            dateBox('종료일', _to, false),
          ],
        ),
        const SizedBox(height: 10),
        // 빠른 선택 3개는 어느 폰에서도 한 줄 (2.1.1: '지난달' 뺌, 칸을 똑같이 나누고 글자는 줄여서라도 한 줄)
        Row(
          children: [
            for (final q in QuickRange.values) ...[
              if (q != QuickRange.values.first) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  key: ValueKey('quick_${q.name}'),
                  // 지금 기간이 이 빠른 선택과 같으면 고른 것으로 표시: 네이비 채움 + 흰 글자 (2.1.1, 퀴즈 선택 칩과 같은 색)
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    foregroundColor: quickSelected(q, _from, _to, now) ? Colors.white : const Color(0xFF1F1F1F),
                    backgroundColor: quickSelected(q, _from, _to, now) ? kQuickSelected : null,
                    side: BorderSide(color: quickSelected(q, _from, _to, now) ? kQuickSelected : const Color(0xFFDADCE0)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    final x = q.range(now);
                    _set(x.from, x.to);
                  },
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(q.label, maxLines: 1)),
                ),
              ),
            ],
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(error, style: const TextStyle(color: Color(0xFFD93025), fontSize: 13)),
          ),
        const SizedBox(height: 16),
        if (r == null)
          FilledButton(
            onPressed: error != null || _loading ? null : _runPreview,
            child: _loading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('이 기간 문자 확인'),
          )
        else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFF1F4F9), borderRadius: BorderRadius.circular(10)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 제목을 길게 누르면 숨은 진단 (찾은 문자·발신번호 일치·주소 형식만)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: () => showDialog<void>(context: context, builder: (_) => importDiagDialog(r)),
                  child: Text(
                    r.approvals == 0 ? kNoApprovalTitle : '이 기간 승인 문자 ${r.approvals}건',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 4),
                if (r.approvals == 0)
                  Text(keepWords(kNoApprovalBody), style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF3C4043)))
                else
                  for (final l in resultLines(
                    fresh: r.report.fresh.length,
                    dup: r.duplicates,
                    ignored: r.report.ignoredHits.length,
                  ))
                    Text(l, style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF3C4043))),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (r.report.fresh.isEmpty && r.report.ignoredHits.isEmpty)
            OutlinedButton(onPressed: widget.onNothing ?? () => widget.onConfirm(r), child: const Text('닫기'))
          else
            FilledButton(onPressed: () => widget.onConfirm(r), child: const Text('불러오기')),
        ],
        if (_failure != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_failure!, style: const TextStyle(color: Color(0xFFD93025), fontSize: 13)),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------
// 불러오기 결과 (REQ-61): 검사 건수 같은 진단 숫자는 빼고 경우별로 한두 줄. 진단은 제목 길게 누르기로만
// ------------------------------------------------------------------

/// 새로 넣었을 때 (메인 스낵바·사전입력 3단계 공용). 중복이 있으면 한 줄 더
String importAddedMessage(int added, int skipped) =>
    ['분류 대기에 $added건 넣었습니다', if (skipped > 0) '이미 있던 $skipped건은 건너뛰었습니다'].join('\n');

const kNoNewImportTitle = '새로 불러온 문자가 없습니다';
const kNoApprovalTitle = '이 기간엔 카드 승인 문자가 없습니다';
const kNoApprovalBody = '카드 문자 설정의 카드번호 끝 4자리가\n맞는지 확인해 보십시오.';
String noNewImportBody(int n) => '이 기간 카드 승인 문자 $n건은\n모두 이미 들어와 있습니다.';

/// 새로 넣은 게 없을 때의 팝업. 승인 문자가 아예 없으면 카드번호 확인 안내 + [카드 문자 설정] 작은 링크.
/// 제목을 길게 누르면 [importDiagDialog] (검사 건수·주소 형식).
Widget importResultDialog(BuildContext context, ImportPreview p, {VoidCallback? onCardSettings}) {
  final none = p.approvals == 0;
  return NoticeDialog(
    icon: const NoticeInfoIcon(),
    title: none ? kNoApprovalTitle : kNoNewImportTitle,
    body: none ? kNoApprovalBody : noNewImportBody(p.approvals),
    onTitleLongPress: () => showDialog<void>(context: context, builder: (_) => importDiagDialog(p)),
    child: none && onCardSettings != null
        ? Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              onPressed: () {
                Navigator.pop(context);
                onCardSettings();
              },
              child: const Text('카드 문자 설정'),
            ),
          )
        : null,
  );
}

/// 숨은 진단 (결과 팝업·미리보기 제목 길게 누르기): 찾은 카드 승인 문자, 그중 발신번호 일치, 주소 형식만.
/// 문자함 전체를 몇 건 봤는지는 보여 주지 않는다 (REQ-66 B: 다른 문자도 앱에 들어간다고 오해하지 않게)
Widget importDiagDialog(ImportPreview p) => NoticeDialog(
  title: '불러오기 진단',
  stats: [
    NoticeStat('찾은 카드 승인 문자', '${p.approvals}건'),
    NoticeStat('그중 발신번호 일치', '${p.bySender}건'),
  ],
  body: '',
  child: p.scan.addrSamples.isEmpty
      ? null
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SelectableText(
            '카드 승인 문자의 주소 형식\n${p.scan.addrSamples.join('\n')}',
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
        ),
);
