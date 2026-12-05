import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_worddeer/bank.dart';
import 'package:app_worddeer/pages/session.dart';
import 'package:app_worddeer/progress.dart';

/// 「练一下 · xxx」是单题场景：答完要停在本页，让「答对了」和这个词留在眼前。
///
/// 之前的实现是答对 750ms 后无条件 [_next]：队列只有一道题时直接跳到
/// 「今天又前进了一步」的结算页 —— 那个页面是给一轮复习收尾用的，
/// 练一个词也弹它，用户连答案都来不及看。
void main() {
  const detail = 'n.水池,游泳池,水塘';

  Word word({String en = 'pool', String zh = '水池；游泳池'}) => Word(
        en: en,
        zh: zh,
        detail: detail,
        phUs: '[puːl]',
        phUk: '',
        lv: 1,
        cefr: const ['A2'],
        topic: const ['test'],
      );

  setUp(() {
    Progress.I.states.clear();
  });

  Future<void> mount(WidgetTester t, List<SessionItem> items) async {
    await t.pumpWidget(MaterialApp(
      home: SessionPage(items: items, title: '练一下 · ${items.first.w.en}'),
    ));
    await t.pump();
  }

  testWidgets('单题：答对后停在本页，不跳结算页，「答对了」不消失', (tester) async {
    await mount(tester, [SessionItem(word(), QType.spell, true, const [])]);

    await tester.enterText(find.byType(TextField), 'pool');
    await tester.tap(find.text('提交'));
    await tester.pump();

    expect(find.text('答对了'), findsOneWidget);

    // 原来 750ms 后就翻页了，这里等到 3 秒仍在
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('答对了'), findsOneWidget, reason: '面板要长久显示，不能一闪而过');
    expect(find.text('今天又前进了一步'), findsNothing,
        reason: '单题练完不该弹整轮学习的结算页');

    // 底部按钮收尾回详情页，而不是「继续」
    expect(find.text('完成'), findsOneWidget);
    expect(find.text('继续'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('单题：反馈面板不再重复题干已经有的释义', (tester) async {
    await mount(tester, [SessionItem(word(), QType.spell, true, const [])]);

    await tester.enterText(find.byType(TextField), 'pool');
    await tester.tap(find.text('提交'));
    await tester.pump();

    // 题干卡片（含释义）一份，反馈面板只留单词 + 译文，detail 不再出现第二次
    expect(find.text('水池；游泳池'), findsNWidgets(2));
    expect(find.text(detail), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('多题：答对仍会自动翻到下一题（正常队列节奏没被破坏）', (tester) async {
    await mount(tester, [
      SessionItem(word(en: 'pool', zh: '水池；游泳池'), QType.spell, true, const []),
      SessionItem(word(en: 'dish', zh: '盘子'), QType.spell, true, const []),
    ]);

    await tester.enterText(find.byType(TextField), 'pool');
    await tester.tap(find.text('提交'));
    await tester.pump();
    expect(find.text('答对了'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('2/2'), findsOneWidget, reason: '队列里还有题，答对后照常推进');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('小屏（320×640）单题：答完不溢出，底部按钮仍在屏内', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await mount(tester, [
      SessionItem(word(), QType.choice, true,
          const ['水池；游泳池', '盘子', '街道', '按钮']),
    ]);

    await tester.tap(find.text('水池；游泳池'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull, reason: '不能出现 BOTTOM OVERFLOWED');
    expect(find.text('答对了'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);

    final btn = tester.getRect(find.widgetWithText(ElevatedButton, '完成'));
    expect(btn.bottom, lessThanOrEqualTo(640),
        reason: '「完成」不能被挤出屏幕（以前它贴着底边，被手势条压住）');
    expect(btn.bottom, lessThanOrEqualTo(640 - 22),
        reason: '固定操作区自己还要留 22 的呼吸位');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('底部安全区：手势条高度要加在「完成」下面，而不是盖住它', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    // 真机全面屏底部手势条约 24~34
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);

    await mount(tester, [
      SessionItem(word(), QType.choice, true,
          const ['水池；游泳池', '盘子', '街道', '按钮']),
    ]);

    await tester.tap(find.text('水池；游泳池'));
    await tester.pumpAndSettle();

    final btn = tester.getRect(find.widgetWithText(ElevatedButton, '完成'));
    expect(btn.bottom, lessThanOrEqualTo(844 - 34),
        reason: 'SafeArea 没生效的话按钮会压在手势条下面');

    await tester.pumpWidget(const SizedBox());
  });
}
