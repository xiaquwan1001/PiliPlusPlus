import 'package:piliplusplus/pages/setting/models/model.dart';
import 'package:piliplusplus/pages/setting/models/play_settings.dart';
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

/// 播放器「更多设置」面板内的播放设置快捷分组。
///
/// 直接渲染 `playSettings` 模型的 `widget`（即 `SetSwitchItem`/`PopupListTile`），
/// 纵向 `Column` 排布，不做横向滚动。
class QuickPlaySettingsSection extends StatelessWidget {
  const QuickPlaySettingsSection({
    super.key,
    this.switchKeys = quickPlaySwitchKeys,
    this.popupTitles = quickPlayPopupTitles,
  });

  final Set<String> switchKeys;
  final Set<String> popupTitles;

  @override
  Widget build(BuildContext context) {
    final items = selectQuickPlaySettings(
      playSettings,
      switchKeys: switchKeys,
      popupTitles: popupTitles,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [for (final item in items) item.widget],
    );
  }
}
