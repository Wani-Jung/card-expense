import 'package:flutter/material.dart';

import 'category_badge.dart';
import 'check.dart';
import 'expense.dart';
import 'layout.dart';
import 'vendor.dart';

/// 메인과 같은 차량비/운영비 버튼 (추천 강조 포함, 작은 크기)
typedef CategoryButtonBuilder = Widget Function(String category, Recommendation? rec, VoidCallback onPressed,
    {String? label});

/// 날짜·가맹점 / 금액 한 줄
Widget _headline(Expense e) => Row(children: [
      Expanded(
        child: Text(
          '${fmtDateTime(e.dateTime)} · ${e.merchant.isEmpty ? '(가맹점 미상)' : e.merchant}',
          style: const TextStyle(fontSize: 13),
        ),
      ),
      Text(e.isCancel ? '승인취소 ${won(e.signedAmount)}' : won(e.amount),
          style: TextStyle(fontWeight: FontWeight.bold, color: e.isCancel ? Colors.red : null)),
    ]);

/// [무시] 등 테두리 버튼: [차량비][운영비] 작은 버튼과 같은 높이·모서리 (REQ-67 4: 알약 모양으로 위로 떠 보이지 않게)
Widget _smallOutlined(String label, VoidCallback onPressed) => OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 30),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
      onPressed: onPressed,
      child: Text(label),
    );

/// 달 구분선. "2026년 10월 ────"
class MonthDivider extends StatelessWidget {
  final String label;
  const MonthDivider(this.label, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        child: Row(children: [
          // 긴 머리줄(월 · 건수 · 합계)도 좁은 화면에서 넘치지 않게
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xFF5F6368), fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 8),
          const Expanded(child: Divider(height: 1)),
        ]),
      );
}

/// 이번 달 1일보다 앞선 미분류 건 (REQ-69 C: 잘못 들어온 지난 문자 한꺼번에 무시용)
List<Expense> pendingBeforeMonth(List<Expense> items, DateTime now) {
  final start = DateTime(now.year, now.month);
  return [
    for (final e in items)
      if (e.category == null && e.dateTime.isBefore(start)) e,
  ];
}

/// 메인 '분류 대기' 카드 (2.0.3): 보고 있는 기간(1개월 = 그 달, 합산 = 두 달)의 미분류만, 최신순.
/// [others] = 그 밖 달의 미분류 수 → 카드 아래 '다른 달 미분류 n건 ›'. 배지·7일 알림은 전체 기준 그대로
({List<Expense> here, int others}) pendingInView(List<Expense> items, List<DateTime> months) {
  final all = items.where((e) => e.category == null);
  final here = all.where((e) => months.any(e.inMonth)).toList()
    ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
  return (here: here, others: all.length - here.length);
}

String otherPendingLabel(int n) => '다른 달 미분류 $n건';

/// 한꺼번에 무시 버튼 글자·확인창 문구 (REQ-69 C)
/// 2.1.2: 버튼은 짧게 '미분류 n건 한꺼번에 무시'(대상은 그대로 이번 달 이전 건, 확인창 제목에 범위를 적음)
String ignoreOldLabel(int n) => '미분류 $n건 한꺼번에 무시';
String ignoreOldTitle(int n) => '이번 달 이전 미분류 $n건을 무시하시겠습니까?';
const kIgnoreOldBody = '지우지 않고 무시한 내역으로 옮깁니다.\n무시한 내역에서 언제든 되살릴 수 있습니다.';

/// 메뉴 > 내역 관리 > 미분류 내역. 모든 달의 분류 대기 건을 최신순으로.
/// 버튼은 메인 분류 대기와 같은 동작 (추천 표시, 같은 업체 일괄 정리, 등록 업체 기억, 되돌리기).
class UnclassifiedScreen extends StatelessWidget {
  final List<Expense> items;
  final Listenable changes;
  final Recommendation? Function(String merchant) recommend;
  final Future<void> Function(Expense e, String category) onClassify;
  final CategoryButtonBuilder button;

  /// [이번 달 이전 미분류 n건 한꺼번에 무시] (확인창·되돌리기는 메인이). 없으면 버튼 숨김
  final Future<void> Function()? onIgnoreOld;
  final DateTime Function()? clock;

  /// 2.1.2: 메인 분류 대기와 같은 한 줄 카드(엄지가 닿기 쉬운 오른쪽 버튼). 없으면 예전 모양(문구 줄 + 아래 버튼)
  final Widget Function(Expense e)? card;

  const UnclassifiedScreen({
    super.key,
    required this.items,
    required this.changes,
    required this.recommend,
    required this.onClassify,
    required this.button,
    this.onIgnoreOld,
    this.clock,
    this.card,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: changes,
        builder: (context, _) {
          final list = items.where((e) => e.category == null).toList()
            ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
          final old = pendingBeforeMonth(list, (clock ?? DateTime.now)()).length;
          return Scaffold(
            appBar: AppBar(title: Text('미분류 내역 (${list.length}건)')),
            body: list.isEmpty
                ? const Center(child: Text('미분류 내역이 없습니다', style: TextStyle(color: Colors.black45)))
                : ListView(
                    padding: EdgeInsets.only(bottom: listBottomPad(context)),
                    children: [
                      if (old > 0 && onIgnoreOld != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.visibility_off_outlined, size: 18),
                            label: FittedBox(fit: BoxFit.scaleDown, child: Text(ignoreOldLabel(old), maxLines: 1)),
                            onPressed: onIgnoreOld,
                          ),
                        ),
                      for (final (i, e) in list.indexed) ...[
                        if (i == 0 || !list[i - 1].inMonth(e.dateTime))
                          MonthDivider('${e.dateTime.year}년 ${e.dateTime.month}월'),
                        if (card != null)
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: card!(e))
                        else ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _headline(e),
                            const SizedBox(height: 10),
                            Builder(builder: (_) {
                              final rec = recommend(e.merchant);
                              return Wrap(spacing: 6, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                button(kCar, rec, () => onClassify(e, kCar)),
                                button(kOps, rec, () => onClassify(e, kOps)),
                                _smallOutlined('무시', () => onClassify(e, kIgnored)),
                              ]);
                            }),
                          ]),
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ],
                      ],
                    ],
                  ),
          );
        },
      );
}

/// 메뉴 > 내역 관리 > 확인 필요 내역. 실수 의심 규칙별로 묶어서 이유와 함께.
class CheckScreen extends StatelessWidget {
  final List<CheckIssue> Function() issues;
  final Listenable changes;
  final Future<void> Function(Expense e, String category) onChange;
  final Future<void> Function(CheckIssue issue) onOk;

  /// 중복 의심 [하나 무시]: [e] 를 '중복' 사유로 무시, 원본은 [original]
  final Future<void> Function(Expense e, Expense original) onIgnoreDuplicate;

  /// 승인 후 취소 [확인했어요]: 묶음 두 건을 함께 '취소로 상쇄'로 무시
  final Future<void> Function(CheckIssue issue) onConfirmCancel;
  final CategoryButtonBuilder button;

  const CheckScreen({
    super.key,
    required this.issues,
    required this.changes,
    required this.onChange,
    required this.onOk,
    required this.onIgnoreDuplicate,
    required this.onConfirmCancel,
    required this.button,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: changes,
        builder: (context, _) {
          final all = issues();
          return Scaffold(
            appBar: AppBar(title: Text('확인 필요 내역 (${all.length}건)')),
            body: all.isEmpty
                ? const Center(child: Text('확인이 필요한 내역이 없습니다', style: TextStyle(color: Colors.black45)))
                : ListView(
                    padding: EdgeInsets.only(bottom: listBottomPad(context)),
                    children: [
                      for (final rule in CheckRule.values)
                        if (all.any((i) => i.rule == rule)) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                            child: Text('${rule.title} (${all.where((i) => i.rule == rule).length}건)',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                          ),
                          for (final i in all.where((i) => i.rule == rule)) _card(i),
                        ],
                    ],
                  ),
          );
        },
      );

  Widget _card(CheckIssue i) {
    if (i.rule == CheckRule.duplicate) return _duplicateCard(i);
    if (i.rule == CheckRule.cancelled) return _cancelledCard(i);
    final e = i.e;
    final to = oppositeCategory(e);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _headline(e),
          const SizedBox(height: 4),
          Text('현재 ${categoryLabel(e.category!)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          Text(i.reason, style: const TextStyle(fontSize: 12, color: Color(0xFF5F6368))),
          const SizedBox(height: 10),
          // 유지를 권하는 쪽으로 강조 (REQ-47): [이대로 맞아요] = 지금 분류 색 채움, [X로 변경] = 테두리만 + 바꿀 분류 색 글자
          Wrap(spacing: 6, runSpacing: 10, children: [
            keepButton(e.category!, () => onOk(i)),
            changeButton(to, () => onChange(e, to)),
          ]),
        ]),
      ),
    );
  }

  /// [이대로 맞아요]: 지금 분류 색으로 채우고 진하게
  static Widget keepButton(String cat, VoidCallback onPressed) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: cat == kCar ? kCarColor : kOpsColor,
          foregroundColor: cat == kCar ? Colors.white : kOpsText,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
        onPressed: onPressed,
        child: const Text('이대로 맞습니다'),
      );

  /// [X로 변경]: 테두리만, 글자는 바꿀 분류 색 (운영비 노랑은 흰 바탕에서 안 보여 진한 갈색 글자 + 노랑 테두리)
  static Widget changeButton(String to, VoidCallback onPressed) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: to == kCar ? kCarColor : kOpsText,
          side: BorderSide(color: to == kCar ? kCarColor : kOpsColor, width: 1.5),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        onPressed: onPressed,
        child: Text('${categoryLabel(to)}로 변경'),
      );

  /// 승인 후 취소: 원승인 + 취소 한 카드. 한 건씩 따로 무시·분류하는 버튼은 없다.
  Widget _cancelledCard(CheckIssue i) {
    final o = i.group.first, c = i.group.last;
    String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                  '${two(o.dateTime.month)}.${two(o.dateTime.day)} · ${o.merchant.isEmpty ? '(가맹점 미상)' : o.merchant}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
            Text(categoryLabel(o.category!), style: const TextStyle(fontSize: 12, color: Color(0xFF5F6368))),
          ]),
          const SizedBox(height: 4),
          Text('${hm(o.dateTime)} 승인 ${won(o.amount)} / ${hm(c.dateTime)} 취소 ${won(-c.amount)} → 합계 0원',
              style: const TextStyle(fontSize: 13)),
          if (i.rebuy != null)
            Text('${hm(i.rebuy!.dateTime)} 재결제 ${won(i.rebuy!.amount)} 있음',
                style: const TextStyle(fontSize: 12, color: Color(0xFF5F6368))),
          const SizedBox(height: 10),
          _smallOutlined('확인했습니다', () => onConfirmCancel(i)),
        ]),
      ),
    );
  }

  /// 중복 의심: 묶음 하나를 카드 하나로 (시간 나란히). 카테고리 변경 버튼 없음.
  Widget _duplicateCard(CheckIssue i) {
    final first = i.group.first;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: merchantText(first.merchant, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
            Text(first.isCancel ? '승인취소 ${won(first.signedAmount)}' : won(first.amount),
                style: TextStyle(fontWeight: FontWeight.bold, color: first.isCancel ? Colors.red : null)),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final g in i.group)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFF1F3F4), borderRadius: BorderRadius.circular(6)),
                child: Text('${fmtDateTime(g.dateTime)} · ${categoryLabel(g.category!)}',
                    style: const TextStyle(fontSize: 12)),
              ),
          ]),
          const SizedBox(height: 4),
          Text(i.reason, style: const TextStyle(fontSize: 12, color: Color(0xFF5F6368))),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 10, children: [
            _smallOutlined('둘 다 맞습니다', () => onOk(i)),
            // 가장 늦은 건을 무시, 원본은 가장 이른 건
            _smallOutlined('하나 무시', () => onIgnoreDuplicate(i.group.last, first)),
          ]),
        ]),
      ),
    );
  }
}

/// 메뉴 > 내역 관리 > 확인한 내역. 차량비·운영비로 분류가 끝난 전체 내역(대기·무시 제외, 승인취소 포함).
/// 위쪽 가맹점 검색(부분 일치) + [전체] [차량비] [운영비] 칩, 월별 묶음 최신순, 월 머리줄에 건수·합계(취소 차감, 칩·검색 기준).
/// 항목을 누르면 메인과 같은 편집 시트.
class ConfirmedScreen extends StatefulWidget {
  final List<Expense> items;
  final Listenable changes;
  final Future<void> Function(Expense e) onTap;
  const ConfirmedScreen({super.key, required this.items, required this.changes, required this.onTap});

  @override
  State<ConfirmedScreen> createState() => _ConfirmedScreenState();
}

class _ConfirmedScreenState extends State<ConfirmedScreen> {
  String? _cat; // null = 전체
  String _query = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.changes,
    builder: (context, _) {
      final q = _query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
      final list =
          widget.items
              .where((e) => e.category == kCar || e.category == kOps)
              .where((e) => _cat == null || e.category == _cat)
              .where((e) => q.isEmpty || e.merchant.toLowerCase().replaceAll(RegExp(r'\s+'), '').contains(q))
              .toList()
            ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
      final any = widget.items.any((e) => e.category == kCar || e.category == kOps);
      // 월별 건수·합계
      final byMonth = <String, ({int n, int sum})>{};
      for (final e in list) {
        final k = '${e.dateTime.year}-${e.dateTime.month}';
        final cur = byMonth[k] ?? (n: 0, sum: 0);
        byMonth[k] = (n: cur.n + 1, sum: cur.sum + e.signedAmount);
      }
      Widget chip(String label, String? cat) =>
          ChoiceChip(label: Text(label), selected: _cat == cat, onSelected: (_) => setState(() => _cat = cat));
      return Scaffold(
        appBar: AppBar(title: Text('분류한 내역 (${list.length}건)')),
        body: !any
            ? const Center(
                child: Text('분류한 내역이 없습니다', style: TextStyle(color: Colors.black45)),
              )
            : ListView(
                padding: EdgeInsets.only(bottom: listBottomPad(context)),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: '가맹점 검색',
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Wrap(spacing: 8, children: [chip('전체', null), chip('차량비', kCar), chip('운영비', kOps)]),
                  ),
                  if (list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(
                        child: Text('조건에 맞는 내역이 없습니다', style: TextStyle(color: Colors.black45)),
                      ),
                    ),
                  for (final (i, e) in list.indexed) ...[
                    if (i == 0 || !list[i - 1].inMonth(e.dateTime))
                      Builder(
                        builder: (_) {
                          final m = byMonth['${e.dateTime.year}-${e.dateTime.month}']!;
                          return MonthDivider('${e.dateTime.year}년 ${e.dateTime.month}월 · ${m.n}건 · 합계 ${won(m.sum)}');
                        },
                      ),
                    ListTile(
                      onTap: () => widget.onTap(e),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                      leading: CategoryBadge(e.category),
                      title: merchantText(e.merchant),
                      subtitle: Text('${fmtDateTime(e.dateTime)}${e.isCancel ? ' · 승인취소' : ''}'),
                      trailing: Text(
                        won(e.signedAmount),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: e.isCancel ? Colors.red : null,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      );
    },
  );
}
