import 'package:flutter/material.dart';

import 'layout.dart';
import 'notice_dialog.dart';

/// 메인 앱바 왼쪽 위 '부가 / 기능' 버튼 (2.2.12, 사용자 결정: 아이콘 없이 두 줄 글자, 검정 채움 정사각).
/// 누르면 아래에서 [showAddonSheet] 판이 올라온다. 앞으로 부가기능은 여기에 타일로 하나씩 늘린다.
class AddonButton extends StatelessWidget {
  final VoidCallback onTap;
  const AddonButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          button: true,
          label: '부가기능',
          child: Material(
            color: kInk,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              key: const ValueKey('addon_button'),
              borderRadius: BorderRadius.circular(9),
              onTap: onTap,
              child: const SizedBox.square(
                dimension: 36,
                child: Center(
                  child: ExcludeSemantics(
                    child: Text(
                      '부가\n기능',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kOnInk, fontSize: 11, fontWeight: FontWeight.bold, height: 1.15),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// 이스터에그 (2.3.10): 요약표 운영비 잔여 빈칸을 3초 안에 5번 누르면 부가기능 버튼 자리를 옮길지 묻는다.
const kAddonMoveTaps = 5;
const kAddonMoveWithin = Duration(seconds: 3);

/// 누른 표시(물결·소리) 없이 빠른 연속 터치만 세는 칸. [child] 안의 버튼을 누른 건 세지 않는다
class AddonSecretCell extends StatefulWidget {
  final VoidCallback onUnlock;
  final Widget child;
  const AddonSecretCell({super.key, required this.onUnlock, required this.child});

  @override
  State<AddonSecretCell> createState() => _AddonSecretCellState();
}

class _AddonSecretCellState extends State<AddonSecretCell> {
  final _taps = <DateTime>[];

  void _tap() {
    final now = DateTime.now();
    _taps
      ..removeWhere((t) => now.difference(t) > kAddonMoveWithin)
      ..add(now);
    if (_taps.length < kAddonMoveTaps) return;
    _taps.clear();
    widget.onUnlock();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _tap,
        child: widget.child,
      );
}

/// 부가기능 판의 타일 하나
class AddonItem {
  final IconData icon;
  final String title;
  final Future<void> Function() onTap;
  /// true 면 Material 아이콘 대신 영수증 + 서명 그림 ([ReceiptSignPainter], 2.3.7)
  final bool signed;
  const AddonItem(this.icon, this.title, this.onTap, {this.signed = false});
}

/// 타일 아이콘: 보통은 Material 아이콘, signed 면 직접 그린 '영수증 + 오른쪽 아래 흘려 쓴 사인'
class AddonIcon extends StatelessWidget {
  final IconData icon;
  final bool signed;
  final double size;
  const AddonIcon(this.icon, {super.key, this.signed = false, this.size = 28});

  @override
  Widget build(BuildContext context) {
    if (!signed) return Icon(icon, size: size, color: kInk);
    // 직접 그린 그림은 여백이 적어 Material 아이콘보다 조금 크게 잡아야 같은 무게로 보인다
    return CustomPaint(
      key: const ValueKey('addon_sign'),
      size: Size.square(size * 8 / 7),
      painter: const ReceiptSignPainter(),
    );
  }
}

/// 영수증 타일 그림 (2.3.7, 사용자 확정 시안 3번): 모서리 접힌 서류 + 글줄 두 개,
/// 오른쪽 아래를 테두리 없는 흰 원으로 비우고 그 안에 가로로 흘려 쓴 사인. 연필 없음.
/// 좌표는 24 칸 기준(미리보기 SVG 와 같은 값)
class ReceiptSignPainter extends CustomPainter {
  final Color background;
  const ReceiptSignPainter({this.background = Colors.white});

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 24;
    canvas.save();
    canvas.scale(k);
    // 그림 범위(x 4~22.8, y 2.5~22.8)를 칸 가운데로
    canvas.translate(-1.4, -0.65);
    final pen = Paint()
      ..color = kInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(4, 2.5)
        ..lineTo(12.5, 2.5)
        ..lineTo(16, 6)
        ..lineTo(16, 18)
        ..lineTo(4, 18)
        ..close()
        ..moveTo(12.5, 2.5)
        ..lineTo(12.5, 6)
        ..lineTo(16, 6)
        ..moveTo(7, 9)
        ..lineTo(12.5, 9)
        ..moveTo(7, 12)
        ..lineTo(11, 12),
      pen,
    );
    canvas.drawCircle(const Offset(17, 17), 5.8, Paint()..color = background);
    canvas.drawPath(
      Path()
        ..moveTo(12.8, 18.6)
        ..cubicTo(14.0, 18.2, 14.8, 14.0, 15.9, 14.2)
        ..cubicTo(16.7, 14.4, 15.6, 17.8, 16.4, 17.9)
        ..cubicTo(17.2, 18.0, 17.7, 16.5, 18.4, 16.5)
        ..cubicTo(19.0, 16.5, 18.9, 17.5, 19.6, 17.5)
        ..cubicTo(20.2, 17.5, 20.7, 17.1, 21.2, 16.8),
      pen,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(ReceiptSignPainter old) => old.background != background;
}

/// 부가기능 판: 흰 타일 3칸 격자. 타일을 누르면 판 위에 그 화면을 연다 (2.3.2: 뒤로가기하면 판이 그대로 남게)
Future<void> showAddonSheet(BuildContext context, List<AddonItem> items) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: kPageBg,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewPaddingOf(ctx).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 2, bottom: 12),
            child: Text('부가기능', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: kInk)),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.95,
            children: [
              for (final it in items)
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    key: ValueKey('addon_${it.title}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: it.onTap,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AddonIcon(it.icon, signed: it.signed),
                          const SizedBox(height: 8),
                          ..._tileTitle(it.title),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// 타일 글자: 괄호 설명은 다음 줄에 작게 한 줄로 ('현장사진 압축' / '(대용량메일 방지)', 2.3.3 — 길어서 잘리던 것)
List<Widget> _tileTitle(String title) {
  final i = title.indexOf(' (');
  final head = i < 0 ? title : title.substring(0, i);
  final sub = i < 0 ? null : title.substring(i + 1);
  return [
    Text(
      keepWords(head),
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, color: kInk, height: 1.2),
    ),
    if (sub != null)
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(sub, maxLines: 1, style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
        ),
      ),
  ];
}
