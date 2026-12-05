import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'app_settings.dart';
import 'bank.dart';
import 'curriculum.dart';
import 'pages/match.dart';
import 'pages/settings.dart';
import 'ui.dart';

/// 「游戏页字体」临时调节项的截图验证入口。
///
///   flutter run -t lib/typo_probe.dart -d windows
///
/// 先把 AppSettings 调成一组偏大的值（单词 22/w600、音标 14/w500），再看两件事：
///   1. 设置页那一块长什么样（滚动到字体区）；design/shots/typo-settings.png
///   2. 牌面放大后棋盘还放不放得下（放不下会滚动，不能出红色溢出）；
///      design/shots/typo-match.png
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WordBank.I.load();
  await AppSettings.I.setGameType(
    enSize: 22,
    zhSize: 20,
    phSize: 14,
    deSize: 13,
    mainWeight: 600,
    subWeight: 500,
  );
  runApp(const _ProbeApp());
}

final GlobalKey _rootKey = GlobalKey();
final ValueNotifier<int> _page = ValueNotifier<int>(0);

class _ProbeApp extends StatelessWidget {
  const _ProbeApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: const Color(0xFF8D939E),
              child: Center(
                child: SizedBox(
                  width: 390,
                  height: 844,
                  child: MediaQuery(
                    data: const MediaQueryData(
                      size: Size(390, 844),
                      devicePixelRatio: 2,
                      padding: EdgeInsets.only(top: 24, bottom: 26),
                      viewPadding: EdgeInsets.only(top: 24, bottom: 26),
                    ),
                    child: MediaQuery.withClampedTextScaling(
                      minScaleFactor: kTextScale,
                      maxScaleFactor: kTextScaleMax,
                      child: RepaintBoundary(
                        key: _rootKey,
                        child: ValueListenableBuilder<int>(
                          valueListenable: _page,
                          builder: (context, v, _) =>
                              v == 0 ? const SettingsPage() : _match(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const _Shooter(),
        ],
      ),
    );
  }
}

Widget _match() {
  final words = Curriculum.I.unitsOf('A1').first.words;
  return MatchPage(
    words: words,
    title: 'U1 学习关',
    subtitle: 'A1 · 5 对 5 配对',
  );
}

class _Shooter extends StatefulWidget {
  const _Shooter();
  @override
  State<_Shooter> createState() => _ShooterState();
}

class _ShooterState extends State<_Shooter> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loop());
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  Future<void> _loop() async {
    final dir = Directory('${Directory.current.path}/design/shots');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    await WidgetsBinding.instance.endOfFrame;

    // 滚动到「游戏页字体」那一块
    _scrollTo(590);
    await Future<void>.delayed(const Duration(milliseconds: 260));
    await WidgetsBinding.instance.endOfFrame;
    await _shoot('${dir.path}/typo-settings.png');

    // 换到配对棋盘，看放大后的牌面
    _page.value = 1;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await WidgetsBinding.instance.endOfFrame;
    await _shoot('${dir.path}/typo-match.png');

    stdout.writeln('TYPO PROBE OK -> ${dir.path}/typo-{settings,match}.png');
    exit(0);
  }

  /// 找到页面里那个 ListView 的滚动位置并跳过去
  void _scrollTo(double y) {
    ScrollableState? found;
    void walk(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        found = e.state as ScrollableState;
        return;
      }
      e.visitChildElements(walk);
    }

    final ctx = _rootKey.currentContext;
    if (ctx is Element) ctx.visitChildElements(walk);
    found?.position.jumpTo(y);
  }

  Future<void> _shoot(String path) async {
    final b =
        _rootKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(data!.buffer.asUint8List());
  }
}
