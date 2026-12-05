import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'bank.dart';
import 'pages/session.dart';
import 'ui.dart';

/// 答题页（「练一下 · xxx」单题场景）的截图验证入口。
///
///   flutter run -t lib/session_probe.dart -d windows
///
/// 它会：摆一个拼写题 → 截一张作答前 → 用合成指针事件点「提交」 →
/// 截作答后 → 再等 2.5 秒截一张，确认「答对了」还在、没跳结算页。
/// 输出 design/shots/session-{1,2,3}.png，然后退出。
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WordBank.I.load();
  runApp(const _ProbeApp());
}

final GlobalKey _rootKey = GlobalKey();

/// 取释义最长的一个 A1 词：牌面最难排的那种，排版问题一眼就能看见
Word _pick() {
  final pool = WordBank.I.byLevel[1] ?? WordBank.I.words;
  var best = pool.first;
  for (final w in pool) {
    if (w.detail.length > best.detail.length) best = w;
  }
  return best;
}

class _ProbeApp extends StatelessWidget {
  const _ProbeApp();

  @override
  Widget build(BuildContext context) {
    final w = _pick();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: kTextScale,
        maxScaleFactor: kTextScaleMax,
        child: child!,
      ),
      home: Stack(
        children: [
          RepaintBoundary(
            key: _rootKey,
            // 单题：word_detail 里「练一下这个词」就是这条路径
            child: SessionPage(
              items: [SessionItem(w, QType.spell, true, const [])],
              title: '练一下 · ${w.en}',
            ),
          ),
          const _Shooter(),
        ],
      ),
    );
  }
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

  // 只负责定时截图，不参与画面
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  Future<void> _loop() async {
    final dir = Directory('${Directory.current.path}/design/shots');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    await WidgetsBinding.instance.endOfFrame;

    await _shoot('${dir.path}/session-1.png');

    // 底部大按钮（高 50、下边距 16）的正中
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    await _tap(Offset(size.width / 2, size.height - 41));

    await Future<void>.delayed(const Duration(milliseconds: 500));
    await WidgetsBinding.instance.endOfFrame;
    await _shoot('${dir.path}/session-2.png');

    // 原来 750ms 就跳走了，这里再等 2.5 秒看它是不是还在
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    await WidgetsBinding.instance.endOfFrame;
    await _shoot('${dir.path}/session-3.png');

    stdout.writeln('SESSION PROBE OK -> ${dir.path}/session-{1,2,3}.png');
    exit(0);
  }

  /// 合成一次点击：小米真机不给 adb 注入，桌面这边走框架自己的事件管道
  Future<void> _tap(Offset p) async {
    const id = 99;
    GestureBinding.instance
        .handlePointerEvent(PointerDownEvent(pointer: id, position: p));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    GestureBinding.instance
        .handlePointerEvent(PointerUpEvent(pointer: id, position: p));
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }

  Future<void> _shoot(String path) async {
    final b = _rootKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(data!.buffer.asUint8List());
  }
}
