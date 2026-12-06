import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_worddeer/bank.dart';
import 'package:app_worddeer/breath_node.dart';
import 'package:app_worddeer/curriculum.dart';
import 'package:app_worddeer/entitlement.dart';
import 'package:app_worddeer/pages/home.dart';
import 'package:app_worddeer/progress.dart';
import 'package:app_worddeer/ui.dart';

/// 当前关「呼吸」的视觉留档（不是回归测试）。
///
/// 测试环境里动画不跑（[kInWidgetTest]），所以这里不去截动画的某一帧 ——
/// 那必然拍到静态帧，还依赖 pump 的毫秒数，golden 一改就漂。
/// 改成把呼吸进度 u 直接喂给 [BreathRing]，收 / 中 / 张三档稳定可复现。
///
///   flutter test test/breath_probe.dart --update-goldens
///
/// 产物：test/shots/breath-ring-01..03.png（收 → 中 → 张）、breath-home.png
Future<void> _loadFont() async {
  final bytes = File('C:/Windows/Fonts/Deng.ttf').readAsBytesSync();
  // 同时注册成 Roboto：首页里大量 Text 用裸 TextStyle，不带 family，
  // 走的是默认字体族 —— 只注册 'Probe' 的话中文全是方框
  for (final family in const ['Probe', 'Roboto']) {
    final loader = FontLoader(family)
      ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme().copyWith(
        textTheme: buildTheme()
            .textTheme
            .apply(fontFamily: 'Probe', fontFamilyFallback: const ['Roboto']),
      ),
      home: home,
    );

/// 单独一个节点：外圈 + 内圈，背景用首页的底色
Widget _node(double u) => Scaffold(
      backgroundColor: kBg,
      body: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            BreathRing(size: 56, u: u),
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [kPrimary, kPrimaryDeep],
                ),
              ),
              child: const Text('U21',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
            ),
          ],
        ),
      ),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFont();
    SharedPreferences.setMockInitialValues({});
    await WordBank.I.load();
    await Progress.I.load();
    await Curriculum.I.load();
    Ent.I.ent = const Entitlement();
  });

  testWidgets('外圈三相位：收 / 中 / 张', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    const shots = [0.0, .5, 1.0];
    for (var i = 0; i < shots.length; i++) {
      await tester.pumpWidget(_app(_node(shots[i])));
      await tester.pump();
      await expectLater(
        find.byType(BreathRing),
        matchesGoldenFile('shots/breath-ring-0${i + 1}.png'),
      );
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('首页当前关布局（静态帧）', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(const Scaffold(body: HomePage())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    await expectLater(
      find.byType(HomePage),
      matchesGoldenFile('shots/breath-home.png'),
    );

    await tester.pumpWidget(const SizedBox());
  });
}
