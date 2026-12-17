import 'package:piliplusplus/pages/setting/models/model.dart';
import 'package:piliplusplus/pages/setting/models/play_settings.dart';
import 'package:piliplusplus/pages/setting/models/reply_settings.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

/// 播放器「更多设置」面板里「播放设置」分组默认覆盖的开关键。
///
/// 只挑选播放中就地可改的项；`playSettings` 仍是唯一事实来源，这里只按
/// `setKey` 过滤，不复制模型定义。
const Set<String> quickPlaySwitchKeys = <String>{
  SettingBoxKey.tempPlayerConf,
  SettingBoxKey.showFsLockBtn,
  SettingBoxKey.showFsScreenshotBtn,
  SettingBoxKey.showBatteryLevel,
  SettingBoxKey.showFSActionItem,
  SettingBoxKey.showDmChart,
  SettingBoxKey.enableVerticalExpand,
  SettingBoxKey.showArgueMsg,
};

/// 播放器「更多设置」面板里「播放设置」分组默认覆盖的弹窗项（按 title 命中）。
///
/// 不含 `播放顺序`：面板里已有专门的 `PopupListTile`（走
/// `plPlayerController.setPlayRepeat`，保留 `tempPlayerConf` 语义）。
const Set<String> quickPlayPopupTitles = <String>{
  '底部进度条展示',
};

/// 播放器「更多设置」里第二组视频相关快捷开关：观看人数 + 评论显示开关。
///
/// 键来自两个模型源：`enableOnlineTotal` 在 `playSettings`，
/// `showVideoReply`/`showBangumiReply` 在 `replySettings`；
/// 这里只按 key 选，不复制模型或开关组件。
const Set<String> quickPlayExtraSwitchKeys = <String>{
  SettingBoxKey.enableOnlineTotal,
  SettingBoxKey.showVideoReply,
  SettingBoxKey.showBangumiReply,
};

/// 第二组快捷开关的模型来源，交给 [QuickPlaySettingsSection.sources]。
List<List<SettingsModel>> get quickPlayExtraSources => [
  playSettings,
  replySettings,
];

/// 从 [source] 里按 key 挑出快捷播放设置项：`SwitchModel` 按 `setKey` 命中，
/// `PopupModel` 按 `title` 命中，其余类型丢弃。
List<SettingsModel> selectQuickPlaySettings(
  List<SettingsModel> source, {
  required Set<String> switchKeys,
  Set<String> popupTitles = const {},
}) {
  return source.where((model) {
    return switch (model) {
      SwitchModel(:final setKey) => switchKeys.contains(setKey),
      PopupModel(:final title) => popupTitles.contains(title),
      _ => false,
    };
  }).toList();
}

/// 从多个模型源里按 key/title 选出快捷设置项，保持源顺序。
List<SettingsModel> selectQuickPlaySettingsFrom(
  Iterable<List<SettingsModel>> sources, {
  required Set<String> switchKeys,
  Set<String> popupTitles = const {},
}) {
  return [
    for (final source in sources)
      ...selectQuickPlaySettings(
        source,
        switchKeys: switchKeys,
        popupTitles: popupTitles,
      ),
  ];
}

/// 播放器「更多设置」面板内的播放设置快捷分组。
///
/// 直接渲染 `playSettings` 模型的 `widget`（即 `SetSwitchItem`/`PopupListTile`），
/// 纵向 `Column` 排布，不做横向滚动。
class QuickPlaySettingsSection extends StatelessWidget {
  const QuickPlaySettingsSection({
    super.key,
    this.sources,
    this.switchKeys = quickPlaySwitchKeys,
    this.popupTitles = quickPlayPopupTitles,
  });

  /// 模型来源；为 `null` 时只用 [playSettings]（默认调用兼容）。
  final List<List<SettingsModel>>? sources;
  final Set<String> switchKeys;
  final Set<String> popupTitles;

  @override
  Widget build(BuildContext context) {
    final items = selectQuickPlaySettingsFrom(
      sources ?? [playSettings],
      switchKeys: switchKeys,
      popupTitles: popupTitles,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [for (final item in items) item.widget],
    );
  }
}
