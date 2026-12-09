import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notice_dialog.dart';

/// 받는 메일 칸 (2.3.4, 사진 압축·영수증 보내기 화면 맨 위 — 사용자의 예전 사진 앱처럼).
/// 칸에 바로 써서 고칠 수 있고, 오른쪽 ▾ 를 누르면 최근 보낸 주소 목록에서 고른다 (목록 줄의 X 로 지움).
/// 기본값은 그 기능으로 마지막에 보낸 주소. 보내기에 성공하면 [rememberSentMail] 로 목록 맨 앞에 올린다.

const kRecentMailKey = 'mail_recent_v1';
const kRecentMailMax = 5;

bool looksLikeMail(String s) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s.trim());

/// 최근 보낸 주소 (가장 최근이 앞). 예전 버전에서 저장한 영수증·사진 주소도 처음엔 목록에 넣는다
List<String> recentMails(SharedPreferences prefs) {
  final list = prefs.getStringList(kRecentMailKey);
  if (list != null) return list;
  return {
    for (final k in const ['photo_mail_v1', 'receipt_mail_v1'])
      if (looksLikeMail(prefs.getString(k) ?? '')) prefs.getString(k)!,
  }.toList();
}

/// 보낸 주소를 목록 맨 앞에 (같은 주소는 하나만, 최대 [kRecentMailMax]개)
Future<void> rememberSentMail(SharedPreferences prefs, String mail) async {
  final m = mail.trim();
  final list = [m, ...recentMails(prefs).where((e) => e.toLowerCase() != m.toLowerCase())];
  await prefs.setStringList(kRecentMailKey, list.take(kRecentMailMax).toList());
}

Future<void> forgetMail(SharedPreferences prefs, String mail) =>
    prefs.setStringList(kRecentMailKey, recentMails(prefs).where((e) => e != mail).toList());

class MailRecipientField extends StatefulWidget {
  final SharedPreferences prefs;
  final TextEditingController controller;
  final bool enabled;
  const MailRecipientField({super.key, required this.prefs, required this.controller, this.enabled = true});

  @override
  State<MailRecipientField> createState() => _MailRecipientFieldState();
}

class _MailRecipientFieldState extends State<MailRecipientField> {
  @override
  Widget build(BuildContext context) {
    final recent = recentMails(widget.prefs);
    return TextField(
      key: const ValueKey('mail_field'),
      controller: widget.controller,
      enabled: widget.enabled,
      keyboardType: TextInputType.emailAddress,
      autocorrect: false,
      style: const TextStyle(fontSize: 16),
      decoration: InputDecoration(
        labelText: '받는 메일 주소',
        hintText: 'name@company.com',
        filled: true,
        fillColor: Colors.white,
        prefixIcon: const Icon(Icons.mail_outline),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD5D9DE)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kInk, width: 1.5),
        ),
        suffixIcon: recent.isEmpty
            ? null
            : PopupMenuButton<String>(
                key: const ValueKey('mail_recent'),
                tooltip: '최근 보낸 주소',
                enabled: widget.enabled,
                icon: const Icon(Icons.arrow_drop_down, size: 28),
                position: PopupMenuPosition.under,
                onSelected: (m) {
                  widget.controller.text = m;
                  FocusScope.of(context).unfocus();
                },
                itemBuilder: (ctx) => [
                  for (final m in recent)
                    PopupMenuItem<String>(
                      value: m,
                      padding: const EdgeInsets.only(left: 16, right: 4),
                      child: Row(children: [
                        Expanded(child: Text(m, overflow: TextOverflow.ellipsis)),
                        IconButton(
                          key: ValueKey('mail_forget_$m'),
                          tooltip: '목록에서 지우기',
                          icon: const Icon(Icons.close, size: 18, color: Color(0xFF9AA0A6)),
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await forgetMail(widget.prefs, m);
                            if (mounted) setState(() {});
                          },
                        ),
                      ]),
                    ),
                ],
              ),
      ),
    );
  }
}

/// 사진·영수증 화면의 빈 칸 안내 (두 화면 문구·모양 통일, 2.3.4). 누르는 기능 없음
class EmptyPickBox extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyPickBox({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 36, color: const Color(0xFFB0B5BB)),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Color(0xFF5F6368))),
          ]),
        ),
      );
}
