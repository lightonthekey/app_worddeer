import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'pages/login.dart';
import 'ui.dart';

/// 注册页截图验证入口（390×844 手机框，底部按 26 的手势条还原）。
///
///   flutter run -t lib/login_probe.dart -d windows
///
/// 输出 design/shots/login-register.png：检查协议勾选行、昵称计数器不溢出、不换行错乱。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _ProbeApp());
}

final GlobalKey _rootKey = GlobalKey();

class _ProbeApp extends StatelessWidget {
  const _ProbeApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Stack(
        children: [
          ColoredBox(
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
                      child: const Scaffold(body: LoginPage()),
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
    await WidgetsBinding.instance.endOfFrame;
    final p = _centerOfText('没有账号？注册一个');
    if (p == null) {
      stdout.writeln('PROBE FAIL: 找不到注册切换按钮');
      exit(1);
    }
    await _tap(p);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await WidgetsBinding.instance.endOfFrame;

    final dir = Directory('${Directory.current.path}/design/shots');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final b = _rootKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final path = '${dir.path}/login-register.png';
    File(path).writeAsBytesSync(data!.buffer.asUint8List());
    stdout.writeln('LOGIN PROBE OK -> $path');
    exit(0);
  }

  Offset? _centerOfText(String text) {
    Offset? found;
    void walk(Element e) {
      if (found != null) return;
      if (e.widget is Text && (e.widget as Text).data == text) {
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
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}
