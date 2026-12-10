import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import 'expense.dart';
import 'flavor.dart';
import 'layout.dart';
import 'mail_field.dart';
import 'native.dart';
import 'notice_dialog.dart';
import 'snack.dart';

export 'mail_field.dart' show looksLikeMail;

// ---------------- 메뉴 > 결제 영수증 보내기 (2.2.0 실험실, 2.2.10 결제내역·등록 업체 사이 메뉴 항목) ----------------
// 예전엔 영수증에 서명을 손으로 쓰고 사무실 복합기로 스캔해 업무 PC 로 받았다. 그걸 폰 안에서 끝낸다:
// 영수증 찍기(또는 사진 고르기, Play 서비스 문서 스캐너가 테두리를 잘라 반듯하게) → A4 왼쪽에 살짝 여백을 두고 배치 →
// 처음 한 번 등록해 둔 서명(투명 배경)을 영수증 오른쪽 위(또는 아래)에 얹음 → PDF → 메일 앱(받는 사람·제목·첨부 채움).
// 앱 안 로그인·메일 발송 권한은 쓰지 않는다(공유창으로 사용자의 메일 앱). 사진·서명은 휴대폰 안에만.

/// A4 (PDF 포인트, 1pt = 1/72 inch)
const kA4Width = 595.28;
const kA4Height = 841.89;

/// 영수증 배치: 왼쪽 여백 살짝(약 1cm), 위·아래·오른쪽 여백
const kReceiptLeft = 28.0;
const kReceiptTop = 40.0;
const kReceiptBottom = 40.0;
const kReceiptRight = 40.0;

/// 영수증 최대 폭 (약 10.5cm — 실제 영수증(8cm)과 비슷한 크기로, 사진이 넓어도 너무 커지지 않게)
const kReceiptMaxWidth = 300.0;

/// 서명 크기·영수증과의 간격
const kSignWidth = 150.0;
const kSignMaxHeight = 60.0;

/// 서명 크기 배율 범위 (2.2.6, 미리보기 아래 [−] 슬라이더 [+])
const kSignScaleMin = 0.5;
const kSignScaleMax = 2.0;
const kSignGap = 6.0;

/// 영수증·서명이 들어갈 자리 (A4 포인트 좌표). 영수증 위에 서명 한 줄 자리를 비워 두고,
/// 서명 기본 자리는 영수증 오른쪽 끝에 맞춰 바로 위 — 손으로 영수증 위쪽에 서명하던 자리와 같게.
/// [signOffset] 은 사용자가 끌어서 옮긴 자리: 서명 왼쪽 위 − 영수증 오른쪽 위 (2.2.5). 페이지 밖으로는 안 나간다
({Rect receipt, Rect sign}) receiptLayout({
  required double imageWidth,
  required double imageHeight,
  required double signWidth,
  required double signHeight,
  Offset? signOffset,
  double signScale = 1,
}) {
  // 서명 크기: 폭 150, 너무 길쭉하면 높이 60 에 맞춤
  final signAspect = signHeight <= 0 ? 3.0 : signWidth / signHeight;
  var sw = kSignWidth;
  var sh = sw / signAspect;
  if (sh > kSignMaxHeight) {
    sh = kSignMaxHeight;
    sw = sh * signAspect;
  }
  final boxW = kA4Width - kReceiptLeft - kReceiptRight;
  final maxW = boxW < kReceiptMaxWidth ? boxW : kReceiptMaxWidth;
  final maxH = kA4Height - kReceiptTop - kReceiptBottom - sh - kSignGap;
  final scale = [maxW / imageWidth, maxH / imageHeight].reduce((a, b) => a < b ? a : b);
  final rw = imageWidth * scale;
  final rh = imageHeight * scale;
  // 영수증 위 서명 자리는 기본 크기(배율 1)로 비워 둔다 — 크기를 바꿔도 영수증은 안 움직임
  final receipt = Rect.fromLTWH(kReceiptLeft, kReceiptTop + sh + kSignGap, rw, rh);
  final k = signScale.clamp(kSignScaleMin, kSignScaleMax);
  sw *= k;
  sh *= k;
  // 기본: 서명 오른쪽 끝 = 영수증 오른쪽 끝, 아래 끝 = 영수증 바로 위 (영수증이 서명보다 좁으면 왼쪽 여백에서 시작)
  var sx = (receipt.right - sw) < kReceiptLeft ? kReceiptLeft : receipt.right - sw;
  var sy = receipt.top - kSignGap - sh;
  if (signOffset != null) {
    sx = receipt.right + signOffset.dx;
    sy = receipt.top + signOffset.dy;
  }
  sx = sx.clamp(0.0, kA4Width - sw);
  sy = sy.clamp(0.0, kA4Height - sh);
  return (receipt: receipt, sign: Rect.fromLTWH(sx, sy, sw, sh));
}

/// 서명 자리(A4 좌표) → 저장할 값 (서명 왼쪽 위 − 영수증 오른쪽 위)
Offset signOffsetOf(Rect receipt, Rect sign) => sign.topLeft - receipt.topRight;

/// 영수증 PDF (A4 한 장)
Future<Uint8List> buildReceiptPdf({
  required Uint8List receipt,
  required Size receiptSize,
  required Uint8List sign,
  required Size signSize,
  Offset? signOffset,
  double signScale = 1,
}) async {
  final l = receiptLayout(
    imageWidth: receiptSize.width,
    imageHeight: receiptSize.height,
    signWidth: signSize.width,
    signHeight: signSize.height,
    signOffset: signOffset,
    signScale: signScale,
  );
  pw.Widget place(Rect r, Uint8List bytes) => pw.Positioned(
        left: r.left,
        top: r.top,
        child: pw.Image(pw.MemoryImage(bytes), width: r.width, height: r.height, fit: pw.BoxFit.fill),
      );
  final doc = pw.Document(title: '영수증');
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.SizedBox(
      width: kA4Width,
      height: kA4Height,
      child: pw.Stack(children: [place(l.receipt, receipt), place(l.sign, sign)]),
    ),
  ));
  return doc.save();
}

/// 메일 제목·파일 이름에 쓰는 날짜
String receiptStamp(DateTime d, {String sep = '.'}) =>
    '${d.year}$sep${d.month.toString().padLeft(2, '0')}$sep${d.day.toString().padLeft(2, '0')}';
String receiptMailSubject(DateTime d) => '영수증 ${receiptStamp(d)}';

/// 결제내역에서 고르기 (2.3.8): 고를 수 있는 결제 = 최근 [days]일 승인(취소·무시 뺌), 최신순 최대 [max]건
List<Expense> receiptPayments(Iterable<Expense> items, DateTime now, {int days = 60, int max = 50}) {
  final from = DateTime(now.year, now.month, now.day).subtract(Duration(days: days));
  final list = [
    for (final e in items)
      if (!e.isCancel && e.category != kIgnored && !e.dateTime.isBefore(from) && e.amount > 0) e
  ]..sort((a, b) => b.dateTime.compareTo(a.dateTime));
  return list.length > max ? list.sublist(0, max) : list;
}

/// 파일 이름에 못 쓰는 글자는 '_', 공백은 붙이고, 너무 길면 자름
String receiptNamePart(String s, {int max = 20}) {
  var t = s.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').replaceAll(RegExp(r'\s+'), '').trim();
  if (t.length > max) t = t.substring(0, max);
  return t;
}

/// 영수증 화면 결제 고르는 줄 (2.3.8)
const kReceiptPickLabel = '파일제목 설정';
const kReceiptPickHint = '(내역에서 고르기)';

/// 메일 제목 앞머리 (2.3.8, 우리 앱에서 보낸 메일인 걸 알아보게)
const kReceiptMailTag = '[공감카드 관리]';

/// 파일 이름 앞부분 (2.3.8): 분류한 결제면 '영수증(차량비)'·'영수증(운영비)', 아니면 '영수증'
String receiptPrefix(Expense? paid) => switch (paid?.category) {
      kCar => '영수증(차량비)',
      kOps => '영수증(운영비)',
      _ => '영수증',
    };

/// PDF 파일 이름: 결제를 골랐으면 '영수증(차량비)_20261210_45000원_OO주유소.pdf', 아니면 오늘 날짜
String receiptFileName(DateTime now, {Expense? paid}) {
  if (paid == null) return '영수증_${receiptStamp(now, sep: '')}_${now.millisecondsSinceEpoch % 100000}.pdf';
  final shop = receiptNamePart(paid.merchant);
  return '${receiptPrefix(paid)}_${receiptStamp(paid.dateTime, sep: '')}_${paid.amount}원${shop.isEmpty ? '' : '_$shop'}.pdf';
}

/// 같은 메일에 같은 이름이 있으면 '_2', '_3' 을 붙임
String uniqueReceiptName(String name, Iterable<String> taken) {
  final set = taken.toSet();
  if (!set.contains(name)) return name;
  final dot = name.lastIndexOf('.');
  final base = dot < 0 ? name : name.substring(0, dot), ext = dot < 0 ? '' : name.substring(dot);
  for (var i = 2;; i++) {
    final n = '${base}_$i$ext';
    if (!set.contains(n)) return n;
  }
}

String _md(DateTime d) => '${two(d.month)}.${two(d.day)}';

/// 메일 제목 (2.3.8). [paids] = 보내는 영수증마다 고른 결제(안 골랐으면 null)
/// 1건: '[공감카드 관리] 영수증(차량비) 2026.12.09 OO주유소 45,000원' / 안 골랐으면 '[공감카드 관리] 영수증 2026.12.10'
/// 여러 건: 다 골랐으면 '[공감카드 관리] 영수증 3건 · 합계 69,000원 (12.01~12.09)', 아니면 '[공감카드 관리] 영수증 3건 (2026.12.10)'
String receiptSubjectFor(DateTime now, List<Expense?> paids) {
  if (paids.length <= 1) {
    final p = paids.isEmpty ? null : paids.first;
    if (p == null) return '$kReceiptMailTag 영수증 ${receiptStamp(now)}';
    final shop = p.merchant.trim();
    return '$kReceiptMailTag ${receiptPrefix(p)} ${receiptStamp(p.dateTime)}${shop.isEmpty ? '' : ' $shop'} ${won(p.amount)}';
  }
  final n = paids.length;
  if (paids.any((p) => p == null)) return '$kReceiptMailTag 영수증 $n건 (${receiptStamp(now)})';
  final ps = paids.cast<Expense>().toList()..sort((a, b) => a.dateTime.compareTo(b.dateTime));
  final total = ps.fold<int>(0, (s, e) => s + e.amount);
  final from = _md(ps.first.dateTime), to = _md(ps.last.dateTime);
  return '$kReceiptMailTag 영수증 $n건 · 합계 ${won(total)} (${from == to ? from : '$from~$to'})';
}

/// 메일 본문: 영수증 목록 한 줄씩
String receiptMailBody(List<Expense?> paids) {
  final b = StringBuffer('영수증 ${paids.length}건\n');
  for (var i = 0; i < paids.length; i++) {
    final p = paids[i];
    b.write('\n${i + 1}. ');
    if (p == null) {
      b.write('영수증');
    } else {
      final cat = switch (p.category) { kCar => '차량비 · ', kOps => '운영비 · ', _ => '' };
      b.write('$cat${_md(p.dateTime)} ${p.merchant.trim()} ${won(p.amount)}');
    }
  }
  b.write('\n\n$kAppName 앱으로 보냄');
  return b.toString();
}

/// 메일 앱으로 PDF 여러 개 (기본)
Future<bool> sendReceiptFiles({required List<String> paths, required String to, required String subject, String? body}) =>
    Native.sendFilesMail(paths: paths, to: to, subject: subject, body: body, mime: 'application/pdf');

/// 저장 값: 받는 메일·서명 위치. 서명 이미지는 앱 전용 폴더의 파일([kSignFile])
/// 빈 칸 안내 (사진 압축과 같은 말투·모양, 2.3.4)
const kReceiptEmptyText = '찍은 영수증이 여기에 보입니다';

class ReceiptStore {
  final SharedPreferences prefs;
  const ReceiptStore(this.prefs);
  /// 받는 메일 기본값 = 영수증으로 마지막에 보낸 주소, 없으면 최근 보낸 주소(사진 포함) (2.3.4)
  String get mail {
    final r = recentMails(prefs);
    return prefs.getString('receipt_mail_v1') ?? (r.isEmpty ? '' : r.first);
  }
  Future<void> setMail(String v) => prefs.setString('receipt_mail_v1', v.trim());

  /// 끌어서 옮긴 서명 자리 (2.2.5, 없으면 기본 자리). 예전 위/아래 값(receipt_sign_top_v1)은 읽지 않는다
  Offset? get signOffset {
    final x = prefs.getDouble('receipt_sign_dx_v1'), y = prefs.getDouble('receipt_sign_dy_v1');
    return x == null || y == null ? null : Offset(x, y);
  }

  Future<void> setSignOffset(Offset v) async {
    await prefs.setDouble('receipt_sign_dx_v1', v.dx);
    await prefs.setDouble('receipt_sign_dy_v1', v.dy);
  }

  /// 서명 크기 배율 (2.2.6, 기본 1)
  double get signScale => (prefs.getDouble('receipt_sign_scale_v1') ?? 1).clamp(kSignScaleMin, kSignScaleMax);
  Future<void> setSignScale(double v) => prefs.setDouble('receipt_sign_scale_v1', v);
}

/// 스캐너를 못 열 때 안내 (2.2.2: 이유 한 줄을 같이 보여 원인을 찾게)
String scanErrorText(String code, String? message) {
  if (code == 'MODULE_DOWNLOADING') return '스캐너를 내려받는 중입니다. 잠시 뒤 다시 눌러 주십시오';
  final m = (message ?? code).trim();
  final short = m.length > 160 ? '${m.substring(0, 160)}…' : m;
  return short.isEmpty ? '영수증 스캐너를 열 수 없습니다' : '영수증 스캐너를 열 수 없습니다\n($short)';
}

/// 화면 이름 (메뉴 항목·앱바)
const kReceiptTitle = '결제 영수증 보내기';

const kSignFile = 'signature.png';

/// 메일 주소 모양인지 (대충)

// ---------------- 서명 등록 ----------------

/// 손가락으로 쓴 획 → 투명 배경 PNG. 글씨 둘레만 잘라 낸다(여백 조금). 획이 없으면 null
Future<Uint8List?> signaturePng(List<List<Offset>> strokes, {double scale = 3, double strokeWidth = 3.2}) async {
  final pts = [for (final s in strokes) ...s];
  if (pts.isEmpty) return null;
  var minX = pts.first.dx, maxX = minX, minY = pts.first.dy, maxY = minY;
  for (final p in pts) {
    if (p.dx < minX) minX = p.dx;
    if (p.dx > maxX) maxX = p.dx;
    if (p.dy < minY) minY = p.dy;
    if (p.dy > maxY) maxY = p.dy;
  }
  final pad = strokeWidth * 2;
  final origin = Offset(minX - pad, minY - pad);
  final w = ((maxX - minX) + pad * 2) * scale;
  final h = ((maxY - minY) + pad * 2) * scale;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  canvas.scale(scale);
  canvas.translate(-origin.dx, -origin.dy);
  paintStrokes(canvas, strokes, strokeWidth: strokeWidth);
  final img = await rec.endRecording().toImage(w.ceil().clamp(1, 4000), h.ceil().clamp(1, 4000));
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}

/// 검은 펜 느낌으로 획 그리기 (점 사이를 부드럽게)
void paintStrokes(Canvas canvas, List<List<Offset>> strokes, {double strokeWidth = 3.2}) {
  final paint = Paint()
    ..color = const Color(0xFF111111)
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;
  for (final s in strokes) {
    if (s.isEmpty) continue;
    if (s.length == 1) {
      canvas.drawCircle(s.first, strokeWidth / 2, paint..style = PaintingStyle.fill);
      paint.style = PaintingStyle.stroke;
      continue;
    }
    final path = Path()..moveTo(s.first.dx, s.first.dy);
    for (var i = 1; i < s.length - 1; i++) {
      final mid = Offset((s[i].dx + s[i + 1].dx) / 2, (s[i].dy + s[i + 1].dy) / 2);
      path.quadraticBezierTo(s[i].dx, s[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(s.last.dx, s.last.dy);
    canvas.drawPath(path, paint);
  }
}

/// 서명 등록 화면: 흰 칸에 손가락으로 쓰고 [저장] → 투명 배경 PNG 를 돌려준다
class SignatureScreen extends StatefulWidget {
  const SignatureScreen({super.key});

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  var _strokes = <List<Offset>>[];

  /// 되돌리기용: 손을 대기 전 획 목록 (쓰기·지우기·다시 쓰기 모두 한 번씩, 2.2.7)
  final _history = <List<List<Offset>>>[];
  bool _eraser = false;
  Offset? _eraserAt;
  bool _saving = false;

  List<List<Offset>> _copy() => [for (final s in _strokes) List.of(s)];

  void _remember() {
    _history.add(_copy());
    if (_history.length > 50) _history.removeAt(0);
  }

  void _undo() {
    if (_history.isEmpty) return;
    setState(() => _strokes = _history.removeLast());
  }

  void _clear() {
    _remember();
    setState(() => _strokes = []);
  }

  void _start(Offset p) {
    _remember();
    setState(() {
      if (_eraser) {
        _eraserAt = p;
        _strokes = eraseStrokes(_strokes, p, kEraserRadius);
      } else {
        _strokes.add([p]);
      }
    });
  }

  void _move(Offset p) => setState(() {
        if (_eraser) {
          _eraserAt = p;
          _strokes = eraseStrokes(_strokes, p, kEraserRadius);
        } else {
          _strokes.last.add(p);
        }
      });

  void _end() {
    if (_eraserAt != null) setState(() => _eraserAt = null);
    // 아무것도 안 지운 지우개질은 되돌리기에 안 남김
    if (_history.isNotEmpty && _sameAsLast()) _history.removeLast();
  }

  bool _sameAsLast() {
    final last = _history.last;
    if (last.length != _strokes.length) return false;
    for (var i = 0; i < last.length; i++) {
      if (last[i].length != _strokes[i].length) return false;
    }
    return true;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final png = await signaturePng(_strokes);
    if (!mounted) return;
    Navigator.of(context).pop(png);
  }

  @override
  Widget build(BuildContext context) {
    final tool = TextButton.styleFrom(visualDensity: VisualDensity.compact);
    const on = Color(0xFF1F3A68);
    return Scaffold(
        appBar: AppBar(title: const Text('서명 등록')),
        body: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, listBottomPad(context) - 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(keepWords('아래 흰 칸에 영수증에 쓰던 서명을 써 주십시오.'), style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 4),
            const Text('(예: 한★공 홍길동)',
                key: ValueKey('sign_example'), style: TextStyle(fontSize: 15, color: Color(0xFF5F6368))),
            const SizedBox(height: 8),
            // 도구 (2.2.7): 펜 / 지우개 / 되돌리기
            Row(children: [
              TextButton.icon(
                key: const ValueKey('sign_pen'),
                style: tool.copyWith(foregroundColor: WidgetStatePropertyAll(_eraser ? const Color(0xFF9AA0A6) : on)),
                onPressed: () => setState(() => _eraser = false),
                icon: const Icon(Icons.edit, size: 20),
                label: Text('펜', style: TextStyle(fontWeight: _eraser ? FontWeight.normal : FontWeight.bold)),
              ),
              TextButton.icon(
                key: const ValueKey('sign_eraser'),
                style: tool.copyWith(foregroundColor: WidgetStatePropertyAll(_eraser ? on : const Color(0xFF9AA0A6))),
                onPressed: () => setState(() => _eraser = true),
                icon: const Icon(Icons.auto_fix_normal, size: 20),
                label: Text('지우개', style: TextStyle(fontWeight: _eraser ? FontWeight.bold : FontWeight.normal)),
              ),
              const Spacer(),
              TextButton.icon(
                key: const ValueKey('sign_undo'),
                style: tool,
                onPressed: _history.isEmpty ? null : _undo,
                icon: const Icon(Icons.undo, size: 20),
                label: const Text('되돌리기'),
              ),
            ]),
            const SizedBox(height: 4),
            // 정사각형으로 넓게 (2.2.5). 화면이 낮으면 남는 높이만큼
            Flexible(
              child: Center(child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                key: const ValueKey('sign_pad'),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFDADCE0)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: GestureDetector(
                    onPanStart: (d) => _start(d.localPosition),
                    onPanUpdate: (d) => _move(d.localPosition),
                    onPanEnd: (_) => _end(),
                    onPanCancel: _end,
                    child: CustomPaint(painter: _PadPainter(_strokes, _eraserAt), size: Size.infinite),
                  ),
                ),
              ),
            ),
            )),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('sign_clear'),
                  onPressed: _strokes.isEmpty ? null : _clear,
                  child: const Text('다시 쓰기'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: kInk, foregroundColor: kOnInk),
                  onPressed: _strokes.isEmpty || _saving ? null : _save,
                  child: const Text('저장'),
                ),
              ),
            ]),
          ]),
        ),
      );
  }
}

/// 지우개 반지름 (화면 좌표)
const kEraserRadius = 16.0;

/// 지우개: [p] 둘레 [r] 안에 든 점을 빼고, 끊긴 곳에서 획을 나눈다. 두 점 미만 조각은 버림 (2.2.7)
List<List<Offset>> eraseStrokes(List<List<Offset>> strokes, Offset p, double r) {
  final out = <List<Offset>>[];
  for (final s in strokes) {
    var cur = <Offset>[];
    for (final q in s) {
      if ((q - p).distance <= r) {
        if (cur.length >= 2) out.add(cur);
        cur = <Offset>[];
      } else {
        cur.add(q);
      }
    }
    if (cur.length >= 2 || (cur.length == 1 && s.length == 1)) out.add(cur);
  }
  return out;
}

class _PadPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Offset? eraserAt;
  _PadPainter(this.strokes, this.eraserAt);

  @override
  void paint(Canvas canvas, Size size) {
    paintStrokes(canvas, strokes);
    // 지우개 자리 (저장 이미지엔 안 들어감)
    if (eraserAt != null) {
      canvas.drawCircle(eraserAt!, kEraserRadius, Paint()..color = const Color(0x22000000));
      canvas.drawCircle(eraserAt!, kEraserRadius,
          Paint()..style = PaintingStyle.stroke..color = const Color(0x66000000)..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}

// ---------------- 결제 영수증 보내기 화면 ----------------

/// 이미지 파일 크기 (가로·세로 픽셀)
Future<Size> imageSizeOf(Uint8List bytes) async {
  final img = await decodeImageFromList(bytes);
  return Size(img.width.toDouble(), img.height.toDouble());
}

class ReceiptScreen extends StatefulWidget {
  final ReceiptStore store;

  /// 테스트에서 바꿔 끼우는 것들 (기본은 네이티브)
  final Future<String?> Function() scan;
  final Future<String?> Function() filesDir;
  final Future<String?> Function() cacheDir;
  final Future<bool> Function({required List<String> paths, required String to, required String subject, String? body}) sendMail;
  final DateTime Function() now;

  /// 결제내역 (2.3.8, 고르면 PDF 이름·메일 제목에 날짜·금액·가맹점)
  final List<Expense> payments;

  const ReceiptScreen({
    super.key,
    required this.store,
    this.payments = const [],
    this.scan = Native.scanReceipt,
    this.filesDir = Native.filesDir,
    this.cacheDir = Native.cacheDir,
    this.sendMail = sendReceiptFiles,
    this.now = DateTime.now,
  });

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  File? _signFile;
  Uint8List? _sign;
  Size? _signSize;
  Uint8List? _receipt;
  Size? _receiptSize;
  late Offset? _signOffset = widget.store.signOffset;
  late double _signScale = widget.store.signScale;
  bool _loading = true;
  bool _busy = false;
  Expense? _paid;

  /// 이미 마친 영수증 (2.3.8, 한 메일에 모아 보냄)
  final List<({String path, Expense? paid})> _done = [];
  late final _mailCtl = TextEditingController(text: widget.store.mail);

  @override
  void dispose() {
    _mailCtl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadSign();
  }

  Future<void> _loadSign() async {
    final dir = await widget.filesDir();
    if (dir != null) {
      final f = File('$dir/$kSignFile');
      _signFile = f;
      if (await f.exists()) {
        final b = await f.readAsBytes();
        _sign = b;
        _signSize = await imageSizeOf(b);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(appSnackBar(content: Text(s)));

  Future<void> _registerSign() async {
    final png = await Navigator.of(context).push<Uint8List?>(MaterialPageRoute(builder: (_) => const SignatureScreen()));
    if (png == null || _signFile == null) return;
    await _signFile!.writeAsBytes(png, flush: true);
    final size = await imageSizeOf(png);
    if (!mounted) return;
    setState(() {
      _sign = png;
      _signSize = size;
    });
    _toast('서명을 저장했습니다');
  }

  Future<void> _scan() async {
    if (_busy) return; // 스캐너가 떠 있는 동안 다시 누르지 않게 (2.2.3)
    setState(() => _busy = true);
    String? path;
    try {
      path = await widget.scan();
    } on PlatformException catch (e) {
      if (mounted) _toast(scanErrorText(e.code, e.message));
      return;
    } catch (e) {
      if (mounted) _toast(scanErrorText('', '$e'));
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (path == null) return; // 취소
    final b = await File(path).readAsBytes();
    final size = await imageSizeOf(b);
    if (!mounted) return;
    setState(() {
      _receipt = b;
      _receiptSize = size;
      _paid = null; // 새 영수증이면 결제도 다시 고르게
    });
  }

  bool _checkMail() {
    final to = _mailCtl.text.trim();
    if (looksLikeMail(to)) return true;
    _toast(to.isEmpty ? '맨 위에 받는 메일 주소를 넣어 주십시오' : '받는 메일 주소를 확인해 주십시오');
    return false;
  }

  /// [메일로 보내기]: 다음 영수증이 있는지 묻고, 있으면 이어서 찍고 없으면 모아서 보냄 (2.3.8)
  Future<void> _send() async {
    if (_receipt == null || _sign == null || _busy) return;
    if (!_checkMail()) return;
    final more = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('다음 영수증도 있나요?'),
        content: Text(keepWords('있으면 이어서 찍고, 한 메일에 모아서 보냅니다.')),
        actions: [
          TextButton(
            key: const ValueKey('receipt_more'),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('이어서 찍기'),
          ),
          FilledButton(
            key: const ValueKey('receipt_send_now'),
            style: FilledButton.styleFrom(backgroundColor: kInk, foregroundColor: kOnInk),
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('바로 보내기'),
          ),
        ],
      ),
    );
    if (more == null || !mounted) return;
    if (!await _finishCurrent()) return;
    if (!mounted) return;
    if (more) {
      _toast('${_done.length}번째 영수증을 담았습니다');
      await _scan();
    } else {
      await _sendAll();
    }
  }

  /// 지금 영수증을 PDF 로 만들어 모은 목록에 담고, 화면은 다음 영수증 받을 준비
  Future<bool> _finishCurrent() async {
    final receipt = _receipt, sign = _sign;
    if (receipt == null || sign == null) return false;
    setState(() => _busy = true);
    try {
      final pdf = await buildReceiptPdf(
        receipt: receipt,
        receiptSize: _receiptSize!,
        sign: sign,
        signSize: _signSize!,
        signOffset: _signOffset,
        signScale: _signScale,
      );
      final cache = await widget.cacheDir();
      if (cache == null) throw StateError('no cache');
      final dir = Directory('$cache/receipts');
      await dir.create(recursive: true);
      final name = uniqueReceiptName(
          receiptFileName(widget.now(), paid: _paid), _done.map((d) => d.path.split('/').last));
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(pdf, flush: true);
      if (!mounted) return false;
      setState(() {
        _done.add((path: file.path, paid: _paid));
        _receipt = null;
        _receiptSize = null;
        _paid = null;
      });
      return true;
    } catch (_) {
      if (mounted) _toast('PDF 를 만들지 못했습니다');
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 모은 영수증을 한 메일로
  Future<void> _sendAll() async {
    if (_done.isEmpty || _busy) return;
    if (!_checkMail()) return;
    final to = _mailCtl.text.trim();
    setState(() => _busy = true);
    try {
      final paids = [for (final d in _done) d.paid];
      final ok = await widget.sendMail(
        paths: [for (final d in _done) d.path],
        to: to,
        subject: receiptSubjectFor(widget.now(), paids),
        body: receiptMailBody(paids),
      );
      if (ok) {
        await widget.store.setMail(to);
        await rememberSentMail(widget.store.prefs, to);
      }
      if (!mounted) return;
      if (!ok) {
        _toast('메일 앱을 열 수 없습니다');
      } else {
        // 메일 앱으로 넘긴 뒤엔 이 화면을 닫아 메뉴로 (2.2.7, 메일 앱에서 돌아오면 메뉴)
        _done.clear();
        _toast('메일 앱으로 넘겼습니다');
        Navigator.of(context).pop(); // maybePop 은 아직 다시 안 그린 PopScope(canPop: false)에 막힘
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 모은 영수증이 있는데 나가려 하면 확인 (보내지 않은 영수증이 사라지니까)
  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('모은 영수증 ${_done.length}건을 보내지 않고 나갈까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('취소')),
          TextButton(
            key: const ValueKey('receipt_leave'),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('나가기'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(_done.clear);
      Navigator.of(context).pop();
    }
  }

  /// 앞서 마친 영수증 목록
  Widget _doneCard() => Container(
        key: const ValueKey('receipt_done'),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD5D9DE)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('담은 영수증 ${_done.length}건 · 한 메일로 보냅니다',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          for (final d in _done)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(d.path.split('/').last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF5F6B7A))),
            ),
        ]),
      );

  /// 서명을 끄는 중 (미리보기 화면 픽셀 → A4 포인트로 바꿔서 옮김)
  /// (화면을 다시 그리기 전에 움직임이 여러 번 와도 빠짐없게, 늘 지금 상태에서 계산)
  ({Rect receipt, Rect sign}) _layoutAt(Offset? o, {double? scale}) => receiptLayout(
          imageWidth: _receiptSize!.width,
          imageHeight: _receiptSize!.height,
          signWidth: _signSize!.width,
          signHeight: _signSize!.height,
          signOffset: o,
          signScale: scale ?? _signScale,
        );

  void _dragSign(Offset deltaPt) {
    final now = _layoutAt(_signOffset);
    final moved = _layoutAt(signOffsetOf(now.receipt, now.sign.shift(deltaPt)));
    setState(() => _signOffset = signOffsetOf(moved.receipt, moved.sign));
  }

  /// 서명 크기 바꾸기 (2.2.6): 서명 가운데를 그대로 두고 키우고 줄인다. [save] 면 저장
  void _setSignScale(double v, {bool save = false}) {
    v = v.clamp(kSignScaleMin, kSignScaleMax);
    final now = _layoutAt(_signOffset);
    final c = now.sign.center;
    final size = _layoutAt(null, scale: v).sign.size;
    final want = Rect.fromCenter(center: c, width: size.width, height: size.height);
    final moved = _layoutAt(signOffsetOf(now.receipt, want), scale: v);
    setState(() {
      _signScale = v;
      _signOffset = signOffsetOf(moved.receipt, moved.sign);
    });
    if (save) {
      widget.store.setSignScale(v);
      widget.store.setSignOffset(_signOffset!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _done.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text(kReceiptTitle)),
        body: _loading ? const Center(child: CircularProgressIndicator()) : _main(),
      ),
    );
  }

  /// 순서 (2.2.1): ① 영수증 찍기(서명 없어도 먼저) → ② 서명 없으면 등록 / 있으면 미리보기를 눌러 위·아래 → ③ 메일
  Widget _main() {
    final hasReceipt = _receipt != null;
    final hasSign = _sign != null;
    final gold = FilledButton.styleFrom(backgroundColor: kInk, foregroundColor: kOnInk, minimumSize: const Size.fromHeight(48));
    final outline = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48));
    const hintStyle = TextStyle(fontSize: 12.5, color: Color(0xFF5F6B7A));
    final scanLabel = hasReceipt ? '다시 찍기' : '영수증 찍기 · 사진 고르기';
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, listBottomPad(context)),
      children: [
        // 받는 메일 (2.3.4, 사진 압축과 같이 맨 위. 기본값 = 마지막에 보낸 주소, ▾ 로 최근 주소)
        MailRecipientField(prefs: widget.store.prefs, controller: _mailCtl, enabled: !_busy),
        const SizedBox(height: 12),
        // 미리보기는 화면 높이 40% 까지 — 버튼이 한 화면에 보이게 (2.3.4 메일 칸이 위에 생겨 45 → 40)
        Center(
          child: SizedBox(height: MediaQuery.sizeOf(context).height * 0.40, child: _preview()),
        ),
        const SizedBox(height: 8),
        if (hasReceipt)
          Text(
            keepWords(hasSign ? '서명을 손가락으로 끌어서 원하는 곳에 옮길 수 있습니다' : '서명을 한 번 등록해 두면 다음부터는 바로 얹습니다'),
            key: const ValueKey('receipt_hint'),
            textAlign: TextAlign.center,
            style: hintStyle,
          ),
        // 서명 크기 (2.2.6): 서명을 두 손가락으로 벌리기는 손가락이 크면 불편해서 아래 슬라이더·[−][+]로
        if (hasReceipt && hasSign)
          Row(key: const ValueKey('sign_scale'), children: [
            const Text('서명 크기', style: TextStyle(fontSize: 13, color: Color(0xFF5F6B7A))),
            IconButton(
              key: const ValueKey('sign_smaller'),
              tooltip: '서명 작게',
              onPressed: _signScale <= kSignScaleMin ? null : () => _setSignScale(_signScale - 0.1, save: true),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Expanded(
              child: Slider(
                key: const ValueKey('sign_scale_slider'),
                value: _signScale,
                min: kSignScaleMin,
                max: kSignScaleMax,
                activeColor: kInk,
                onChanged: (v) => _setSignScale(v),
                onChangeEnd: (v) => _setSignScale(v, save: true),
              ),
            ),
            IconButton(
              key: const ValueKey('sign_bigger'),
              tooltip: '서명 크게',
              onPressed: _signScale >= kSignScaleMax ? null : () => _setSignScale(_signScale + 0.1, save: true),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ]),
        if (hasReceipt && widget.payments.isNotEmpty) ...[
          const SizedBox(height: 4),
          _paidRow(),
        ],
        if (_done.isNotEmpty) ...[
          const SizedBox(height: 8),
          _doneCard(),
        ],
        const SizedBox(height: 12),
        if (!hasReceipt && _done.isNotEmpty) ...[
          FilledButton.icon(
            key: const ValueKey('receipt_send_all'),
            style: gold,
            onPressed: _busy ? null : _sendAll,
            icon: const Icon(Icons.mail_outline),
            label: Text('담은 영수증 ${_done.length}건 보내기'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('receipt_scan'),
            style: outline,
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('영수증 더 찍기'),
          ),
        ] else if (!hasReceipt)
          FilledButton.icon(
            key: const ValueKey('receipt_scan'),
            style: gold,
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(scanLabel),
          )
        else ...[
          if (hasSign)
            FilledButton.icon(
              key: const ValueKey('receipt_send'),
              style: gold,
              onPressed: _busy ? null : _send,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.mail_outline),
              label: const Text('메일로 보내기'),
            )
          else
            FilledButton.icon(
              key: const ValueKey('receipt_register_sign'),
              style: gold,
              onPressed: _registerSign,
              icon: const Icon(Icons.draw_outlined),
              label: const Text('서명 등록하기'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('receipt_scan'),
            style: outline,
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(scanLabel),
          ),
        ],
        const SizedBox(height: 16),
        if (hasSign)
          Center(
            child: TextButton(
              key: const ValueKey('receipt_resign'),
              onPressed: _registerSign,
              child: const Text('서명 다시 등록', style: TextStyle(fontSize: 13)),
            ),
          ),
      ],
    );
  }

  /// 어느 결제의 영수증인지 (2.3.8). 고르면 파일 이름·메일 제목이 날짜·금액·가맹점으로
  Widget _paidRow() {
    final p = _paid;
    const grey = Color(0xFF5F6B7A);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFD5D9DE)),
      ),
      child: InkWell(
        key: const ValueKey('receipt_pick_paid'),
        borderRadius: BorderRadius.circular(12),
        onTap: _busy ? null : _pickPaid,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: Row(children: [
            Icon(p == null ? Icons.drive_file_rename_outline : Icons.check_circle, size: 20, color: kInk),
            const SizedBox(width: 10),
            Expanded(
              // 2.3.8: '결제내역에서 고르기 (…)' 는 무슨 버튼인지 안 와닿아서 → '파일제목 설정 (내역에서 고르기)'
              child: p == null
                  ? const FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                              text: kReceiptPickLabel,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kInk)),
                          TextSpan(text: ' $kReceiptPickHint', style: TextStyle(fontSize: 13, color: grey)),
                        ]),
                        maxLines: 1,
                      ),
                    )
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      merchantText(p.merchant, maxLines: 1, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      Text('${won(p.amount)} · ${fmtShortDateTime(p.dateTime)}',
                          style: const TextStyle(fontSize: 13, color: grey)),
                    ]),
            ),
            if (p != null)
              IconButton(
                key: const ValueKey('receipt_clear_paid'),
                tooltip: '고른 결제 빼기',
                onPressed: _busy ? null : () => setState(() => _paid = null),
                icon: const Icon(Icons.close, size: 20),
              )
            else
              const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.chevron_right, color: grey)),
          ]),
        ),
      ),
    );
  }

  Future<void> _pickPaid() async {
    final list = widget.payments;
    final picked = await showModalBottomSheet<Expense>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('어느 결제의 영수증인가요?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1, indent: 20, endIndent: 20),
                itemBuilder: (_, i) {
                  final e = list[i];
                  return ListTile(
                    key: ValueKey('receipt_paid_${e.id}'),
                    tileColor: Colors.transparent,
                    selected: _paid?.id == e.id,
                    selectedColor: kInk,
                    title: merchantText(e.merchant, maxLines: 1),
                    subtitle: Text(fmtShortDateTime(e.dateTime)),
                    trailing: Text(won(e.amount), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    onTap: () => Navigator.of(c).pop(e),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _paid = picked);
  }

  /// A4 미리보기 (PDF 와 같은 배치). 서명은 끌어서 옮긴다 (2.2.5, 손을 떼면 자리 저장)
  Widget _preview() => AspectRatio(
        aspectRatio: kA4Width / kA4Height,
        child: Container(
          key: const ValueKey('receipt_preview'),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFDADCE0)),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: LayoutBuilder(builder: (_, c) {
            final receipt = _receipt;
            if (receipt == null) {
              // 빈 칸은 안내만 (2.3.4: 눌러서 찍기 없앰, 찍기는 아래 버튼으로만. 문구·모양은 사진 압축과 통일)
              return const EmptyPickBox(icon: Icons.receipt_long_outlined, text: kReceiptEmptyText);
            }
            final k = c.maxWidth / kA4Width;
            final sign = _sign;
            final signSize = _signSize ?? const Size(300, 100); // 등록 전엔 자리만
            final l = receiptLayout(
              imageWidth: _receiptSize!.width,
              imageHeight: _receiptSize!.height,
              signWidth: signSize.width,
              signHeight: signSize.height,
              signOffset: _signOffset,
              signScale: _signScale,
            );
            Widget at(Rect r, Widget child) =>
                Positioned(left: r.left * k, top: r.top * k, width: r.width * k, height: r.height * k, child: child);
            return Stack(clipBehavior: Clip.none, children: [
                at(l.receipt, Image.memory(receipt, fit: BoxFit.fill)),
                at(
                  l.sign,
                  sign != null
                      // 서명에 닿은 손가락은 목록 스크롤보다 먼저 잡고(Eager), 움직임은 Listener 로 받는다
                      ? Listener(
                          onPointerMove: (e) => _dragSign(e.delta / k),
                          onPointerUp: (_) {
                            final o = _signOffset;
                            if (o != null) widget.store.setSignOffset(o);
                          },
                          child: RawGestureDetector(
                            key: const ValueKey('receipt_sign'),
                            gestures: {
                              EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                                EagerGestureRecognizer.new,
                                (_) {},
                              ),
                            },
                            child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(color: kInk.withValues(alpha: 0.8)),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Image.memory(sign, fit: BoxFit.fill),
                              ),
                              // 옮길 수 있다는 표시 (미리보기에만, PDF 엔 없음)
                              Positioned(
                                left: -9,
                                top: -9,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: const BoxDecoration(color: kInk, shape: BoxShape.circle),
                                  child: const Icon(Icons.open_with, size: 12, color: kOnInk),
                                ),
                              ),
                            ]),
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: const Color(0xFFBDC1C6)),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          alignment: Alignment.center,
                          child: const FittedBox(
                            child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Text('서명 자리', style: TextStyle(color: Color(0xFF9AA0A6))),
                            ),
                          ),
                        ),
                ),
              ]);
          }),
        ),
      );
}
