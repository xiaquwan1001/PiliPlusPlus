import 'dart:math' as math;

import 'package:piliplusplus/common/widgets/color_palette.dart';
import 'package:piliplusplus/common/widgets/custom_toast.dart';
import 'package:piliplusplus/common/widgets/dialog/dialog.dart';
import 'package:piliplusplus/common/widgets/image/network_img_layer.dart';
import 'package:piliplusplus/common/widgets/scroll_physics.dart'
    show kSpringDescription;
import 'package:piliplusplus/common/widgets/stateful_builder.dart';
import 'package:piliplusplus/models/common/bar_hide_type.dart';
import 'package:piliplusplus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:piliplusplus/models/common/home_tab_type.dart';
import 'package:piliplusplus/models/common/member/tab_type.dart';
import 'package:piliplusplus/models/common/mine_tab_type.dart';
import 'package:piliplusplus/models/common/msg/msg_unread_type.dart';
import 'package:piliplusplus/models/common/nav_bar_config.dart';
import 'package:piliplusplus/models/common/theme/theme_color_type.dart';
import 'package:piliplusplus/models/common/theme/theme_type.dart';
import 'package:piliplusplus/pages/main/controller.dart';
import 'package:piliplusplus/pages/mine/controller.dart';
import 'package:piliplusplus/pages/setting/slide_color_picker.dart';
import 'package:piliplusplus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/ordered_multi_select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/slider_dialog.dart';
import 'package:piliplusplus/plugin/pl_player/utils/fullscreen.dart';
import 'package:piliplusplus/utils/device_utils.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/extension/theme_ext.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:piliplusplus/utils/ui_scale.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

/// 图片质量：一个入口同时调列表图片（`defaultPicQa`）与查看大图（`previewQuality`）。
///
/// 两个 key 仍分开存（读侧 `Pref.picQuality` / `Pref.previewQ` 各自独立）；
/// 确定时只写变了的 key，列表图片变更仍要同步 `GlobalData().imgQuality`。
Future<void> showImageQualityDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final initPicQa = Pref.picQuality;
  final initPreviewQ = Pref.previewQ;
  var picQa = initPicQa;
  var previewQ = initPreviewQ;

  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('图片质量'),
        contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: Text('列表图片')),
                Text('$picQa%'),
              ],
            ),
            Slider(
              value: picQa.toDouble(),
              min: 10,
              max: 100,
              divisions: 9,
              label: '$picQa%',
              onChanged: (value) =>
                  setDialogState(() => picQa = value.toInt()),
            ),
            Row(
              children: [
                const Expanded(child: Text('查看大图')),
                Text('$previewQ%'),
              ],
            ),
            Slider(
              value: previewQ.toDouble(),
              min: 10,
              max: 100,
              divisions: 9,
              label: '$previewQ%',
              onChanged: (value) =>
                  setDialogState(() => previewQ = value.toInt()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final changedPic = picQa != initPicQa;
              final changedPreview = previewQ != initPreviewQ;
              if (!changedPic && !changedPreview) return;
              if (changedPic) {
                GlobalData().imgQuality = picQa;
                await GStorage.setting.put(SettingBoxKey.defaultPicQa, picQa);
              }
              if (changedPreview) {
                await GStorage.setting.put(
                  SettingBoxKey.previewQuality,
                  previewQ,
                );
              }
              SmartDialog.showToast('设置成功');
              setState();
            },
            child: const Text('确定'),
          ),
        ],
      ),
    ),
  );
}

/// 侧边栏：改用侧边栏（`useSideBar`）与隐藏侧边栏文字（`hideSideBarLabel`）
/// 都只在启动期读一次（`MainController` 构造），故弹窗底部统一提示重启生效。
Future<void> showSideBarDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        void update(Future<void> Function() write) {
          write().whenComplete(() {
            setDialogState(() {});
            setState();
          });
        }

        return AlertDialog(
          title: const Text('侧边栏'),
          contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                title: const Text('改用侧边栏'),
                subtitle: const Text('开启后底栏与顶栏被替换，且相关设置失效'),
                value: Pref.useSideBar,
                onChanged: (value) => update(
                  () => GStorage.setting.put(SettingBoxKey.useSideBar, value),
                ),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                title: const Text('隐藏侧边栏文字'),
                subtitle: const Text('仅显示图标，减少侧边栏占用宽度'),
                value: Pref.hideSideBarLabel,
                onChanged: (value) => update(
                  () => GStorage.setting
                      .put(SettingBoxKey.hideSideBarLabel, value),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Text(
                  '以上两项均重启后生效',
                  style: TextStyle(
                    fontSize: 12,
                    color: ColorScheme.of(context).outline,
                  ),
                ),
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

void showUiScaleDialog(BuildContext context, VoidCallback setState) {
  const minUiScale = DeviceUtils.minSupportedUiScale;
  const maxUiScale = DeviceUtils.fixedMaxUiScale;
  final hintText =
      '${minUiScale.toStringAsFixed(2)} - ${maxUiScale.toStringAsFixed(2)}';

  double uiScale = Pref.uiScale;
  final textController = TextEditingController(
    text: uiScale.toStringAsFixed(2),
  );

  // 生效点只有「确定 / 重置」两处（`applyUiScale` 是全局唯一入口，见
  // `lib/utils/ui_scale.dart`）。刻意**不做**「拖动/输入即预览」：缩放会改
  // ViewConfiguration（整棵树按新逻辑宽重排），对话框自己也会被压窄到按钮
  // 重叠——1.6 倍真机实测对话框正文只剩一条窄柱。

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('界面缩放'),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
      // 缩放越大、逻辑宽越窄：`dialogTheme` 的 minWidth 280 在高倍率下会把
      // 对话框挤成一条窄柱（1.6 倍真机实测「取消/确定」重叠、重置按不到）。
      // 这里放开最小宽并允许内容滚动，保证**任何倍率下都能改回来**。
      constraints: const BoxConstraints(minWidth: 0, maxWidth: 420),
      content: StatefulBuilder(
        onDispose: textController.dispose,
        builder: (context, setDialogState) => SingleChildScrollView(
          child: Column(
            spacing: 20,
            mainAxisSize: MainAxisSize.min,
            children: [
              Slider(
                padding: .zero,
                value: uiScale,
                min: minUiScale,
                max: maxUiScale,
                secondaryTrackValue: 1.0,
                divisions: ((maxUiScale - minUiScale) * 20).toInt(),
                label: textController.text,
                onChanged: (value) {
                  final next = value.toPrecision(2);
                  setDialogState(() {
                    uiScale = next;
                    textController.text = next.toStringAsFixed(2);
                  });
                },
                // 拖动只改读数，不落生效（见上面的注释：预览会把对话框压变形）。
              ),
              TextFormField(
                controller: textController,
                keyboardType: const .numberWithOptions(decimal: true),
                inputFormatters: [
                  LengthLimitingTextInputFormatter(4),
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.]+')),
                ],
                decoration: InputDecoration(
                  labelText: '缩放比例',
                  hintText: hintText,
                  helperText: '改完立刻生效，不需要重启',
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) {
                  final parsed = double.tryParse(value);
                  if (parsed != null &&
                      parsed >= minUiScale &&
                      parsed <= maxUiScale) {
                    setDialogState(() {
                      uiScale = parsed;
                    });
                  }
                },
              ),
              if (uiScale > DeviceUtils.warnUiScaleAbove)
                Row(
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: ColorScheme.of(context).error,
                    ),
                    Expanded(
                      child: Text(
                        '超过 ${DeviceUtils.warnUiScaleAbove.toStringAsFixed(2)} 后'
                        '部分页面可能排版溢出（本仓只对 ≤'
                        '${DeviceUtils.warnUiScaleAbove.toStringAsFixed(2)} 做过布局'
                        '回归）。遇到挤压请调低。',
                        style: TextStyle(
                          fontSize: 12,
                          color: ColorScheme.of(context).error,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            GStorage.setting.delete(SettingBoxKey.uiScale).whenComplete(() {
              setState();
              applyUiScale(1.0);
              Get.appUpdate();
            });
          },
          child: const Text('重置'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            GStorage.setting.put(SettingBoxKey.uiScale, uiScale).whenComplete(
              () {
                setState();
                applyUiScale(uiScale);
                Get.appUpdate();
              },
            );
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

void showSpringDialog(BuildContext context, _) {
  final List<String> springDescription = Pref.springDescription
      .map((i) => i.toString())
      .toList(growable: false);
  bool physicalMode = true;

  void physical2Duration() {
    final mass = double.parse(springDescription[0]);
    final stiffness = double.parse(springDescription[1]);
    final damping = double.parse(springDescription[2]);

    final duration = math.sqrt(4 * math.pi * math.pi * mass / stiffness);
    final dampingRatio = damping / (2.0 * math.sqrt(mass * stiffness));
    final bounce = dampingRatio < 1.0
        ? 1.0 - dampingRatio
        : 1.0 / dampingRatio - 1;

    springDescription[0] = duration.toString();
    springDescription[1] = bounce.toString();
  }

  /// from [SpringDescription.withDurationAndBounce] but with higher precision
  void duration2Physical() {
    final duration = double.parse(springDescription[0]);
    final bounce = double.parse(springDescription[1]).clamp(-1.0, 1.0);

    final stiffness = 4 * math.pi * math.pi / math.pow(duration, 2);
    final dampingRatio = bounce > 0 ? 1.0 - bounce : 1.0 / (bounce + 1);
    final damping = 2 * math.sqrt(stiffness) * dampingRatio;

    springDescription[0] = '1';
    springDescription[1] = stiffness.toString();
    springDescription[2] = damping.toString();
  }

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Row(
        mainAxisAlignment: .spaceBetween,
        children: [
          const Text('弹簧参数'),
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: .compact,
              tapTargetSize: .shrinkWrap,
            ),
            onPressed: () {
              try {
                if (physicalMode) {
                  physical2Duration();
                } else {
                  duration2Physical();
                }
                physicalMode = !physicalMode;
                (context as Element).markNeedsBuild();
              } catch (e) {
                SmartDialog.showToast(e.toString());
              }
            },
            child: Text(physicalMode ? '滑动时间' : '物理参数'),
          ),
        ],
      ),
      content: Column(
        key: ValueKey(physicalMode),
        mainAxisSize: .min,
        children: [
          ...List.generate(
            physicalMode ? 3 : 2,
            (index) => TextFormField(
              autofocus: index == 0,
              initialValue: springDescription[index],
              keyboardType: .numberWithOptions(
                signed: !physicalMode && index == 1,
                decimal: true,
              ),
              onChanged: (value) => springDescription[index] = value,
              inputFormatters: [
                !physicalMode && index == 1
                    ? FilteringTextInputFormatter.allow(RegExp(r'[-\d\.]+'))
                    : FilteringTextInputFormatter.allow(RegExp(r'[\d\.]+')),
              ],
              decoration: InputDecoration(
                labelText: (physicalMode
                    ? const ['mass', 'stiffness', 'damping']
                    : const ['duration', 'bounce'])[index],
                suffixText: !physicalMode && index == 0 ? 's' : null,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              '确定后立即生效；重置需重启后生效',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Get.back();
            GStorage.setting.delete(SettingBoxKey.springDescription);
            SmartDialog.showToast('重置成功，重启后恢复默认');
          },
          child: const Text('重置'),
        ),
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () {
            try {
              if (!physicalMode) {
                duration2Physical();
              }
              final res = springDescription.map(double.parse).toList();
              Get.back();
              GStorage.setting.put(SettingBoxKey.springDescription, res);
              kSpringDescription = SpringDescription(
                mass: res[0],
                stiffness: res[1],
                damping: res[2],
              );
              SmartDialog.showToast('设置成功，已立即生效');
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

Future<void> showTransitionDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<Transition>(
    context: context,
    builder: (context) => SelectDialog<Transition>(
      title: '页面过渡动画',
      value: Pref.pageTransition,
      values: Transition.values.map((e) => (e, e.name)).toList(),
    ),
  );
  if (res != null) {
    Get.rootController.defaultTransition = res;
    await GStorage.setting.put(SettingBoxKey.pageTransition, res.index);
    setState();
  }
}

Future<void> showCardWidthDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('列表最大列宽度（默认240dp）'),
      value: Pref.smallCardWidth,
      min: 150.0,
      max: 500.0,
      divisions: 35,
      suffix: 'dp',
    ),
  );
  if (res != null) {
    // 只写新 key `smallCardWidth`（Batch15：旧 key `recommendCardWidth` 由
    // 启动时一次性迁移搬走，读路径已无回退）。
    await GStorage.setting.put(SettingBoxKey.smallCardWidth, res);
    // 宽度是 build 时读 Pref（rcmd/view.dart 与 Grid.smallCardWidth），
    // 无需重启；但已建页面的 gridDelegate 是 late final ⇒ 重进页面生效。
    SmartDialog.showToast('已保存，重新进入页面后生效');
    setState();
  }
}

/// 紧凑模式三态：null=自动 / true=强制紧凑 / false=强制常规。

Future<void> showCompactModeDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  // SelectDialog 的 pop 是 `v ?? value`，T 为 bool? 时选「自动」（null）会被
  // 吞成旧值，改用 0/1/2 索引承载三态。
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '紧凑模式',
      value: switch (Pref.compactMode) {
        null => 0,
        true => 1,
        false => 2,
      },
      values: const [(0, '自动（默认）'), (1, '强制紧凑'), (2, '强制常规')],
    ),
  );
  if (res == null) return;
  // 选「自动」时删 key（箱内无值 = null），不得写成 false。
  if (res == 0) {
    await GStorage.setting.delete(SettingBoxKey.compactMode);
  } else {
    await GStorage.setting.put(SettingBoxKey.compactMode, res == 1);
  }
  setState();
}

/// 顶/底栏收起：一个入口管三件事（谁收起 + 收起节奏）。
///
/// 2026-12-14 简化：早先是并列三个控件（「顶/底栏收起类型」Popup + 「首页顶栏收起」
/// 「首页底栏收起」两个开关），同一件事拆在两层，看不出「类型」只是节奏、开关才是
/// 到底收谁；三个 key 物理上仍分开存（`barHideType` / `hideSearchBar` / `hideTabBar`），
/// 因为读侧 `MainController` 要独立取值。

Future<void> showBarHideDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        // 先落盘再刷界面：读侧（`Pref.hideTopBar`）每次 build 都现读，
        // 副标题必须等箱内值真的变了再重绘。
        void update(Future<void> Function() write) {
          write().whenComplete(() {
            // 这里拿到的是本仓 `StatefulBuilder` 的 `State.setState`（VoidCallback），
            // 不是 Flutter 的 `StateSetter`。
            setDialogState(() {});
            // 页内副标题跟着变；真正生效仍靠重启（MainController 在 onInit 读一次）。
            setState();
          });
        }

        return AlertDialog(
          title: const Text('顶/底栏收起'),
          contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                title: const Text('首页顶栏收起'),
                subtitle: const Text('列表滑动时收起顶栏'),
                value: Pref.hideTopBar,
                onChanged: (value) => update(
                  () => GStorage.setting.put(SettingBoxKey.hideTopBar, value),
                ),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                title: const Text('首页底栏收起'),
                subtitle: const Text('列表滑动时收起底栏'),
                value: Pref.hideBottomBar,
                onChanged: (value) => update(
                  () =>
                      GStorage.setting.put(SettingBoxKey.hideBottomBar, value),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                title: const Text('收起节奏'),
                subtitle: Text('当前：${Pref.barHideType.label}'),
                onTap: () async {
                  final res = await showDialog<BarHideType>(
                    context: context,
                    builder: (context) => SelectDialog<BarHideType>(
                      title: '收起节奏',
                      value: Pref.barHideType,
                      values: [
                        for (final item in BarHideType.values)
                          (item, item.label),
                      ],
                    ),
                  );
                  if (res == null) return;
                  update(
                    () => GStorage.setting.put(
                      SettingBoxKey.barHideType,
                      res.index,
                    ),
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Text(
                  '以上三项均重启后生效',
                  style: TextStyle(
                    fontSize: 12,
                    color: ColorScheme.of(context).outline,
                  ),
                ),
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

void showReduceColorDialog(BuildContext context, VoidCallback setState) {
  final reduceLuxColor = Pref.reduceLuxColor;
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      clipBehavior: Clip.hardEdge,
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      title: const Text('Color Picker'),
      content: SlideColorPicker(
        color: reduceLuxColor ?? Colors.white,
        onChanged: (Color? color) {
          if (color != null && color != reduceLuxColor) {
            if (color == Colors.white) {
              NetworkImgLayer.reduceLuxColor = null;
              GStorage.setting.delete(SettingBoxKey.reduceLuxColor);
              SmartDialog.showToast('设置成功');
              setState();
            } else {
              void onConfirm() {
                NetworkImgLayer.reduceLuxColor = color;
                GStorage.setting.put(
                  SettingBoxKey.reduceLuxColor,
                  color.toARGB32(),
                );
                SmartDialog.showToast('设置成功');
                setState();
              }

              if (color.computeLuminance() < 0.2) {
                showConfirmDialog(
                  context: context,
                  title: Text(
                    '确认使用#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6)}？',
                  ),
                  content: const Text('所选颜色过于昏暗，可能会影响图片观看'),
                  onConfirm: onConfirm,
                );
              } else {
                onConfirm();
              }
            }
          }
        },
      ),
    ),
  );
}

Future<void> showToastDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('Toast不透明度'),
      value: CustomToast.toastOpacity,
      min: 0.0,
      max: 1.0,
      divisions: 10,
    ),
  );
  if (res != null) {
    CustomToast.toastOpacity = res;
    await GStorage.setting.put(SettingBoxKey.defaultToastOp, res);
    SmartDialog.showToast('设置成功');
    setState();
  }
}

void setThemeType(ThemeType value, VoidCallback setState) {
  try {
    Get.find<MineController>().themeType.value = value;
  } catch (_) {}
  GStorage.setting.put(SettingBoxKey.themeMode, value.index);
  Get.changeThemeMode(ThemeUtils.themeMode = value.toThemeMode);
  setState();
}

Widget themeTrailing(ThemeData theme) {
  if (Pref.dynamicColor) {
    return Icon(Icons.color_lens_rounded, color: theme.colorScheme.primary);
  }
  final customColor = Pref.customColor;
  final color =
      colorThemeTypes.elementAtOrNull(customColor)?.color ?? Color(customColor);
  return SizedBox.square(
    dimension: 20,
    child: ColorPalette(
      colorScheme: color.asColorSchemeSeed(
        Pref.schemeVariant,
        theme.brightness,
      ),
      selected: false,
      showBgColor: false,
    ),
  );
}

void onHorizontalScreenChanged(bool value) {
  if (value) {
    fullMode();
  } else {
    portraitUpMode();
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
