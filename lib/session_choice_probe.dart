import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'bank.dart';
import 'pages/session.dart';
import 'ui.dart';

/// 选择题版「练一下 · kick」的截图验证入口（竖屏手机框）。
///
///   flutter run -t lib/session_choice_probe.dart -d windows
///
/// 关注点：固定操作区「完成」不能被底部手势条压住。
/// 所以这里用 390×844 的手机框 + `padding.bottom = 26`（手势条）来还原，
/// 输出 design/shots/session-choice-{1,2,3}.png：
///   1 = 作答前  2 = 点对后（含「答对了」）  3 = 2.5 秒后（面板还在）
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WordBank.I.load();
  runApp(const _ProbeApp());
}

final GlobalKey _rootKey = GlobalKey();

const Word _w = Word(
  en: 'kick',
  zh: '踢',
  detail: 'v.踢，踹；开始',
  phUs: '[kɪk]',
  phUk: '',
  lv: 1,
  cefr: ['A1'],
  topic: ['test'],
);

/// 和用户截图同序：正确答案排第三格
const List<String> _opts = ['开始', '街道', '踢', '按钮'];

class _ProbeApp extends StatelessWidget {
  const _ProbeApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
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
                    // 顶部 24 = 状态栏，底部 26 = 三键/手势导航条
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
                        child: const SessionPage(
                          items: [
                            SessionItem(_w, QType.choice, false, _opts),
                          ],
                          title: '练一下 · kick',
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

    await _shoot('${dir.path}/session-choice-1.png');

    // 点正确的那一格（按文字找，不靠固定坐标 —— 布局改了也不会点偏）
    final p = _centerOfText('踢');
    if (p == null) {
      stdout.writeln('PROBE FAIL: 找不到选项「踢」');
      exit(1);
    }
    await _tap(p);

    await Future<void>.delayed(const Duration(milliseconds: 600));
    await WidgetsBinding.instance.endOfFrame;
    await _shoot('${dir.path}/session-choice-2.png');

    await Future<void>.delayed(const Duration(milliseconds: 2500));
    await WidgetsBinding.instance.endOfFrame;
    await _shoot('${dir.path}/session-choice-3.png');

    stdout.writeln('SESSION CHOICE OK -> ${dir.path}/session-choice-{1,2,3}.png');
    exit(0);
  }

  /// 在树上找文字节点，返回它在视图坐标系里的中心点
  Offset? _centerOfText(String text) {
    Offset? found;
    void walk(Element e) {
      if (found != null) return;
      final w = e.widget;
      if (w is Text && w.data == text) {
        final ro = e.renderObject;
        if (ro is RenderBox && ro.hasSize) {
          found = ro.localToGlobal(ro.size.center(Offset.zero));
          return;
        }
      }
      e.visitChildElements(walk);
    }

    final ctx = _rootKey.currentContext;
    if (ctx is! Element) return null;
    ctx.visitChildElements(walk);
    return found;
  }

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
