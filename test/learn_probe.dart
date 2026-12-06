import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_worddeer/audio.dart';
import 'package:app_worddeer/bank.dart';
import 'package:app_worddeer/curriculum.dart';
import 'package:app_worddeer/pages/learn_words.dart';
import 'package:app_worddeer/practice.dart';
import 'package:app_worddeer/pages/level_words.dart';
import 'package:app_worddeer/pages/review.dart';
import 'package:app_worddeer/progress.dart';
import 'package:app_worddeer/ui.dart';

/// 认词页 / 学习页 / 复习页新卡的视觉探针（不是回归测试）。
///
///   flutter test test/learn_probe.dart --update-goldens
///
/// 产物：test/shots/learn-01-level … 05-review。
Future<void> _loadFont() async {
  final bytes = File('C:/Windows/Fonts/Deng.ttf').readAsBytesSync();
  final loader = FontLoader('Probe')
    ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));

  // 等线没有 IPA 音标符号（ˈ ə ʃ ɪ），音标会变成空格；
  // 用 Segoe UI 兜底，截图才看得清音标列到底放不放得下
  for (final f in const ['C:/Windows/Fonts/segoeui.ttf']) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final seg = FontLoader('ProbeIpa')
      ..addFont(
          Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)));
    await seg.load();
    break;
  }

  final emoji = File('C:/Windows/Fonts/seguiemj.ttf');
  if (emoji.existsSync()) {
    final e = FontLoader('ProbeEmoji')
      ..addFont(Future<ByteData>.value(
          ByteData.view(emoji.readAsBytesSync().buffer)));
    await e.load();
  }
  await loader.load();

  for (final p in const [
    'D:/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  ]) {
    final f = File(p);
    if (!f.existsSync()) continue;
    final icons = FontLoader('MaterialIcons')
      ..addFont(
          Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
    await icons.load();
    break;
  }
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme().copyWith(
        textTheme: buildTheme()
            .textTheme
            .apply(fontFamily: 'Probe', fontFamilyFallback: const ['ProbeIpa', 'ProbeEmoji']),
      ),
      home: Scaffold(body: home),
    );

List<Word> _b1Words() {
  final units = Curriculum.I.unitsOf('B1');
  return units.firstWhere((u) => !u.review).words;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFont();
    SharedPreferences.setMockInitialValues({});
    Voice.mute = true;
    await WordBank.I.load();
    await Progress.I.load();
    await Curriculum.I.load();
  });

  testWidgets('认词页：首屏与滑到底', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final words = _b1Words();
    await tester.pumpWidget(_app(LevelWordsPage(
      words: words,
      unitId: 'U21',
      levelName: 'B1 进阶',
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    // 点两行，看勾
    await tester.tap(find.text(words[0].en));
    await tester.tap(find.text(words[1].en));
    await tester.pump();

    await expectLater(
      find.byType(LevelWordsPage),
      matchesGoldenFile('shots/learn-01-level.png'),
    );

    await tester.scrollUntilVisible(
      find.text('开始关卡 →'),
      320,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(LevelWordsPage),
      matchesGoldenFile('shots/learn-02-level-end.png'),
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('学习页：单词 / 完成', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final words = _b1Words();
    await tester.pumpWidget(_app(LearnWordsPage(
      words: words,
      unitId: 'U21',
      levelName: 'B1 进阶',
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    await tester.tap(find.text('继续 →'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续 →'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(LearnWordsPage),
      matchesGoldenFile('shots/learn-03-word.png'),
    );

    // 只剩 1 个词的批次，点一下就到完成页
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(LearnWordsPage(
      words: words.take(1).toList(),
      unitId: 'U21',
      levelName: 'B1 进阶',
    )));
    await tester.pump();
    await tester.tap(find.text('学完这 1 个'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(LearnWordsPage),
      matchesGoldenFile('shots/learn-04-done.png'),
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('小屏 320×568：两个页面都不溢出', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final words = _b1Words();
    await tester.pumpWidget(_app(LevelWordsPage(
      words: words,
      unitId: 'U21',
      levelName: 'B1 进阶',
    )));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(LevelWordsPage),
      matchesGoldenFile('shots/learn-06-small-level.png'),
    );

    await tester.pumpWidget(_app(LearnWordsPage(
      words: words,
      unitId: 'U21',
      levelName: 'B1 进阶',
    )));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(LearnWordsPage),
      matchesGoldenFile('shots/learn-07-small-word.png'),
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('学习页：练一下 → 练习页 → 回到原词', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final words = _b1Words();
    await tester.pumpWidget(_app(LearnWordsPage(
      words: words,
      unitId: 'U21',
      levelName: 'B1 进阶',
    )));
    await tester.pump();
    await tester.tap(find.text('继续 →'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续 →'));
    await tester.pumpAndSettle();

    // 现在是第 3 个词
    final cur = words[2].en;

    // 底部左侧的次级按钮
    await expectLater(
      find.byType(LearnWordsPage),
      matchesGoldenFile('shots/learn-08-with-practice.png'),
    );

    await tester.tap(find.text('练一下'));
    await tester.pumpAndSettle();
    expect(find.byType(PracticePage), findsOneWidget);
    // 练习页的选项是随机抽的，这里只截「回到学习页」那帧；
    // 练习页本身由下面单独一条用例固定随机种子再截，否则 golden 会飘

    // 关掉练习：回到学习页，还是刚才那个词
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(LearnWordsPage), findsOneWidget);
    expect(find.text(cur), findsOneWidget);
    await expectLater(
      find.byType(LearnWordsPage),
      matchesGoldenFile('shots/learn-10-back.png'),
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('练过并答错的词，不会被「继续」顶回明天', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final w = _b1Words().first;
    final now = DateTime.now().millisecondsSinceEpoch;
    // 模拟练习里答错：box 被打回 0，10 分钟后到期
    Progress.I.states[w.en] = CardState(
        box: 0, due: now + 10 * 60 * 1000, seen: 1, wrong: 1, last: now);

    await tester.pumpWidget(_app(LearnWordsPage(
      words: [w],
      unitId: 'U21',
      levelName: 'B1 进阶',
    )));
    await tester.pump();
    await tester.tap(find.text('学完这 1 个'));
    await tester.pumpAndSettle();

    // 档位与到期时间都要留在练习给出的位置上
    expect(Progress.I.states[w.en]!.box, 0);
    expect(Progress.I.states[w.en]!.due, now + 10 * 60 * 1000);

    Progress.I.states.clear();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('复习页：新词卡', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    // 造 12 个到期的词，让待复习卡有数字
    final now = DateTime.now().millisecondsSinceEpoch;
    final all = WordBank.I.words;
    for (var i = 0; i < 12 && i < all.length; i++) {
      Progress.I.states[all[i].en] =
          CardState(box: 1, due: now - 60000, seen: 1, right: 1, last: now);
    }
    Progress.I.todayNew = 3;

    await tester.pumpWidget(_app(const ReviewPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    await expectLater(
      find.byType(ReviewPage),
      matchesGoldenFile('shots/learn-05-review.png'),
    );

    Progress.I.states.clear();
    await tester.pumpWidget(const SizedBox());
  });

  // 练习页的干扰项是随机抽的，必须固定种子，否则每次跑出来的四个选项都不一样
  testWidgets('练习页：固定随机种子', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(PracticePage(
      word: _b1Words()[2],
      setNo: 0,
      random: Random(7),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await expectLater(
      find.byType(PracticePage),
      matchesGoldenFile('shots/learn-09-practice.png'),
    );

    await tester.pumpWidget(const SizedBox());
  });
}
