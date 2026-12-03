import 'package:flutter/material.dart';
import 'receipt.dart' show kReceiptTitle;

import 'flavor.dart';
import 'law_notice.dart';
import 'layout.dart';
import 'menu_screen.dart';
import 'rural_quiz.dart';

/// 실험실 '업무 Quiz' 항목 이름·설명 (2.2.5)
const kWorkQuizTitle = '업무 Quiz';
String get workQuizSubtitle => kShowRuralQuiz ? '안전 OX Quiz · 법령 Quiz 4종' : '안전 OX Quiz';

/// 메뉴 > 실험실 (REQ-47·51, 2.2.5 정리): [업무 Quiz] 한 항목(누르면 퀴즈 목록 [WorkQuizScreen]) + [결제 영수증 보내기].
/// 항목을 누르면 그 화면, 돌아오면 설명을 다시 읽는다.
class LabScreen extends StatefulWidget {
  final String Function() quizSummary;
  final Future<void> Function() onQuiz;
  final Future<void> Function(LawQuiz) onLaw;
  final Future<void> Function()? onReceipt;
  const LabScreen({
    super.key,
    required this.quizSummary,
    required this.onQuiz,
    required this.onLaw,
    this.onReceipt,
  });

  @override
  State<LabScreen> createState() => _LabScreenState();
}

class _LabScreenState extends State<LabScreen> {
  VoidCallback _then(Future<void> Function() f) => () async {
    await f();
    if (mounted) setState(() {});
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('실험실')),
    body: ListView(
      padding: EdgeInsets.only(bottom: listBottomPad(context)),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            keepWords('카드 관리 말고 업무에 도움이 될 만한 기능을 시험해 보는 곳이에요.'),
            style: const TextStyle(fontSize: 12, color: Color(0xFF5F6368)),
          ),
        ),
        ListTile(
          key: const ValueKey('lab_work_quiz'),
          leading: const QuizIcon(),
          title: const Text(kWorkQuizTitle),
          subtitle: Text(workQuizSubtitle, style: const TextStyle(fontSize: 12)),
          trailing: const Icon(Icons.chevron_right),
          onTap: _then(() => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => WorkQuizScreen(quizSummary: widget.quizSummary, onQuiz: widget.onQuiz, onLaw: widget.onLaw),
              ))),
        ),
        if (widget.onReceipt != null) ...[
          const Divider(height: 1, thickness: 0.5),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text(kReceiptTitle),
            subtitle: const Text('찍으면 서명 얹어 A4 PDF 로 메일까지', style: TextStyle(fontSize: 12)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _then(widget.onReceipt!),
          ),
        ],
      ],
    ),
  );
}

/// 실험실 > 업무 Quiz (2.2.5): 안전 OX Quiz(설명 '연속 N일 · 정답률 NN%'), 법령 Quiz 4종([kLawQuizzes] 순서, 부제 없이 제목만),
/// `kShowRuralQuiz` 일 때 맨 아래 출처·고지 [LawSourceNotice](원문 출처~기준일)
class WorkQuizScreen extends StatefulWidget {
  final String Function() quizSummary;
  final Future<void> Function() onQuiz;
  final Future<void> Function(LawQuiz) onLaw;
  const WorkQuizScreen({super.key, required this.quizSummary, required this.onQuiz, required this.onLaw});

  @override
  State<WorkQuizScreen> createState() => _WorkQuizScreenState();
}

class _WorkQuizScreenState extends State<WorkQuizScreen> {
  VoidCallback _then(Future<void> Function() f) => () async {
    await f();
    if (mounted) setState(() {});
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(kWorkQuizTitle)),
    body: ListView(
      padding: EdgeInsets.only(bottom: listBottomPad(context)),
      children: [
        ListTile(
          leading: const QuizIcon(),
          title: const Text('안전 OX Quiz'),
          subtitle: Text(widget.quizSummary(), style: const TextStyle(fontSize: 12)),
          trailing: const Icon(Icons.chevron_right),
          onTap: _then(widget.onQuiz),
        ),
        if (kShowRuralQuiz)
          for (final law in kLawQuizzes) ...[
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: Icon(law.icon),
              title: Text(law.title),
              trailing: const Icon(Icons.chevron_right),
              onTap: _then(() => widget.onLaw(law)),
            ),
          ],
        if (kShowRuralQuiz) const LawSourceNotice(),
      ],
    ),
  );
}
