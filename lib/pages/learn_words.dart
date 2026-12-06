import 'package:flutter/material.dart';

import '../audio.dart';
import '../bank.dart';
import '../curriculum.dart';
import '../practice.dart';
import '../progress.dart';
import '../ui.dart';

/// 学习新词：一页一个词，点「继续」才翻下一个。
///
/// 跟关卡里的认词页（20 个一屏、自己滑）刻意做成两种形态：
/// - 关卡里在赶进度，需要**看到全貌**，一屏扫完心里有数；
/// - 复习入口是碎片时间补新词，一页一个更省注意力，也不用滑。
///
/// 每翻过一个词记一次 SRS（认识），明天就会出现在复习队列里 ——
/// 完成页那句「已排进明天的复习」必须是真的，否则学完隔天全忘。
///
/// 返回 true 表示学完了一批（调用方据此刷新首页/复习页数字）。
class LearnWordsPage extends StatefulWidget {
  const LearnWordsPage({
    super.key,
    required this.words,
    required this.unitId,
    required this.levelName,
  });

  final List<Word> words;

  /// 'U21'，顶栏副标题用
  final String unitId;

  /// 'B1 进阶'
  final String levelName;

  @override
  State<LearnWordsPage> createState() => _LearnWordsPageState();
}

class _LearnWordsPageState extends State<LearnWordsPage> {
  int _i = 0;
  bool _done = false;

  /// 已经记过 SRS 的词（重复翻回同一个词时不要重复加档）
  final Set<String> _graded = {};

  int get _total => widget.words.length;
  Word get _w => widget.words[_i];

  @override
  void initState() {
    super.initState();
    // 进来就读一遍，省一次点击
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _total > 0) Voice.say(_w.en);
    });
  }

  /// 翻过这个词：记一次「认识」，进明天的复习队列。
  void _markSeen() {
    if (_graded.contains(_w.en)) return;
    _graded.add(_w.en);
    // 这个词如果刚在「练一下」里被判过，档位已经由练习定好了：
    // 答错会把 box 打回 0（10 分钟后就该重来），这时再 grade(2) 会把它
    // 直接推到明天，等于把刚练出来的「不会」抹掉。所以只在完全没有记录时
    // 才补一次「学过」，其余情况保留练习给出的档位。
    if (!Progress.I.states.containsKey(_w.en)) {
      Progress.I.grade(_w, 2, isNew: true);
    }
    Curriculum.I.addToday(1);
    Progress.I.save();
  }

  /// 练一下这个词：走现成的练习链（每次随机一套 4~5 种练法）。
  ///
  /// 练完点「继续」或右上角关闭都会 pop 回这一页，词序不变 ——
  /// 用户刚练过的词还在眼前，不用重新翻一遍。
  Future<void> _practice() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => PracticePage(word: _w),
    ));
    if (!mounted) return;
    setState(() {}); // 练习可能改过 SRS（答错降档）
    appTick.value++; // 首页 / 复习页的进度跟着变
  }

  void _next() {
    _markSeen();
    if (_i + 1 >= _total) {
      setState(() => _done = true);
      appTick.value++;
      return;
    }
    setState(() => _i++);
    Voice.say(_w.en);
  }

  /// 跳过不算学过：不记 SRS，明天也不会来复习
  void _skip() {
    if (_i + 1 >= _total) {
      setState(() => _done = true);
      appTick.value++;
      return;
    }
    setState(() => _i++);
    Voice.say(_w.en);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, cs) => Column(
            children: [
              _topBar(context),
              if (!_done) _progressBar(),
              Expanded(child: _done ? _doneView() : _card()),
              _footer(context, cs.maxHeight),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 顶栏

  Widget _topBar(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(_graded.isNotEmpty),
            icon: Icon(Icons.close_rounded, size: 22, color: kN4),
            tooltip: '退出',
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('学习新词',
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: kInk)),
                const SizedBox(height: 1),
                Text('${widget.unitId} · ${widget.levelName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: kMuted)),
              ],
            ),
          ),
          // 学完之后没什么可跳的，按钮让位给留白
          if (!_done)
            TextButton(
              onPressed: _skip,
              style: TextButton.styleFrom(
                foregroundColor: kMuted,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('跳过',
                  style:
                      TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }

  Widget _progressBar() {
    final ratio = _total == 0 ? 0.0 : (_i + 1) / _total;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text('第 ',
                  style: TextStyle(fontSize: 10.5, color: kMuted)),
              Text('${_i + 1}',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: kPrimaryDeep)),
              Text(' / $_total 个',
                  style: TextStyle(fontSize: 10.5, color: kMuted)),
              const Spacer(),
              Text('还剩 ${(_total - _i - 1).clamp(0, _total)} 个',
                  style: TextStyle(fontSize: 10.5, color: kMuted)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 4,
              backgroundColor: kN1,
              valueColor: AlwaysStoppedAnimation<Color>(kPrimary),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- 词卡

  Widget _card() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Voice.say(_w.en),
      child: Container(
        margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: kLine),
        ),
        child: LayoutBuilder(
          builder: (context, cs) {
            // 小屏（或系统大字号）卡片矮：收紧内边距、释义少一行、
            // 底部那句提示直接不显示 —— 否则它会盖住最后一行释义
            final tight = cs.maxHeight < 430;
            final pad = tight ? 24.0 : 40.0;
            return Stack(
          children: [
            Positioned(
              top: 16,
              left: 20,
              child: Text(widget.levelName,
                  style: TextStyle(fontSize: 10, color: kMuted)),
            ),
            Center(
              child: SingleChildScrollView(
                // 内容超出卡片高度时允许卡内滚动兜底，
                // 不让它变成一条红黑溢出条
                padding: EdgeInsets.fromLTRB(22, pad, 22, pad),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _w.en,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.8,
                            color: kInk),
                      ),
                    ),
                    if (_w.phUs.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(_w.phUs,
                          style: TextStyle(
                              fontSize: 14, color: kMuted, letterSpacing: 0.2)),
                    ],
                    const SizedBox(height: 18),
                    _speaker(),
                    const SizedBox(height: 22),
                    Container(
                      width: 26,
                      height: 2,
                      decoration: BoxDecoration(
                        color: kN2,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(_w.zh,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                            color: kInk)),
                    if (_w.detail.isNotEmpty) ...[
                      const SizedBox(height: 9),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Text(_w.detail,
                            textAlign: TextAlign.center,
                            maxLines: tight ? 2 : 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13, height: 1.7, color: kMuted)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (!tight)
              Positioned(
                left: 0,
                right: 0,
                bottom: 16,
                child: Text('点一下再听一遍',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, color: kMuted)),
              ),
          ],
            );
          },
        ),
      ),
    );
  }

  Widget _speaker() {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(color: kPrimary50, shape: BoxShape.circle),
      child: Icon(Icons.volume_up_rounded, size: 20, color: kPrimary),
    );
  }

  // ---------------------------------------------------------------- 完成

  Widget _doneView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF9EF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_rounded,
                size: 36, color: Color(0xFF237A00)),
          ),
          const SizedBox(height: 18),
          Text('$_total 个新词学完了',
              style: TextStyle(
                  fontSize: 19, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 8),
          Text('已排进明天的复习',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.7, color: kMuted)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 底部

  Widget _footer(BuildContext context, double h) {
    return Padding(
      // 按钮不贴底：底部留约 18% 屏高，单手握持时拇指正好停在这里
      padding: EdgeInsets.fromLTRB(20, 12, 20, h * 0.18),
      child: Row(
        children: [
          // 学完的完成页没有「当前这个词」，练一下无处可练
          if (!_done) ...[
            _practiceButton(context),
            const SizedBox(width: 10),
          ],
          Expanded(child: _primaryButton(context)),
        ],
      ),
    );
  }

  /// 次级按钮：练一下。浅底，不和「继续」抢主次。
  Widget _practiceButton(BuildContext context) {
    const radius = 15.0;
    return Semantics(
      button: true,
      label: '练一下 ${_w.en}',
      child: SizedBox(
        width: 104,
        height: 50,
        child: Material(
          color: kPrimary50,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            onTap: _practice,
            borderRadius: BorderRadius.circular(radius),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.play_arrow_rounded, size: 18, color: kPrimary),
                const SizedBox(width: 3),
                Text('练一下',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: kPrimaryDeep)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryButton(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: kPrimaryDeep,
            offset: const Offset(0, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Material(
        color: kPrimary,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: () {
            if (_done) {
              Navigator.of(context).pop(true);
            } else {
              _next();
            }
          },
          borderRadius: BorderRadius.circular(15),
          child: SizedBox(
            height: 50,
            child: Center(
              child: Text(
                _done
                    ? '继续'
                    : (_i + 1 >= _total ? '学完这 $_total 个' : '继续 →'),
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
