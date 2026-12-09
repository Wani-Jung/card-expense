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
  const AddonItem(this.icon, this.title, this.onTap);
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
            childAspectRatio: 1.05,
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
                          Icon(it.icon, size: 28, color: kInk),
                          const SizedBox(height: 8),
                          Text(
                            // 괄호 설명은 다음 줄로 ('사진 압축하여 전송' / '(대용량메일 방지)')
                            keepWords(it.title.replaceAll(' (', '\n(')),
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            style: const TextStyle(fontSize: 13, color: kInk, height: 1.2),
                          ),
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
