import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_worddeer/bank.dart';
import 'package:app_worddeer/curriculum.dart';
import 'package:app_worddeer/entitlement.dart';
import 'package:app_worddeer/pages/home.dart';
import 'package:app_worddeer/progress.dart';
import 'package:app_worddeer/ui.dart';

/// 首页当前关「呼吸」的四帧对照（不是回归测试）。
///
/// 注意：这个探针需要动画真的跑，跑之前把 `lib/ui.dart` 里的
/// `kInWidgetTest` 临时改成 `false`，跑完改回来 —— 否则截到的是静态帧。
///
///   flutter test test/breath_probe.dart --update-goldens
///
/// 产物：test/shots/breath-01..04.png（收 → 张 → 收）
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

Widget _app() => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme().copyWith(
        textTheme: buildTheme()
            .textTheme
            .apply(fontFamily: 'Probe', fontFamilyFallback: const ['Roboto']),
      ),
      home: const Scaffold(body: HomePage()),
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

  testWidgets('当前关呼吸四帧', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    // 周期 3200ms（0 → 1），来回一次 6400ms
    const shots = [
      (1, 0), // 收
      (2, 3200), // 张到最大
      (3, 3200), // 回到收
      (4, 1600), // 又半张
    ];

    for (final (i, gap) in shots) {
      if (gap > 0) await tester.pump(Duration(milliseconds: gap));
      await expectLater(
        find.byType(HomePage),
        matchesGoldenFile('shots/breath-0$i.png'),
      );
    }
  });
}
