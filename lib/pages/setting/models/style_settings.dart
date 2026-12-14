import 'dart:io';
import 'dart:math' as math;

import 'package:piliplusplus/common/widgets/color_palette.dart';
import 'package:piliplusplus/common/widgets/custom_toast.dart';
import 'package:piliplusplus/common/widgets/dialog/dialog.dart';
import 'package:piliplusplus/common/widgets/emote_tooltip.dart'
    show enableEmoteTooltip;
import 'package:piliplusplus/common/widgets/image/network_img_layer.dart';
import 'package:piliplusplus/common/widgets/pendant_avatar.dart';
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
import 'package:piliplusplus/pages/setting/models/model.dart';
import 'package:piliplusplus/pages/setting/slide_color_picker.dart';
import 'package:piliplusplus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/ordered_multi_select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/select_dialog.dart';
import 'package:piliplusplus/pages/setting/widgets/slider_dialog.dart';
import 'package:piliplusplus/plugin/pl_player/utils/fullscreen.dart';
import 'package:piliplusplus/utils/device_utils.dart';
import 'package:piliplusplus/utils/extension/file_ext.dart';
import 'package:piliplusplus/utils/extension/get_ext.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/extension/theme_ext.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:piliplusplus/utils/ui_scale.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;
import 'package:path/path.dart' as path;

List<SettingsModel> get styleSettings => [
  if (PlatformUtils.isDesktop) ...[
    // 非 const：defaultVal 依赖运行期 Platform.isLinux
    SwitchModel(
      title: '显示窗口标题栏',
      leading: const Icon(Icons.window),
      setKey: SettingBoxKey.showWindowTitleBar,
      defaultVal: !Platform.isLinux,
      needReboot: true,
    ),
    const SwitchModel(
      title: '显示托盘图标',
      leading: Icon(Icons.donut_large_rounded),
      setKey: SettingBoxKey.showTrayIcon,
      defaultVal: true,
      needReboot: true,
    ),
  ],
  if (Platform.isLinux) _useSSDModel(),
  SwitchModel(
    title: '横屏适配',
    subtitle: '启用横屏布局与逻辑，平板、折叠屏等可开启；建议全屏方向设为【不改变当前方向】',
    leading: const Icon(Icons.phonelink_outlined),
    setKey: SettingBoxKey.horizontalScreen,
    defaultVal: Pref.horizontalScreen,
    onChanged: _onHorizontalScreenChanged,
  ),
  SwitchModel(
    title: '改用侧边栏',
    subtitle: '开启后底栏与顶栏被替换，且相关设置失效',
    leading: const Icon(Icons.chrome_reader_mode_outlined),
    setKey: SettingBoxKey.useSideBar,
    // 非 const：默认值依赖运行期尺寸/DPR
    defaultVal: DeviceUtils.isLinuxTablet,
    needReboot: true,
  ),
  SwitchModel(
    title: '隐藏侧边栏文字',
    subtitle: '仅显示图标，减少侧边栏占用宽度',
    leading: const Icon(Icons.label_off_outlined),
    setKey: SettingBoxKey.hideSideBarLabel,
    defaultVal: DeviceUtils.isLinuxTablet,
    needReboot: true,
  ),
  NormalModel(
    title: 'App字体设置',
    subtitle: '点击设置',
    leading: const Icon(Icons.text_fields),
    onTap: (context, setState) => Get.toNamed('/fontSetting'),
  ),
  NormalModel(
    title: '界面缩放',
    getSubtitle: () {
      return '整站等比放大（布局/字号/触控靶一起变），改完立刻生效、不需重启。'
          '当前：${Pref.uiScale.toStringAsFixed(2)} '
          '（可调 ${DeviceUtils.minSupportedUiScale.toStringAsFixed(2)} - '
          '${DeviceUtils.fixedMaxUiScale.toStringAsFixed(2)}，'
          '超过 ${DeviceUtils.warnUiScaleAbove.toStringAsFixed(2)} 会有排版溢出风险）';
    },
    leading: const Icon(Icons.zoom_in_outlined),
    onTap: _showUiScaleDialog,
  ),
  NormalModel(
    title: '紧凑模式',
    getSubtitle: () {
      final mode = switch (Pref.compactMode) {
        null => '自动',
        true => '强制紧凑',
        false => '强制常规',
      };
      return '当前：$mode。自动：有效宽 < 320 dp 时收紧间距与图标';
    },
    leading: const Icon(Icons.compress_outlined),
    onTap: _showCompactModeDialog,
  ),
  const SwitchModel(
    title: '首页切换页面动画',
    leading: Icon(Icons.home_outlined),
    setKey: SettingBoxKey.mainTabBarView,
    defaultVal: false,
    needReboot: true,
  ),
  if (PlatformUtils.isDesktop)
    const SwitchModel(
      title: '首页显示刷新按钮',
      leading: Icon(Icons.refresh),
      setKey: SettingBoxKey.showRefreshFAB,
      defaultVal: true,
      needReboot: true,
    ),
  NormalModel(
    title: '页面过渡动画',
    leading: const Icon(Icons.animation),
    getSubtitle: () => '当前：${Pref.pageTransition.name}',
    onTap: _showTransitionDialog,
  ),
  const SwitchModel(
    title: '优化平板导航栏',
    leading: Icon(Icons.auto_fix_high),
    setKey: SettingBoxKey.optTabletNav,
    defaultVal: true,
    needReboot: true,
  ),
  const SwitchModel(
    title: 'MD3样式底栏',
    subtitle: 'Material You设计规范底栏，关闭可变窄',
    leading: Icon(Icons.design_services_outlined),
    setKey: SettingBoxKey.enableMYBar,
    defaultVal: true,
    needReboot: true,
  ),
  const SwitchModel(
    title: '悬浮底栏',
    leading: Icon(MdiIcons.soundbar),
    setKey: SettingBoxKey.floatingNavBar,
    defaultVal: false,
    needReboot: true,
  ),
  SwitchModel(
    title: '显示粉丝勋章',
    leading: const Icon(MdiIcons.medalOutline),
    setKey: SettingBoxKey.showMedal,
    defaultVal: true,
    onChanged: (value) => GlobalData().showMedal = value,
  ),
  SwitchModel(
    title: '展示头像/评论/动态装饰',
    leading: const Icon(MdiIcons.stickerCircleOutline),
    setKey: SettingBoxKey.showDecorate,
    defaultVal: true,
    onChanged: (value) => PendantAvatar.showDecorate = value,
  ),
  SwitchModel(
    title: '点击表情显示 Tooltip',
    leading: const Icon(Icons.emoji_emotions_outlined),
    setKey: SettingBoxKey.enableEmoteTooltip,
    defaultVal: false,
    onChanged: (value) => enableEmoteTooltip = value,
  ),
  NormalModel(
    leading: const Icon(Icons.calendar_view_week_outlined),
    title: '列表宽度（dp）限制',
    getSubtitle: () =>
        '当前: ${Pref.smallCardWidth.toInt()}dp（主页推荐流与其他列表页共用），屏幕宽度:${MediaQuery.widthOf(Get.context!).toPrecision(2)}dp。宽度越小列数越多。',
    onTap: _showCardWidthDialog,
  ),
  const SwitchModel(
    title: '播放页移除安全边距',
    leading: Icon(Icons.fit_screen_outlined),
    setKey: SettingBoxKey.removeSafeArea,
    defaultVal: false,
  ),
  // 动态页显示类（瀑布流 / UP 主面板位置 / 关注列表 / 未读标记）已整体迁到
  // 「动态设置」（`dyn_settings.dart`）：本组只管全局外观，不接管某个页面的行为。
  PopupModel(
    title: '消息未读标记',
    leading: const Icon(MdiIcons.bellBadgeOutline),
    value: () => Pref.msgBadgeMode,
    items: DynamicBadgeMode.values,
    onSelected: _setMsgBadge,
  ),
  NormalModel(
    onTap: _showMsgUnReadDialog,
    title: '消息未读类型',
    leading: const Icon(MdiIcons.bellCogOutline),
    getSubtitle: () =>
        '当前消息类型：${Pref.msgUnReadTypeV2.map((item) => item.title).join('、')}',
  ),
  NormalModel(
    title: '顶/底栏收起',
    leading: const Icon(MdiIcons.arrowExpandVertical),
    getSubtitle: () =>
        '顶栏${Pref.hideTopBar ? '收起' : '常驻'} · '
        '底栏${Pref.hideBottomBar ? '收起' : '常驻'} · '
        '节奏：${Pref.barHideType.label}（改动重启后生效）',
    onTap: _showBarHideDialog,
  ),
  NormalModel(
    title: '用户页默认展示TAB',
    leading: const Icon(Icons.tab),
    getSubtitle: () => '当前优先展示「${Pref.memberTab.title}」',
    onTap: _showMemberTabDialog,
  ),
  SwitchModel(
    title: '显示UP主页小店TAB',
    leading: const Icon(Icons.shop_outlined),
    setKey: SettingBoxKey.showMemberShop,
    defaultVal: false,
    onChanged: (value) => MemberTabType.showMemberShop = value,
  ),
  NormalModel(
    onTap: (context, setState) => _showQualityDialog(
      context: context,
      title: const Text('图片质量'),
      initValue: Pref.picQuality,
      onChanged: (picQuality) async {
        GlobalData().imgQuality = picQuality;
        await GStorage.setting.put(SettingBoxKey.defaultPicQa, picQuality);
        setState();
      },
    ),
    title: '图片质量',
    subtitle: '选择合适的图片清晰度，上限100%',
    leading: const Icon(Icons.image_outlined),
    getTrailing: (theme) =>
        Text('${Pref.picQuality}%', style: theme.textTheme.titleSmall),
  ),
  NormalModel(
    onTap: (context, setState) => _showQualityDialog(
      context: context,
      title: const Text('查看大图质量'),
      initValue: Pref.previewQ,
      onChanged: (picQuality) async {
        await GStorage.setting.put(SettingBoxKey.previewQuality, picQuality);
        setState();
      },
    ),
    title: '查看大图质量',
    subtitle: '选择合适的图片清晰度，上限100%',
    leading: const Icon(Icons.image_outlined),
    getTrailing: (theme) =>
        Text('${Pref.previewQ}%', style: theme.textTheme.titleSmall),
  ),
  NormalModel(
    onTap: _showReduceColorDialog,
    title: '深色下图片颜色叠加',
    subtitle: '显示颜色=图片原色x所选颜色，大图查看不受影响',
    leading: const Icon(Icons.format_color_fill_outlined),
    getTrailing: (theme) => Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: Pref.reduceLuxColor ?? Colors.white,
        shape: BoxShape.circle,
      ),
    ),
  ),
  NormalModel(
    leading: const Icon(Icons.opacity_outlined),
    title: '气泡提示不透明度',
    subtitle: '自定义气泡提示(Toast)不透明度',
    getTrailing: (theme) => Text(
      CustomToast.toastOpacity.toStringAsFixed(1),
      style: theme.textTheme.titleSmall,
    ),
    onTap: _showToastDialog,
  ),
  PopupModel(
    leading: const Icon(Icons.flashlight_on_outlined),
    title: '主题模式',
    value: () => Pref.themeType,
    items: ThemeType.values,
    onSelected: _setThemeType,
  ),
  SwitchModel(
    leading: const Icon(Icons.invert_colors),
    title: '纯黑主题',
    subtitle: 'OLED 纯黑，仅在深色外观下生效',
    setKey: SettingBoxKey.isPureBlackTheme,
    defaultVal: false,
    onChanged: (value) {
      // 亮色下开关不改变界面，但仍要重建：否则暗色主题停在旧值，
      // 之后切到暗色/系统入夜仍是旧主题（纯黑不生效或关不掉，THEME-DIAG §2.③）。
      Get.updateMyAppTheme();
      if (!ThemeUtils.isDarkMode) {
        SmartDialog.showToast('纯黑主题仅在深色外观下生效');
      }
    },
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/colorSetting'),
    leading: const Icon(Icons.color_lens_outlined),
    title: '应用主题',
    getSubtitle: () => '当前主题：${Pref.dynamicColor ? '动态取色' : '指定颜色'}',
    getTrailing: _themeTrailing,
  ),
  NormalModel(
    onTap: _showMineTabsDialog,
    title: '我的页卡片',
    leading: const Icon(Icons.person_outline),
    getSubtitle: () =>
        '当前显示：${Pref.mineTabs.map((item) => item.label).join('、')}',
  ),
  PopupModel(
    leading: const Icon(Icons.home_outlined),
    title: '默认启动页',
    value: () => Pref.defaultHomePage,
    items: NavigationBarType.values,
    onSelected: (value, setState) {
      GStorage.setting
          .put(SettingBoxKey.defaultHomePage, value.index)
          .whenComplete(setState);
      SmartDialog.showToast('重启生效');
    },
  ),
  const NormalModel(
    title: '滑动动画弹簧参数',
    leading: Icon(Icons.chrome_reader_mode_outlined),
    onTap: _showSpringDialog,
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed(
      '/barSetting',
      arguments: {
        'key': SettingBoxKey.tabBarSort,
        'defaultBars': HomeTabType.values,
        'title': '首页标签页',
      },
    ),
    title: '首页标签页',
    subtitle: '删除或调换首页标签页',
    leading: const Icon(Icons.toc_outlined),
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed(
      '/barSetting',
      arguments: {
        'key': SettingBoxKey.navBarSort,
        'defaultBars': NavigationBarType.values,
        'title': 'Navbar',
      },
    ),
    title: 'Navbar编辑',
    subtitle: '删除或调换Navbar',
    leading: const Icon(Icons.toc_outlined),
  ),
  SwitchModel(
    title: '返回时直接退出',
    subtitle: '开启后在主页任意tab按返回键都直接退出，关闭则先回到Navbar的第一个tab',
    leading: const Icon(Icons.exit_to_app_outlined),
    setKey: SettingBoxKey.directExitOnBack,
    defaultVal: false,
    onChanged: (value) => Get.find<MainController>().directExitOnBack = value,
  ),
  if (Platform.isAndroid)
    NormalModel(
      onTap: (context, setState) => Get.toNamed('/displayModeSetting'),
      title: '屏幕帧率',
      leading: const Icon(Icons.autofps_select_outlined),
    ),
];

void _showQualityDialog({
  required BuildContext context,
  required Widget title,
  required int initValue,
  required ValueChanged<int> onChanged,
}) {
  showDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      value: initValue.toDouble(),
      title: title,
      min: 10,
      max: 100,
      divisions: 9,
      suffix: '%',
      precise: 0,
    ),
  ).then((result) {
    if (result != null) {
      SmartDialog.showToast('设置成功');
      onChanged(result.toInt());
    }
  });
}

void _showUiScaleDialog(BuildContext context, VoidCallback setState) {
  const minUiScale = DeviceUtils.minSupportedUiScale;
  const maxUiScale = DeviceUtils.fixedMaxUiScale;
  final original = Pref.uiScale;
  final hintText =
      '${minUiScale.toStringAsFixed(2)} - ${maxUiScale.toStringAsFixed(2)}';

  double uiScale = original;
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

void _showSpringDialog(BuildContext context, _) {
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
        children: List.generate(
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
      ),
      actions: [
        TextButton(
          onPressed: () {
            Get.back();
            GStorage.setting.delete(SettingBoxKey.springDescription);
            SmartDialog.showToast('重置成功，重启生效');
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
              SmartDialog.showToast('设置成功');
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

Future<void> _showTransitionDialog(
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

Future<void> _showCardWidthDialog(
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
Future<void> _showCompactModeDialog(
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
Future<void> _showBarHideDialog(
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
                  () => GStorage.setting.put(SettingBoxKey.hideBottomBar, value),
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

void _setMsgBadge(DynamicBadgeMode value, VoidCallback setState) {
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

Future<void> _showMsgUnReadDialog(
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

void _showReduceColorDialog(BuildContext context, VoidCallback setState) {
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

Future<void> _showToastDialog(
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

void _setThemeType(ThemeType value, VoidCallback setState) {
  try {
    Get.find<MineController>().themeType.value = value;
  } catch (_) {}
  GStorage.setting.put(SettingBoxKey.themeMode, value.index);
  Get.changeThemeMode(ThemeUtils.themeMode = value.toThemeMode);
  setState();
}

NormalModel _useSSDModel() {
  final file = File(path.join(appSupportDirPath, 'use_ssd'));
  void onChanged(BuildContext context, VoidCallback setState) {
    (file.existsSync() ? file.tryDel() : file.create()).whenComplete(setState);
  }

  return NormalModel(
    title: '使用SSD（Server-Side Decoration）',
    leading: const Icon(Icons.web_asset),
    onTap: onChanged,
    getTrailing: (theme) => Builder(
      builder: (context) => Transform.scale(
        scale: 0.8,
        alignment: .centerRight,
        child: Switch(
          value: file.existsSync(),
          onChanged: (_) =>
              onChanged(context, (context as Element).markNeedsBuild),
        ),
      ),
    ),
  );
}

Widget _themeTrailing(ThemeData theme) {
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

void _onHorizontalScreenChanged(bool value) {
  if (value) {
    fullMode();
  } else {
    portraitUpMode();
  }
}

Future<void> _showMineTabsDialog(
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

Future<void> _showMemberTabDialog(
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
