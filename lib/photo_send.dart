import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:io';

import 'layout.dart';
import 'native.dart';
import 'notice_dialog.dart';
import 'receipt.dart' show looksLikeMail;
import 'snack.dart';

/// 부가기능 > 사진 줄여 보내기 (2.2.12)
/// 예전 개인 앱(v2.0.0)을 옮겨 왔다. 줄이는 방식(긴 변 1280·품질 60, EXIF 삭제, 실패는 원본 복사)은
/// 네이티브 `PhotoShrink.kt`, 화면 흐름(고르기 → 썸네일·뱃지 → 용량 요약 → 보내기, 썸네일을 눌러 원본/빼기)은 그 앱 그대로.
/// 메일은 그 앱처럼 직접 보내지 않고(구글 로그인·Gmail API 없음) 영수증 보내기와 같이 메일 앱에 첨부로 넘긴다.
/// 2.3.2: 사용자 지정 이름 (예전 '사진 줄여 보내기')
const kPhotoSendTitle = '사진 압축하여 전송 (대용량메일 방지)';

/// 메일 한 통 용량 상한 (그 앱과 같은 18MB). 넘으면 여러 통으로 나눈다
const kMaxMailBytes = 18 * 1024 * 1024;

/// 고른 순서대로 담다가 다음 장을 넣으면 18MB 를 넘으면 거기서 끊고 새 통 (그 앱 규칙 그대로).
/// 한 장이 18MB 를 넘으면 그 장 혼자 한 통
List<List<PhotoItem>> planMails(List<PhotoItem> items, {int maxBytes = kMaxMailBytes}) {
  final out = <List<PhotoItem>>[];
  var cur = <PhotoItem>[];
  var bytes = 0;
  for (final e in items) {
    if (cur.isNotEmpty && bytes + e.sendSize > maxBytes) {
      out.add(cur);
      cur = [];
      bytes = 0;
    }
    cur.add(e);
    bytes += e.sendSize;
  }
  if (cur.isNotEmpty) out.add(cur);
  return out;
}

class PhotoStore {
  final SharedPreferences prefs;
  const PhotoStore(this.prefs);

  /// 받는 메일. 처음엔 영수증 보내기에 넣은 주소를 쓴다
  String get mail => prefs.getString('photo_mail_v1') ?? prefs.getString('receipt_mail_v1') ?? '';
  Future<void> setMail(String v) => prefs.setString('photo_mail_v1', v.trim());

  /// 압축파일(ZIP)로 묶어 보내기 (2.3.1, 예전 앱의 ZIP 스위치). 기본 꺼짐
  bool get zip => prefs.getBool('photo_zip_v1') ?? false;
  Future<void> setZip(bool v) => prefs.setBool('photo_zip_v1', v);
}

/// ZIP 파일 이름: photos_20261209.zip, 나눠 보내면 photos_20261209_1.zip
String photoZipName(DateTime d, {int part = 1, int parts = 1}) =>
    'photos_${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}'
    '${parts > 1 ? '_$part' : ''}.zip';

/// 사진 한 장 (줄인 파일 + 원본 정보)
class PhotoItem {
  final String uri;
  final String path;
  final String name;
  final String base;
  final int origSize;
  final int size;

  /// 줄이지 못해 원본을 그대로 담은 사진 (HEIC 등). 원본/줄이기 전환 없음
  final bool fallback;

  /// 사용자가 '원본으로 보내기'를 고름
  bool useOriginal = false;

  PhotoItem({
    required this.uri,
    required this.path,
    required this.name,
    required this.base,
    required this.origSize,
    required this.size,
    required this.fallback,
  });

  static PhotoItem? fromNative(Map<String, Object?> m) {
    final path = m['path'] as String?;
    if (path == null || m['error'] != null) return null;
    return PhotoItem(
      uri: m['uri'] as String? ?? '',
      path: path,
      name: m['name'] as String? ?? path.split('/').last,
      base: m['base'] as String? ?? '',
      origSize: (m['origSize'] as num?)?.toInt() ?? 0,
      size: (m['size'] as num?)?.toInt() ?? 0,
      fallback: m['fallback'] == true,
    );
  }

  bool get canToggle => !fallback;

  /// 보낼 때의 용량. 폴백을 먼저 본다(폴백도 원본 크기라 '원본'과 헷갈리지 않게)
  int get sendSize => fallback ? size : (useOriginal ? origSize : size);
}

/// 용량 글자: 1KB 미만 B, 1MB 미만 KB(소수 1), 그 이상 MB(소수 2) — 그 앱과 같은 규칙
String fmtBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  return '${(b / (1024 * 1024)).toStringAsFixed(2)} MB';
}

/// 제목: '사진 2026.12.09 (3장)', 나눠 보내면 '사진 2026.12.09 (3장, 1/2)'
String photoMailSubject(DateTime d, int n, {int part = 1, int parts = 1}) =>
    '사진 ${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')} '
    '($n장${parts > 1 ? ', $part/$parts' : ''})';

/// 메일 본문 요약 (그 앱의 '첨부파일 요약'을 줄임). [names] 는 실제 첨부 파일 이름(원본은 original_…)
String photoMailBody(List<PhotoItem> items, List<String> names, {String? zipName}) {
  final orig = items.fold<int>(0, (s, e) => s + e.origSize);
  final send = items.fold<int>(0, (s, e) => s + e.sendSize);
  final b = StringBuffer()
    ..writeln('[첨부 사진 요약]')
    ..writeln('- 사진: ${items.length}장')
    ..writeln('- 원본 용량: ${fmtBytes(orig)}')
    ..writeln('- 보내는 용량: ${fmtBytes(send)}');
  if (zipName != null) b.writeln('- 압축파일: $zipName 하나로 묶음');
  b.writeln('----------------------------');
  for (var i = 0; i < items.length; i++) {
    final e = items[i];
    final n = i < names.length ? names[i] : e.name;
    if (e.fallback) {
      b.writeln('· $n : ${fmtBytes(e.size)} (줄이지 못함)');
    } else if (e.useOriginal) {
      b.writeln('· $n : ${fmtBytes(e.origSize)} (원본)');
    } else {
      b.writeln('· $n : ${fmtBytes(e.origSize)} → ${fmtBytes(e.size)}');
    }
  }
  return b.toString().trimRight();
}

class PhotoSendScreen extends StatefulWidget {
  final PhotoStore store;

  /// 테스트에서 바꿔 끼우는 것들 (기본은 네이티브)
  final Future<List<String>> Function() pick;
  final Future<List<Map<String, Object?>>> Function(List<String>) shrink;
  final Future<String?> Function(String uri, String base) copyOriginal;
  final Future<String?> Function(List<String> paths, String name) zip;
  final Future<bool> Function({required List<String> paths, required String to, required String subject, String? body, String mime})
      sendMail;
  final DateTime Function() now;

  /// 갤러리에서 공유받아 열었을 때 바로 줄일 사진 (2.2.12)
  final List<String> initialUris;

  const PhotoSendScreen({
    super.key,
    required this.store,
    this.initialUris = const [],
    this.pick = Native.pickPhotos,
    this.shrink = Native.shrinkPhotos,
    this.copyOriginal = Native.copyOriginalPhoto,
    this.zip = Native.zipPhotos,
    this.sendMail = Native.sendFilesMail,
    this.now = DateTime.now,
  });

  @override
  State<PhotoSendScreen> createState() => _PhotoSendScreenState();
}

class _PhotoSendScreenState extends State<PhotoSendScreen> {
  final _items = <PhotoItem>[];
  int _failed = 0;
  int _working = 0; // 줄이는 중인 장 수
  bool _sending = false;
  int _sentMails = 0; // 나눠 보내는 중 이미 메일 앱으로 넘긴 통 수

  void _toast(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(appSnackBar(content: Text(m)));

  @override
  void initState() {
    super.initState();
    if (widget.initialUris.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => add(widget.initialUris));
    }
  }

  Future<void> _pick() async {
    if (_working > 0 || _sending) return;
    List<String> uris;
    try {
      uris = await widget.pick();
    } catch (_) {
      if (mounted) _toast('사진을 고를 수 없습니다');
      return;
    }
    await add(uris);
  }

  /// 사진을 줄여서 목록에 더한다 (고르기·공유받기 공용)
  Future<void> add(List<String> uris) async {
    if (uris.isEmpty || !mounted) return;
    setState(() => _working = uris.length);
    try {
      final res = await widget.shrink(uris);
      if (!mounted) return;
      final got = res.map(PhotoItem.fromNative).whereType<PhotoItem>().toList();
      setState(() {
        _items.addAll(got);
        _failed += uris.length - got.length;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _failed += uris.length);
        _toast('사진을 줄이지 못했습니다');
      }
    } finally {
      if (mounted) setState(() => _working = 0);
    }
  }

  Future<String?> _askMail() async {
    final ctl = TextEditingController(text: widget.store.mail);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('받는 메일 주소'),
        content: TextField(
          key: const ValueKey('photo_mail_field'),
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(hintText: 'name@company.com'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(ctl.text.trim()), child: const Text('저장')),
        ],
      ),
    );
    if (v == null) return null;
    if (!looksLikeMail(v)) {
      if (mounted) _toast('메일 주소 모양이 아닙니다');
      return null;
    }
    await widget.store.setMail(v);
    if (mounted) setState(() {});
    return v;
  }

  Future<void> _send() async {
    if (_items.isEmpty || _working > 0 || _sending) return;
    var to = widget.store.mail;
    if (!looksLikeMail(to)) {
      final v = await _askMail();
      if (v == null) return;
      to = v;
    }
    setState(() => _sending = true);
    try {
      final mails = planMails(_items);
      final batch = mails.first;
      final parts = _sentMails + mails.length;
      final part = _sentMails + 1;
      final paths = <String>[];
      for (final e in batch) {
        if (e.useOriginal && !e.fallback) {
          final p = await widget.copyOriginal(e.uri, e.base);
          if (p == null) throw StateError('copy');
          paths.add(p);
        } else {
          paths.add(e.path);
        }
      }
      final names = paths.map((p) => p.split('/').last).toList();
      final now = widget.now();
      // ZIP 은 2장 이상일 때만 (예전 앱처럼 1장이면 그냥 사진)
      String? zipName;
      var files = paths;
      if (widget.store.zip && batch.length > 1) {
        zipName = photoZipName(now, part: part, parts: parts);
        final z = await widget.zip(paths, zipName);
        if (z == null) throw StateError('zip');
        files = [z];
      }
      final ok = await widget.sendMail(
        paths: files,
        to: to,
        subject: photoMailSubject(now, batch.length, part: part, parts: parts),
        body: photoMailBody(batch, names, zipName: zipName),
        mime: zipName != null ? 'application/zip' : 'image/*',
      );
      if (!mounted) return;
      if (!ok) {
        _toast('메일 앱을 열 수 없습니다');
      } else if (mails.length > 1) {
        // 나눠 보내기: 넘긴 통의 사진은 목록에서 빼고, 남은 사진으로 다음 통을 기다린다
        setState(() {
          _items.removeRange(0, batch.length);
          _sentMails++;
        });
        _toast('$part/$parts통째를 메일 앱으로 넘겼습니다. 보낸 뒤 돌아와서 다음 메일을 보내 주십시오');
      } else {
        // 영수증 보내기와 같이: 다 넘긴 뒤엔 화면을 닫는다 (파일은 하루 뒤 정리)
        _toast(parts > 1 ? '$parts통을 모두 메일 앱으로 넘겼습니다' : '메일 앱으로 넘겼습니다');
        Navigator.of(context).maybePop();
      }
    } catch (_) {
      if (mounted) _toast('보낼 파일을 만들지 못했습니다');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _view(int index) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PhotoViewer(
        items: _items,
        initial: index,
        onChanged: () => setState(() {}),
      ),
    ));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final orig = _items.fold<int>(0, (s, e) => s + e.origSize);
    final send = _items.fold<int>(0, (s, e) => s + e.sendSize);
    final fallbacks = _items.where((e) => e.fallback).length;
    final busy = _working > 0 || _sending;
    final mails = planMails(_items);
    final parts = _sentMails + mails.length;
    const grey = Color(0xFF5F6368);

    return Scaffold(
      appBar: AppBar(title: const Text(kPhotoSendTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, listBottomPad(context)),
        children: [
          // 사진 고르기 (그 앱의 '갤러리에서 사진 고르기')
          SizedBox(
            height: 52,
            child: (_items.isEmpty ? FilledButton.icon : OutlinedButton.icon)(
              key: const ValueKey('photo_pick'),
              onPressed: busy ? null : _pick,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_items.isEmpty ? '사진 고르기' : '사진 더 고르기', style: const TextStyle(fontSize: 16)),
            ),
          ),
          const SizedBox(height: 16),
          if (_items.isEmpty && _working == 0)
            Card(
              margin: EdgeInsets.zero,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: busy ? null : _pick,
                child: const SizedBox(
                  height: 140,
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.photo_library_outlined, size: 36, color: Color(0xFFB0B5BB)),
                      SizedBox(height: 8),
                      Text('고른 사진이 여기에 보입니다', style: TextStyle(color: grey)),
                    ]),
                  ),
                ),
              ),
            ),
          if (_items.isNotEmpty)
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => _Thumb(item: _items[i], index: i, onTap: () => _view(i)),
              ),
            ),
          if (_working > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Text('사진 $_working장을 줄이는 중입니다', style: const TextStyle(color: grey)),
              ]),
            ),
          if (_items.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(keepWords('사진을 누르면 원본으로 바꾸거나 뺄 수 있습니다.'), style: const TextStyle(fontSize: 12, color: grey)),
            const SizedBox(height: 12),
            // 용량 요약 (그 앱의 '총 N장 선택됨 / 원본 용량 ➔ 전송 용량')
            Card(
              key: const ValueKey('photo_summary'),
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('총 ${_items.length}장', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Text(fmtBytes(orig), style: const TextStyle(fontSize: 15, color: grey)),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.arrow_forward, size: 18, color: grey),
                    ),
                    Text(fmtBytes(send), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kInk)),
                  ]),
                  if (fallbacks > 0) _note('$fallbacks장은 줄이지 못해 원본 크기로 담았습니다'),
                  if (_failed > 0) _note('$_failed장은 불러오지 못했습니다'),
                  if (mails.length > 1 || _sentMails > 0)
                    _note(_sentMails > 0
                        ? '18MB가 넘어 메일 $parts통으로 나눕니다. $_sentMails통을 넘겼고 ${mails.length}통 남았습니다'
                        : '18MB가 넘어 메일 ${mails.length}통으로 나눠 보냅니다'),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            // 압축파일로 묶기 (예전 앱의 'ZIP 으로 묶어서 보내기', 선택은 기기에 저장)
            Card(
              margin: EdgeInsets.zero,
              child: SwitchListTile(
                key: const ValueKey('photo_zip'),
                value: widget.store.zip,
                onChanged: busy
                    ? null
                    : (v) async {
                        await widget.store.setZip(v);
                        if (mounted) setState(() {});
                      },
                title: const Text('압축파일(ZIP)로 묶어 보내기', style: TextStyle(fontSize: 15)),
                subtitle: widget.store.zip
                    ? const Text('사진이 1장이면 그대로 보냅니다', style: TextStyle(fontSize: 12))
                    : null,
              ),
            ),
          ] else if (_failed > 0)
            _note('$_failed장은 불러오지 못했습니다'),
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              key: const ValueKey('photo_send'),
              onPressed: _items.isEmpty || busy ? null : _send,
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kOnInk))
                  : const Icon(Icons.forward_to_inbox_outlined),
              label: Text(
                parts > 1 && _items.isNotEmpty ? '메일로 보내기 (${_sentMails + 1}/$parts)' : '메일로 보내기',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(
                widget.store.mail.isEmpty ? '받는 메일: 보낼 때 묻습니다' : '받는 메일: ${widget.store.mail}',
                style: const TextStyle(fontSize: 13, color: grey),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(onPressed: busy ? null : _askMail, child: const Text('바꾸기')),
          ]),
          const SizedBox(height: 16),
          Text(
            keepWords('긴 변 1280px로 줄이고 위치·촬영기기 정보를 지웁니다.'),
            style: const TextStyle(fontSize: 12, color: Color(0xFF80868B)),
          ),
        ],
      ),
    );
  }

  Widget _note(String s) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline, size: 16, color: kCarWarn),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(keepWords(s), style: const TextStyle(fontSize: 13, color: Color(0xFF5F6368)))),
        ]),
      );
}

/// 상태 뱃지: 원본(초록) / 미압축(주황). 줄인 사진은 뱃지 없음
Widget? photoBadge(PhotoItem e) {
  // 폴백을 먼저 본다 (폴백도 원본 크기라서)
  if (e.fallback) return const _Badge('미압축', Color(0xFFE8710A));
  if (e.useOriginal) return const _Badge('원본', Color(0xFF1E8E3E));
  return null;
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  const _Badge(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
      );
}

class _Thumb extends StatelessWidget {
  final PhotoItem item;
  final int index;
  final VoidCallback onTap;
  const _Thumb({required this.item, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final badge = photoBadge(item);
    return GestureDetector(
      key: ValueKey('photo_thumb_$index'),
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox.square(
          dimension: 104,
          child: Stack(fit: StackFit.expand, children: [
            Image.file(
              File(item.path),
              fit: BoxFit.cover,
              cacheWidth: 312,
              errorBuilder: (_, _, _) => const ColoredBox(
                color: Color(0xFFE5E8EB),
                child: Icon(Icons.image_outlined, color: Color(0xFF80868B)),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: kInk, shape: BoxShape.circle),
                child: Text('${index + 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
            if (badge != null) Positioned(left: 4, bottom: 4, child: badge),
          ]),
        ),
      ),
    );
  }
}

/// 사진 크게 보기 (그 앱의 확대 화면): 좌우 넘기기, 두 손가락 확대(확대 중엔 넘어가지 않게),
/// 현재 용량, [빼기] [원본으로 보내기 ↔ 줄여서 보내기] [닫기]
class PhotoViewer extends StatefulWidget {
  final List<PhotoItem> items;
  final int initial;
  final VoidCallback onChanged;
  const PhotoViewer({super.key, required this.items, required this.initial, required this.onChanged});

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  final _pointers = <int>{};

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _remove() {
    widget.items.removeAt(_index);
    widget.onChanged();
    if (widget.items.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _index = _index.clamp(0, widget.items.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final e = items[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1} / ${items.length}', style: const TextStyle(color: Colors.white)),
      ),
      body: Column(children: [
        Expanded(
          child: Listener(
            onPointerDown: (p) => setState(() => _pointers.add(p.pointer)),
            onPointerUp: (p) => setState(() => _pointers.remove(p.pointer)),
            onPointerCancel: (p) => setState(() => _pointers.remove(p.pointer)),
            child: PageView.builder(
              controller: _page,
              physics: _pointers.length > 1 ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
              dragStartBehavior: DragStartBehavior.down,
              itemCount: items.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: Image.file(
                    File(items[i].path),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.viewPaddingOf(context).bottom),
          child: Column(children: [
            Text('현재 용량: ${fmtBytes(e.sendSize)}', style: const TextStyle(color: Colors.white, fontSize: 15)),
            if (e.fallback)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: const Color(0xFFE8710A).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(8)),
                child: Text(
                  'HEIC 등 일부 형식은 변환할 수 없어\n원본 그대로 보냅니다.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFFFB171), fontSize: 13),
                ),
              ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('photo_remove'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF6B6B),
                    backgroundColor: Colors.transparent,
                    side: const BorderSide(color: Color(0xFFFF6B6B)),
                  ),
                  onPressed: _remove,
                  child: const Text('빼기'),
                ),
              ),
              if (e.canToggle) ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const ValueKey('photo_toggle'),
                    style: FilledButton.styleFrom(
                      backgroundColor: e.useOriginal ? const Color(0xFF1E8E3E) : Colors.white,
                      foregroundColor: e.useOriginal ? Colors.white : kInk,
                    ),
                    onPressed: () {
                      setState(() => e.useOriginal = !e.useOriginal);
                      widget.onChanged();
                    },
                    child: FittedBox(child: Text(e.useOriginal ? '줄여서 보내기' : '원본으로 보내기')),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.transparent,
                    side: const BorderSide(color: Colors.white54),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('닫기'),
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}
