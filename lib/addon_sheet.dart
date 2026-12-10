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

/// 부가기능 판의 타일 하나
class AddonItem {
  final IconData icon;
  final String title;
  final Future<void> Function() onTap;
  /// true 면 아이콘 오른쪽 아래에 서명 한 획을 걸쳐 그림 (2.3.6: 영수증 + 서명, 연필 없음)
  final bool signed;
  const AddonItem(this.icon, this.title, this.onTap, {this.signed = false});
}

/// 타일 아이콘: 큰 아이콘 + (signed 면) 오른쪽 아래 모서리에 영수증 안팎으로 걸치는 서명 한 획
class AddonIcon extends StatelessWidget {
  final IconData icon;
  final bool signed;
  const AddonIcon(this.icon, {super.key, this.signed = false});

  @override
  Widget build(BuildContext context) {
    final main = Icon(icon, size: 28, color: kInk);
    if (!signed) return main;
    // 서명이 오른쪽으로 삐져나온 만큼 왼쪽으로 조금 옮겨 타일 가운데에 보이게
    return Transform.translate(
      offset: const Offset(-4, 0),
      child: SizedBox(
      width: 28,
      height: 28,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          main,
          const Positioned(
            right: -9,
            bottom: -1,
            child: CustomPaint(key: ValueKey('addon_sign'), size: Size(24, 13), painter: SignStrokePainter()),
          ),
        ],
      ),
      ),
    );
  }
}

/// 서명 한 획. 흰 테두리를 먼저 굵게 그려 영수증 선 위에서도 또렷하게
class SignStrokePainter extends CustomPainter {
  const SignStrokePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24, sy = size.height / 13;
    final path = Path()
      ..moveTo(1 * sx, 9 * sy)
      ..cubicTo(3 * sx, 2 * sy, 5.5 * sx, 2 * sy, 6.5 * sx, 8 * sy)
      ..cubicTo(7.3 * sx, 12 * sy, 9.5 * sx, 11 * sy, 11 * sx, 6 * sy)
      ..cubicTo(12 * sx, 3 * sy, 13.6 * sx, 3.5 * sy, 14 * sx, 8 * sy)
      ..cubicTo(14.5 * sx, 10.5 * sy, 17 * sx, 10 * sy, 18.5 * sx, 6.5 * sy)
      ..lineTo(23 * sx, 4.5 * sy);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, stroke(Colors.white, 4.5));
    canvas.drawPath(path, stroke(kInk, 1.8));
  }

  @override
  bool shouldRepaint(SignStrokePainter oldDelegate) => false;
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
