import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bank.dart';
import 'entitlement.dart';
import 'progress.dart';

/// 一个 CEFR 级别（A1..C1）
class LvInfo {
  final String id;
  final String name;
  final int code;

  const LvInfo(this.id, this.name, this.code);
}

const List<LvInfo> kLevels = [
  LvInfo('A1', '入门', 1),
  LvInfo('A2', '基础', 2),
  LvInfo('B1', '进阶', 3),
  LvInfo('B2', '高阶', 4),
  LvInfo('C1', '精通', 5),
];

/// 主题（名称 + 图标）。主题与分级一对多绑定：每个级别只显示挂在该级别下的主题。
class ThemeInfo {
  final String name;
  final String emoji;

  const ThemeInfo(this.name, this.emoji);
}

/// A1 兜底主题（与后台 topic_catalog 种子一致）；其他级别从词库取
const List<ThemeInfo> kThemes = [
  ThemeInfo('个人信息', '🪪'),
  ThemeInfo('动物', '🐾'),
  ThemeInfo('天气季节', '🌤'),
  ThemeInfo('学校学习', '📚'),
  ThemeInfo('家庭家人', '👪'),
  ThemeInfo('数字', '🔢'),
  ThemeInfo('日常问候', '👋'),
  ThemeInfo('时间', '⏰'),
  ThemeInfo('衣服', '👕'),
  ThemeInfo('身体', '🫀'),
  ThemeInfo('颜色', '🎨'),
  ThemeInfo('食物饮品', '🍽'),
];

/// 全部主题的图标（后台目录新增主题时没配图标的用 📖）
const Map<String, String> kTopicEmoji = {
  // A1
  '个人信息': '🪪', '动物': '🐾', '天气季节': '🌤', '学校学习': '📚',
  '家庭家人': '👪', '数字': '🔢', '日常问候': '👋', '时间': '⏰',
  '衣服': '👕', '身体': '🫀', '颜色': '🎨', '食物饮品': '🍽',
  // A2
  '交通出行': '🚌', '假期旅行': '✈️', '健康': '💊', '兴趣爱好': '🎯',
  '城市地点': '🏙', '描述人物': '🧑', '方位位置': '🧭', '日常作息': '🌅',
  '职业': '👷', '购物': '🛒', '运动': '⚽', '餐饮': '🍜',
  // B1
  '人际关系': '🤝', '城市生活': '🏘', '媒体新闻': '📰', '学习考试': '📝',
  '工作职场': '💼', '教育与未来': '🚀', '旅行经历': '🗺', '环境环保': '🌱',
  '生活健康': '🏃', '科技网络': '💻', '表达观点': '💬', '金钱经济': '💰',
  // B2
  '全球议题': '🌍', '决策风险': '🎲', '医疗健康': '🏥', '可持续发展': '♻️',
  '商业经济': '📈', '心理情感': '💗', '法律权利': '📜', '社会问题': '🏛',
  '科学研究': '🔬', '职业生涯': '📊', '艺术文化': '🎭', '语言沟通': '🗣',
  // C1
  '公共卫生': '🦠', '哲学思想': '🤔', '复杂社会分析': '🧩', '学术高等教育': '🎓',
  '心理认知': '🧠', '法律治理': '⚖️', '科技伦理前沿': '🤖', '经济金融': '🏦',
  '能源地缘': '⚡', '艺术批判': '🖼', '语言学术': '🔤', '高级商业管理': '🗂',
};

ThemeInfo _theme(String name) => ThemeInfo(name, kTopicEmoji[name] ?? '📖');

/// 全校主题总数（各年级主题不重复，直接相加）
int themeCount() {
  var n = 0;
  for (final l in kLevels) {
    n += themesFor(l.id).length;
  }
  return n;
}

/// 词库规模摘要，如「7201 词 · A1–C1 · 60 主题」。
/// 全部按当前词库实时算：界面里写死数字，后台换一版词库就会变成假话。
String bankSummary() {
  final n = WordBank.I.words.length;
  if (n == 0) return '词库加载中…';
  final codes = WordBank.I.byLevel.keys.toList()..sort();
  final ids = [for (final l in kLevels) l.id];
  final range = codes.isEmpty
      ? 'A1–C1'
      : '${ids[(codes.first - 1).clamp(0, ids.length - 1)]}'
          '–${ids[(codes.last - 1).clamp(0, ids.length - 1)]}';
  return '$n 词 · $range · ${themeCount()} 主题';
}

/// 推导结果的缓存（按级别），热更新词库后随 [Curriculum.invalidateCache] 清空
Map<String, List<ThemeInfo>>? _derivedThemeCache;

/// 某级别的主题列表。优先用内容包下发的分级绑定表（后台 topic_catalog）；
/// 词库数据里没带层级表时，按词表推导（每个主题取其词分级众数，
/// 与后台目录种子规则一致），保证旧数据也能按级展示。
List<ThemeInfo> themesFor(String lv) {
  final bank = WordBank.I;
  if (bank.levelTopics.isNotEmpty) {
    return [for (final n in bank.levelTopics[lv] ?? const <String>[]) _theme(n)];
  }
  return _derivedThemeCache?.putIfAbsent(lv, () => _deriveThemes(lv)) ??
      _deriveThemes(lv);
}

List<ThemeInfo> _deriveThemes(String lv) {
  // 主题 → (级别 → 词数)。按词的 cefr 列表逐级计数（与后台目录种子规则一致），
  // 不能用 w.lv——那是第 5 列的级别序号，一词多级时不准
  final dist = <String, Map<int, int>>{};
  final codeOf = {for (final l in kLevels) l.id: l.code};
  for (final w in WordBank.I.words) {
    for (final t in w.topic) {
      final m = dist.putIfAbsent(t, () => {});
      for (final c in w.cefr) {
        final code = codeOf[c];
        if (code != null) m[code] = (m[code] ?? 0) + 1;
      }
    }
  }
  final want = kLevels.firstWhere((l) => l.id == lv, orElse: () => kLevels[0]);
  final names = <String>[];
  dist.forEach((t, m) {
    var bestLv = 1;
    var bestN = -1;
    m.forEach((code, n) {
      if (n > bestN || (n == bestN && code < bestLv)) {
        bestLv = code;
        bestN = n;
      }
    });
    if (bestLv == want.code) names.add(t);
  });
  names.sort();
  return [for (final n in names) _theme(n)];
}

/// 关卡：每 5 个学习关插入 1 关复习
class Unit {
  final String id; // U1..U27
  final bool review;
  final List<Word> words;

  const Unit(this.id, this.review, this.words);

  int get total => words.length;
  String get title => review ? '$id 复习关' : '$id 学习关';

  /// 关卡序号（U12 → 12），复习关的序号也占位
  int get no => int.tryParse(id.substring(1)) ?? 0;
}

/// 学习页要学的一批新词（[unitId] 是这批词第一个词所在的关）
class NewBatch {
  final String unitId;
  final List<Word> words;

  const NewBatch(this.unitId, this.words);

  bool get isEmpty => words.isEmpty;
}

/// 课程进度：级别 / 关卡 / 主题 / 今日目标。/// 与 [Progress] 的 SRS 记忆状态分开存，互不干扰。
class Curriculum {
  Curriculum._();
  static final Curriculum I = Curriculum._();

  /// 每关词数。
  ///
  /// 50 词一关时，一次要坐三四十分钟，复习关更是 250 词；改成 20 词后
  /// 一关约 6~8 分钟，正好是一次碎片时间。
  static const int perUnit = 20;

  /// 每几个学习关收一次复习
  static const int learnPerReview = 5;

  // 免费开放几关、几个主题由后台权益决定（Ent），这里不再写死

  static const int dailyGoal = 50;

  static const _kStore = 'curriculum_v1';

  String curLv = 'A1';

  /// 已通关：'A1:U1' -> true
  final Map<String, bool> passed = {};

  /// 半程进度：'A1:U3' -> 已学词数
  final Map<String, int> part = {};

  /// 主题已学：'A1:t0' -> 词数
  final Map<String, int> themes = {};

  int todayWords = 0;
  String dayKey = '';

  /// 最后修改时间（epoch ms）：云同步时用来判断「谁的数据更新」。
  /// 只在真正发生学习行为时更新，读档/存盘不碰，否则每次启动都会把自己变成"最新"。
  int updatedAt = 0;

  /// 演示数据标记：debug 包写入的假进度**只存在于内存**，绝不落盘。
  /// 之前会跟着 save() 写进 prefs，而 debug / release 同包名同签名共用一份
  /// 本地存储 —— 用户装上正式版后，会看到「已通关 U1/U2、今日 30 词」
  /// 这种根本不是自己学出来的进度。
  bool _demo = false;

  /// 进度变化回调（由 ProgressSync 注册，用于标记待同步）
  void Function()? onChanged;

  final Map<String, List<Unit>> _cache = {};
  final Map<String, List<Word>> _themeCache = {};

  /// 词库热更新后调用：关卡、主题与推导缓存都是按词库内容缓存的，必须清掉
  void invalidateCache() {
    _cache.clear();
    _themeCache.clear();
    _derivedThemeCache?.clear();
  }

  SharedPreferences? _sp;

  // ---------------------------------------------------------------- 持久化

  Future<void> load() async {
    _sp = await SharedPreferences.getInstance();
    final raw = _sp!.getString(_kStore);
    if (raw != null && raw.isNotEmpty) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        curLv = m['curLv'] as String? ?? 'A1';
        (m['passed'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
          if (v == true) passed[k] = true;
        });
        (m['part'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
          part[k] = (v as num).toInt();
        });
        (m['themes'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
          themes[k] = (v as num).toInt();
        });
        todayWords = (m['todayWords'] as num?)?.toInt() ?? 0;
        dayKey = m['dayKey'] as String? ?? '';
        updatedAt = (m['ts'] as num?)?.toInt() ?? 0;
      } catch (_) {
        // 存档损坏就当新用户
      }
    }
    _rollDay();
    _seedIfEmpty();
    await save();
  }

  Future<void> save() async {
    if (_sp == null) return;
    // 演示数据不落盘：demo 只在本次会话里好看，不能污染用户的真实存档
    if (_demo) return;
    await _sp!.setString(
      _kStore,
      jsonEncode({
        'curLv': curLv,
        'passed': passed,
        'part': part,
        'themes': themes,
        'todayWords': todayWords,
        'dayKey': dayKey,
        'ts': updatedAt,
      }),
    );
  }

  /// 标记「有改动」：更新时间戳 + 通知同步模块
  void _touch() {
    updatedAt = DateTime.now().millisecondsSinceEpoch;
    onChanged?.call();
  }

  String get _today {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  void _rollDay() {
    if (dayKey == _today) return;
    dayKey = _today;
    todayWords = 0;
  }

  /// 演示数据：只在 debug 包、且从未玩过时写入内存，方便对照设计稿
  void _seedIfEmpty() {
    if (!kDebugMode) return;
    if (passed.isNotEmpty || part.isNotEmpty || themes.isNotEmpty) return;
    _demo = true;
    passed['A1:U1'] = true;
    passed['A1:U2'] = true;
    part['A1:U3'] = 8;
    themes['A1:t0'] = 12;
    todayWords = 30;
  }

  /// 用户真的开始学了：先丢掉演示数据，再让本次改动正常落盘
  void _endDemo() {
    if (!_demo) return;
    _demo = false;
    passed.clear();
    part.clear();
    themes.clear();
    todayWords = 0;
  }

  // ---------------------------------------------------------------- 课程树

  /// 某级别的关卡表：每 20 词一关，每 5 个学习关后插一关复习
  /// （复习关把这 5 关的 100 词再过一遍）。
  ///
  /// 关数不是固定值：词库有多少词就切多少关。词库热更新后词数变了，
  /// 这里跟着变，不用改代码。
  ///
  /// **跳着取词，不是顺着切 20 个一份**：词库后半段是字母序
  /// （about, above, action, activity…），顺着切会让整关 20 个词全是 A 开头，
  /// 玩家能靠首字母猜答案，也不像真在学词。
  ///
  /// 做法是按一个与词数互质的步长扫一遍词表（`pool[(k * 关数) % 词数]`，
  /// 互质保证每个词刚好取到一次），再按 20 个一段切开。每关的词来自词表
  /// 各个段落，首字母自然散开（实测每关同字母最多 3–4 个），而且除最后一关
  /// 外都是整整 20 词，复习关正好是 100 词。
  ///
  /// 这个划分只取决于词库内容，重启、换设备都完全一致，
  /// 已学进度（按关记数）不会错位。
  List<Unit> unitsOf(String lv) {
    if (_cache.containsKey(lv)) return _cache[lv]!;
    final info = kLevels.firstWhere((l) => l.id == lv, orElse: () => kLevels[0]);
    final pool = WordBank.I.byLevel[info.code] ?? WordBank.I.words;
    if (pool.isEmpty) return const [];

    final learnCount = (pool.length / perUnit).ceil();
    // 步长要跟词数互质，扫一遍才不会重复/漏词
    var stride = learnCount;
    while (_gcd(stride, pool.length) != 1) {
      stride++;
    }
    final spread = [
      for (var k = 0; k < pool.length; k++) pool[(k * stride) % pool.length],
    ];
    final buckets = [
      for (var i = 0; i < learnCount; i++)
        spread.sublist(
          i * perUnit,
          math.min((i + 1) * perUnit, spread.length),
        ),
    ];

    final out = <Unit>[];
    final learns = <List<Word>>[];
    var no = 0;

    for (final words in buckets) {
      learns.add(words);
      out.add(Unit('U${++no}', false, words));

      // 满 5 关收一段复习；整个级别学完就不再补复习关
      if (learns.length % learnPerReview == 0 && learns.length < learnCount) {
        final tail = learns.sublist(learns.length - learnPerReview);
        out.add(Unit('U${++no}', true, [
          for (final u in tail) ...u,
        ]));
      }
    }
    _cache[lv] = out;
    return out;
  }

  static int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  /// 该级别的关卡总数（界面上所有「x / y 关」的分母都用它）
  int unitCountOf(String lv) => unitsOf(lv).length;

  /// 该级别的词数（下拉面板「已学 x / y 词」的分母）
  int wordCountOf(String lv) {
    final info = kLevels.firstWhere((l) => l.id == lv, orElse: () => kLevels[0]);
    return (WordBank.I.byLevel[info.code] ?? const <Word>[]).length;
  }

  Unit unitAt(String lv, int index) {
    final list = unitsOf(lv);
    return list[index.clamp(0, list.length - 1)];
  }

  String _key(String lv, String unitId) => '$lv:$unitId';

  bool isPassed(String lv, String unitId) => passed[_key(lv, unitId)] == true;

  int partOf(String lv, String unitId) {
    final u = unitsOf(lv).firstWhere((e) => e.id == unitId,
        orElse: () => Unit(unitId, false, const []));
    return isPassed(lv, unitId)
        ? u.total
        : (part[_key(lv, unitId)] ?? 0).clamp(0, u.total);
  }

  /// 关卡是否可以进：先看会员额度（级别 + 第几关），再看是否通关了上一关
  bool isOpen(String lv, int index) {
    if (!Ent.I.canLevel(lv) || !Ent.I.canUnit(index)) return false;
    if (index <= 0) return true;
    return isPassed(lv, unitsOf(lv)[index - 1].id);
  }

  /// 是否只是"会员额度不够"锁住的（区别于进度没到）
  bool lockedByPlan(String lv, int index) =>
      !Ent.I.canLevel(lv) || !Ent.I.canUnit(index);

  int passedCount(String lv) =>
      unitsOf(lv).where((u) => isPassed(lv, u.id)).length;

  /// 学习页的一批新词：从当前关往后，按**单元顺序**取没学过的词。
  ///
  /// 不能用 [Progress.newWords]（那是全库字母序），否则复习页学到的词
  /// 和下一关要练的词对不上，用户会觉得「学的和练的不是一回事」。
  /// 返回的 [NewBatch.unitId] 是这批词**第一个**词所在的关，标题用它。
  NewBatch newBatch({int limit = perUnit}) {
    final lv = curLv;
    final units = unitsOf(lv);
    final out = <Word>[];
    var unitId = '';
    for (var i = currentIndex(lv); i < units.length && out.length < limit; i++) {
      for (final w in units[i].words) {
        if (Progress.I.states.containsKey(w.en)) continue;
        if (out.isEmpty) unitId = units[i].id;
        out.add(w);
        if (out.length >= limit) break;
      }
    }
    return NewBatch(unitId, out);
  }

  /// 当前该学到第几关（全部通关时返回最后一关）
  int currentIndex(String lv) {
    final list = unitsOf(lv);
    for (var i = 0; i < list.length; i++) {
      if (!isPassed(lv, list[i].id)) return i;
    }
    return list.length - 1;
  }

  void markPassed(String lv, String unitId) {
    _endDemo();
    passed[_key(lv, unitId)] = true;
    part.remove(_key(lv, unitId));
    _touch();
    save();
  }

  /// 只前进不后退：重做同一关不会把已学比例做小
  void setPart(String lv, String unitId, int done) {
    _endDemo();
    final k = _key(lv, unitId);
    if (passed[k] == true) return;
    final old = part[k] ?? 0;
    if (done > old) {
      part[k] = done;
      _touch();
      save();
    }
  }

  /// 结算后累加今日词数（跨天自动清零）。
  /// 学完词就算今天打过卡 —— 打卡记录按天存，不靠计数器。
  void addToday(int n) {
    _endDemo();
    _rollDay();
    todayWords += n;
    if (n > 0) Progress.I.markCheckin();
    _touch();
    save();
  }

  double get todayRatio => (todayWords / dailyGoal).clamp(0.0, 1.0);

  int get todayLeft => (dailyGoal - todayWords).clamp(0, dailyGoal);

  // ---------------------------------------------------------------- 主题

  /// 当前级别的主题列表（主题与分级绑定，每个级别只看自己的）
  List<ThemeInfo> get curThemes => themesFor(curLv);

  String themeKey(int i) => '$curLv:t$i';

  bool themeUnlocked(int i) => Ent.I.canTheme(i);

  /// 某主题在某级别下的词：该级别优先，不够再往下补
  List<Word> themeWords(int i, {int limit = perUnit}) {
    final themes = curThemes;
    if (i >= themes.length) return const [];
    final ck = '$curLv:$i';
    if (_themeCache.containsKey(ck)) return _themeCache[ck]!;
    final name = themes[i].name;
    final info = kLevels.firstWhere((l) => l.id == curLv, orElse: () => kLevels[0]);

    final same = <Word>[];
    final lower = <Word>[];
    for (final w in WordBank.I.words) {
      if (!w.topic.contains(name)) continue;
      if (w.lv == info.code) {
        same.add(w);
      } else if (w.lv < info.code) {
        lower.add(w);
      }
    }
    final out = <Word>[...same, ...lower].take(limit).toList();
    if (out.isNotEmpty) _themeCache[ck] = out;
    return out;
  }

  int themeLearned(int i) {
    final total = themeWords(i).length;
    return (themes[themeKey(i)] ?? 0).clamp(0, total);
  }

  void markTheme(String lv, int i, int learned) {
    _endDemo();
    final key = '$lv:t$i';
    if (learned > (themes[key] ?? 0)) {
      themes[key] = learned;
      _touch();
      save();
    }
  }
}
