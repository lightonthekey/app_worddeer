import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'audio.dart';
import 'app_settings.dart';
import 'bank.dart';
import 'confetti.dart';
import 'progress.dart';
import 'sfx.dart';
import 'ui.dart';

/// 「练一下这个词」的题型。
///
/// 和 [SessionPage] 的 `QType` 分开：那个是每日队列（一题一词、答完就过），
/// 这个是单词语境下的多步练习链（同一个词连做 4~5 种），状态机不一样，
/// 混在一个枚举里会让 session 的 switch 被迫处理用不到的题型。
enum PType {
  /// 看词选义（英 → 中，四选一）
  choice,

  /// 听音选义（听 → 中，四选一）
  listen,

  /// 看义选词（中 → 英，四选一）
  rev,

  /// 补全拼写（挖 1~3 个字母）
  fill,

  /// 完整默写（中 → 英，全拼）
  spell,

  /// 例句填空（语境里填这个词）
  cloze,

  /// 词义连线（4 对）
  link,
}

/// 一道题的全部预生成数据。
///
/// 关键：**所有随机都在建链时做完**（选项、挖空位置、连线两列的落位），
/// 渲染只读不算。否则 `setState` 一次就重洗一次牌，用户刚记住的位置全变 ——
/// 连线题以前在原型里就是这么错的。
class PStep {
  final PType type;

  /// choice / listen / rev 的四个选项（已含答案、已打乱）
  final List<String> options;

  /// fill：要填的字母下标（只落在字母上，连字符/空格不挖）
  final List<int> blanks;

  /// link：左列英文、对应的中文、右列（存 left 下标，已打乱）
  final List<String> left;
  final List<String> leftBrief;
  final List<int> right;

  /// cloze：句子被挖空后的前后两段
  final String s1;
  final String s2;

  const PStep({
    required this.type,
    this.options = const [],
    this.blanks = const [],
    this.left = const [],
    this.leftBrief = const [],
    this.right = const [],
    this.s1 = '',
    this.s2 = '',
  });
}

/// 例句语料。
///
/// 后台词库现在没有例句列（`Word` 只有 8 个字段），所以这里是空的，
/// 「例句填空」会自动降级成「补全拼写」—— 宁可少一种练法，也不能出一道空题。
/// 语料到位后往 [_s] 里填 `en -> (前半句, 后半句)`，第 2、4 套会自动启用 cloze。
class ExampleBank {
  ExampleBank._();

  static const Map<String, List<String>> _s = {};

  static bool has(String en) => _s.containsKey(en);

  static List<String>? of(String en) => _s[en];
}

/// 四套练习链 + 出题数据生成。
class PracticePlan {
  PracticePlan._();

  /// 4 套：两套 4 种、两套 5 种。
  ///
  /// 三条约束：① 每套都有「完整默写」（唯一的纯产出，判断到底会不会写）；
  /// ② 每套强度配平（不会出现一套里三个打字题连在一起）；
  /// ③ 第 2 套故意不从「看词选义」开场，从听开始，体感差异最大。
  static const List<List<PType>> sets = [
    [PType.choice, PType.fill, PType.spell, PType.link],
    [PType.listen, PType.rev, PType.cloze, PType.spell],
    [PType.choice, PType.listen, PType.fill, PType.spell, PType.link],
    [PType.choice, PType.rev, PType.cloze, PType.spell, PType.link],
  ];

  /// 上次用过哪套（进程内）。连点两次「练一下」不会撞同一套。
  static int _last = -1;

  static int pickSet(Random rnd) {
    if (_last < 0) return _last = rnd.nextInt(sets.length);
    // 在「除上次以外」的集合里均匀取，避免 4 套时总在 1/3 之间跳
    var n = rnd.nextInt(sets.length - 1);
    if (n >= _last) n++;
    return _last = n;
  }

  static List<PStep> build(Word w, {int? setNo, Random? random}) {
    final rnd = random ?? Random();
    final n = setNo ?? pickSet(rnd);
    _last = n;
    return [for (final t in sets[n]) _step(_downgrade(t, w), w, rnd)];
  }

  /// 数据缺口降级：没有例句就把 cloze 换成 fill，题型位置不变。
  static PType _downgrade(PType t, Word w) =>
      t == PType.cloze && !ExampleBank.has(w.en) ? PType.fill : t;

  static PStep _step(PType t, Word w, Random rnd) {
    switch (t) {
      case PType.choice:
      case PType.listen:
        return PStep(type: t, options: _options(w, rnd, english: false));
      case PType.rev:
        return PStep(type: t, options: _options(w, rnd, english: true));
      case PType.fill:
        return PStep(type: t, blanks: blanksOf(w, rnd));
      case PType.spell:
        return const PStep(type: PType.spell);
      case PType.cloze:
        final e = ExampleBank.of(w.en);
        return PStep(
          type: PType.cloze,
          s1: e?[0] ?? '',
          s2: e?[1] ?? '',
        );
      case PType.link:
        final words = [w, ..._others(w, rnd, 3)]..shuffle(rnd);
        return PStep(
          type: PType.link,
          left: [for (final x in words) x.en],
          leftBrief: [for (final x in words) x.brief],
          right: List.generate(words.length, (i) => i)..shuffle(rnd),
        );
    }
  }

  /// 挖空位置：首字母永远给出，只在字母上挖，连字符/空格/撇号跳过。
  ///
  /// 长度分档（1/2/3 个）是按「A1 觉得全默写太难」设计的台阶：
  /// 短词挖一个，长词挖三个，难度都落在「想一下能想起来」。
  static List<int> blanksOf(Word w, Random rnd) {
    final letters = <int>[
      for (var i = 1; i < w.en.length; i++)
        if (RegExp(r'[a-zA-Z]').hasMatch(w.en[i])) i,
    ];
    if (letters.isEmpty) return const [];
    final n = w.en.length <= 4 ? 1 : (w.en.length <= 7 ? 2 : 3);
    letters.shuffle(rnd);
    final picked = letters.take(min(n, letters.length)).toList()..sort();
    return picked;
  }

  /// 四个选项（含答案，已打乱）。按 `brief` 去重 ——
  /// 词库里有 682 个重复释义，不去重会出现两个一模一样的选项。
  static List<String> _options(Word w, Random rnd, {required bool english}) {
    final pool = <String>{english ? w.en : w.brief};
    final same = WordBank.I.byLevel[w.lv] ?? WordBank.I.words;
    var guard = 0;
    while (pool.length < 4 && guard < 400 && same.isNotEmpty) {
      guard++;
      final c = same[rnd.nextInt(same.length)];
      if (c.en == w.en) continue;
      pool.add(english ? c.en : c.brief);
    }
    return pool.toList()..shuffle(rnd);
  }

  static List<Word> _others(Word w, Random rnd, int n) {
    final same = WordBank.I.byLevel[w.lv] ?? WordBank.I.words;
    final out = <Word>[];
    final seenEn = {w.en};
    final seenBrief = {w.brief};
    var guard = 0;
    while (out.length < n && guard < 400 && same.isNotEmpty) {
      guard++;
      final c = same[rnd.nextInt(same.length)];
      if (!seenEn.add(c.en)) continue;
      if (!seenBrief.add(c.brief)) continue; // 释义相同连起来会有歧义
      out.add(c);
    }
    return out;
  }
}

/// 「练一下 · word」：同一个词连做 4~5 种练法。
///
/// 交互约定（产品定稿）：
/// - 答对：闪一行「✓ 答对了」，0.85 秒自动进下一题，不用点。
/// - 答错：只把选错的那项标红，0.8 秒后**原地恢复**让用户重做，不跳题、不显示答案。
/// - 不想做：底部「跳过」只跳当前这一种。
/// - 练完：只有一个「继续」回词条。
class PracticePage extends StatefulWidget {
  const PracticePage({
    super.key,
    required this.word,
    this.setNo,
    this.random,
  });

  final Word word;

  /// 指定第几套（0 起）。不传就随机，且不与上次重复。
  final int? setNo;

  /// 出题随机源。只为测试可复现，正式调用不传。
  final Random? random;

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  static const _autoNext = Duration(milliseconds: 850);
  static const _wrongHold = Duration(milliseconds: 800);

  late final List<PStep> _steps;

  int _i = 0;
  bool _finished = false;

  /// 当前题答对（绿色一闪）
  bool _right = false;

  /// 当前题答错（红色一闪，随后原地恢复）
  bool _wrongNow = false;

  String _picked = '';

  int _wrongCount = 0;
  int _skipped = 0;

  /// 错过的题号。同一步反复错只记一次，否则统计会被刷爆
  final Set<int> _wrongSteps = {};

  /// 已连对的英文（left 下标）。右侧释义是不是已连对由 `_s.right` 反查，
  /// 不再单独存一份 —— 两列永远一致，不会出现「一边绿一边白」。
  Set<int> _linkHit = {};

  /// 选中的英文（left 下标）与选中的中文（right 列下标），互斥，最多一个非空。
  /// 两侧都能先点，先点中文再点英文照样连得上。
  int? _linkSel;
  int? _linkSelR;
  int? _missL;
  int? _missR;

  /// 刚连对的那一对「词 = 释义」，在底部提示行闪一下（1.4s）。
  /// 主功能配对靠卡片变绿 + 飞走给回执，这里格子只会灰掉，
  /// 不给这句话就只剩音效，用户会觉得「对了怎么没反应」。
  String? _linkTip;
  Timer? _tipTimer;

  /// 刚连对的那一对：两格先绿一下再过渡到灰。
  /// 主功能配对成功也是这个节奏（220ms 颜色过渡 + 纸屑），
  /// 只灰不变绿的话，连对瞬间像「格子被禁用」而不是「配上了」。
  int? _linkFlash;
  Timer? _flashTimer;

  /// 连线页的纸屑（同主功能：从两格连线中点炸一簇）
  final ConfettiField _field = ConfettiField();

  /// 纸屑层的坐标系：纸屑坐标是相对这个 Stack 算的
  final GlobalKey _stackKey = GlobalKey();

  /// 每个格子的位置（算爆点用）。按需创建，不预设行数。
  final Map<String, GlobalKey> _cellKeys = {};
  GlobalKey _cellKey(int side, int idx) =>
      _cellKeys.putIfAbsent('$side-$idx', () => GlobalKey());

  final _spellCtl = TextEditingController();
  final _spellFocus = FocusNode();

  /// 补全拼写用一个隐藏输入框收字，字母格只做展示。
  /// 逐格 TextField 要管 18 个 controller + 焦点跳转 + 退格回退，
  /// 而单输入框天然支持退格和输入法，槽位照样一格格填。
  final _fillCtl = TextEditingController();
  final _fillFocus = FocusNode();

  Timer? _timer;
  final _start = DateTime.now();

  Word get _w => widget.word;
  PStep get _s => _steps[_i];

  @override
  void initState() {
    super.initState();
    _steps = PracticePlan.build(_w, setNo: widget.setNo, random: widget.random);
    Voice.prefetch([_w.en]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _s.type == PType.listen) Voice.say(_w.en);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tipTimer?.cancel();
    _flashTimer?.cancel();
    _field.dispose();
    _spellCtl.dispose();
    _spellFocus.dispose();
    _fillCtl.dispose();
    _fillFocus.dispose();
    super.dispose();
  }

  // ---------------- 判定 ----------------

  void _submit(bool ok) {
    if (_right || _wrongNow) return;
    if (ok) {
      if (AppSettings.I.haptic) HapticFeedback.lightImpact();
      setState(() => _right = true);
      _timer = Timer(_autoNext, _next);
      return;
    }

    // 答错：本步第一次错才降档（降档是纠错，答对不升档 —— 升档要完整关卡的证据）
    if (_wrongSteps.add(_i)) {
      _wrongCount++;
      if (_wrongSteps.length == 1) {
        Progress.I.grade(_w, 0, isNew: !Progress.I.states.containsKey(_w.en));
      }
    }
    if (AppSettings.I.haptic) HapticFeedback.mediumImpact();
    setState(() => _wrongNow = true);
    _timer = Timer(_wrongHold, _restore);
  }

  /// 答错后恢复原样：只清本题的作答状态，不重新出题（否则选项会换一批）。
  void _restore() {
    if (!mounted) return;
    setState(() {
      _wrongNow = false;
      _picked = '';
      _missL = null;
      _missR = null;
      _linkSel = null;
      _linkSelR = null;
      _linkTip = null;
      _linkFlash = null;
      _fillCtl.clear();
      _spellCtl.clear();
    });
    _tipTimer?.cancel();
    _flashTimer?.cancel();
    if (_s.type == PType.fill) _fillFocus.requestFocus();
  }

  void _next() {
    _timer?.cancel();
    if (_i + 1 >= _steps.length) {
      Progress.I.save();
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _i++;
      _right = false;
      _wrongNow = false;
      _picked = '';
      _linkHit = {};
      _linkSel = null;
      _linkSelR = null;
      _missL = null;
      _missR = null;
      _linkTip = null;
      _linkFlash = null;
      _fillCtl.clear();
      _spellCtl.clear();
    });
    _tipTimer?.cancel();
    _flashTimer?.cancel();
    // 换题时把还在飘的纸屑收掉：下一题可能是打字题，落下来的纸片很干扰
    _field.clear();
    if (_s.type == PType.listen) Voice.say(_w.en);
    if (_s.type == PType.fill) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fillFocus.requestFocus();
      });
    }
  }

  void _skip() {
    _skipped++;
    _next();
  }

  void _checkFill() {
    final typed = _fillCtl.text.toLowerCase();
    final blanks = _s.blanks;
    var ok = typed.length == blanks.length;
    if (ok) {
      for (var k = 0; k < blanks.length; k++) {
        if (typed[k] != _w.en[blanks[k]].toLowerCase()) {
          ok = false;
          break;
        }
      }
    }
    _submit(ok);
  }

  void _checkSpell() {
    _submit(_spellCtl.text.trim().toLowerCase() == _w.en.toLowerCase() ||
        _spellCtl.text.trim().toLowerCase() == _w.norm);
  }

  void _tapLink(int side, int idx) {
    if (_right || _wrongNow) return;

    // 已连对的两侧都不能再点。右侧若只是「看着白」还能点，
    // 用户会把已经连对的那一对再点一次，直接判错并给词条降档。
    final taken =
        side == 0 ? _linkHit.contains(idx) : _linkHit.contains(_s.right[idx]);
    if (taken) return;

    if (side == 0) {
      // 点英文就出声：和主功能配对一致，边配边把词读一遍，音和形才对得上。
      // （点中文不读 —— 读的是英文词，读两遍反而吵）
      Voice.say(_s.left[idx]);
      // 已经选了一个中文 → 这一下就是判定
      if (_linkSelR != null) {
        _judgeLink(idx, _linkSelR!);
        return;
      }
      // 再点一次同一格 = 取消选中
      setState(() => _linkSel = _linkSel == idx ? null : idx);
      return;
    }

    // 已经选了一个英文 → 这一下就是判定
    if (_linkSel != null) {
      _judgeLink(_linkSel!, idx);
      return;
    }
    setState(() => _linkSelR = _linkSelR == idx ? null : idx);
  }

  /// 一英一中配上了就锁死两格；配错了只标红，不揭答案。
  void _judgeLink(int l, int r) {
    if (_s.right[r] == l) {
      final all = _linkHit.length + 1 >= _s.left.length;
      if (AppSettings.I.haptic) HapticFeedback.mediumImpact();
      // 先算爆点：setState 之后这两格可能已经变成灰的「已连对」，
      // 位置不变，但要在重建前取，免得读到还没布局的新树。
      final pa = _centerOf(_cellKey(0, l));
      final pb = _centerOf(_cellKey(1, r));
      setState(() {
        _linkHit.add(l);
        _linkSel = null;
        _linkSelR = null;
        _linkTip = '✓ ${_s.left[l]} = ${_s.leftBrief[l]}';
        _linkFlash = l;
      });
      // 绿一下（220ms 过渡）再转灰：连对的那一瞬间要有「配上了」的动静，
      // 和主功能配对的节奏一致
      _flashTimer?.cancel();
      _flashTimer = Timer(const Duration(milliseconds: 320), () {
        if (mounted) setState(() => _linkFlash = null);
      });
      // 纸屑从两格连线中点炸开（主功能同款）：在各自中心炸会正好盖住刚配对的词
      if (pa != null && pb != null) {
        _field.burstAt(
          Offset((pa.dx + pb.dx) / 2, (pa.dy + pb.dy) / 2),
          n: 14,
          boost: 2.2,
        );
      }
      // 回执留一会儿再收：太快消失等于没有
      _tipTimer?.cancel();
      _tipTimer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) setState(() => _linkTip = null);
      });
      // 成功音效走「设置 → 音效」开关（Sfx 内部读 AppSettings.sfx）
      if (!all) Sfx.success();
      // 最后一对交给 _submit：整题判对，不再额外响一声
      if (all) _submit(true);
      return;
    }
    setState(() {
      _missL = l;
      _missR = r;
      _linkSel = null;
      _linkSelR = null;
      _linkTip = null; // 错的时候「答错了」优先，别被上一对的 ✓ 挡住
    });
    _tipTimer?.cancel();
    _submit(false);
  }

  // ---------------- 界面 ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBg,
        elevation: 0,
        title: Text(_finished ? '练习完成' : '练一下 · ${_w.en}',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w600, color: kInk)),
        leading: IconButton(
          icon: Icon(Icons.close, color: kMuted),
          onPressed: () {
            Progress.I.save();
            Navigator.of(context).pop();
          },
        ),
      ),
      body: Stack(
        key: _stackKey,
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: _finished ? _summary() : _body(),
            ),
          ),
          // 纸屑层盖在最上面，不接点击（内部 IgnorePointer）
          Positioned.fill(child: ConfettiOverlay(field: _field)),
        ],
      ),
    );
  }

  Widget _body() {
    return Column(
      children: [
        _dots(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 26),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_question()],
                ),
              ),
            ),
          ),
        ),
        _footer(),
      ],
    );
  }

  /// 进度点：已过实心、当前空心。比进度条轻，也不会让人以为「还有 20 题」。
  Widget _dots() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var k = 0; k < _steps.length; k++)
            Container(
              width: k == _i ? 9 : 7,
              height: k == _i ? 9 : 7,
              margin: const EdgeInsets.symmetric(horizontal: 3.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: k < _i
                    ? kPrimary
                    : (k == _i ? Colors.transparent : kN2),
                border: k == _i
                    ? Border.all(color: kPrimary, width: 1.6)
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  Widget _footer() {
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final safe = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: kBg,
        border: Border(top: BorderSide(color: kLine.withValues(alpha: 0.7))),
      ),
      child: Padding(
        // 键盘弹起时只留一点点：那 80 多 px 的抬升是给「无键盘」算的，
        // 键盘一开再抬就顶到屏幕中间了。收起时抬到拇指区（屏高约 82%）。
        padding: EdgeInsets.fromLTRB(20, 12, 20, kb > 0 ? 10 : 72 + safe),
        child: _bottomBar(),
      ),
    );
  }

  Widget _bottomBar() {
    if (_right) {
      final last = _i >= _steps.length - 1;
      return Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: kGreen.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kGreen.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle_rounded, size: 19, color: kGreen),
            const SizedBox(width: 8),
            Text('答对了',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kGreen)),
            const Spacer(),
            Text(last ? '即将完成' : '自动进入下一题',
                style: TextStyle(fontSize: 11.5, color: kMuted)),
          ],
        ),
      );
    }

    final t = _s.type;
    if (!_wrongNow && (t == PType.spell || t == PType.cloze)) {
      // 打字题也要留出口：用户不想默写时不能只能靠关页面退出
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _bigButton('提交', _checkSpell),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _skip,
            style: TextButton.styleFrom(foregroundColor: kMuted),
            child: const Text('跳过', style: TextStyle(fontSize: 13.5)),
          ),
        ],
      );
    }

    // 刚连对的一对优先占这一行：配对游戏靠卡片变绿+飞走给回执，
    // 这里格子只会灰掉，不给这句话就只剩音效，用户会觉得「对了怎么没反应」。
    final tip = _wrongNow ? null : _linkTip;
    final legend = tip ??
        (_wrongNow
            ? '答错了，马上恢复原样重做 · 或跳过'
            : (t == PType.fill
                ? '填满后自动检查 · 或跳过'
                : (t == PType.link
                    ? '连完全部 ${_s.left.length} 对继续 · 或跳过'
                    : '选一个答案，或跳过')));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton(
            onPressed: _skip,
            style: OutlinedButton.styleFrom(
              foregroundColor: kMuted,
              side: BorderSide(color: kLine),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('跳过',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          legend,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: tip != null ? 12.5 : 11.5,
            fontWeight: tip != null ? FontWeight.w600 : FontWeight.w400,
            color: tip != null ? kGreen : kMuted,
          ),
        ),
      ],
    );
  }

  Widget _bigButton(String label, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: kPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text(label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _card({required Widget child, double minH = 0}) {
    return Container(
      constraints: BoxConstraints(minHeight: minH),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kLine),
      ),
      child: child,
    );
  }

  Widget _question() {
    switch (_s.type) {
      case PType.choice:
        return _choiceLike();
      case PType.listen:
        return _listen();
      case PType.rev:
        return _choiceLike();
      case PType.fill:
        return _fill();
      case PType.spell:
        return _spell();
      case PType.cloze:
        return _cloze();
      case PType.link:
        return _link();
    }
  }

  // 看词选义 / 看义选词：同一套骨架，题干和选项方向不同
  Widget _choiceLike() {
    final rev = _s.type == PType.rev;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          child: Column(
            children: [
              Text(rev ? _w.brief : _w.en,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: rev ? 30 : 34,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      color: kInk)),
              if (!rev && _w.phUs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Text(_w.phUs,
                      style: TextStyle(fontSize: 13, color: kMuted)),
                ),
              if (rev && _w.detail.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_w.detail,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: kMuted, height: 1.5)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final o in _s.options)
          _tile(
            text: o,
            isAnswer: o == (rev ? _w.en : _w.brief),
            picked: _picked == o,
            onTap: () {
              setState(() => _picked = o);
              _submit(o == (rev ? _w.en : _w.brief));
            },
          ),
      ],
    );
  }

  Widget _listen() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          child: Column(
            children: [
              Semantics(
                button: true,
                label: '播放发音',
                child: GestureDetector(
                  onTap: () => Voice.say(_w.en),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: kPrimary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child:
                        Icon(Icons.volume_up_rounded, size: 34, color: kPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text('点击重听', style: TextStyle(fontSize: 12, color: kMuted)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final o in _s.options)
          _tile(
            text: o,
            isAnswer: o == _w.brief,
            picked: _picked == o,
            onTap: () {
              setState(() => _picked = o);
              _submit(o == _w.brief);
            },
          ),
      ],
    );
  }

  Widget _tile({
    required String text,
    required bool isAnswer,
    required bool picked,
    required VoidCallback onTap,
  }) {
    // 答对只标绿自己选的那项；答错只标红自己选的那项 —— 正确项绝不亮，
    // 否则等于把答案直接送出去。
    final green = _right && isAnswer;
    final red = _wrongNow && picked;

    Color border = kLine;
    Color bg = kCard;
    Color fg = kInk;
    if (green) {
      border = kGreen.withValues(alpha: 0.55);
      bg = kGreen.withValues(alpha: 0.08);
      fg = kGreen;
    } else if (red) {
      border = kRed.withValues(alpha: 0.5);
      bg = kRed.withValues(alpha: 0.07);
      fg = kRed;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Semantics(
        button: true,
        enabled: !_right && !_wrongNow,
        selected: picked,
        label: green
            ? '正确答案：$text'
            : (red ? '你选的：$text，不对' : text),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: (_right || _wrongNow) ? null : onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: border, width: green || red ? 1.4 : 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(text,
                      style: TextStyle(fontSize: 15, color: fg, height: 1.3)),
                ),
                if (green)
                  Icon(Icons.check_circle_rounded, size: 19, color: kGreen)
                else if (red)
                  Icon(Icons.cancel_rounded, size: 19, color: kRed),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- 补全拼写 ----------------

  Widget _fill() {
    final blanks = _s.blanks;
    final typed = _fillCtl.text.toLowerCase();
    final n = _w.en.length;
    // 字母格要紧凑：一格一个字母，格子做宽了整词会散成「一排放着几个方块」，
    // 看不出是一个词。长词再缩一档，否则 18 字母会被折成三行、从词中间断开。
    final side = n >= 16 ? 22.0 : (n >= 12 ? 26.0 : 30.0);
    final gap = n >= 16 ? 3.0 : (n >= 12 ? 4.0 : 4.5);

    var k = 0; // 已填到第几个空
    final cells = <Widget>[];
    for (var i = 0; i < n; i++) {
      final c = _w.en[i];
      if (!RegExp(r'[a-zA-Z]').hasMatch(c)) {
        // 连字符 / 空格 / 撇号：固定显示，不占输入位
        cells.add(SizedBox(
          width: 10,
          child: Center(
            child: Text(c,
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w600, color: kMuted)),
          ),
        ));
        continue;
      }
      final isBlank = blanks.contains(i);
      final shown = isBlank
          ? (k < typed.length ? typed[k] : '')
          : c;
      final ok = isBlank && _right && shown.isNotEmpty;
      final bad = isBlank && _wrongNow && shown.isNotEmpty;
      if (isBlank) k++;

      cells.add(Container(
        key: ValueKey('slot$i'),
        width: side,
        height: side + 8,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isBlank
              ? (bad
                  ? kRed.withValues(alpha: 0.08)
                  : (ok ? kGreen.withValues(alpha: 0.08) : kPrimary.withValues(alpha: 0.06)))
              : kCard,
          borderRadius: BorderRadius.circular(side >= 28 ? 8 : 7),
          border: Border.all(
            color: bad
                ? kRed.withValues(alpha: 0.5)
                : (ok
                    ? kGreen.withValues(alpha: 0.5)
                    : (isBlank ? kPrimary.withValues(alpha: 0.45) : kLine)),
            width: isBlank ? 1.2 : 1,
          ),
        ),
        child: Text(
          shown,
          style: TextStyle(
            fontSize: side >= 30 ? 19 : (side >= 26 ? 17 : 15),
            fontWeight: FontWeight.w500,
            color: bad ? kRed : (isBlank ? kPrimaryDeep : kInk),
          ),
        ),
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          child: Column(
            children: [
              Text(_w.zh,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w500, color: kInk)),
              if (_w.detail.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_w.detail,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: kMuted, height: 1.5)),
                ),
              const SizedBox(height: 8),
              Text('${_w.en.length} 个字母 · 已给出 ${_w.en.length - blanks.length} 个',
                  style: TextStyle(fontSize: 12, color: kMuted)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Semantics(
          label: '补全拼写，点这里开始输入',
          child: GestureDetector(
            onTap: () => _fillFocus.requestFocus(),
            child: Padding(
              // 18 字母的词正好能把一行填满，留 6px 免得贴到屏幕边
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: gap,
                runSpacing: gap + 2,
                children: cells,
              ),
            ),
          ),
        ),
        // 隐藏输入框：只负责收字符，不占版面
        SizedBox(
          width: 1,
          height: 1,
          child: TextField(
            controller: _fillCtl,
            focusNode: _fillFocus,
            autofocus: true,
            showCursor: false,
            enableInteractiveSelection: false,
            style: const TextStyle(color: Colors.transparent, fontSize: 1),
            decoration: const InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
              LengthLimitingTextInputFormatter(blanks.length),
            ],
            onChanged: (_) {
              setState(() {});
              if (_fillCtl.text.length == blanks.length) {
                _timer?.cancel();
                _timer = Timer(const Duration(milliseconds: 220), _checkFill);
              }
            },
          ),
        ),
      ],
    );
  }

  // ---------------- 完整默写 ----------------

  Widget _spell() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          child: Column(
            children: [
              Text(_w.zh,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 26, fontWeight: FontWeight.w500, color: kInk)),
              if (_w.detail.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_w.detail,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: kMuted, height: 1.5)),
                ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: () => Voice.say(_w.en),
                    tooltip: '播放发音',
                    icon: Icon(Icons.volume_up_rounded,
                        size: 20, color: kPrimary),
                  ),
                  Text('${_w.en.length} 个字母 · 首字母 ${_w.en[0].toUpperCase()}',
                      style: TextStyle(fontSize: 12, color: kMuted)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        TextField(
          controller: _spellCtl,
          focusNode: _spellFocus,
          autofocus: true,
          enabled: !_right && !_wrongNow,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.none,
          style: const TextStyle(
              fontSize: 22, letterSpacing: 2, fontWeight: FontWeight.w500),
          textAlign: TextAlign.center,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r"[a-zA-Z\-\s'’]")),
          ],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _checkSpell(),
          decoration: _inputDeco(_wrongNow ? kRed : null),
        ),
      ],
    );
  }

  // ---------------- 例句填空 ----------------

  Widget _cloze() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: _s.s1),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: Container(
                      width: max(78, _w.en.length * 11 + 20),
                      height: 26,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: _wrongNow
                                ? kRed.withValues(alpha: 0.5)
                                : kPrimary.withValues(alpha: 0.45),
                            width: 2,
                          ),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          _spellCtl.text,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _wrongNow ? kRed : kPrimaryDeep),
                        ),
                      ),
                    ),
                  ),
                  TextSpan(text: _s.s2),
                ]),
                style: TextStyle(fontSize: 17, height: 1.7, color: kInk),
              ),
              const SizedBox(height: 12),
              Text('提示：${_w.detail} · ${_w.en.length} 个字母',
                  style: TextStyle(fontSize: 12, color: kMuted, height: 1.5)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _spellCtl,
          focusNode: _spellFocus,
          autofocus: true,
          enabled: !_right && !_wrongNow,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.none,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
          textAlign: TextAlign.center,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r"[a-zA-Z\-\s'’]")),
          ],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _checkSpell(),
          decoration: _inputDeco(_wrongNow ? kRed : null),
        ),
      ],
    );
  }

  InputDecoration _inputDeco(Color? bad) {
    return InputDecoration(
      hintText: '输入英文单词',
      hintStyle: TextStyle(fontSize: 15, letterSpacing: 0, color: kN3),
      filled: true,
      fillColor: kCard,
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: bad ?? kLine, width: bad != null ? 1.4 : 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: bad ?? kLine, width: bad != null ? 1.4 : 1),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
            color: bad ?? kLine, width: bad != null ? 1.4 : 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: bad ?? kPrimary),
      ),
    );
  }

  // ---------------- 词义连线 ----------------

  Widget _link() {
    final n = _s.left.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 连线本身就是这一页在干什么，不需要再拿一张卡解释「把单词和释义连起来」。
        // 只留一行标签，让人一眼确认当前题型。
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text('选择配对',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: kMuted)),
        ),
        for (var r = 0; r < n; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                Expanded(child: _linkCell(side: 0, idx: r)),
                const SizedBox(width: 10),
                Expanded(child: _linkCell(side: 1, idx: r)),
              ],
            ),
          ),
      ],
    );
  }

  /// 某个格子中心在纸屑层坐标系里的位置（爆点用）
  Offset? _centerOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || stack == null || !box.hasSize) return null;
    final local = stack.globalToLocal(box.localToGlobal(Offset.zero));
    return local + Offset(box.size.width / 2, box.size.height / 2);
  }

  Widget _linkCell({required int side, required int idx}) {
    // side 0 = 左列（英文，下标即 left 下标）；1 = 右列（第 idx 个释义）
    // 右侧是不是已连对，用 left 下标反查，两列永远同步变绿
    final hit = side == 0
        ? _linkHit.contains(idx)
        : _linkHit.contains(_s.right[idx]);
    final sel = side == 0 ? _linkSel == idx : _linkSelR == idx;
    final miss = (side == 0 && _missL == idx) || (side == 1 && _missR == idx);
    final text = side == 0 ? _s.left[idx] : _s.leftBrief[_s.right[idx]];

    // 刚连对的那一对：先绿一下（和主功能配对成功同色），320ms 后回到灰
    final flash = _linkFlash != null &&
        (side == 0 ? _linkFlash == idx : _s.right[idx] == _linkFlash);

    Color border = kLine;
    Color bg = kCard;
    Color fg = kInk;
    if (flash) {
      border = kGreen.withValues(alpha: 0.55);
      bg = kGreen.withValues(alpha: 0.1);
      fg = kGreen;
    } else if (hit) {
      // 连对的这一对「用掉了」——置灰退到背景里，不再抢注意力。
      // 格子已锁死（onTap: null），灰底灰字就是「已用掉」的唯一标识。
      border = kLine;
      bg = kN1;
      fg = kMuted;
    } else if (miss) {
      border = kRed.withValues(alpha: 0.5);
      bg = kRed.withValues(alpha: 0.07);
      fg = kRed;
    } else if (sel) {
      border = kPrimary;
      bg = kPrimary.withValues(alpha: 0.08);
      fg = kPrimaryDeep;
    }

    return Semantics(
      // 位置只用来算纸屑爆点；测试找格子用的还是下面 InkWell 的 ValueKey
      key: _cellKey(side, idx),
      button: true,
      selected: sel || hit,
      label: (side == 0 ? '英文 $text' : '释义 $text') + (hit ? '，已连对' : ''),
      child: InkWell(
        key: ValueKey('lk$side-$idx'),
        borderRadius: BorderRadius.circular(13),
        onTap: hit ? null : () => _tapLink(side, idx),
        child: AnimatedContainer(
          // 绿→灰、白→红都走 220ms 过渡（主功能卡片的时长），别硬切
          duration: const Duration(milliseconds: 220),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: border, width: miss || sel ? 1.4 : 1),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: side == 0 ? 13.5 : 14, color: fg),
          ),
        ),
      ),
    );
  }

  // ---------------- 完成 ----------------

  Widget _summary() {
    final secs = DateTime.now().difference(_start).inSeconds;
    final total = _steps.length;
    final done = total - _skipped;
    final mm = secs >= 60 ? '${secs ~/ 60} 分 ${secs % 60} 秒' : '$secs 秒';
    return SafeArea(
      top: false,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: kGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded, size: 44, color: kGreen),
              ),
              const SizedBox(height: 16),
              Text('${_w.en} 练完了',
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: kInk)),
              const SizedBox(height: 6),
              Text(
                _skipped > 0 ? '跳过 $_skipped 种，实际练了 $done 种' : '$total 种练法都过了一遍',
                style: TextStyle(fontSize: 13, color: kMuted),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 18),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: kLine),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _stat('$done/$total', '练法'),
                    _stat('$_wrongCount', '答错'),
                    _stat(mm, '用时'),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('继续',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String v, String label) {
    return Column(
      children: [
        Text(v,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 11, color: kMuted)),
      ],
    );
  }
}
