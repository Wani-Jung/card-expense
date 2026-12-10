import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'addon_sheet.dart';
import 'flavor.dart';
import 'layout.dart';
import 'native.dart';
import 'notice_dialog.dart';

/// 우측 상단 톱니 → 메뉴 화면. 섹션 제목 없이 한 목록, 항목 사이엔 얇은 구분선만.
/// '결제내역'은 그 자리에서 펼친다 (2.1.1: 예전 '결제내역 입력'·'내역 관리'를 합침, '사전입력사항'은 뺌 — 기능이 모두 다른 항목에 있음).
/// 접힌 상태는 스크롤 없이 한 화면에.
/// 모든 항목은 메뉴를 닫지 않고 메뉴 위에 화면을 띄운다 → 뒤로가기 하면 메뉴로. 돌아오면 건수·설명을 다시 읽고
/// 펼침 상태는 그대로. 업데이트 확인은 메뉴에 머문 채 진행 표시와 결과 창을 띄운다.
/// 개인정보처리방침 열기 확인 (REQ-67 15)
const kPrivacyOpenMessage = '개인정보처리방침을\n브라우저로 엽니다.';

/// 'Made by wani' 를 누르면 뜨는 문의 안내 (2.1.1). 버튼 없이 두 줄 가운데, 바깥을 누르면 닫힘
const kContactMessage = '문의사항, 개선요청은\n2210231로 쪽지 부탁드립니다.';

class ContactDialog extends StatelessWidget {
  const ContactDialog({super.key});

  @override
  Widget build(BuildContext context) => Dialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(28, 32, 28, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(kContactMessage, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, height: 1.6)),
          const SizedBox(height: 16),
          // 오픈소스 라이선스 고지 (2.1.1): Flutter 가 앱에 넣어 둔 패키지 라이선스 원문을 보여 주는 기본 화면
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF80868B),
              textStyle: const TextStyle(fontSize: 12, decoration: TextDecoration.underline),
            ),
            onPressed: () {
              final nav = Navigator.of(context);
              nav.pop(); // 팝업을 닫고 메뉴 위에 라이선스 화면
              nav.push(MaterialPageRoute<void>(builder: (_) => const LicensePage(applicationName: kAppName)));
            },
            child: const Text(kLicenseLabel),
          ),
        ],
      ),
    ),
  );
}

const kLicenseLabel = '오픈소스 라이선스';

/// 메뉴 맨 위 항목 높이 (설명 유무와 상관없이 같게)
const kMenuItemHeight = 64.0;

const kMenuSearchHint = '메뉴 검색';
const kMenuSearchEmpty = '찾는 메뉴가 없어요';

const _chosung = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ';

/// 메뉴 검색 (2.3.7): 띄어쓰기·대소문자 무시하고 포함하면 맞음. 자음만 치면 초성으로도 찾는다 ('ㅇㅅㅈ' → 영수증)
bool menuSearchMatch(String text, String query) {
  String norm(String v) => v.toLowerCase().replaceAll(RegExp(r'\s'), '');
  final t = norm(text), q = norm(query);
  if (q.isEmpty) return false;
  if (t.contains(q)) return true;
  final onlyJamo = q.runes.every((r) => r >= 0x3131 && r <= 0x314E);
  if (!onlyJamo) return false;
  final initials = String.fromCharCodes(t.runes.map((r) {
    if (r < 0xAC00 || r > 0xD7A3) return r;
    return _chosung.codeUnitAt((r - 0xAC00) ~/ 588);
  }));
  return initials.contains(q);
}

/// 검색 결과 한 줄
class _Entry {
  final Widget icon;
  final String title;
  /// 어디 안에 있는지 ('결제내역' 등). 맨 위 항목이면 null
  final String? path;
  /// 화면엔 안 보이는 찾기 낱말
  final String keywords;
  final VoidCallback? onTap;
  const _Entry(this.icon, this.title, this.path, this.keywords, this.onTap);
  bool matches(String q) => menuSearchMatch('$title $keywords', q);
}

class MenuScreen extends StatefulWidget {
  final Future<void> Function() onImport, onPaste, onVendors;

  /// 업데이트 확인. 메뉴를 닫지 않고, 확인하는 동안 항목 오른쪽에 작은 로딩 표시.
  /// null(스토어판)이면 '업데이트 확인' 대신 누를 수 없는 '버전 정보'만 보인다.
  final Future<void> Function()? onUpdate;

  /// 카드 문자 설정 (카드번호·발신번호). 저장하고 돌아오면 설명의 현재 값을 다시 읽는다.
  final Future<void> Function() onSettings;
  final String Function() cardSummary;

  /// 권한 설정. 설명은 "문자 읽기 켜짐 · 알림 감지 꺼짐" 같은 현재 상태 요약(시스템 권한 그대로)
  final Future<void> Function() onPermissions;
  final String Function() permSummary;

  /// 문자 읽기 권한이 꺼져 있으면 true → '권한 설정' 오른쪽에 노란 느낌표 (2.1.1, 2.1.7 부터 시스템 권한만)
  final bool Function() permAlert;

  /// 실험실 (안전 OX Quiz·법령 Quiz 4종). 설명은 안의 항목 이름
  final Future<void> Function() onLab;

  /// 부가기능 타일 (2.3.7: 메인 왼쪽 위 판과 같은 것을 메뉴 '부가기능'에서도 연다, 검색에도 나옴)
  final List<AddonItem> addons;


  /// 내역 관리 건수 (미분류, 확인 필요, 무시한, 확인한 = 차량비·운영비로 분류된 전체). 각 화면에서 돌아오면 다시 센다.
  final ({int pending, int check, int ignored, int confirmed}) Function() counts;
  final Future<void> Function() onUnclassified, onCheck, onIgnored, onConfirmed;

  /// 내역 관리 펼침 맨 아래 '미분류 알림 받기'. [remindBlocked] = 시스템 알림이 꺼져서 OFF 인 상태 (안내 한 줄)
  final bool Function() remindOn, remindBlocked;
  final Future<void> Function(bool on) onRemind;

  const MenuScreen({
    super.key,
    required this.onImport,
    required this.onPaste,
    required this.onVendors,
    this.onUpdate,
    required this.onSettings,
    required this.cardSummary,
    required this.onPermissions,
    required this.permSummary,
    this.permAlert = _noAlert,
    required this.onLab,
    this.addons = const [],
    required this.counts,
    required this.onUnclassified,
    required this.onCheck,
    required this.onIgnored,
    required this.onConfirmed,
    required this.remindOn,
    required this.remindBlocked,
    required this.onRemind,
  });

  static bool _noAlert() => false;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  /// 펼친 항목 (지금은 '결제내역' 하나). 기본 접힘, 확인 필요가 1건 이상이면 펼친 채 시작
  late String? _expanded = widget.counts().check > 0 ? 'records' : null;
  void _toggle(String key) => setState(() => _expanded = _expanded == key ? null : key);

  /// 진행 중인 항목 (오른쪽 작은 로딩): 'update' 업데이트 확인
  final _busy = <String>{};
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  static const _subBg = Color(0xFFF8F9FA);

  /// 검색 중이면 앱바가 검색 칸. 뒤로가기는 먼저 검색을 닫는다
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() => setState(() {
        _searching = false;
        _search.clear();
      });

  /// 검색에서 '결제내역'·'미분류 알림 받기'를 누르면 검색을 닫고 결제내역을 펼친다
  void _showRecords() => setState(() {
        _searching = false;
        _search.clear();
        _expanded = 'records';
      });

  Future<void> _openAddons() => showAddonSheet(context, widget.addons);

  /// 개인정보처리방침: 바로 브라우저로 가지 않고 확인 먼저. [열기]만 링크 이동 (모든 판, REQ-67 15 공용 팝업)
  Future<void> _openPrivacy() async {
    var go = false;
    await showDialog<void>(
      context: context,
      builder: (_) => NoticeDialog(
        icon: const NoticeInfoIcon(),
        title: '개인정보처리방침',
        body: kPrivacyOpenMessage,
        okLabel: '열기',
        onOk: () => go = true,
        cancelLabel: '취소',
      ),
    );
    if (go) await launchUrl(Uri.parse(kPrivacyUrl), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    // 메뉴 위에 화면을 띄우고, 돌아오면 건수·설명 다시 읽기 (펼침 상태는 그대로)
    VoidCallback openThen(Future<void> Function() f) => () async {
      await f();
      if (mounted) setState(() {});
    };
    // 메뉴에 머문 채 실행, 끝날 때까지 오른쪽에 작은 로딩
    VoidCallback? busyThen(String key, Future<void> Function() f) => _busy.contains(key)
        ? null
        : () async {
            setState(() => _busy.add(key));
            try {
              await f();
            } finally {
              if (mounted) setState(() => _busy.remove(key));
            }
          };
    Widget? spinner(String key) => _busy.contains(key)
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : null;

    // 건수 배지: 0건이면 회색. [alert](미분류·확인 필요, 내역 관리 합계)는 1건 이상이면 빨강, 나머지는 검정
    // 할 일(미분류·확인 필요)이 있으면 빨강, 그 밖의 숫자(무시한·분류한 내역)와 0건은 연회색 (REQ-67 17)
    Widget badge(int n, {bool alert = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: n > 0 && alert ? const Color(0xFFD93025) : const Color(0xFFF1F3F4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$n건',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: n > 0 && alert ? Colors.white : const Color(0xFF80868B),
        ),
      ),
    );

    // 설명 있는 항목과 없는 항목 높이를 같게 (2.3.1~2.3.2, 사용자): 흰 칸 하나(회색 틈 없음)에 같은 높이,
    // 글자 크기 설정을 키워도 같이 커지게. 누르는 효과도 칸 전체
    final itemHeight = MediaQuery.textScalerOf(context).scale(kMenuItemHeight);
    Widget item(IconData? icon, String title, String? subtitle, VoidCallback? onTap, {Widget? trailing, Widget? leading}) =>
        Material(
      color: Theme.of(context).listTileTheme.tileColor ?? Colors.white,
      child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: itemHeight),
      child: Center(
      child: ListTile(
      tileColor: Colors.transparent,
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      leading: leading ?? Icon(icon),
      title: Text(title, style: const TextStyle(fontSize: 16)),
      // 2.2.12: 설명은 꼭 필요한 항목(카드·권한·버전)만 (사용자: 부연설명 최소화)
      subtitle: subtitle == null
          ? null
          : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
      trailing: trailing,
    )))));
    // 펼친 하위 항목: 들여쓰기 + 약간 작은 글씨 + 아주 연한 회색 배경
    Widget sub(IconData icon, String title, VoidCallback? onTap,
            {Widget? trailing, bool onSurface = false, bool bold = false}) =>
        ListTile(
      tileColor: _subBg,
      dense: true,
      visualDensity: const VisualDensity(vertical: -2),
      contentPadding: const EdgeInsets.only(left: 56, right: 16),
      leading: Icon(icon, size: 20),
      title: Text(title, style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.bold : null)),
      trailing: trailing,
      enabled: onSurface || onTap != null,
      onTap: onTap,
    );
    Widget chevron(bool open) => Icon(open ? Icons.expand_less : Icons.expand_more, color: const Color(0xFF5F6368));
    const line = Divider(height: 1, thickness: 0.5);

    final c = w.counts();

    // 검색 대상: 맨 위 항목 + 펼침 안 항목 + 부가기능 타일 + 실험실 안 퀴즈
    const records = '결제내역';
    final entries = <_Entry>[
      _Entry(const Icon(Icons.receipt_long_outlined), records, null, '내역 결제', _showRecords),
      _Entry(const Icon(Icons.history), '지난 문자 불러오기', records, '문자함 가져오기 기간', openThen(w.onImport)),
      _Entry(const Icon(Icons.content_paste), '문자 붙여넣기', records, '복사 클립보드', openThen(w.onPaste)),
      _Entry(const Icon(Icons.inbox_outlined), '미분류 내역', records, '분류 대기', openThen(w.onUnclassified)),
      _Entry(const Icon(Icons.rule), '확인 필요 내역', records, '중복 실수', openThen(w.onCheck)),
      _Entry(const Icon(Icons.visibility_off_outlined), '무시한 내역', records, '되살리기', openThen(w.onIgnored)),
      _Entry(const Icon(Icons.task_alt), '분류한 내역', records, '차량비 운영비 검색', openThen(w.onConfirmed)),
      _Entry(const Icon(Icons.notifications_none), '미분류 알림 받기', records, '알림', _showRecords),
      _Entry(const Icon(Icons.storefront), '등록 업체·추천 키워드', null, '가게 가맹점 업체 키워드 추천', openThen(w.onVendors)),
      _Entry(const Icon(Icons.credit_card), '카드 문자 설정', null, '카드번호 발신번호', openThen(w.onSettings)),
      _Entry(const Icon(Icons.shield_outlined), '권한 설정', null, '문자 읽기 알림 감지', openThen(w.onPermissions)),
      _Entry(const Icon(Icons.science_outlined), '실험실', null, '퀴즈', openThen(w.onLab)),
      _Entry(const Icon(Icons.science_outlined), '업무 Quiz', '실험실', '퀴즈 안전 OX 법령 농어촌정비법 건설기술 진흥법 국가계약법 건축법',
          openThen(w.onLab)),
      if (w.addons.isNotEmpty)
        _Entry(const Icon(Icons.apps), '부가기능', null, '', openThen(_openAddons)),
      for (final a in w.addons)
        _Entry(AddonIcon(a.icon, signed: a.signed, size: 24), a.title, '부가기능',
            a.signed ? '서명 메일 PDF' : '사진 메일 용량 줄이기 ZIP', openThen(a.onTap)),
      _Entry(const Icon(Icons.privacy_tip_outlined), '개인정보처리방침', null, '', _openPrivacy),
      if (w.onUpdate != null)
        _Entry(const Icon(Icons.info_outline), isStoreChannel ? '버전 정보' : '업데이트 확인', null, '업데이트 버전',
            busyThen('update', w.onUpdate!)),
    ];
    final query = _search.text;
    final results = entries.where((e) => e.matches(query)).toList();

    // 펼친 항목이 있으면 뒤로가기는 먼저 접기만 (2.3.3 사용자 요청)
    return PopScope(
      canPop: _expanded == null && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searching) {
          _closeSearch();
        } else {
          setState(() => _expanded = null);
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                key: const ValueKey('menu_search_field'),
                controller: _search,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 17),
                decoration: const InputDecoration(
                  hintText: kMenuSearchHint,
                  border: InputBorder.none,
                  isDense: true,
                ),
              )
            : const Text('메뉴'),
        actions: [
          if (_searching)
            IconButton(
              key: const ValueKey('menu_search_close'),
              tooltip: '검색 닫기',
              icon: const Icon(Icons.close),
              onPressed: _closeSearch,
            )
          else
            IconButton(
              key: const ValueKey('menu_search'),
              tooltip: kMenuSearchHint,
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _searching = true),
            ),
        ],
      ),
      body: _searching && query.trim().isNotEmpty
          ? (results.isEmpty
              ? const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Text(kMenuSearchEmpty, style: TextStyle(fontSize: 15, color: Color(0xFF80868B))),
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.only(bottom: listBottomPad(context)),
                  itemCount: results.length,
                  separatorBuilder: (_, _) => line,
                  itemBuilder: (_, i) {
                    final e = results[i];
                    return KeyedSubtree(
                      key: ValueKey('menu_result_${e.title}'),
                      child: item(null, e.title, e.path, e.onTap, leading: e.icon),
                    );
                  },
                ))
          : ListView(
        padding: EdgeInsets.only(bottom: listBottomPad(context)),
        children: [
          // 결제내역 (2.1.1): 넣기(불러오기·붙여넣기) → 내역 화면들 → 미분류 알림 스위치
          item(
            Icons.receipt_long_outlined,
            '결제내역',
            null,
            () => _toggle('records'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                badge(c.pending + c.check, alert: true),
                const SizedBox(width: 4),
                chevron(_expanded == 'records'),
              ],
            ),
          ),
          if (_expanded == 'records') ...[
            sub(Icons.history, '지난 문자 불러오기', openThen(w.onImport), bold: true),
            sub(Icons.content_paste, '문자 붙여넣기', openThen(w.onPaste)),
            sub(Icons.inbox_outlined, '미분류 내역', openThen(w.onUnclassified), trailing: badge(c.pending, alert: true)),
            sub(Icons.rule, '확인 필요 내역', openThen(w.onCheck), trailing: badge(c.check, alert: true)),
            sub(Icons.visibility_off_outlined, '무시한 내역', openThen(w.onIgnored), trailing: badge(c.ignored)),
            sub(Icons.task_alt, '분류한 내역', openThen(w.onConfirmed), trailing: badge(c.confirmed)),
            sub(
              Icons.notifications_none,
              '미분류 알림 받기',
              null,
              onSurface: true,
              trailing: Switch(
                value: w.remindOn(),
                onChanged: (v) async {
                  // 2.2.12: 아래 안내 줄은 뺐다. 휴대폰 설정에서 알림이 막혀 있으면 켤 때 설정 화면으로
                  final blocked = w.remindBlocked();
                  await w.onRemind(v);
                  if (v && blocked && !w.remindOn()) await Native.openAppSettings();
                  if (mounted) setState(() {});
                },
              ),
            ),
          ],
          // 결제 영수증 보내기는 2.3.2 에 메뉴에서 뺌 (부가기능에만)
          line,
          item(Icons.storefront,'등록 업체·추천 키워드', null, openThen(w.onVendors)),
          line,
          item(Icons.credit_card, '카드 문자 설정', w.cardSummary(), openThen(w.onSettings)),
          line,
          item(Icons.shield_outlined, '권한 설정', w.permSummary(), openThen(w.onPermissions),
              trailing: w.permAlert() ? const PermAlertBadge() : null),
          line,
          item(
            Icons.science_outlined,
            '실험실',
            null,
            openThen(w.onLab),
          ),
          // 부가기능 (2.3.7 사용자: 메인 왼쪽 위 버튼 말고 메뉴에서도). 누르면 같은 판이 메뉴 위로 올라온다
          if (w.addons.isNotEmpty) ...[
            line,
            item(Icons.apps, '부가기능', null, openThen(_openAddons)),
          ],
          line,
          item(Icons.privacy_tip_outlined, '개인정보처리방침', '문자·알림은 휴대폰 안에서만 처리합니다', _openPrivacy),
          line,
          FutureBuilder<PackageInfo>(
            future: _info,
            builder: (_, snap) {
              final version = snap.hasData ? 'v${snap.data!.version}' : '';
              final onUpdate = w.onUpdate;
              if (onUpdate == null) return item(Icons.info_outline, '버전 정보', version, null);
              // 스토어판은 '버전 정보'(누르면 Play 인앱 업데이트 확인, REQ-64), 깃허브판은 '업데이트 확인'
              return item(
                isStoreChannel ? Icons.info_outline : Icons.system_update,
                isStoreChannel ? '버전 정보' : '업데이트 확인',
                isStoreChannel ? version : '현재 $version',
                busyThen('update', onUpdate),
                trailing: spinner('update'),
              );
            },
          ),
          // 크레딧: 목록 항목이 아니라 맨 아래 작은 글씨. 누르면 문의 안내 팝업 (2.1.1, 바깥을 누르면 닫힘)
          Padding(
            padding: const EdgeInsets.only(top: 32, bottom: 8),
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showDialog<void>(context: context, builder: (_) => const ContactDialog()),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Text('Made by wani', style: TextStyle(fontSize: 12, color: Colors.black)),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

/// 메뉴 '안전 OX Quiz' 아이콘: 다른 메뉴 아이콘과 같은 24dp·같은 색, 둥근 사각 테두리 안에 굵은 'QUIZ'.
/// 외부 폰트·이미지 없이 직접 그린다 (글자는 칸에 맞게 자동 크기).
class QuizIcon extends StatelessWidget {
  final double size;
  const QuizIcon({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? ListTileTheme.of(context).iconColor ?? const Color(0xFF5F6368);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _QuizIconPainter(color)),
    );
  }
}

class _QuizIconPainter extends CustomPainter {
  final Color color;
  _QuizIconPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.085;
    final rect = Rect.fromLTWH(stroke / 2 + s * 0.04, s * 0.2, s - stroke - s * 0.08, s * 0.6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(s * 0.14)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    // 'QUIZ' 를 테두리 안쪽 폭에 맞춰 자동 크기
    final inner = rect.deflate(stroke * 1.1);
    var fontSize = inner.height;
    TextPainter tp;
    do {
      tp = TextPainter(
        text: TextSpan(
          text: 'QUIZ',
          style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w900, color: color, height: 1, letterSpacing: 0),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      fontSize -= 0.25;
    } while ((tp.width > inner.width || tp.height > inner.height) && fontSize > 2);
    tp.paint(canvas, Offset(inner.center.dx - tp.width / 2, inner.center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(_QuizIconPainter old) => old.color != color;
}
