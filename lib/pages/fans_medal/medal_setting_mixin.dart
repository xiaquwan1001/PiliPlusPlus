import 'package:piliplusplus/models_new/live/live_config_plugs/data.dart';
import 'package:piliplusplus/pages/fans_medal/controller.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

mixin MedalSettingMixin<T extends StatefulWidget> on State<T> {
  FansMedalController get medalController;
  ThemeData? get pageTheme => null;

  Future<void> showMedalSettingDialog() async {
    if (medalController.config == null) {
      final res = await medalController.getConfigPlus();
      if (!res || !mounted) return;
    }
    final config = medalController.config!;
    showDialog(
      context: context,
      builder: (context) {
        void onChanged(String key, bool value) => medalController
            .setConfigPlus(key: key, status: !value)
            .then((success) {
              if (success && context.mounted) {
                (context as Element).markNeedsBuild();
              }
            });

        final child = SimpleDialog(
          clipBehavior: .hardEdge,
          title: const Text('展示设置'),
          children: [
            SwitchListTile(
              dense: true,
              controlAffinity: .trailing,
              title: const Text(
                '个人空间公开显示佩戴的粉丝勋章',
                style: TextStyle(fontSize: 14),
              ),
              value: !config.closeSpaceMedal,
              onChanged: (value) =>
                  onChanged(ConfigPlusData.kCloseSpaceMedalKey, value),
            ),
            SwitchListTile(
              dense: true,
              controlAffinity: .trailing,
              title: const Text(
                '勋章墙公开显示所有的粉丝勋章',
                style: TextStyle(fontSize: 14),
              ),
              subtitle: const Text('关闭后，勋章墙仅显示佩戴中的勋章'),
              value: !config.closeSpaceMedal && !config.onlyShowWearing,
              onChanged: (value) => !config.closeSpaceMedal
                  ? onChanged(ConfigPlusData.kOnlyShowWearingKey, value)
                  : SmartDialog.showToast('需先开启"个人空间公开显示佩戴的粉丝勋章"'),
            ),
            // 读取点：live_room/controller_mixin/medal.dart 仅在直播间初始化
            // （`isInit`）时读该键，故改完需重进直播间生效。
            SwitchListTile(
              dense: true,
              controlAffinity: .trailing,
              title: const Text(
                '自动佩戴直播间粉丝牌',
                style: TextStyle(fontSize: 14),
              ),
              subtitle: const Text('重新进入直播间后生效'),
              value: Pref.autoWearMedal,
              onChanged: (value) =>
                  Pref.write(
                    SettingBoxKey.autoWearMedal,
                    value,
                  ).then((_) {
                    if (context.mounted) {
                      (context as Element).markNeedsBuild();
                    }
                  }),
            ),
          ],
        );
        final theme = pageTheme;
        if (theme != null) {
          return Theme(data: theme, child: child);
        }
        return child;
      },
    );
  }
}
