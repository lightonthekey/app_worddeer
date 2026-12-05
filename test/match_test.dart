import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_worddeer/app_settings.dart';
import 'package:app_worddeer/bank.dart';
import 'package:app_worddeer/pages/match.dart';

import 'package:app_worddeer/confetti.dart';
import 'package:app_worddeer/ui.dart';

Word _w(int i) => Word(
      en: 'w$i',
      zh: '词$i',
      detail: 'n.词$i, 释义$i',
      phUs: '[w$i]',
      phUk: '',
      lv: 1,
      cefr: const [],
      topic: const [],
    );

const ok50 = Color(0xFFEAF9EF);
const bad50 = Color(0xFFFCECEC);

/// 收尾置灰的卡（和 lib 里的 _cardBox 保持一致；走主题中性阶 k1）
Color get doneBg => kN1;

/// 某一格现在是哪个词（返回序号，空格返回 -1）
int _slotWord(WidgetTester t, bool en, int slot) {
  for (var k = 0; k < 40; k++) {
    final f = find.descendant(
      of: find.byKey(ValueKey('${en ? 'en' : 'zh'}$slot')),
      matching: find.text(en ? 'w$k' : '词$k'),
    );
    if (f.evaluate().isNotEmpty) return k;
  }
  return -1;
}

List<int> _column(WidgetTester t, bool en) =>
    [for (var i = 0; i < kPairs; i++) _slotWord(t, en, i)];

/// 某一格卡的底色（白=普通、绿=配对成功、红=配错）
Color? _slotBg(WidgetTester t, bool en, int slot) {
  final f = find.descendant(
    of: find.byKey(ValueKey('${en ? 'en' : 'zh'}$slot')),
    matching: find.byType(AnimatedContainer),
  );
  if (f.evaluate().isEmpty) return null;
  final d = t.widget<AnimatedContainer>(f.first).decoration as BoxDecoration?;
  return d?.color;
}

/// 巩固台里按位置排列的英文（左→右）
List<String> _shelfWords(WidgetTester t) => t
    .widgetList<Text>(find.descendant(
      of: find.byKey(const ValueKey('shelf')),
      matching: find.byType(Text),
    ))
    .map((w) => w.data ?? '')
    .where((s) => s.startsWith('w'))
    .toList();

Future<void> _mount(WidgetTester t, {int n = 10, MatchScene? scene, String? title}) async {
  await t.pumpWidget(MaterialApp(
    home: MatchPage(
      words: List.generate(n, _w),
      title: title ?? 'U3 学习关',
      scene: scene ?? MatchScene.level,
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 60));
}

/// 点一对能配上的卡；[settle] 是配对后要等的时长（默认走完整条时间轴）
Future<int> _playOne(WidgetTester t, {int settle = 1100}) async {
  var ei = -1;
  var zi = -1;
  for (var i = 0; i < kPairs && ei < 0; i++) {
    final w = _slotWord(t, true, i);
    if (w < 0) continue;
    // 已经配对（绿/置灰）的卡不能再点，换一对
    final bg = _slotBg(t, true, i);
    if (bg == ok50 || bg == doneBg) continue;
    for (var j = 0; j < kPairs; j++) {
      if (_slotBg(t, false, j) == ok50) continue;
      if (_slotWord(t, false, j) == w) {
        ei = i;
        zi = j;
        break;
      }
    }
  }
  expect(ei, greaterThanOrEqualTo(0), reason: '桌上该有一对能配上的卡');
  final word = _slotWord(t, true, ei);

  await t.tap(find.descendant(
    of: find.byKey(ValueKey('en$ei')),
    matching: find.text('w$word'),
  ));
  await t.pump();
  await t.tap(find.descendant(
    of: find.byKey(ValueKey('zh$zi')),
    matching: find.text('词$word'),
  ));
  await t.pump();
  await t.pump(Duration(milliseconds: settle));
  // 巩固台跟拍靠帧推进，补几帧让它滚到底
  for (var k = 0; k < 10; k++) {
    await t.pump(const Duration(milliseconds: 60));
  }
  return word;
}

void main() {
  testWidgets('首屏：4 行 8 张卡，巩固台空着', (tester) async {
    await _mount(tester);

    for (var i = 0; i < kPairs; i++) {
      expect(find.byKey(ValueKey('en$i')), findsOneWidget);
      expect(find.byKey(ValueKey('zh$i')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('en4')), findsNothing,
        reason: '棋盘只有 4 行');

    // 4 张英文 + 4 张中文
    expect(_column(tester, true).where((w) => w >= 0).length, kPairs);
    expect(_column(tester, false).where((w) => w >= 0).length, kPairs);

    expect(find.text('巩固台'), findsOneWidget, reason: '空态第一张背景卡上印台子名字');
    expect(_shelfWords(tester), isEmpty);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('中文卡保留释义：detail 显示在中文下面', (tester) async {
    await _mount(tester);
    expect(find.textContaining('n.词'), findsWidgets,
        reason: '中文卡副行应该是 w.detail');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('配对正确：变绿 → 飞进巩固台 → 英文原位补新词', (tester) async {
    await _mount(tester);

    final e0 = _slotWord(tester, true, 0);
    var zi = -1;
    for (var j = 0; j < kPairs; j++) {
      if (_slotWord(tester, false, j) == e0) {
        zi = j;
        break;
      }
    }
    expect(zi, greaterThanOrEqualTo(0));

    final enBefore = _column(tester, true);

    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('en0')),
      matching: find.text('w$e0'),
    ));
    await tester.pump();
    await tester.tap(find.descendant(
      of: find.byKey(ValueKey('zh$zi')),
      matching: find.text('词$e0'),
    ));
    await tester.pump();

    // 判定后（140ms）两张卡变绿
    await tester.pump(const Duration(milliseconds: 200));
    expect(_slotBg(tester, true, 0), ok50, reason: '英文卡该变绿');
    expect(_slotBg(tester, false, zi), ok50, reason: '中文卡该变绿');

    // 再等飞行 + 落位（480 + 340）走完
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump();

    // 巩固台里有这个词，台子名字也让位给了词
    expect(_shelfWords(tester), ['w$e0']);
    expect(find.text('巩固台'), findsNothing);

    // 英文列位置固定：第 0 格换成了新词，其余 3 格原地不动
    expect(_slotWord(tester, true, 0), isNot(e0));
    for (var i = 1; i < kPairs; i++) {
      expect(_slotWord(tester, true, i), enBefore[i],
          reason: '英文列第 $i 行不该动');
    }

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('判错：只红一下，卡不回退也不换位', (tester) async {
    await _mount(tester);

    final e0 = _slotWord(tester, true, 0);
    var zi = -1;
    for (var j = 0; j < kPairs; j++) {
      if (_slotWord(tester, false, j) != e0) {
        zi = j;
        break;
      }
    }

    final enBefore = _column(tester, true);
    final zhBefore = _column(tester, false);

    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('en0')),
      matching: find.text('w$e0'),
    ));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('zh$zi')));
    await tester.pump();

    await tester.pump(const Duration(milliseconds: 200));
    expect(_slotBg(tester, true, 0), bad50);
    expect(_slotBg(tester, false, zi), bad50);

    // 恢复
    await tester.pump(const Duration(milliseconds: 600));
    expect(_slotBg(tester, true, 0), Colors.white);
    expect(_column(tester, true), enBefore, reason: '配错不该换牌');
    expect(_column(tester, false), zhBefore);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('流畅度：判定完立刻能配下一组，直接连对 2', (tester) async {
    await _mount(tester);

    // 第一对（只等判定，不等它落地）
    await _playOne(tester, settle: 200);

    // 立刻配第二对（此刻上一对还在飞）
    await _playOne(tester, settle: 200);
    expect(find.text('连对 2！'), findsOneWidget,
        reason: '上一组的动画没走完也应该能接着配');

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('巩固台不丢词：一关的词全留着，自动跟到最右', (tester) async {
    await _mount(tester, n: 12);

    final got = <int>[];
    for (var k = 0; k < 5; k++) {
      got.add(await _playOne(tester, settle: 900));
    }

    // 自动跟到最右：一屏 3 个整格，左边再露出前一格的一小条
    // （露出 1/5 是刻意的，让用户知道这排能往左滑）
    final seen = _shelfWords(tester);
    expect(seen.sublist(seen.length - 3),
        ['w${got[2]}', 'w${got[3]}', 'w${got[4]}'],
        reason: '新词落位后轨道该跟到最右');
    expect(seen.length, greaterThanOrEqualTo(4),
        reason: '左边缘要露出前一格的一点，否则看着像静态表格');

    // 往回拖：最早那个还在（没被挤掉），只是滑到视口外了
    await tester.drag(
        find.byKey(const ValueKey('shelf')), const Offset(400, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_shelfWords(tester).first, 'w${got[0]}',
        reason: '往回滑应该还能看到第一个');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('最后 4 对原地置灰，不消失也不补位', (tester) async {
    await _mount(tester, n: 8); // 8 词 = 8 次配对，最后一次屏正好是「最后 4 对」

    for (var k = 0; k < 8; k++) {
      await _playOne(tester, settle: 900);
    }

    // 8 张卡全留在原位，而且是灰的
    for (var i = 0; i < kPairs; i++) {
      expect(_slotWord(tester, true, i), greaterThanOrEqualTo(0),
          reason: '第 $i 行英文不该消失');
      expect(_slotWord(tester, false, i), greaterThanOrEqualTo(0),
          reason: '第 $i 行中文不该消失');
      expect(_slotBg(tester, true, i), doneBg, reason: '第 $i 行英文该置灰');
      expect(_slotBg(tester, false, i), doneBg, reason: '第 $i 行中文该置灰');
    }

    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('本关完成'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('中文列每次配对后都重排，且不会出现「同一行左右同词」', (tester) async {
    await _mount(tester, n: 16);

    var changed = 0;
    List<int> prev = _column(tester, false);
    for (var k = 0; k < 4; k++) {
      await _playOne(tester, settle: 1200);
      final now = _column(tester, false);
      // 不变式：没有任何一行左右是同一个词
      final en = _column(tester, true);
      for (var i = 0; i < kPairs; i++) {
        if (en[i] >= 0 && now[i] >= 0) {
          expect(now[i], isNot(en[i]), reason: '第 $i 行左右成了同一对');
        }
      }
      if (now.join(',') != prev.join(',')) changed++;
      prev = now;
    }
    expect(changed, greaterThanOrEqualTo(2), reason: '中文列该被打乱，不能固定');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('整局能打完并出结算', (tester) async {
    await _mount(tester, n: 10);

    for (var k = 0; k < 10; k++) {
      await _playOne(tester, settle: 1100);
      if (find.text('本关完成').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('本关完成'), findsOneWidget);
    expect(find.textContaining('一次全对'), findsOneWidget,
        reason: '结算只在底部留一行成绩');
    // 弹层彻底不做了
    expect(find.text('再来一局'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('结算动画放完自动退回上一页，不用手动点', (tester) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await Navigator.of(c).push<bool>(MaterialPageRoute(
                  builder: (_) => MatchPage(
                    words: List.generate(4, _w),
                    title: 'U1 学习关',
                    scene: MatchScene.level,
                  ),
                ));
              },
              child: const Text('开始'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();

    for (var k = 0; k < 4; k++) {
      await _playOne(tester, settle: 900);
    }

    // 收尾动画期间还留在牌桌上，能看到「本关完成」
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('本关完成'), findsOneWidget);

    // 1.6s 之后自己退回，并把「通关」回传给上一页
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.text('开始'), findsOneWidget, reason: '应自动退回主界面');
    expect(result, isTrue, reason: '退回时要带上通关结果');
  });

  testWidgets('主题场景：玩法一致，结算文案是「主题完成」', (tester) async {
    await _mount(tester, n: 6, scene: MatchScene.theme);

    for (var k = 0; k < 6; k++) {
      await _playOne(tester, settle: 1100);
      if (find.text('主题完成').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('主题完成'), findsOneWidget);
    expect(find.textContaining('一次全对'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('词数不是 4 的倍数（13 词）也能打完', (tester) async {
    await _mount(tester, n: 13);

    for (var k = 0; k < 13; k++) {
      await _playOne(tester, settle: 1100);
      if (find.text('本关完成').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('本关完成'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // 回归：释义特别长时，卡片曾经因为"量出来两行、实际排三行"被判溢出（红黑条纹）。
  // 现在卡片高度由内容自己撑开，副文字最多两行 + 省略号。
  testWidgets('长释义：卡片不溢出，副文字最多两行', (tester) async {
    await tester.binding.setSurfaceSize(const Size(414, 736));
    const longDetail =
        'v.咬, 咬伤, 咬钩, 开始产生不良影响 n.咬的动作, 咬合方式, 一小口食物, 少量食物, 咬伤, 浓郁风味, 刺骨的寒冷, 效力, 咬钩';
    await tester.pumpWidget(MaterialApp(
      home: MatchPage(
        words: [
          for (var i = 0; i < 8; i++)
            Word(
              en: 'bite$i',
              zh: '咬$i',
              detail: longDetail,
              phUs: '[baɪt]',
              phUk: '',
              lv: 1,
              cefr: const [],
              topic: const [],
            ),
        ],
        title: 'U1 学习关',
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    expect(tester.takeException(), isNull, reason: '长释义不该把卡片撑破');

    final subs = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').startsWith('v.咬'));
    expect(subs, isNotEmpty);
    for (final t in subs) {
      expect(t.maxLines, isNotNull);
      expect(t.maxLines!, lessThanOrEqualTo(2), reason: '释义最多两行，第三行用省略号');
    }

    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('小屏（320×568）不溢出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    await _mount(tester, n: 12);

    expect(tester.takeException(), isNull, reason: '小屏首屏不该 overflow');

    await _playOne(tester, settle: 1200);
    expect(tester.takeException(), isNull, reason: '巩固台有词后也不该 overflow');

    await _playOne(tester, settle: 1200);
    await _playOne(tester, settle: 1200);
    await _playOne(tester, settle: 1400);
    expect(tester.takeException(), isNull, reason: '巩固台满 3 个左移时不该 overflow');

    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });

  test('纸屑：中点炸开后能全部散尽', () {
    final f = ConfettiField(seed: 1);
    f.burstAt(const Offset(100, 100), n: 14);
    expect(f.length, 14);
    f.advanceFrames(600);
    expect(f.length, 0);
  });

  testWidgets('巩固台：词满 3 个以上时，左边缘要露出前一格的一小条', (tester) async {
    await _mount(tester, n: 12);

    final got = <int>[];
    for (var k = 0; k < 4; k++) {
      got.add(await _playOne(tester, settle: 900));
    }
    // 跟拍滚动可能补滚一次（懒加载的 maxScrollExtent 是估算值），等它停稳
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    final shelf = tester.getRect(find.byKey(const ValueKey('shelf')));
    // 台子内壁：Container 的 padding 是 6
    final innerLeft = shelf.left + 6;
    // 能滑时的槽宽：内宽扣掉 3 个 gap，按 3.2 格摊
    final slotW = (shelf.width - 12 - 18) / 3.2;

    // 第 1 个词被推到视口左边外面，只露一截 —— 这就是"能往左滑"的暗示
    final first = tester.getRect(find.text('w${got[0]}'));
    expect(first.left, lessThan(innerLeft),
        reason: '左边缘该露出前一格的一部分，否则看着像静态表格');
    // 露出的宽度是槽宽的一小截（设计上 1/5；滚动到位有空隙，留宽容差）
    expect(innerLeft - first.left, greaterThan(slotW * .08),
        reason: '至少要露出一点，才看得出能往左滑');
    expect(innerLeft - first.left, lessThan(slotW * .45),
        reason: '不能露出大半格，那样前排就残缺了');

    // 后 3 个是完整可见的，右端齐平
    final last = tester.getRect(find.text('w${got[3]}'));
    expect(last.right, lessThanOrEqualTo(shelf.right + 1));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('牌面字体读设置：改字号/字重，卡片（含中文卡）立刻跟着变', (tester) async {
    // 没有 mock 的 prefs 会让 getInstance 卡在平台通道上（testWidgets 里不会自己回包）
    SharedPreferences.setMockInitialValues({});
    await AppSettings.I.resetGameType();
    await _mount(tester);

    // 卡里第 0 个 Text 是主文字（单词/词），第 1 个是音标/释义
    // 中文列的词是打乱的，不能按内容找，只能按顺序取
    Text cardText(bool en, [int i = 0]) => tester
        .widgetList<Text>(find.descendant(
          of: find.byKey(ValueKey(en ? 'en0' : 'zh0')),
          matching: find.byType(Text),
        ))
        .elementAt(i);

    expect(cardText(true).style!.fontSize, AppSettings.kDefEnSize);
    expect(cardText(true).style!.fontWeight, FontWeight.w500);
    expect(cardText(false).style!.fontSize, AppSettings.kDefZhSize);

    await AppSettings.I.setGameType(
      enSize: 22,
      zhSize: 20,
      phSize: 14,
      deSize: 13,
      mainWeight: 700,
      subWeight: 600,
    );
    await tester.pump();

    // 不退出重进也要立刻变：MatchPage 监听了 AppSettings
    expect(cardText(true).style!.fontSize, 22);
    expect(cardText(true).style!.fontWeight, FontWeight.w700);
    expect(cardText(false).style!.fontSize, 20);
    expect(cardText(false).style!.fontWeight, FontWeight.w700);

    // 音标 / 释义用的是另一组字号
    expect(cardText(true, 1).style!.fontSize, 14);
    expect(cardText(true, 1).style!.fontWeight, FontWeight.w600);
    expect(cardText(false, 1).style!.fontSize, 13);

    await AppSettings.I.resetGameType();
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
  });
}
