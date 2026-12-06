import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ui.dart';

/// 当前关的「呼吸节点」：外圈 5 段虚线随呼吸放大 / 收拢，内圈文字轮换 4 种动画。
///
/// 参数与 `design/breath.html` 的默认配置一一对应，改那边记得同步这里。
/// 外圈刻意做成虚线而不是实线：虚线才让「缝隙在张开」读得出来，
/// 实线圈只能靠变粗 / 变淡表达呼吸，放在 56dp 的小节点上几乎看不出来。
class BreathNode extends StatefulWidget {
  const BreathNode({
    super.key,
    required this.size,
    required this.tokens,
    required this.gradient,
    required this.textStyle,
  });

  /// 节点直径（外圈会画到 [size] * 1.6 的框里，超出部分不参与布局）
  final double size;

  /// 内圈依次轮换的文字，至少 2 个才有「换字」可言
  final List<String> tokens;

  final Gradient gradient;
  final TextStyle textStyle;

  @override
  State<BreathNode> createState() => _BreathNodeState();
}

class _BreathNodeState extends State<BreathNode>
    with SingleTickerProviderStateMixin {
  /// 一个完整呼吸 3.2s 单向跑完（吸 1.6 + 呼 1.6），
  /// 用 repeat 而不是 repeat(reverse)，底部才有和顶点对称的停顿。
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  int _token = 0;
  double _lastU = 0;

  @override
  void initState() {
    super.initState();
    if (!kInWidgetTest) {
      _c.addListener(_onTick);
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onTick);
    _c.dispose();
    super.dispose();
  }

  /// 到顶点（张满）时换一次字，和「一次呼吸换一个词」的节奏对齐
  void _onTick() {
    final u = _breathU(_c.value);
    if (_lastU < .985 && u >= .985) {
      setState(() => _token = (_token + 1) % widget.tokens.length);
    }
    _lastU = u;
  }

  @override
  Widget build(BuildContext context) {
    final ring = widget.size * 1.62;

    return SizedBox.expand(
      child: OverflowBox(
        maxWidth: ring,
        maxHeight: ring,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final u = kInWidgetTest ? 0.0 : _breathU(_c.value);
            return SizedBox(
              width: ring,
              height: ring,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  BreathRing(size: widget.size, u: u),
                  Container(
                    width: widget.size,
                    height: widget.size,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: widget.gradient,
                      // 只有柔光，没有向下偏移的实心影 —— 那层影会把视觉圆心
                      // 压低 2px，看起来就像外圈歪了
                      boxShadow: [
                        BoxShadow(
                          color: ta(kPrimaryDeep, (0x8C - 0x3F * u).round()),
                          blurRadius: 26 + 14 * u,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: FxText(
                      text: widget.tokens[_token],
                      style: widget.textStyle,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 外圈：5 段等分圆弧。段长钉死在「小圈」时的长度，
/// 圈涨大后多出来的周长全变成缝 —— 呼吸感来自缝隙变宽，而不是段变长。
///
/// 单独成 widget 是为了让视觉探针能在**固定相位**截图：
/// 测试环境里动画不跑（见 [kInWidgetTest]），抓不到中间态，
/// 只能把 u 直接喂进来才拍得到「收到最小 / 张到最大」的对照图。
class BreathRing extends StatelessWidget {
  const BreathRing({super.key, required this.size, required this.u});

  /// 节点直径（外圈画到 size * 1.62 的框里）
  final double size;

  /// 0 = 收到最小，1 = 张到最大
  final double u;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.62,
      height: size * 1.62,
      child: CustomPaint(painter: _RingPainter(u: u, nodeSize: size)),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.u, required this.nodeSize});

  /// 0 = 收到最小，1 = 张到最大
  final double u;

  /// 节点直径。画布比节点大一圈（留给张满时的外圈），
  /// 半径要按**节点**算，不能按画布算，否则圈会大一倍还溢出画布。
  final double nodeSize;

  @override
  void paint(Canvas canvas, Size size) {
    final base = nodeSize / 2;
    final r = base * (BreathSpec.sMin + (BreathSpec.sMax - BreathSpec.sMin) * u);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = BreathSpec.stroke
      ..strokeCap = StrokeCap.round
      ..color = ta(_ringColor,
          (255 * (1 - (1 - BreathSpec.fade) * u)).round());

    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: r);
    final cLen = 2 * math.pi * r;
    final unit = cLen / BreathSpec.seg;

    // 段长 = 小圈时的「段」，之后不再变
    final rMin = base * BreathSpec.sMin;
    final dash = math.min(
      (2 * math.pi * rMin / BreathSpec.seg) * (1 - BreathSpec.gapMin),
      unit * .9,
    );
    final sweep = dash / cLen * 2 * math.pi;
    final step = 2 * math.pi / BreathSpec.seg;

    // 段中心固定在 3/6/9/12 点方向：呼吸时只有缝在张合，整圈不会打转
    for (var i = 0; i < BreathSpec.seg; i++) {
      canvas.drawArc(rect, i * step - sweep / 2, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.u != u || old.nodeSize != nodeSize;
}

/// 外圈灰阶：和「未完成关」的边框同一系，浅到不抢内圈
Color get _ringColor => Color.lerp(kBg, kInk, .18)!;

/// 呼吸参数，与 `design/breath.html` 面板里的默认值对应
class BreathSpec {
  const BreathSpec._();

  static const double period = 3.2;
  static const double hold = .18;
  static const double ratio = 2.6;
  static const double sMin = 1.14;
  static const double sMax = 1.55;
  static const int seg = 5;
  static const double stroke = 5;
  static const double gapMin = .22;
  static const double fade = .55;
}

// ---------------------------------------------------------------- 速度 → 半径

const int _kN = 200;

/// 「速度随半径线性下降」积分成的时间表：t = ∫ du / v(u)。
/// 用表而不是公式，是因为反解 u(t) 没有初等表达，查表 + 二分足够稳。
final List<double> _lut = () {
  final ts = <double>[0];
  var t = 0.0;
  for (var i = 1; i <= _kN; i++) {
    final u = (i - .5) / _kN;
    final v = 1 - (1 - 1 / BreathSpec.ratio) * math.pow(u, 1.25);
    t += (1 / _kN) / v;
    ts.add(t);
  }
  return ts;
}();

/// 呼吸进度：吸气正着走、呼气倒着走，两端各留 [BreathSpec.hold] 的停顿
double _breathU(double v) {
  const half = BreathSpec.period / 2;
  const move = half - BreathSpec.hold;
  final q = v * BreathSpec.period;
  if (q < half) return _uOf(math.min(q, move) / move);
  return _uOf(1 - math.min(q - half, move) / move);
}

double _uOf(double frac) {
  final target = frac.clamp(0.0, 1.0) * _lut.last;
  var lo = 0, hi = _kN;
  while (hi - lo > 1) {
    final mid = (lo + hi) >> 1;
    if (_lut[mid] < target) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  final span = _lut[hi] - _lut[lo];
  return (lo + (target - _lut[lo]) / (span == 0 ? 1 : span)) / _kN;
}

// ---------------------------------------------------------------- 换字动画

/// 内圈文字：每次 [text] 变化按「淡入淡出 → 上滑 → 打字机 → 翻牌」依次换，
/// 单用其中一种看久了会腻，轮着来才像活的。
class FxText extends StatefulWidget {
  const FxText({super.key, required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<FxText> createState() => _FxTextState();
}

class _FxTextState extends State<FxText>
    with SingleTickerProviderStateMixin {
  static const _effects = ['fade', 'slide', 'type', 'flip'];

  /// 出 150ms + 入 215ms
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 365),
    value: 1,
  );

  late String _shown = widget.text;
  late String _prev = widget.text;
  int _fx = -1;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant FxText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _prev = _shown;
    _shown = widget.text;
    _fx = (_fx + 1) % _effects.length;
    if (kInWidgetTest) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => _paint(),
    );
  }

  Widget _paint() {
    final p = _c.value;
    final fx = _fx < 0 ? 'fade' : _effects[_fx];

    if (fx == 'type') {
      // 前 45% 把旧字逐字删掉，后 55% 把新字逐字打出来
      final s = p < .45
          ? _take(_prev, 1 - p / .45)
          : _take(_shown, (p - .45) / .55);
      return Text(s, style: widget.style, maxLines: 1);
    }

    // 出 150 / 总 365 ≈ .41
    const outEnd = .41;
    final out = p < outEnd;
    final k = out ? (p / outEnd) : ((p - outEnd) / (1 - outEnd));
    final text = out ? _prev : _shown;

    switch (fx) {
      case 'slide':
        return Opacity(
          opacity: (out ? 1 - k : k).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, out ? -12 * k : 12 * (1 - k)),
            child: Text(text, style: widget.style, maxLines: 1),
          ),
        );
      case 'flip':
        return Opacity(
          opacity: (out ? 1 - k : k).clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0015)
              ..rotateX((out ? -1 : 1) * math.pi / 2 * k),
            child: Text(text, style: widget.style, maxLines: 1),
          ),
        );
      default:
        return Opacity(
          opacity: (out ? 1 - k : k).clamp(0.0, 1.0),
          child: Text(text, style: widget.style, maxLines: 1),
        );
    }
  }

  /// 按比例取前 n 个字符（中文按 rune 算，别把汉字劈成半个）
  static String _take(String s, double f) {
    final runes = s.runes.toList();
    final n = (runes.length * f.clamp(0.0, 1.0)).round();
    return String.fromCharCodes(runes.take(n));
  }
}
