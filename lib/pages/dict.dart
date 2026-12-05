import 'dart:math';

import 'package:flutter/material.dart';

import '../audio.dart';
import '../bank.dart';
import '../curriculum.dart';
import '../progress.dart';
import '../ui.dart';
import 'word_detail.dart';

class DictPage extends StatefulWidget {
  const DictPage({super.key});

  @override
  State<DictPage> createState() => _DictPageState();
}

class _DictPageState extends State<DictPage> {
  final _ctl = TextEditingController();
  List<Word> _res = const [];
  String _kw = '';

  /// 「随便看看」的洗牌种子：每次进页面换一批，同一页面重绘时保持不变
  /// （用真随机的话，搜索框每次 setState 都会跳一批新词，很晃眼）。
  final int _idleSeed = Random().nextInt(1 << 30);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _search(String q) {
    setState(() {
      _kw = q;
      _res = WordBank.I.search(q, limit: 60);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text('词典',
                style: TextStyle(
                    fontSize: 21, fontWeight: FontWeight.w700, color: kInk)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: TextField(
              controller: _ctl,
              onChanged: _search,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: '输入英文或中文，如 abandon / 放弃',
                hintStyle: TextStyle(fontSize: 13, color: kN3),
                prefixIcon: Icon(Icons.search, size: 20, color: kMuted),
                suffixIcon: _kw.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.clear, size: 18, color: kMuted),
                        onPressed: () {
                          _ctl.clear();
                          _search('');
                        },
                      ),
                filled: true,
                fillColor: kCard,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: kLine),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: kLine),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: kPrimary),
                ),
              ),
            ),
          ),
          Expanded(
            child: _kw.isEmpty ? _idle() : _list(),
          ),
        ],
      ),
    );
  }

  Widget _idle() {
    final p = Progress.I;
    final all = WordBank.I.words;
    // 优先给「学过的词」；还没有学习记录就随机抽 8 个 ——
    // 固定取前 8 个的话，每次进词典看到的永远是同一批。
    final learned = [for (final w in all) if (p.states.containsKey(w.en)) w];
    final rnd = Random(_idleSeed);
    final picks = <Word>[];
    if (learned.isNotEmpty) {
      learned.shuffle(rnd);
      picks.addAll(learned.take(8));
    } else {
      final pool = List<Word>.from(all)..shuffle(rnd);
      picks.addAll(pool.take(8));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      children: [
        Text('随便看看',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kInk)),
        const SizedBox(height: 10),
        ...picks.map((w) => _tile(w)),
        const SizedBox(height: 18),
        Text('词库共 ${bankSummary()}',
            style: TextStyle(fontSize: 11, color: kMuted)),
      ],
    );
  }

  Widget _list() {
    if (_res.isEmpty) {
      return Center(
        child: Text('没找到，换个词试试',
            style: TextStyle(fontSize: 13, color: kMuted)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      itemCount: _res.length,
      itemBuilder: (_, i) => _tile(_res[i]),
    );
  }

  Widget _tile(Word w) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _open(w),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kLine),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(w.en,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: kInk)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: kN2,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(w.levelName,
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: kMuted)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(w.zh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: kMuted)),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Voice.say(w.en),
              tooltip: '播放「${w.en}」发音',
              icon: Icon(Icons.volume_up_rounded,
                  size: 18, color: kPrimary),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            ),
          ],
        ),
      ),
    );
  }

  /// 详情做成整页：音标、双口音发音、学习记录、还能直接练一次。
  /// 原来的 bottom sheet 内容太薄，也没法在里面做任何操作。
  void _open(Word w) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WordDetailPage(word: w),
    ));
  }
}
