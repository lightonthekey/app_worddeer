import 'package:flutter/material.dart';

import '../audio.dart';
import '../bank.dart';
import '../practice.dart';
import '../progress.dart';
import '../ui.dart';

/// 单词详情页。
///
/// 之前点词只是弹一个 bottom sheet，内容薄、也没法在里面练；
/// 现在做成整页，从词典、复习列表、游戏里的巩固台都能进来。
///
/// 数据都来自本地词库 + 本地进度，不额外发请求：
/// 发音走 [Voice]（缓存 + 在线兜底），断网时能看到词义，只是没声。
class WordDetailPage extends StatefulWidget {
  const WordDetailPage({super.key, required this.word});

  final Word word;

  @override
  State<WordDetailPage> createState() => _WordDetailPageState();
}

class _WordDetailPageState extends State<WordDetailPage> {
  Word get w => widget.word;

  @override
  void initState() {
    super.initState();
    // 进来先读一遍：查词的人十有八九就是想听它怎么念。
    // 放到首帧之后，别和路由转场动画抢带宽。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Voice.say(w.en);
    });
  }

  /// 只练这一个词：走练习链（每次随机一套 4~5 种练法）。
  Future<void> _practice() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => PracticePage(word: w),
    ));
    if (!mounted) return;
    setState(() {}); // 回来刷新学习记录
    appTick.value++;
  }

  @override
  Widget build(BuildContext context) {
    final st = Progress.I.states[w.en];
    final mastered = st?.mastered ?? false;

    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 30),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: '返回',
                  icon: Icon(Icons.chevron_left_rounded, color: kInk, size: 26),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                ),
                const Spacer(),
                if (mastered)
                  _pill('已掌握', kGreen, Icons.verified_rounded)
                else
                  _pill(w.levelName, kPrimary, null),
              ],
            ),
            const SizedBox(height: 10),

            // ---------------------------------------------------- 词头
            // 长词（characteristically 这种）自动缩放，不换行也不截断
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                w.en,
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  letterSpacing: -.5,
                  color: kInk,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _sayButton('美', w.phUs, 'us'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _sayButton('英', w.phUk, 'uk'),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ---------------------------------------------------- 释义
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.zh,
                      style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: kInk)),
                  if (w.detail.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(w.detail,
                        style: TextStyle(
                            fontSize: 13.5, height: 1.6, color: kMuted)),
                  ],
                  if (w.cefr.isNotEmpty || w.topic.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _chip(w.levelName, kPrimary),
                        for (final t in w.cefr)
                          if (t != w.levelName) _chip(t, kMuted),
                        for (final t in w.topic.take(3)) _chip(t, kGreen),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ---------------------------------------------------- 学习记录
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('学习记录',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: kInk)),
                      const Spacer(),
                      Text(
                        st == null
                            ? '还没学过'
                            : (st.seen == 0
                                ? '还没练过'
                                : (mastered ? '已掌握' : '巩固中')),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: st == null
                                ? kMuted
                                : (mastered ? kGreen : kPrimary)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _stat('${st?.seen ?? 0}', '练习'),
                      _divider(),
                      _stat('${st?.right ?? 0}', '正确'),
                      _divider(),
                      _stat('${st?.wrong ?? 0}', '错误',
                          color: (st?.wrong ?? 0) > 0 ? kRed : null),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    st == null
                        ? '配对这个词一次，就会进入记忆曲线'
                        : '下次复习：${_dueText(st)}',
                    style: TextStyle(fontSize: 12, color: kMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: _practice,
                style: FilledButton.styleFrom(
                  backgroundColor: kPrimary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: Text('练一下这个词',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Text('例句与词形变化正在整理，会在后续版本补上',
                  style: TextStyle(fontSize: 11, color: kN3)),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 组件

  /// 发音按钮：左边口音 + 音标，点一下读这个词
  Widget _sayButton(String accent, String ph, String type) {
    const radius = 14.0;
    return Semantics(
      button: true,
      label: '播放${accent == 'us' ? '美式' : '英式'}发音',
      child: Material(
        color: kCard,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: () => Voice.say(w.en, type: type),
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: kLine),
            ),
            child: Row(
              children: [
                Icon(Icons.volume_up_rounded, size: 18, color: kPrimary),
                const SizedBox(width: 7),
                Text(accent,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: kPrimary)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    ph.isEmpty ? '—' : ph,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: kMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(String value, String label, {Color? color}) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: color ?? kInk,
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11, color: kMuted)),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 26, color: kLine);

  Widget _pill(String text, Color color, IconData? icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }

  /// 「下次复习」的人话版本：宁可粗略，也别甩给用户一个时间戳
  String _dueText(CardState st) {
    if (st.due <= 0) return '未安排';
    final due = DateTime.fromMillisecondsSinceEpoch(st.due);
    final diff = due.difference(DateTime.now());
    if (diff.isNegative) return '现在';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟后';
    if (diff.inHours < 24) return '${diff.inHours} 小时后';
    final d = diff.inDays;
    if (d < 30) return '$d 天后';
    return '${(d / 30).round()} 个月后';
  }
}
