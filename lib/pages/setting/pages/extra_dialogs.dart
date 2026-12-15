import 'package:piliplusplus/common/widgets/stateful_builder.dart';
import 'package:piliplusplus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:piliplusplus/models/common/home_tab_type.dart';
import 'package:piliplusplus/models/common/member/tab_type.dart';
import 'package:piliplusplus/models/common/mine_tab_type.dart';
import 'package:piliplusplus/models/common/msg/msg_unread_type.dart';
import 'package:piliplusplus/models/common/nav_bar_config.dart';
import 'package:piliplusplus/pages/main/controller.dart';
import 'package:piliplusplus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/ordered_multi_select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/select_dialog.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

/// 导航栏编辑：首页标签页（`tabBarSort`）与 Navbar（`navBarSort`）共用
/// `/barSetting` 路由，分别带各自 key/defaultBars/title 进入。
Future<void> showNavBarEditDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('导航栏编辑'),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.toc_outlined),
            title: const Text('首页标签页'),
            subtitle: const Text('删除或调换首页标签页'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.pop(context);
              Get.toNamed(
                '/barSetting',
                arguments: {
                  'key': SettingBoxKey.tabBarSort,
                  'defaultBars': HomeTabType.values,
                  'title': '首页标签页',
                },
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.toc_outlined),
            title: const Text('Navbar'),
            subtitle: const Text('删除或调换Navbar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.pop(context);
              Get.toNamed(
                '/barSetting',
                arguments: {
                  'key': SettingBoxKey.navBarSort,
                  'defaultBars': NavigationBarType.values,
                  'title': 'Navbar',
                },
              );
            },
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: Get.back, child: const Text('取消')),
      ],
    ),
  );
}

void setMsgBadge(DynamicBadgeMode value, VoidCallback setState) {
  final mainController = Get.find<MainController>()..msgBadgeMode = value;
  if (value != DynamicBadgeMode.hidden) {
    mainController.queryUnreadMsg(true);
  } else {
    mainController.clearUnreadMsg();
  }
  GStorage.setting
      .put(SettingBoxKey.msgBadgeMode, value.index)
      .whenComplete(setState);
}

/// 消息未读：标记样式（`setMsgBadge` 即时写 `msgBadgeMode` 并刷新/清空角标）
/// 与未读类型（`msgUnReadTypeV2` + `MainController.msgUnReadTypes`）一个入口。
Future<void> showMsgUnreadDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        void refresh() {
          setDialogState(() {});
          setState();
        }

        return AlertDialog(
          title: const Text('消息未读'),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('标记样式'),
                subtitle: Text('当前：${Pref.msgBadgeMode.label}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final res = await showDialog<DynamicBadgeMode>(
                    context: context,
                    builder: (context) => SelectDialog<DynamicBadgeMode>(
                      title: '标记样式',
                      value: Pref.msgBadgeMode,
                      values: [
                        for (final item in DynamicBadgeMode.values)
                          (item, item.label),
                      ],
                    ),
                  );
                  if (res == null) return;
                  setMsgBadge(res, refresh);
                },
              ),
              ListTile(
                title: const Text('未读类型'),
                subtitle: Text(
                  '当前：${Pref.msgUnReadTypeV2.map((item) => item.title).join('、')}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showMsgUnReadDialog(context, refresh),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: Get.back, child: const Text('完成')),
          ],
        );
      },
    ),
  );
}

Future<void> showMsgUnReadDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<Set<MsgUnReadType>>(
    context: context,
    builder: (context) => MultiSelectDialog<MsgUnReadType>(
      title: '消息未读类型',
      initValues: Pref.msgUnReadTypeV2,
      values: {for (final i in MsgUnReadType.values) i: i.title},
    ),
  );
  if (res != null) {
    final mainController = Get.find<MainController>()..msgUnReadTypes = res;
    if (mainController.msgBadgeMode != DynamicBadgeMode.hidden) {
      mainController.queryUnreadMsg();
    }
    await GStorage.setting.put(
      SettingBoxKey.msgUnReadTypeV2,
      res.map((item) => item.index).toList()..sort(),
    );
    SmartDialog.showToast('设置成功');
    setState();
  }
}

Future<void> showMineTabsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<List<MineTabType>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<MineTabType>(
      title: const Text('我的页卡片'),
      initValues: Pref.mineTabs,
      values: {for (final i in MineTabType.values) i: i.label},
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.mineTabs,
      res.map((item) => item.index).toList(),
    );
    SmartDialog.showToast('重启生效');
    setState();
  }
}

Future<void> showMemberTabDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<MemberTabType>(
    context: context,
    builder: (context) => SelectDialog<MemberTabType>(
      title: '用户页默认展示TAB',
      value: Pref.memberTab,
      values: MemberTabType.values.map((e) => (e, e.title)).toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.memberTab, res.index);
    setState();
  }
}
