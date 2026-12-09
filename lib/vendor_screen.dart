import 'package:flutter/material.dart';

import 'category_badge.dart';
import 'expense.dart';
import 'layout.dart';
import 'vendor.dart';
import 'snack.dart';

/// 메뉴 > 업체 관리. 추천 키워드는 차량비/운영비 묶음 안에 칩으로 촘촘히 (켜짐 = 분류 색 채움, 꺼짐 = 흰 바탕 + 테두리).
/// 칩을 짧게 누르면 끄기/켜기(꺼진 키워드는 추천에 안 씀), 길게 누르면 삭제(확인 + 되돌리기). 분류는 칩에서 바꾸지 않는다
/// (다른 분류로 쓰려면 지우고 새로 추가). 지운 키워드는 '지운 키워드 (n)'에서 골라 다시 넣거나 영구 삭제.
/// 자동 등록 업체는 한 줄씩.
class VendorScreen extends StatefulWidget {
  final VendorBook book;
  final Future<void> Function() onChanged;
  const VendorScreen({super.key, required this.book, required this.onChanged});

  @override
  State<VendorScreen> createState() => _VendorScreenState();
}

class _VendorScreenState extends State<VendorScreen> {
  VendorBook get _book => widget.book;

  Future<void> _changed() async {
    setState(() {});
    await widget.onChanged();
  }

  /// 되돌리기용 상태 사진 (키워드·지운 목록·자동 등록 업체 전부)
  VoidCallback _snapshot() {
    final keywords = List.of(_book.keywords);
    final removed = {..._book.removedDefaults};
    final custom = List.of(_book.removedCustom);
    final purged = {..._book.purged};
    final learned = Map.of(_book.learned);
    return () {
      _book.keywords
        ..clear()
        ..addAll(keywords);
      _book.removedDefaults
        ..clear()
        ..addAll(removed);
      _book.removedCustom
        ..clear()
        ..addAll(custom);
      _book.purged
        ..clear()
        ..addAll(purged);
      _book.learned
        ..clear()
        ..addAll(learned);
    };
  }

  void _undoSnack(String msg, VoidCallback restore) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(appSnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () async {
            restore();
            await _changed();
          },
        ),
      ));
  }

  /// 섹션 [전체 삭제]: 확인 → 삭제 → 스낵바 5초 [되돌리기](전부 원상 복구)
  Future<void> _deleteAll({required String what, required int count, required void Function() run}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('$what $count개를 모두 삭제하시겠습니까?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final restore = _snapshot();
    run();
    await _changed();
    if (mounted) _undoSnack('$what를 모두 삭제했습니다', restore);
  }

  Widget _deleteAllButton(int count, VoidCallback onPressed) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: const Color(0xFF80868B),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: const Size(0, 32),
      textStyle: const TextStyle(fontSize: 12),
    ),
    onPressed: count == 0 ? null : onPressed,
    child: const Text('전체 삭제'),
  );

  Future<void> _add() async {
    final ctrl = TextEditingController();
    var cat = kOps;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('추천 키워드 추가'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '키워드',
                  helperText: '가맹점 이름에 들어 있으면 추천합니다 (대소문자 무시)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              _categorySegments(cat, (v) => setLocal(() => cat = v)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('추가')),
          ],
        ),
      ),
    );
    final word = ctrl.text.trim();
    if (ok != true || keywordKey(word).isEmpty) return;
    // 같은 키워드가 있으면 카테고리만 바꾼다
    _book.addKeyword(KeywordRule(word, cat));
    await _changed();
  }

  static Widget _categorySegments(String cat, ValueChanged<String> onChanged) => SegmentedButton<String>(
    segments: const [
      ButtonSegment(value: kCar, label: Text('차량비')),
      ButtonSegment(value: kOps, label: Text('운영비')),
    ],
    selected: {cat},
    onSelectionChanged: (v) => onChanged(v.first),
  );

  /// 키워드·업체를 누르면 여는 바텀시트: 이름 + [차량비] [운영비] + [저장], 아래 [삭제]
  Future<void> _edit({
    required String name,
    String? note,
    required String current,
    required void Function(String cat) apply,
    required VoidCallback remove,
  }) async {
    var cat = current;
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, listBottomPad(ctx, extra: 8)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              if (note != null) Text(note, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 16),
              _categorySegments(cat, (v) => setLocal(() => cat = v)),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.pop(ctx, cat),
                child: const Text('저장'),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('삭제'),
                onPressed: () => Navigator.pop(ctx, '_delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == '_delete') {
      await _confirmRemove(name, remove);
      return;
    }
    if (picked == null || picked == current) return;
    apply(picked);
    await _changed();
  }

  /// 삭제 전 확인 "'이름'을 목록에서 뺄까요?" → 빼고 5초 [되돌리기]
  Future<void> _confirmRemove(String name, VoidCallback remove) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text("'$name'${_objectParticle(name)} 목록에서 빼시겠습니까?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('빼기')),
        ],
      ),
    );
    if (ok != true) return;
    final restore = _snapshot();
    remove();
    await _changed();
    if (mounted) _undoSnack("'$name'${_objectParticle(name)} 뺐습니다", restore);
  }

  /// 칩 짧게 누르기: 끄기 ↔ 켜기 (바로 저장)
  Future<void> _toggle(KeywordRule k) async {
    _book.toggleKeyword(k);
    await _changed();
  }

  /// 칩 길게 누르기: "'키워드'를 목록에서 뺄까요?" → 지운 키워드로 (5초 되돌리기).
  /// 기본 키워드를 지우면 기억해서 업데이트 때 되살리지 않는다.
  Future<void> _removeKeyword(KeywordRule k) => _confirmRemove(k.keyword, () => _book.removeKeyword(k));

  Future<void> _openRemoved() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RemovedKeywordsScreen(book: _book, onChanged: widget.onChanged),
    ));
    if (mounted) setState(() {});
  }

  /// 차량비 / 운영비 묶음: 제목(개수) + 칩 (직접 등록 먼저)
  Widget _group(String cat) {
    final list = [
      for (final k in _book.keywords)
        if (k.category == cat && !k.isDefault) k,
      for (final k in _book.keywords)
        if (k.category == cat && k.isDefault) k,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryBadge(cat),
              const SizedBox(width: 8),
              Text(
                '${categoryLabel(cat)} (${list.length})',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF3C4043)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const Text('키워드가 없습니다', style: TextStyle(color: Colors.black45, fontSize: 13))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in list)
                  KeywordChip(rule: k, onTap: () => _toggle(k), onLongPress: () => _removeKeyword(k)),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keywords = _book.keywords;
    final removed = _book.removedKeywords;
    final learned = _book.learned.entries.toList()..sort((a, b) => a.value.name.compareTo(b.value.name));
    // 설명은 한 줄 전체 폭으로(오른쪽 버튼에 밀려 '추천해 / 요'로 끊기지 않게), [전체 삭제]는 설명 아래 작은 회색 글자 (REQ-67 21)
    Widget header(String title, String sub, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(keepWords(sub), style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if (trailing != null) Align(alignment: Alignment.centerRight, child: trailing),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('등록 업체·추천 키워드')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('추가'),
      ),
      body: ListView(
        // '+ 추가' 버튼(높이 56 + 아래 여백 16)에 마지막 항목이 가리지 않게
        padding: EdgeInsets.only(bottom: listBottomPad(context, extra: 56 + 16 + 32)),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              '자주 쓴 가게 → 내가 넣은 키워드 → 기본 키워드 순으로 추천합니다',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),
          header(
            '추천 키워드',
            '가맹점 이름에 키워드가 들어 있으면 그 분류를 추천합니다',
            trailing: _deleteAllButton(
              keywords.length,
              () => _deleteAll(what: '추천 키워드', count: keywords.length, run: _book.removeAllKeywords),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('누르면 끄기/켜기 · 길게 누르면 삭제', style: TextStyle(fontSize: 12, color: Colors.black54)),
                SizedBox(width: 10),
                Icon(Icons.person_outline, size: 13, color: Colors.black45),
                Text(' 직접 등록', style: TextStyle(fontSize: 12, color: Colors.black45)),
              ],
            ),
          ),
          _group(kCar),
          _group(kOps),
          // 지운 키워드 (0개면 숨김)
          if (removed.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: TextButton.icon(
                  icon: const Icon(Icons.restore, size: 18),
                  label: Text('지운 키워드 (${removed.length})'),
                  onPressed: _openRemoved,
                ),
              ),
            ),
          header(
            '자동 등록된 업체',
            '분류할 때 고른 카테고리를 기억합니다. 같은 가맹점이 또 오면 추천합니다',
            trailing: _deleteAllButton(
              learned.length,
              () => _deleteAll(what: '자동 등록 업체', count: learned.length, run: _book.learned.clear),
            ),
          ),
          if (learned.isEmpty) const ListTile(title: Text('아직 없습니다', style: TextStyle(color: Colors.black45))),
          for (final entry in learned)
            ListTile(
              leading: CategoryBadge(entry.value.category),
              title: Text(entry.value.name),
              onTap: () => _edit(
                name: entry.value.name,
                current: entry.value.category,
                apply: (cat) => _book.learned[entry.key] = LearnedVendor(entry.value.name, cat),
                remove: () => _book.learned.remove(entry.key),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: '삭제',
                onPressed: () => _confirmRemove(entry.value.name, () => _book.learned.remove(entry.key)),
              ),
            ),
        ],
      ),
    );
  }
}

/// 키워드 칩 (메인 '차량'/'운영' 배지와 같은 색 조합).
/// 켜짐 = 분류 색 채움(차량비 초록 + 흰 글자, 운영비 노랑 + 진한 갈색 글자), 꺼짐 = 흰 바탕 + 분류 색 테두리·글자(흐리게).
/// 직접 등록 키워드는 앞에 작은 사람 아이콘.
class KeywordChip extends StatelessWidget {
  final KeywordRule rule;
  final VoidCallback? onTap, onLongPress;
  const KeywordChip({super.key, required this.rule, this.onTap, this.onLongPress});

  /// 칩 색 (테스트에서도 씀)
  static ({Color bg, Color fg, Color border}) colors(KeywordRule r) {
    final car = r.category == kCar;
    final color = car ? kCarColor : kOpsColor;
    if (r.enabled) return (bg: color, fg: car ? Colors.white : kOpsText, border: color);
    return (
      bg: Colors.white,
      fg: (car ? kCarColor : kOpsText).withValues(alpha: 0.55),
      border: color.withValues(alpha: 0.55),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = colors(rule);
    return Semantics(
      toggled: rule.enabled,
      child: Material(
        color: c.bg,
        shape: StadiumBorder(side: BorderSide(color: c.border, width: 1.2)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!rule.isDefault) ...[Icon(Icons.person_outline, size: 13, color: c.fg), const SizedBox(width: 2)],
                Text(rule.keyword, style: TextStyle(fontSize: 13, color: c.fg, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 업체 관리 > 지운 키워드: 체크한 것만 [다시 넣기], [모두 선택], [영구 삭제](확인).
/// 지운 기본 키워드는 영구 삭제해도 업데이트 때 되살아나지 않는다.
class RemovedKeywordsScreen extends StatefulWidget {
  final VendorBook book;
  final Future<void> Function() onChanged;
  const RemovedKeywordsScreen({super.key, required this.book, required this.onChanged});

  @override
  State<RemovedKeywordsScreen> createState() => _RemovedKeywordsScreenState();
}

class _RemovedKeywordsScreenState extends State<RemovedKeywordsScreen> {
  final _picked = <String>{}; // keywordKey

  List<KeywordRule> get _list => widget.book.removedKeywords;
  List<KeywordRule> get _selected => [
    for (final r in _list)
      if (_picked.contains(r.key)) r,
  ];

  void _toast(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(appSnackBar(content: Text(msg)));

  Future<void> _restore() async {
    final n = widget.book.restoreRemoved(_selected);
    _picked.clear();
    await widget.onChanged();
    if (!mounted) return;
    setState(() {});
    _toast('$n개를 다시 넣었습니다');
  }

  Future<void> _purge() async {
    final sel = _selected;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('${sel.length}개를 지운 키워드 목록에서도 완전히 지우시겠습니까?\n다시 넣을 수 없습니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('영구 삭제'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    widget.book.purgeRemoved(sel);
    _picked.clear();
    await widget.onChanged();
    if (!mounted) return;
    setState(() {});
    _toast('${sel.length}개를 영구 삭제했습니다');
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final allOn = list.isNotEmpty && list.every((r) => _picked.contains(r.key));
    return Scaffold(
      appBar: AppBar(
        title: Text('지운 키워드 (${list.length})'),
        actions: [
          TextButton(
            onPressed: list.isEmpty
                ? null
                : () => setState(() {
                    allOn ? _picked.clear() : _picked.addAll(list.map((r) => r.key));
                  }),
            child: Text(allOn ? '선택 해제' : '모두 선택'),
          ),
        ],
      ),
      body: list.isEmpty
          ? const Center(child: Text('지운 키워드가 없습니다', style: TextStyle(color: Colors.black45)))
          : ListView(
              padding: EdgeInsets.only(bottom: listBottomPad(context, extra: 72)),
              children: [
                for (final r in list)
                  CheckboxListTile(
                    value: _picked.contains(r.key),
                    onChanged: (v) => setState(() => v == true ? _picked.add(r.key) : _picked.remove(r.key)),
                    secondary: CategoryBadge(r.category),
                    title: Text(r.keyword),
                    subtitle: Text(r.isDefault ? '기본 키워드' : '직접 등록', style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
      bottomNavigationBar: list.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
                      onPressed: _picked.isEmpty ? null : _purge,
                      child: const Text('영구 삭제'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _picked.isEmpty ? null : _restore,
                      child: Text('다시 넣기${_picked.isEmpty ? '' : ' (${_picked.length})'}'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// 목적격 조사: 받침 있으면 '을', 없으면 '를'. 한글로 안 끝나면 '을(를)'.
String _objectParticle(String word) {
  if (word.isEmpty) return '을(를)';
  final c = word.runes.last;
  if (c < 0xAC00 || c > 0xD7A3) return '을(를)';
  return (c - 0xAC00) % 28 == 0 ? '를' : '을';
}
