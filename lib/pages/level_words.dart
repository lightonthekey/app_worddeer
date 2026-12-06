import 'package:flutter/material.dart';

import '../audio.dart';
import '../bank.dart';
import '../ui.dart';

/// 关卡的第一步：认词。
///
/// 20 个词**不压进一屏**：行高 58dp，一屏只露 12~13 行，剩下的往下滑。
/// 早先试过把 20 行塞满一屏，每行只剩 30dp 左右 —— 点不准，音标和释义
/// 挤在一起也扫不清，到 B1 全是生词时尤其难受。
///
/// 「开始关卡」跟着列表走，滑到底才出现，而且**不贴底**：停在距屏底约
/// 18% 屏高的位置。单手握机时拇指自然停在那儿，贴底要往下蜷手指。
///
/// 页面只负责「看一眼、听一遍」，不做判分：点过的行右侧打勾，再点取消。
/// 返回 true 表示进关卡，false / null 表示退出。
class LevelWordsPage extends StatefulWidget {
  const LevelWordsPage({
    super.key,
    required this.words,
    required this.unitId,
    required this.levelName,
  });

  final List<Word> words;

  /// 'U21'
  final String unitId;

  /// 'B1 进阶'
  final String levelName;

  @override
  State<LevelWordsPage> createState() => _LevelWordsPageState();
}

class _LevelWordsPageState extends State<LevelWordsPage> {
  /// 点过的行（本次会话内的临时标记，不落盘）
  final Set<int> _heard = {};

  void _tap(int i) {
    setState(() {
      if (!_heard.remove(i)) _heard.add(i);
    });
    Voice.say(widget.words[i].en);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        // 用实际约束而不是 MediaQuery：分屏、折叠屏、测试环境里
        // 两者可能对不上，按约束走才是「这块地方到底多大」
        child: LayoutBuilder(
          builder: (context, cs) {
            // 320 宽的小屏：音标列放不下，整列不显示，宽度让给中文
            final narrow = cs.maxWidth < 360;
            return Column(
              children: [
                _topBar(context),
                _meta(),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.only(
                      top: 12,
                      // 底部留白：按钮滑到底时也不贴边
                      bottom: cs.maxHeight * 0.18,
                    ),
                    children: [
                      _listCard(narrow ? 84 : 96, narrow ? 74 : 78, !narrow),
                      const SizedBox(height: 20),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: _startButton(context),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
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
            onPressed: () => Navigator.of(context).pop(false),
            icon: Icon(Icons.close_rounded, size: 22, color: kN4),
            tooltip: '退出',
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('认词 · ${widget.unitId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: kInk)),
                const SizedBox(height: 1),
                Text('${widget.levelName} · 学习关',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: kMuted)),
              ],
            ),
          ),
          TextButton(
            // 跳过 = 直接进关卡，不记「听过」
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: kMuted,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('跳过',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }

  Widget _meta() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Text('${widget.words.length} 个新词 · 上下滑动',
              style: TextStyle(fontSize: 10.5, color: kMuted)),
          const Spacer(),
          Text('点一行听发音',
              style: TextStyle(fontSize: 10.5, color: kMuted)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 词表

  Widget _listCard(double enW, double zhW, bool showPh) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kLine),
      ),
      child: Column(
        children: [
          for (var i = 0; i < widget.words.length; i++)
            _row(i, enW, zhW, showPh),
        ],
      ),
    );
  }

  Widget _row(int i, double enW, double zhW, bool showPh) {
    final w = widget.words[i];
    final on = _heard.contains(i);
    final last = i == widget.words.length - 1;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _tap(i),
      child: Container(
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(bottom: BorderSide(color: kN1, width: 1)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child: Text(
                '${i + 1}'.padLeft(2, '0'),
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontSize: 10,
                    color: kN3,
                    fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: enW,
              child: Text(
                w.en,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kInk,
                    letterSpacing: -0.1),
              ),
            ),
            const SizedBox(width: 6),
            // 320 宽的小屏放不下音标列：给 40dp 也只会剩个省略号，
            // 不如整列不显示，宽度让给中文，发音点一下照样能听
            if (showPh)
              Expanded(
                child: Text(
                  w.phUs,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: kMuted),
                ),
              )
            else
              const Spacer(),
            const SizedBox(width: 6),
            // 中文右对齐成一列，勾才能落在同一条竖线上
            SizedBox(
              width: zhW,
              child: Text(
                w.brief,
                maxLines: 1,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: kN4),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 22,
              child: Opacity(
                opacity: on ? 1 : 0,
                child: Icon(Icons.check_rounded, size: 16, color: kPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 按钮

  Widget _startButton(BuildContext context) {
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
          onTap: () => Navigator.of(context).pop(true),
          borderRadius: BorderRadius.circular(15),
          child: const SizedBox(
            height: 50,
            child: Center(
              child: Text('开始关卡 →',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ),
          ),
        ),
      ),
    );
  }
}
