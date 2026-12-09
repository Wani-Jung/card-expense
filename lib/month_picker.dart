import 'package:flutter/material.dart';

import 'notice_dialog.dart';

/// 메인 제목('2026년 8월')을 누르면 뜨는 년·월 고르기 (2.3.3, 예전 위쪽 월 진행 표시줄 1~12 대신).
/// 위 ◀ 2026년 ▶ 로 해를 바꾸고, 아래 12달 중 하나를 누르면 그 달을 돌려준다. 바깥·뒤로가기면 null.
Future<DateTime?> showMonthPicker(BuildContext context, DateTime current) => showDialog<DateTime>(
      context: context,
      builder: (_) => MonthPickerDialog(current: current),
    );

class MonthPickerDialog extends StatefulWidget {
  final DateTime current;
  const MonthPickerDialog({super.key, required this.current});

  /// 고를 수 있는 해: 2020년 ~ 내년
  static const firstYear = 2020;
  static int get lastYear => DateTime.now().year + 1;

  @override
  State<MonthPickerDialog> createState() => _MonthPickerDialogState();
}

class _MonthPickerDialogState extends State<MonthPickerDialog> {
  late int _year = widget.current.year.clamp(MonthPickerDialog.firstYear, MonthPickerDialog.lastYear);

  static const _sub = Color(0xFF6B7280);
  static const _future = Color(0xFFBDBDBD);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    Widget arrow(IconData icon, String tip, int dir) {
      final y = _year + dir;
      final ok = y >= MonthPickerDialog.firstYear && y <= MonthPickerDialog.lastYear;
      return IconButton(
        tooltip: tip,
        onPressed: ok ? () => setState(() => _year = y) : null,
        icon: Icon(icon, size: 32),
      );
    }

    Widget month(int m) {
      final sel = widget.current.year == _year && widget.current.month == m;
      final isNow = now.year == _year && now.month == m;
      final past = _year < now.year || (_year == now.year && m <= now.month);
      return InkWell(
        key: ValueKey('pick_month_$m'),
        customBorder: const StadiumBorder(),
        onTap: () => Navigator.pop(context, DateTime(_year, m)),
        child: Container(
          alignment: Alignment.center,
          decoration: sel ? const ShapeDecoration(color: kInk, shape: StadiumBorder()) : null,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              '$m월',
              style: TextStyle(
                fontSize: 16,
                fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                color: sel ? kOnInk : (past ? kInk : _future),
              ),
            ),
            const SizedBox(height: 3),
            // 오늘이 속한 이번 달은 아래 작은 점
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(color: isNow ? (sel ? kOnInk : _sub) : null, shape: BoxShape.circle),
            ),
          ]),
        ),
      );
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            arrow(Icons.arrow_left, '이전 해', -1),
            Expanded(
              child: Text('$_year년',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            arrow(Icons.arrow_right, '다음 해', 1),
          ]),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 6,
            childAspectRatio: 1.35,
            children: [for (var m = 1; m <= 12; m++) month(m)],
          ),
        ]),
      ),
    );
  }
}
