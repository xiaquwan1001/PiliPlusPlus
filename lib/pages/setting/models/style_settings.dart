import 'dart:io';

import 'package:piliplusplus/common/widgets/custom_toast.dart';
import 'package:piliplusplus/common/widgets/emote_tooltip.dart'
    show enableEmoteTooltip;
import 'package:piliplusplus/common/widgets/pendant_avatar.dart';
import 'package:piliplusplus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:piliplusplus/models/common/home_tab_type.dart';
import 'package:piliplusplus/models/common/member/tab_type.dart';
import 'package:piliplusplus/models/common/nav_bar_config.dart';
import 'package:piliplusplus/models/common/theme/theme_type.dart';
import 'package:piliplusplus/pages/main/controller.dart';
import 'package:piliplusplus/pages/setting/models/model.dart';
import 'package:piliplusplus/pages/setting/pages/style_dialogs.dart';
import 'package:piliplusplus/utils/device_utils.dart';
import 'package:piliplusplus/utils/extension/file_ext.dart';
import 'package:piliplusplus/utils/extension/get_ext.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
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
    onChanged: onHorizontalScreenChanged,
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
    onTap: showTransitionDialog,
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
    onTap: showCardWidthDialog,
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
    onSelected: setMsgBadge,
  ),
  NormalModel(
    onTap: showMsgUnReadDialog,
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
        '节奏：${Pref.barHideType.label}（以上三项均重启后生效）',
    onTap: showBarHideDialog,
  ),
  NormalModel(
    title: '用户页默认展示TAB',
    leading: const Icon(Icons.tab),
    getSubtitle: () => '当前优先展示「${Pref.memberTab.title}」（下次进入用户页生效）',
    onTap: showMemberTabDialog,
  ),
  SwitchModel(
    title: '显示UP主页小店TAB',
    subtitle: '下次进入用户页生效',
    leading: const Icon(Icons.shop_outlined),
    setKey: SettingBoxKey.showMemberShop,
    defaultVal: false,
    onChanged: (value) => MemberTabType.showMemberShop = value,
  ),
  NormalModel(
    onTap: (context, setState) => showQualityDialog(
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
    onTap: (context, setState) => showQualityDialog(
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
    getTrailing: themeTrailing,
  ),
  NormalModel(
    onTap: showMineTabsDialog,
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
    subtitle: '确定后立即生效；重置需重启后生效',
    leading: Icon(Icons.chrome_reader_mode_outlined),
    onTap: showSpringDialog,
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
