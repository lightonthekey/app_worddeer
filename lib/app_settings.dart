import 'dart:ui' show FontWeight;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 与账号无关的本地偏好：发音口音、答题震动。
///
/// 这些设置只影响这台设备（换手机重设一次即可），所以不参与云同步，
/// 也不写进 Progress —— 进度模块要保持零 UI 依赖，单测能单独跑。
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings I = AppSettings._();

  static const _kAccent = 'ui.accent';
  static const _kHaptic = 'ui.haptic';
  static const _kSfx = 'ui.sfx';

  /// 游戏页（配对棋盘）牌面字体的临时调试值。定稿后把这里的默认值写死、
  /// 再把设置页那一块撤掉即可（`match.dart` 的 `_mainStyle` / `_subStyle` 直接读它）。
  ///
  /// 四个字号分开存：英文单词、中文翻译、音标、释义各自的版面密度不一样，
  /// 用一个「基准 + 偏移」会调不动（中文想和单词一样大时就没办法了）。
  static const _kGameEnSize = 'ui.game.enSize';
  static const _kGameZhSize = 'ui.game.zhSize';
  static const _kGamePhSize = 'ui.game.phSize';
  static const _kGameDeSize = 'ui.game.deSize';
  static const _kGameMainWeight = 'ui.game.mainWeight';
  static const _kGameSubWeight = 'ui.game.subWeight';

  /// 牌面默认字体 = 当前定稿：单词 19 / 翻译 17，音标 12.5 / 释义 12
  static const double kDefEnSize = 19;
  static const double kDefZhSize = 17;
  static const double kDefPhSize = 12.5;
  static const double kDefDeSize = 12;
  static const int kDefMainWeight = 500;
  static const int kDefSubWeight = 400;

  /// 'us' 美式 / 'uk' 英式；后台音频服务的 type 参数直接用它
  String accent = 'us';

  /// 答题时是否震动（配对成功/失败）
  bool haptic = true;

  /// 游戏音效（配对成功 / 结算）。默认开：没有声音的配对反馈会显得很闷
  bool sfx = true;

  /// 牌面字号：英文单词 / 中文翻译 / 音标 / 释义
  double gameEnSize = kDefEnSize;
  double gameZhSize = kDefZhSize;
  double gamePhSize = kDefPhSize;
  double gameDeSize = kDefDeSize;

  /// 牌面字重：主文字（单词+翻译）、副文字（音标+释义）
  int gameMainWeight = kDefMainWeight;
  int gameSubWeight = kDefSubWeight;

  bool get gameTypeIsDefault =>
      gameEnSize == kDefEnSize &&
      gameZhSize == kDefZhSize &&
      gamePhSize == kDefPhSize &&
      gameDeSize == kDefDeSize &&
      gameMainWeight == kDefMainWeight &&
      gameSubWeight == kDefSubWeight;

  /// 300..900 的整数 → FontWeight（FontWeight.values 下标 = 档位 - 1）
  static FontWeight weightOf(int v) =>
      FontWeight.values[((v ~/ 100) - 1).clamp(0, 8)];

  bool get uk => accent == 'uk';

  String get accentName => uk ? '英式' : '美式';

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final a = sp.getString(_kAccent);
      if (a == 'us' || a == 'uk') accent = a!;
      haptic = sp.getBool(_kHaptic) ?? true;
      sfx = sp.getBool(_kSfx) ?? true;
      gameEnSize = sp.getDouble(_kGameEnSize) ?? kDefEnSize;
      gameZhSize = sp.getDouble(_kGameZhSize) ?? kDefZhSize;
      gamePhSize = sp.getDouble(_kGamePhSize) ?? kDefPhSize;
      gameDeSize = sp.getDouble(_kGameDeSize) ?? kDefDeSize;
      gameMainWeight = sp.getInt(_kGameMainWeight) ?? kDefMainWeight;
      gameSubWeight = sp.getInt(_kGameSubWeight) ?? kDefSubWeight;
    } catch (e) {
      debugPrint('[settings] 读取本地偏好失败：$e');
    }
  }

  Future<void> setAccent(String v) async {
    if (v != 'us' && v != 'uk') return;
    if (v == accent) return;
    accent = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kAccent, v);
    } catch (_) {
      // 写盘失败只影响下次启动的默认值，不影响本次使用
    }
  }

  Future<void> setHaptic(bool v) async {
    if (v == haptic) return;
    haptic = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_kHaptic, v);
    } catch (_) {}
  }

  Future<void> setSfx(bool v) async {
    if (v == sfx) return;
    sfx = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_kSfx, v);
    } catch (_) {}
  }

  /// 改牌面字体（临时调试用）。每个值都可以单独改，有变化才落盘 + 广播。
  Future<void> setGameType({
    double? enSize,
    double? zhSize,
    double? phSize,
    double? deSize,
    int? mainWeight,
    int? subWeight,
  }) async {
    var dirty = false;
    if (enSize != null && enSize != gameEnSize) {
      gameEnSize = enSize;
      dirty = true;
    }
    if (zhSize != null && zhSize != gameZhSize) {
      gameZhSize = zhSize;
      dirty = true;
    }
    if (phSize != null && phSize != gamePhSize) {
      gamePhSize = phSize;
      dirty = true;
    }
    if (deSize != null && deSize != gameDeSize) {
      gameDeSize = deSize;
      dirty = true;
    }
    if (mainWeight != null && mainWeight != gameMainWeight) {
      gameMainWeight = mainWeight;
      dirty = true;
    }
    if (subWeight != null && subWeight != gameSubWeight) {
      gameSubWeight = subWeight;
      dirty = true;
    }
    if (!dirty) return;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setDouble(_kGameEnSize, gameEnSize);
      await sp.setDouble(_kGameZhSize, gameZhSize);
      await sp.setDouble(_kGamePhSize, gamePhSize);
      await sp.setDouble(_kGameDeSize, gameDeSize);
      await sp.setInt(_kGameMainWeight, gameMainWeight);
      await sp.setInt(_kGameSubWeight, gameSubWeight);
    } catch (_) {
      // 写盘失败只影响下次启动的默认值
    }
  }

  /// 恢复牌面默认字体（19/17 · w500，12.5/12 · w400）
  Future<void> resetGameType() => setGameType(
        enSize: kDefEnSize,
        zhSize: kDefZhSize,
        phSize: kDefPhSize,
        deSize: kDefDeSize,
        mainWeight: kDefMainWeight,
        subWeight: kDefSubWeight,
      );
}
