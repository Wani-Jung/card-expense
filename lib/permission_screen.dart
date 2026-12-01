import 'package:flutter/material.dart';

import 'disclosure.dart';
import 'layout.dart';
import 'native.dart';
import 'notice_dialog.dart';

/// 권한 끄기 확인 팝업 문구 (앱이 시스템 권한을 직접 끌 수 없어서 휴대폰 설정으로 보낸다)
const kPermOffTitle = '휴대폰 설정에서 끌 수 있어요';
String permOffBody(String name) => '$name 권한은 앱이 직접 끌 수 없어요.\n설정 화면에서 공감카드 관리를 꺼 주세요.';

/// 알림 감지 설명 (2.1.7: 문자 읽기가 메인, 알림 감지는 크로스체크용 — 문자 권한이 없으면 알림으로 잡은 것도 안 넣음)
const kListenerHelp = '문자 읽기가 켜져 있을 때, 메시지 알림에서도 카드 승인 문자를 바로 한 번 더 잡아요';
const kSmsHelp = '문자함에서 카드 승인 문자를 읽어 와요. 새 문자도 바로 받고, 앱을 열 때 놓친 문자를 채워요';

/// 메뉴 > 권한 설정 (2.1.7). 항목마다 스위치 하나 = 휴대폰의 시스템 권한 상태 그대로.
/// 예전 '앱에서 사용'(앱 안 스위치)은 없앴다 — 앱에선 켜짐인데 시스템 권한이 꺼져 헷갈리는 일이 있어서.
/// 켜면 안내 화면 → 권한 창·설정 화면, 끄면 '휴대폰 설정에서 끌 수 있어요' → 설정 화면.
/// 앱으로 돌아올 때마다(onResume) 시스템 권한 상태를 다시 읽는다.
class PermissionScreen extends StatefulWidget {
  final PermStatus Function() perms;

  /// 메인 상태가 바뀔 때 올라간다 (권한 새로고침 결과가 여기로 들어온다)
  final Listenable changes;
  final Future<void> Function() refresh;

  /// 휴대폰 설정으로 나갈 때 true, 이 화면으로 돌아오면 false (권한을 끄면 앱이 종료되므로 다시 켜질 때 이 화면으로 오게)
  final Future<void> Function(bool leaving)? returnMark;

  const PermissionScreen({
    super.key,
    required this.perms,
    required this.changes,
    required this.refresh,
    this.returnMark,
  });

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

/// 노란 느낌표 기준 (2.1.7): 문자 읽기가 꺼져 있으면. 알림 감지만 꺼진 건 경고하지 않는다(보조라서)
bool permAlertOf(PermStatus p) => p.sms == false;

class _PermissionScreenState extends State<PermissionScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.refresh();
      widget.returnMark?.call(false);
    }
  }

  /// 끄기: 확인 팝업 → [설정 열기]면 설정 화면
  Future<void> _turnOff(String name, Future<void> Function() open) => showDialog<void>(
        context: context,
        builder: (_) => NoticeDialog(
          icon: const NoticeInfoIcon(),
          title: kPermOffTitle,
          body: permOffBody(name),
          okLabel: '설정 열기',
          cancelLabel: '취소',
          onOk: () async {
            await widget.returnMark?.call(true);
            await open();
          },
        ),
      );

  Future<void> _setSms(bool on) async {
    if (!on) return _turnOff('문자 읽기', Native.openAppSettings);
    // 영구 거부면 권한 창이 안 뜨므로 앱 설정 화면으로
    if (widget.perms().smsBlocked) {
      await widget.returnMark?.call(true);
      await Native.openAppSettings();
    } else {
      await requestSmsWithDisclosure(context);
    }
    await widget.refresh();
  }

  Future<void> _setListener(bool on) async {
    if (!on) return _turnOff('알림 감지', Native.openNotificationAccessSettings);
    await openNotificationAccessWithDisclosure(context);
  }

  Widget _card({
    required String title,
    required String desc,
    required bool on,
    required ValueChanged<bool> onChanged,
    String? tag,
    bool alert = false,
  }) =>
      Card(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              if (tag != null) ...[
                const SizedBox(width: 6),
                Text(tag, style: const TextStyle(fontSize: 12, color: Color(0xFF80868B))),
              ],
              // 문자 읽기가 꺼져 있으면 제목 옆 노란 느낌표 (메뉴 '권한 설정'과 같은 표시)
              if (alert) ...[const SizedBox(width: 6), const PermAlertBadge(size: 18)],
              const Spacer(),
              Text(on ? '켜짐' : '꺼짐',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: on ? const Color(0xFF1E8E3E) : const Color(0xFF80868B))),
              Switch(value: on, onChanged: onChanged),
            ]),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(keepWords(desc), style: const TextStyle(fontSize: 13, color: Color(0xFF5F6368))),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.changes,
        builder: (context, _) {
          final p = widget.perms();
          final smsOn = p.sms == true;
          return Scaffold(
            appBar: AppBar(title: const Text('권한 설정')),
            body: ListView(
              padding: EdgeInsets.only(top: 4, bottom: listBottomPad(context)),
              children: [
                _card(
                  title: '문자 읽기',
                  desc: kSmsHelp,
                  on: smsOn,
                  onChanged: _setSms,
                  alert: permAlertOf(p),
                ),
                _card(
                  title: '알림 감지',
                  tag: '보조',
                  desc: kListenerHelp,
                  on: p.listener,
                  onChanged: _setListener,
                ),
              ],
            ),
          );
        },
      );
}
