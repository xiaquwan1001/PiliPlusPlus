import 'package:flex_seed_scheme/flex_seed_scheme.dart' show FlexSchemeVariant;
import 'package:get/get.dart' show Transition;
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' show FontWeight;
import 'package:piliplusplus/models/common/bar_hide_type.dart';
import 'package:piliplusplus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:piliplusplus/models/common/dynamic/dynamics_type.dart';
import 'package:piliplusplus/models/common/dynamic/up_panel_position.dart';
import 'package:piliplusplus/models/common/follow_order_type.dart';
import 'package:piliplusplus/models/common/home_tab_type.dart';
import 'package:piliplusplus/models/common/member/tab_type.dart';
import 'package:piliplusplus/models/common/mine_tab_type.dart';
import 'package:piliplusplus/models/common/msg/msg_unread_type.dart';
import 'package:piliplusplus/models/common/nav_bar_config.dart';
import 'package:piliplusplus/models/common/rcmd_source.dart';
import 'package:piliplusplus/models/common/reply/reply_sort_type.dart';
import 'package:piliplusplus/models/common/sponsor_block/skip_type.dart';
import 'package:piliplusplus/models/common/super_chat_type.dart';
import 'package:piliplusplus/models/common/super_resolution_type.dart';
import 'package:piliplusplus/models/common/theme/theme_type.dart';
import 'package:piliplusplus/models/common/video/subtitle_pref_type.dart';
import 'package:piliplusplus/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:piliplusplus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:piliplusplus/plugin/pl_player/models/play_repeat.dart';
import 'package:piliplusplus/utils/storage_key.dart';

/// [Pref] 的枚举/下标解码与坏值清洗（Batch17 W8 自 `storage_pref.dart` 拆出）。
///
/// 坏值来源有三：导入归档（`config_archive`/`importAllSettings` 整箱导入别的
/// 安装）、跨版本枚举增删导致的历史 index 漂移、手改 hive。这类键已写进箱里，
/// 于是每次启动都在 [Pref] 的 getter 里复现 `RangeError`，而设置页在主壳内，
/// 用户无法从 UI 自愈（Batch4 B3-01/F3-04）。
abstract final class PrefDecode {
  /// 按下标解码枚举的统一入口：非 int 或越界都回落 [def]。
  static T atIndex<T>(dynamic raw, List<T> values, T def) =>
      raw is int && raw >= 0 && raw < values.length ? values[raw] : def;

  /// 按 `enum.name` 解码：未知名字回落 [def]（`values.byName` 会直接抛）。
  static T byName<T extends Enum>(dynamic name, List<T> values, T def) =>
      byNameOrNull(name, values) ?? def;

  static T? byNameOrNull<T extends Enum>(dynamic name, List<T> values) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }

  /// 集合类下标键：逐元素丢掉越界/非 int 项；一项不剩（原值非空）时回落 [def]。
  static Set<T> atIndexSet<T>(dynamic raw, List<T> values, Set<T> def) {
    if (raw is! List) return def;
    final result = <T>{
      for (final index in raw)
        if (index is int && index >= 0 && index < values.length) values[index],
    };
    return result.isEmpty && raw.isNotEmpty ? def : result;
  }

  /// 「按枚举下标解码」的标量键 → 枚举长度。
  static final Map<String, int> _indexBounds = {
    SettingBoxKey.memberTab: MemberTabType.values.length,
    SettingBoxKey.themeMode: ThemeType.values.length,
    SettingBoxKey.dynamicBadgeMode: DynamicBadgeMode.values.length,
    SettingBoxKey.msgBadgeMode: DynamicBadgeMode.values.length,
    SettingBoxKey.defaultHomePage: NavigationBarType.values.length,
    SettingBoxKey.upPanelPosition: UpPanelPosition.values.length,
    SettingBoxKey.fullScreenMode: FullScreenMode.values.length,
    SettingBoxKey.btmProgressBehavior: BtmProgressBehavior.values.length,
    SettingBoxKey.subtitlePreferenceV2: SubtitlePrefType.values.length,
    SettingBoxKey.rcmdSource: RcmdSource.values.length,
    SettingBoxKey.defaultDynamicType: DynamicsTabType.values.length,
    SettingBoxKey.schemeVariant: FlexSchemeVariant.values.length,
    SettingBoxKey.superResolutionType: SuperResolutionType.values.length,
    SettingBoxKey.barHideType: BarHideType.values.length,
    SettingBoxKey.replySortType: ReplySortType.values.length,
    SettingBoxKey.reply2SortType: ReplySortType.values.length,
    SettingBoxKey.pageTransition: Transition.values.length,
    SettingBoxKey.superChatType: SuperChatType.values.length,
    SettingBoxKey.pgcSkipType: SkipType.values.length,
    SettingBoxKey.audioPlayMode: PlayRepeat.values.length,
    SettingBoxKey.followOrderType: FollowOrderType.values.length,
    SettingBoxKey.appFontWeightV2: FontWeight.values.length,
  };

  /// `video` 箱里同类键 → 枚举长度。
  static final Map<String, int> _videoIndexBounds = {
    VideoBoxKey.playRepeat: PlayRepeat.values.length,
  };

  /// 「元素是枚举下标」的 List 键 → 枚举长度（逐元素校验）。
  static final Map<String, int> _indexListBounds = {
    SettingBoxKey.msgUnReadTypeV2: MsgUnReadType.values.length,
    SettingBoxKey.mineTabs: MineTabType.values.length,
    SettingBoxKey.navBarSort: NavigationBarType.values.length,
    SettingBoxKey.tabBarSort: HomeTabType.values.length,
    SettingBoxKey.blockSettings: SkipType.values.length,
  };

  /// 下标 List 的统一读出口：非 List / 逐元素丢弃越界与非 int；一项不剩时
  /// 回落全量默认下标（旧消费方缺省时的兜底行为）。
  static List<int> indexList(dynamic raw, int length) {
    final all = List<int>.generate(length, (i) => i, growable: false);
    if (raw is! List) return all;
    final kept = <int>[
      for (final index in raw)
        if (index is int && index >= 0 && index < length) index,
    ];
    return kept.isEmpty ? all : kept;
  }

  /// 把 `setting`/`video` 箱里已知「按枚举下标解码」的键清洗成合法值：标量越界
  /// 或类型不符就删键（getter 随即回落默认值），List 键逐元素过滤。
  ///
  /// 导入归档（[GStorage.importAllJsonSettings]）与启动（[GStorage.init]）各跑一
  /// 次。`navBarSort`/`tabBarSort` 这类下标 List 键读侧有 getter 兜底，落盘处仍
  /// 先洗掉，避免脏数据留在箱里被再次导出。
  static void sanitizeEnumIndexPrefs(Box setting, Box video) {
    _sanitizeBox(setting, _indexBounds);
    _sanitizeBox(video, _videoIndexBounds);
    for (final MapEntry(key: key, value: length) in _indexListBounds.entries) {
      if (!setting.containsKey(key)) continue;
      final raw = setting.get(key);
      if (raw is! List) {
        setting.delete(key);
        continue;
      }
      if (key == SettingBoxKey.blockSettings) {
        // 位置编码：第 i 项对应第 i 个 SegmentType（消费方 `list[item.index]`）。
        // 过滤会压缩下标 ⇒ 后面的甲段配置整体前移。这里保持位置，只把坏值
        // 换成默认值；超出枚举长度的尾部直接截掉（getter 也会回默认）。
        var changed = raw.length > length;
        final fixed = <int>[];
        for (final index in raw.take(length)) {
          if (index is int && index >= 0 && index < length) {
            fixed.add(index);
          } else {
            fixed.add(SkipType.skipOnce.index);
            changed = true;
          }
        }
        if (changed) setting.put(key, fixed);
        continue;
      }
      final kept = [
        for (final index in raw)
          if (index is int && index >= 0 && index < length) index,
      ];
      if (kept.length == raw.length) continue;
      if (kept.isEmpty) {
        setting.delete(key);
      } else {
        setting.put(key, kept);
      }
    }
  }

  static void _sanitizeBox(Box box, Map<String, int> bounds) {
    for (final MapEntry(key: key, value: length) in bounds.entries) {
      if (!box.containsKey(key)) continue;
      final value = box.get(key);
      if (value is int && value >= 0 && value < length) continue;
      box.delete(key);
    }
  }
}
