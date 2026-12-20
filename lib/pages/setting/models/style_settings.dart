import 'dart:io';

import 'package:piliplusplus/common/widgets/custom_toast.dart';
import 'package:piliplusplus/common/widgets/emote_tooltip.dart'
    show enableEmoteTooltip;
import 'package:piliplusplus/models/common/theme/theme_type.dart';
import 'package:piliplusplus/pages/setting/models/model.dart';
import 'package:piliplusplus/pages/setting/pages/style_dialogs.dart';
import 'package:piliplusplus/utils/device_utils.dart';
import 'package:piliplusplus/utils/extension/file_ext.dart';
import 'package:piliplusplus/utils/extension/get_ext.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

List<SettingsModel> get styleSettings => [
  if (PlatformUtils.isDesktop) ...[
    const SwitchModel(
      title: '显示窗口标题栏',
      leading: Icon(Icons.window),
      setKey: SettingBoxKey.showWindowTitleBar,
      defaultVal: true,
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
    onChanged: onHorizontalScreenChanged,
  ),
  NormalModel(
    title: '侧边栏',
    getSubtitle: () =>
        '改用侧边栏：${Pref.useSideBar ? '开' : '关'} · '
        '隐藏侧边栏文字：${Pref.hideSideBarLabel ? '开' : '关'}',
    leading: const Icon(Icons.chrome_reader_mode_outlined),
    onTap: showSideBarDialog,
  ),
  const SwitchModel(
    title: '视频播放页使用深色主题',
    leading: Icon(Icons.dark_mode_outlined),
    setKey: SettingBoxKey.darkVideoPage,
    defaultVal: false,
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
          '${DeviceUtils.fixedMaxUiScale.toStringAsFixed(2)}）';
    },
    leading: const Icon(Icons.zoom_in_outlined),
    onTap: showUiScaleDialog,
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
    onTap: showCompactModeDialog,
  ),
  NormalModel(
    title: '页面过渡动画',
    leading: const Icon(Icons.animation),
    getSubtitle: () => '当前：${Pref.pageTransition.name}',
    onTap: showTransitionDialog,
  ),
  const NormalModel(
    title: '滑动动画弹簧参数',
    subtitle: '确定后立即生效；重置需重启后生效',
    leading: Icon(Icons.chrome_reader_mode_outlined),
    onTap: showSpringDialog,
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
    subtitle: 'Material You设计规范底栏，关闭可变窄；开启『悬浮底栏』时本项不生效',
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
  const SwitchModel(
    title: '展示头像/评论/动态装饰',
    leading: Icon(MdiIcons.stickerCircleOutline),
    setKey: SettingBoxKey.showDecorate,
    defaultVal: true,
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
    onTap: showCardWidthDialog,
  ),
  // 动态页显示类（瀑布流 / UP 主面板位置 / 关注列表 / 未读标记）已整体迁到
  // 「动态设置」（`dyn_settings.dart`）：本组只管全局外观，不接管某个页面的行为。
  NormalModel(
    title: '顶/底栏收起',
    leading: const Icon(MdiIcons.arrowExpandVertical),
    getSubtitle: () =>
        '顶栏${Pref.hideTopBar ? '收起' : '常驻'} · '
        '底栏${Pref.hideBottomBar ? '收起' : '常驻'} · '
        '节奏：${Pref.barHideType.label}（以上三项均重启后生效）',
    onTap: showBarHideDialog,
  ),
  NormalModel(
    onTap: showImageQualityDialog,
    title: '图片质量',
    getSubtitle: () => '列表图片与查看大图质量（清晰度上限100%）',
    leading: const Icon(Icons.image_outlined),
    getTrailing: (theme) => Text(
      '${Pref.picQuality}% / ${Pref.previewQ}%',
      style: theme.textTheme.titleSmall,
    ),
  ),
  NormalModel(
    onTap: showReduceColorDialog,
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
    onTap: showToastDialog,
  ),
  PopupModel(
    leading: const Icon(Icons.flashlight_on_outlined),
    title: '主题模式',
    value: () => Pref.themeType,
    items: ThemeType.values,
    onSelected: setThemeType,
  ),
  SwitchModel(
    leading: const Icon(Icons.invert_colors),
    title: '纯黑主题',
    subtitle: 'OLED 纯黑，仅在深色外观下生效',
    setKey: SettingBoxKey.isPureBlackTheme,
    defaultVal: false,
    onChanged: (value) {
      // 亮色下开关虽不改变当前界面，但也要重建：否则暗色主题缓存停在旧值，
      // 之后切到暗色/系统入夜仍是旧主题（纯黑不生效或关不掉）。
      Get.updateMyAppTheme();
      if (!ThemeUtils.isDarkMode && !Pref.darkVideoPage) {
        SmartDialog.showToast('纯黑主题仅在深色外观下生效');
      }
    },
  ),
  SwitchModel(
    leading: const Icon(Icons.palette_outlined),
    title: '纯黑主题跟随主题色',
    subtitle: '纯黑下容器与分割线按当前主题色派生层次（仅纯黑主题开启时生效）',
    setKey: SettingBoxKey.pureBlackSeedDerived,
    defaultVal: false,
    onChanged: (value) {
      Get.updateMyAppTheme();
    },
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/colorSetting'),
    leading: const Icon(Icons.color_lens_outlined),
    title: '应用主题',
    getSubtitle: () => '当前主题：${Pref.dynamicColor ? '动态取色' : '指定颜色'}',
    getTrailing: themeTrailing,
  ),
  if (Platform.isAndroid)
    NormalModel(
      onTap: (context, setState) => Get.toNamed('/displayModeSetting'),
      title: '屏幕帧率',
      leading: const Icon(Icons.autofps_select_outlined),
    ),
];

NormalModel _useSSDModel() {
  final file = File(path.join(appSupportDirPath, 'use_ssd'));
  void onChanged(BuildContext context, VoidCallback setState) {
    (file.existsSync() ? file.tryDel() : file.create()).whenComplete(setState);
  }

  return NormalModel(
    title: '使用SSD（Server-Side Decoration）',
    subtitle: '重启后生效',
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
