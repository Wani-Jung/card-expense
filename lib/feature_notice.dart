import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notice_dialog.dart';

/// 처음 설치했을 때 한 번 뜨는 '앱 주요 기능' 안내 (2.3.1, 사용자 요청: 공고문처럼, X·뒤로가기로 닫힘)
const kFeatureNoticeKey = 'feature_notice_v1';

const kFeatureNoticeTitle = '앱 주요 기능';

/// 팝업 맨 아래 작은 안내 (2.3.10, 사용자 문구). 두 줄로 직접 나누고 둘째 줄은 '※' 뒤 글자 위치에 맞춤
const kFeaturePrivacyLines = ['입력한 정보와 카드 문자는 휴대폰에만 저장되며,', '서버로 보내지 않습니다.'];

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
    // 사용자가 적은 문구 그대로, 설명 없이 큰 글자 (2.3.1)
    Widget head(String n, String t) => Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Row(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: kInk, shape: BoxShape.circle),
              child: Text(n, style: const TextStyle(color: kOnInk, fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 12),
            // 2.3.5: 줄바꿈 없이 한 줄 (좁으면 글자만 줄임)
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(t, maxLines: 1, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
            ),
          ]),
        );
    Widget sub(String t) => Padding(
          padding: const EdgeInsets.only(left: 40, top: 8),
          child: Text('· $t', style: const TextStyle(fontSize: 18)),
        );

    return Dialog(
      key: const ValueKey('feature_notice'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 12, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text(kFeatureNoticeTitle, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ),
            IconButton(
              key: const ValueKey('feature_notice_close'),
              tooltip: '닫기',
              icon: const Icon(Icons.close, size: 28),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head('1', '차량비/운영비 구분 관리'),
              head('2', '잔여 금액 확인'),
              head('3', '부가기능'),
              sub('결제 영수증 전송'),
              sub('현장사진 압축 전송'),
              const SizedBox(height: 24),
              // ※ 는 왼쪽에 두고 두 줄은 같은 시작 위치 (내어쓰기). 줄은 직접 나누고, 좁으면 글자만 줄임
              Row(
                key: const ValueKey('feature_notice_privacy'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('※ ', style: _privacyStyle),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final l in kFeaturePrivacyLines)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(l, maxLines: 1, style: _privacyStyle),
                        ),
                    ]),
                  ),
                ],
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

const _privacyStyle = TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF5F6B7A));
