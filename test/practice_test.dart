import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_worddeer/audio.dart';
import 'package:app_worddeer/bank.dart';
import 'package:app_worddeer/confetti.dart';
import 'package:app_worddeer/practice.dart';
import 'package:app_worddeer/progress.dart';
import 'package:app_worddeer/sfx.dart';
import 'package:app_worddeer/ui.dart';

/// 「练一下这个词」的四套练习链。
///
/// 定稿的交互：答对 0.85 秒自动进下一题；答错只标红、0.8 秒后**原地恢复**
/// 让用户重做（不跳题、不给答案）；「跳过」只跳当前这一种。
void main() {
  const ens = [
    'apple', 'bread', 'candy', 'delta', 'eagle', //
    'flame', 'grape', 'honey', 'igloo', 'jelly',
    'knife', 'lemon', 'mango', 'ninja', 'ocean',
    'peach', 'queen', 'river', 'sugar', 'tiger',
  ];

  setUp(() {
    // widget test 没有音频插件，构造播放器会抛 MissingPluginException
    Sfx.mute = true;
    Voice.mute = true;
    final rows = [
      for (var i = 0; i < ens.length; i++)
        '["${ens[i]}","词$i","n. 测试","[a]","[a]",1,"A1","测试"]',
    ];
    WordBank.I.applyRaw('[${rows.join(',')}]');
    Progress.I.states.clear();
  });

  tearDown(() => Progress.I.states.clear());

  Word target() => WordBank.I.byEn['apple']!;

  // ---------------- 出题数据 ----------------

  test('四套：两套 4 种、两套 5 种，且每套都有完整默写', () {
    expect(PracticePlan.sets, hasLength(4));
    expect(PracticePlan.sets.map((e) => e.length).toList(), [4, 4, 5, 5]);
    for (final s in PracticePlan.sets) {
      expect(s, contains(PType.spell), reason: '完整默写是唯一纯产出，任何一套都不能缺');
    }
    // 第 2 套故意不从「看词选义」开场，体感差异最大
    expect(PracticePlan.sets[1].first, PType.listen);
  });

  test('四套的题型覆盖均衡：每个题型至少出现两次', () {
    final all = PracticePlan.sets.expand((e) => e).toList();
    for (final t in PType.values) {
      expect(all.where((e) => e == t).length, greaterThanOrEqualTo(2),
          reason: '$t 只出现一次，用户点两次也未必见得到');
    }
  });

  test('没有例句语料时，cloze 自动降级成 fill（不出空题）', () {
    final steps = PracticePlan.build(target(), setNo: 1);
    expect(steps.map((e) => e.type), isNot(contains(PType.cloze)));
    expect(steps.map((e) => e.type), contains(PType.fill));
    expect(steps, hasLength(4), reason: '降级只换题型，不改变链的长度');
  });

  test('选项恒为 4 个、含答案、无重复（词库有 682 个重复释义）', () {
    for (var set = 0; set < 4; set++) {
      final steps = PracticePlan.build(target(), setNo: set);
      for (final s in steps) {
        if (s.type != PType.choice &&
            s.type != PType.listen &&
            s.type != PType.rev) {
          continue;
        }
        expect(s.options, hasLength(4));
        expect(s.options.toSet(), hasLength(4), reason: '不能出现两个一样的选项');
        expect(s.options, contains(s.type == PType.rev ? 'apple' : '词0'));
      }
    }
  });

  test('挖空：首字母不挖、只挖字母、个数按词长分档', () {
    // apple 5 个字母 → 2 个空
    final short = PracticePlan.blanksOf(target(), _fixed());
    expect(short, hasLength(2));
    expect(short, isNot(contains(0)), reason: '首字母永远给出');

    final long = PracticePlan.blanksOf(_w('environmentalist'), _fixed());
    expect(long, hasLength(3));
    expect(long, isNot(contains(0)));
  });

  test('带连字符的词：连字符不挖空（否则用户没法输入）', () {
    final w = _w('good-looking');
    for (var k = 0; k < 40; k++) {
      final blanks = PracticePlan.blanksOf(w, _fixed(k));
      expect(blanks, isNot(contains(4)), reason: '第 4 位是连字符，不能变成输入格');
      for (final i in blanks) {
        expect(RegExp(r'[a-zA-Z]').hasMatch(w.en[i]), isTrue);
      }
    }
  });

  test('连线：左列 4 个不重复，右列是 0..3 的一个排列', () {
    final s = PracticePlan.build(target(), setNo: 0).last;
    expect(s.type, PType.link);
    expect(s.left, hasLength(4));
    expect(s.left.toSet(), hasLength(4));
    expect(s.leftBrief.toSet(), hasLength(4), reason: '释义相同连起来会有歧义');
    expect(s.right.toList()..sort(), [0, 1, 2, 3]);
  });

  test('同一套连续构建两次，选项顺序不同（每次都重新洗牌）', () {
    final a = PracticePlan.build(target(), setNo: 0).first.options;
    var same = 0;
    for (var k = 0; k < 12; k++) {
      final b = PracticePlan.build(target(), setNo: 0).first.options;
      if (a.join() == b.join()) same++;
    }
    expect(same, lessThan(12), reason: '答案不该永远停在同一个位置');
  });

  test('pickSet 不会连续抽到同一套', () {
    var last = PracticePlan.pickSet(_fixed(1));
    for (var k = 0; k < 60; k++) {
      final n = PracticePlan.pickSet(_fixed(k));
      expect(n, isNot(last), reason: '连点两次「练一下」撞同一套，等于没换');
      expect(n, inInclusiveRange(0, 3));
      last = n;
    }
  });

  // ---------------- 页面行为 ----------------

  Future<void> mount(WidgetTester t, {int seed = 3}) async {
    await t.pumpWidget(MaterialApp(
      home: PracticePage(word: target(), setNo: 0, random: _FixedRandom(seed)),
    ));
    await t.pump();
  }

  String wrongOption(WidgetTester t) {
    final texts = t
        .widgetList<Text>(find.byType(Text))
        .map((e) => e.data)
        .whereType<String>();
    return texts.firstWhere((s) => s.startsWith('词') && s != '词0');
  }

  testWidgets('答错：标红后原地恢复，不跳题、不显示答案', (tester) async {
    await mount(tester);

    await tester.tap(find.text(wrongOption(tester)));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('答对了'), findsNothing);

    // 恢复期：题目还在，选项重新可点
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('apple'), findsOneWidget, reason: '题干必须还是同一个词');
    expect(find.text('跳过'), findsOneWidget, reason: '不想做了要有出口');

    // 恢复后能再做，这次做对
    await tester.tap(find.text('词0'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('答对了'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('答对：0.85 秒后自动进下一题，不用点', (tester) async {
    await mount(tester);

    await tester.tap(find.text('词0'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('答对了'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 900));
    // 第 2 步是补全拼写：出现「已给出 N 个」的提示
    expect(find.textContaining('已给出'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('跳过：只跳当前这一种，接着练下一种', (tester) async {
    await mount(tester);
    expect(find.text('apple'), findsOneWidget);

    await tester.tap(find.text('跳过'));
    await tester.pump();
    expect(find.textContaining('已给出'), findsOneWidget,
        reason: '跳过要推进到下一种，而不是结束整条链');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('补全拼写：隐藏输入框收字，填满自动判定', (tester) async {
    await mount(tester);
    await tester.tap(find.text('跳过')); // choice → fill
    await tester.pump();

    // 页面用的种子是 3，这里用同一种子重算一遍，拿到它实际挖的那几个位置
    final blanks =
        PracticePlan.build(target(), setNo: 0, random: _FixedRandom(3))[1].blanks;
    expect(blanks, isNotEmpty);
    // apple 的挖空位置随机构成，这里按 blanks 拼出正确字母
    final typed = [for (final i in blanks) target().en[i]].join();
    await tester.enterText(find.byType(TextField), typed);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('答对了'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('补全拼写：字母格紧凑（5 字母整排不超 200px）', (tester) async {
    await mount(tester);
    await tester.tap(find.text('跳过')); // choice → fill
    await tester.pump();

    final n = target().en.length;
    final first = tester.getRect(find.byKey(const ValueKey('slot0')));
    final last = tester.getRect(find.byKey(ValueKey('slot${n - 1}')));
    final span = last.right - first.left;
    expect(span, lessThan(200), reason: '格子做宽了整词会散成一排方块，认不出是一个词');
    expect(span, greaterThan(120), reason: '太挤会看不清字母');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('全部跳过 → 完成页只有一个「继续」', (tester) async {
    await mount(tester);

    for (var k = 0; k < 4; k++) {
      await tester.tap(find.text('跳过'));
      await tester.pump(const Duration(milliseconds: 30));
    }

    expect(find.text('apple 练完了'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, '继续'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, '换一套再练'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  // ---------------- 连线页 ----------------

  /// 一路跳过到第 4 步（连线），并把这一步预生成的数据取出来对账
  Future<PStep> toLink(WidgetTester t) async {
    await mount(t);
    for (var k = 0; k < 3; k++) {
      await t.tap(find.text('跳过'));
      await t.pump(const Duration(milliseconds: 30));
    }
    final s = PracticePlan.build(target(), setNo: 0, random: _FixedRandom(3))[3];
    expect(s.type, PType.link);
    return s;
  }

  InkWell cell(WidgetTester t, int side, int idx) =>
      t.widget<InkWell>(find.byKey(ValueKey('lk$side-$idx')));

  testWidgets('连线：连对一对，左右两格一起变「已连对」并锁死', (tester) async {
    final s = await toLink(tester);
    final r = s.right.indexOf(0);

    // 连线本身就是这一页在干什么：只要左上角一行题型标签，不再拿卡片解释两行
    expect(find.text('选择配对'), findsOneWidget, reason: '左上角题型标题');
    expect(find.textContaining('把单词和释义连起来'), findsNothing,
        reason: '说明卡已删，别再放回来');

    await tester.tap(find.text(s.left[0]));
    await tester.pump();
    // 点英文就出声（同主功能配对）：不读词，用户就只是「拖方块」
    expect(Voice.lastSaid, s.left[0], reason: '点英文要读这个单词');
    await tester.tap(find.text(s.leftBrief[0]));
    await tester.pump(const Duration(milliseconds: 40));

    // 连对瞬间要变绿：和主功能配对成功同色，直接跳灰会像「格子被禁用」
    expect(tester.widget<Text>(find.text(s.left[0])).style?.color, kGreen,
        reason: '连对瞬间英文变绿');
    expect(tester.widget<Text>(find.text(s.leftBrief[0])).style?.color, kGreen,
        reason: '连对瞬间释义变绿');
    // 纸屑要从这一对的连线中点炸开（同主功能）
    final overlay =
        tester.widget<ConfettiOverlay>(find.byType(ConfettiOverlay));
    expect(overlay.field.length, greaterThan(0), reason: '连对要炸纸屑');
    // 底部给一句话回执
    expect(find.textContaining('✓ ${s.left[0]}'), findsOneWidget,
        reason: '连对后底部要显示「✓ 词 = 释义」');

    // 320ms 后回到「用掉了」的灰，回执 1.4s 后收起
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<Text>(find.text(s.left[0])).style?.color, kMuted,
        reason: '闪完要置灰');
    expect(tester.widget<Text>(find.text(s.leftBrief[0])).style?.color, kMuted,
        reason: '闪完要置灰');
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.textContaining('✓ ${s.left[0]}'), findsNothing,
        reason: '回执 1.4s 后收起，别一直挂着');

    // 只绿左边是 bug：右边那格必须同样锁定，否则用户看不出哪些中文已用掉
    expect(cell(tester, 0, 0).onTap, isNull, reason: '左列连对后不能再点');
    expect(cell(tester, 1, r).onTap, isNull, reason: '右列连对后也要锁');
    // 置灰已经说明「用掉了」，格子里不再加勾
    expect(find.byIcon(Icons.check_rounded), findsNothing,
        reason: '已连对的格子不加勾');

    // 再点一次已经连对的释义，不能判错
    await tester.tap(find.text(s.leftBrief[0]), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.textContaining('答错了'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('连线：先点中文再点英文，一样连得上', (tester) async {
    final s = await toLink(tester);
    final r = s.right.indexOf(1);

    await tester.tap(find.text(s.leftBrief[1]));
    await tester.pump();
    await tester.tap(find.text(s.left[1]));
    await tester.pump(const Duration(milliseconds: 40));

    expect(cell(tester, 0, 1).onTap, isNull);
    expect(cell(tester, 1, r).onTap, isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('连线：连错只标红，已连对的一对不丢；4 对连完自动判对', (tester) async {
    final s = await toLink(tester);

    // 先连对一对
    await tester.tap(find.text(s.left[0]));
    await tester.pump();
    await tester.tap(find.text(s.leftBrief[0]));
    await tester.pump(const Duration(milliseconds: 40));

    // 再故意连错：左 1 去配一个「既不是 0 也不是 1」的释义（那格还没被锁）
    final wrongR = [0, 1, 2, 3]
        .firstWhere((i) => s.right[i] != 0 && s.right[i] != 1);
    await tester.tap(find.text(s.left[1]));
    await tester.pump();
    await tester.tap(find.text(s.leftBrief[s.right[wrongR]]));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.textContaining('答错了'), findsOneWidget);

    // 恢复后：刚连对的那一对还在（不能因为错一次就清零重来）
    await tester.pump(const Duration(milliseconds: 900));
    expect(cell(tester, 0, 0).onTap, isNull, reason: '已连对的一对要保住');
    expect(find.textContaining('答错了'), findsNothing);

    // 剩下 3 对逐个连完（第 1 对已连，跳过）
    for (var i = 1; i < 4; i++) {
      await tester.tap(find.text(s.left[i]));
      await tester.pump();
      await tester.tap(find.text(s.leftBrief[i]));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('答对了'), findsOneWidget, reason: '4 对连完自动判对，不用再点按钮');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('小屏 320×568：连线全连对也不溢出（置灰后行高不变）', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final s = await toLink(tester);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text(s.left[i]));
      await tester.pump();
      await tester.tap(find.text(s.leftBrief[i]));
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull, reason: '第 ${i + 1} 对连上后溢出');
    }
    expect(find.text('答对了'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  // 四种屏宽 × 四套链：每一屏、每一步都不能溢出，且每一步都有出口
  for (final size in const [Size(390, 844), Size(360, 640), Size(320, 568)]) {
    testWidgets('${size.width.toInt()}×${size.height.toInt()}：四套链逐屏走完都不溢出',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (var set = 0; set < 4; set++) {
        await tester.pumpWidget(MaterialApp(
          // 每套都换一个 key：同一个 State 不会重新 initState，
          // 不换 key 的话第二套会沿用第一套的「已练完」状态
          home: PracticePage(key: ValueKey('set$set'), word: target(), setNo: set),
        ));
        await tester.pump();

        for (var step = 0; step < PracticePlan.sets[set].length; step++) {
          expect(tester.takeException(), isNull,
              reason: '第 ${set + 1} 套第 ${step + 1} 步溢出（${size.width}×${size.height}）');
          // 每一步都要有出口：不是「跳过」就是「提交」
          final hasExit = find.text('跳过').evaluate().isNotEmpty ||
              find.text('提交').evaluate().isNotEmpty;
          expect(hasExit, isTrue,
              reason: '第 ${set + 1} 套第 ${step + 1} 步没有出口，用户只能关页面');
          await tester.tap(find.text('跳过'));
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(find.text('apple 练完了'), findsOneWidget);
      }

      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('小屏 320×640：答错恢复后不溢出，跳过按钮仍在屏内', (tester) async {    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await mount(tester);
    await tester.tap(find.text(wrongOption(tester)));
    await tester.pump(const Duration(milliseconds: 60));

    expect(tester.takeException(), isNull, reason: '不能出现 BOTTOM OVERFLOWED');
    final btn = tester.getRect(find.widgetWithText(OutlinedButton, '跳过'));
    expect(btn.bottom, lessThanOrEqualTo(640));

    await tester.pumpWidget(const SizedBox());
  });
}

/// 可复现的随机源：同一个种子拿同一批数字
class _FixedRandom implements Random {
  final int seed;
  int _n = 0;

  _FixedRandom(this.seed);

  @override
  bool nextBool() => nextInt(2) == 1;

  @override
  double nextDouble() => nextInt(1 << 20) / (1 << 20);

  @override
  int nextInt(int max) {
    _n++;
    return (seed * 1103515245 + 12345 + _n * 7919) % max;
  }
}

Random _fixed([int seed = 7]) => _FixedRandom(seed);

Word _w(String en) => Word(
      en: en,
      zh: '测试',
      detail: 'n. 测试',
      phUs: '[a]',
      phUk: '',
      lv: 1,
      cefr: const ['A1'],
      topic: const ['测试'],
    );
