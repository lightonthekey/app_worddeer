import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'app_settings.dart';

/// 游戏音效（配对成功 / 结算）。
///
/// 素材是 [tools/gen_sfx.py] 合成的，内置在 `assets/sounds/`：
/// 不依赖网络、没有授权问题，单文件 21–41KB。
/// 音色与网页版工具 engmatch.html 的 WebAudio 写法一致（660→880Hz 两声 /
/// C-E-G-C 四音），换音色改脚本里的频率重跑即可。
///
/// 和发音（[Voice]）分开用两个播放器：发音是"用户要听的内容"，
/// 被音效 stop 掉会很莫名其妙；音效则要求低延迟，连打十几次也不能排队。
/// 所以这里单独一个 player，命中即打断自己上一声。
class Sfx {
  static final AudioPlayer _p = AudioPlayer();

  /// 测试里关掉：widget test 没有音频插件，构造 AudioPlayer 会去订阅
  /// `audioplayers.global/events` 平台流，抛出的 MissingPluginException
  /// 会被 flutter_test 记成测试失败。生产代码永远不碰它。
  @visibleForTesting
  static bool mute = false;

  static bool _ready = false;
  static bool _warned = false;

  /// 桌面 / 某些安卓机型上 lowLatency 不可用，失败就退回普通模式，
  /// 不能因为音效把玩法打断。
  static Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _p.setPlayerMode(PlayerMode.lowLatency);
    } catch (e) {
      debugPrint('[sfx] lowLatency 不可用，使用默认模式：$e');
    }
    try {
      await _p.setReleaseMode(ReleaseMode.stop);
    } catch (_) {}
  }

  static Future<void> _play(String asset, {double volume = 1.0}) async {
    if (mute) return;
    if (!AppSettings.I.sfx) return;
    try {
      await _init();
      await _p.stop();
      await _p.setVolume(volume);
      await _p.play(AssetSource(asset));
    } catch (e) {
      // 只报一次日志，但**不永久禁用**：启动瞬间资源没就绪之类的偶发失败，
      // 下一对再试还能响；真机没声也不该把每对都刷一条日志。
      if (!_warned) {
        _warned = true;
        debugPrint('[sfx] 播放 $asset 失败：$e');
      }
    }
  }

  /// 配对成功：660Hz → 880Hz 两声正弦，各 0.12s，总 0.24s（同网页版）。
  /// 音量压到 0.65：点英文卡的同时会读单词，音效太响会盖住发音。
  static void success() => unawaited(_play('sounds/success.wav', volume: .65));

  /// 一关结算：C5-E5-G5-C6 四音上行琶音，总 0.48s（同网页版里程碑音）
  static void finish() => unawaited(_play('sounds/finish.wav', volume: .8));
}
