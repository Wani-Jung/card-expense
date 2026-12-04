import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'flavor.dart';
import 'layout.dart';
import 'native.dart';
import 'notice_dialog.dart';
import 'receipt.dart' show kReceiptTitle;

/// 우측 상단 톱니 → 메뉴 화면. 섹션 제목 없이 한 목록, 항목 사이엔 얇은 구분선만.
/// '결제내역'은 그 자리에서 펼친다 (2.1.1: 예전 '결제내역 입력'·'내역 관리'를 합침, '사전입력사항'은 뺌 — 기능이 모두 다른 항목에 있음).
/// 접힌 상태는 스크롤 없이 한 화면에.
/// 모든 항목은 메뉴를 닫지 않고 메뉴 위에 화면을 띄운다 → 뒤로가기 하면 메뉴로. 돌아오면 건수·설명을 다시 읽고
/// 펼침 상태는 그대로. 업데이트 확인은 메뉴에 머문 채 진행 표시와 결과 창을 띄운다.
/// 개인정보처리방침 열기 확인 (REQ-67 15)
const kPrivacyOpenMessage = '개인정보처리방침을\n브라우저로 열어요.';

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

  /// 메뉴 '결제 영수증 보내기' — 결제내역과 등록 업체 사이 (2.2.9 실험실에서 옮김, 2.2.10 최상위 항목). null 이면 안 보임
  final Future<void> Function()? onReceipt;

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
    this.onReceipt,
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

    Widget item(IconData? icon, String title, String subtitle, VoidCallback? onTap, {Widget? trailing, Widget? leading}) =>
        ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      leading: leading ?? Icon(icon),
      title: Text(title, style: const TextStyle(fontSize: 16)),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
      trailing: trailing,
      onTap: onTap,
    );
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

    return Scaffold(
      appBar: AppBar(title: const Text('메뉴')),
      body: ListView(
        padding: EdgeInsets.only(bottom: listBottomPad(context)),
        children: [
          // 결제내역 (2.1.1): 넣기(불러오기·붙여넣기) → 내역 화면들 → 미분류 알림 스위치
          item(
            Icons.receipt_long_outlined,
            '결제내역',
            '불러오기 · 붙여넣기 · 미분류 · 확인 필요',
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
                  await w.onRemind(v);
                  if (mounted) setState(() {});
                },
              ),
            ),
            if (w.remindBlocked())
              ColoredBox(
                color: _subBg,
                child: Padding(
                  padding: const EdgeInsets.only(left: 56, right: 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '휴대폰 설정에서 알림을 허용해야 받을 수 있어요',
                          style: TextStyle(fontSize: 12, color: Color(0xFF5F6368)),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(fontSize: 12),
                        ),
                        onPressed: Native.openAppSettings,
                        child: const Text('설정 열기'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          // 결제 영수증 보내기 (2.2.10): 결제내역과 등록 업체 사이 메뉴 항목 하나 (2.2.9 엔 결제내역 펼침 안)
          if (w.onReceipt != null) ...[
            line,
            item(Icons.forward_to_inbox_outlined, kReceiptTitle, '영수증을 찍어 서명을 얹고 메일로 보내요',
                openThen(w.onReceipt!)),
          ],
          line,
          item(Icons.storefront,'등록 업체·추천 키워드', '가맹점 이름으로 차량비/운영비를 추천해요', openThen(w.onVendors)),
          line,
          item(Icons.credit_card, '카드 문자 설정', w.cardSummary(), openThen(w.onSettings)),
          line,
          item(Icons.shield_outlined, '권한 설정', w.permSummary(), openThen(w.onPermissions),
              trailing: w.permAlert() ? const PermAlertBadge() : null),
          line,
          item(
            Icons.science_outlined,
            '실험실',
            '업무 Quiz',
            openThen(w.onLab),
          ),
          line,
          item(Icons.privacy_tip_outlined, '개인정보처리방침', '문자·알림은 휴대폰 안에서만 처리해요', _openPrivacy),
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
