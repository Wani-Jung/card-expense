import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'layout.dart';
import 'flavor.dart' show kAppName;
import 'notice_dialog.dart';

/// 처음 설치했을 때 한 번 뜨는 '앱 주요 기능' 안내 (2.3.1, 사용자 요청: 공고문처럼, X·뒤로가기로 닫힘)
const kFeatureNoticeKey = 'feature_notice_v1';

const kFeatureNoticeTitle = '앱 주요 기능';

bool featureNoticeSeen(SharedPreferences p) => p.getBool(kFeatureNoticeKey) ?? false;

/// 안 본 기기에서만 띄우고 본 것으로 기록
Future<void> showFeatureNoticeOnce(BuildContext context, SharedPreferences prefs) async {
  if (featureNoticeSeen(prefs)) return;
  await prefs.setBool(kFeatureNoticeKey, true);
  if (!context.mounted) return;
  await showDialog<void>(context: context, builder: (_) => const FeatureNotice());
}

class FeatureNotice extends StatelessWidget {
  const FeatureNotice({super.key});

  @override
  Widget build(BuildContext context) {
    const grey = Color(0xFF5F6368);
    Widget head(String n, String t) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: kInk, shape: BoxShape.circle),
              child: Text(n, style: const TextStyle(color: kOnInk, fontSize: 12, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          ]),
        );
    Widget line(String t, {bool dot = false}) => Padding(
          padding: const EdgeInsets.only(left: 32, top: 4),
          child: Text(keepWords(dot ? '· $t' : t), style: const TextStyle(fontSize: 14, color: grey, height: 1.4)),
        );

    return Dialog(
      key: const ValueKey('feature_notice'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 12, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text(kFeatureNoticeTitle, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            IconButton(
              key: const ValueKey('feature_notice_close'),
              tooltip: '닫기',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kAppName, style: const TextStyle(fontSize: 13, color: grey)),
              head('1', '차량비·운영비 구분 관리'),
              line('카드 승인 문자를 읽어 건별로 나눠 기록합니다.'),
              head('2', '잔여 금액 확인'),
              line('월별 수립 금액에서 쓴 만큼 빼고 남은 금액을 보여 줍니다.'),
              head('3', '부가기능'),
              line('결제 영수증 보내기', dot: true),
              line('사진 용량 줄여 보내기', dot: true),
              line('메인 왼쪽 위 [부가기능] 버튼에서 엽니다.'),
            ]),
          ),
        ]),
      ),
    );
  }
}
