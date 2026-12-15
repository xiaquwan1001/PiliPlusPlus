import 'package:piliplusplus/models/common/super_resolution_type.dart';
import 'package:piliplusplus/models/common/theme/theme_type.dart';
import 'package:piliplusplus/models/common/video/cdn_type.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:get/get.dart';

/// 多写点设置 key 的唯一写出口（Batch20 合并，行为等价）。
///
/// 每个 key 在本文件只出现一次 `SettingBoxKey` 字面量；调用点的守卫、toast、
/// Rx/setState 副作用仍留在原处。
abstract final class PrefWrites {
  /// 写主题模式并同步 Get 主题；保持同步 void 语义。
  static void themeMode(ThemeType value) {
    Pref.write(SettingBoxKey.themeMode, value.index);
    Get.changeThemeMode(ThemeUtils.themeMode = value.toThemeMode);
  }

  static Future<void> desktopVolume(double value) =>
      Pref.write(SettingBoxKey.desktopVolume, value.toPrecision(3));

  static Future<void> videoQuality(int quality) =>
      Pref.write(SettingBoxKey.defaultVideoQa, quality);

  static Future<void> videoQualityByNetwork(
    int quality, {
    required bool isWifi,
  }) =>
      isWifi
          ? videoQuality(quality)
          : Pref.write(SettingBoxKey.defaultVideoQaCellular, quality);

  static Future<void> audioQuality(int quality) =>
      Pref.write(SettingBoxKey.defaultAudioQa, quality);

  static Future<void> audioQualityByNetwork(
    int quality, {
    required bool isWifi,
  }) =>
      isWifi
          ? audioQuality(quality)
          : Pref.write(SettingBoxKey.defaultAudioQaCellular, quality);

  static Future<void> cdnService(CDNService service) =>
      Pref.write(SettingBoxKey.CDNService, service.name);

  static Future<void> danmakuEnabled(bool value, {required bool live}) =>
      live
          ? Pref.write(SettingBoxKey.enableShowLiveDanmaku, value)
          : Pref.write(SettingBoxKey.enableShowDanmaku, value);

  static Future<void> superResolution(SuperResolutionType type) =>
      Pref.write(SettingBoxKey.superResolutionType, type.index);

  static Future<void> dynamicColor(bool value) =>
      Pref.write(SettingBoxKey.dynamicColor, value);

  static Future<void> playAll(bool value) =>
      Pref.write(SettingBoxKey.enablePlayAll, value);
}
