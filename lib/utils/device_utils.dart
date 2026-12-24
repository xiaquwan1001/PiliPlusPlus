import 'dart:io' show Platform, exit;

import 'package:piliplusplus/services/play_cache/proxy_server.dart';
import 'package:piliplusplus/utils/android/bindings.g.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding, Size;
import 'package:nativeapi/nativeapi.dart' as nativeapi show Size;
import 'package:win32/win32.dart' as kernel32;

abstract final class DeviceUtils {
  static final int sdkInt = AndroidHelper.sdkInt();

  static final isChromeOS = Platform.isAndroid && AndroidHelper.isChromeOS;

  static bool get isTablet {
    return size.shortestSide >= 600;
  }

  /// 桌面端（Linux 触摸平板）是否按平板布局取默认值。
  /// 上游没有「输入模态」维度，Flutter 也没有可靠的触摸屏 API，这里用两个
  /// 已有信号近似：窗口 shortestSide>=600（与 MediaQuery.isTablet 同口径）
  /// 表示平板尺寸，devicePixelRatio>=2 表示合成器按移动面板密度缩放，
  /// 据此排除 DPR=1 的桌面显示器，避免 1080p 笔记本也吃到平板默认值。
  static bool get isLinuxTablet =>
      Platform.isLinux && isTablet && _devicePixelRatio >= 2;

  static double get _devicePixelRatio =>
      WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;

  /// 默认界面缩放（上游口径 1.0；Linux 触摸平板不再自动放大）。
  static double get defaultUiScale => 1.0;

  /// 全局界面缩放的可调上下限（单一来源：设置页滑块/输入校验/Pref clamp 都引用这里）。
  /// 上限与上游一致固定 2.0，下限 0.5。
  static const double fixedMaxUiScale = 2.0;
  static const double minSupportedUiScale = 0.5;

  /// 把存量/输入值 clamp 到 [minSupportedUiScale, fixedMaxUiScale]。
  static double clampUiScale(double value) =>
      value.clamp(minSupportedUiScale, fixedMaxUiScale).toDouble();

  static Size get size {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    return view.physicalSize / view.devicePixelRatio;
  }

  /// 文本输入是否由屏幕内软键盘承担（即需要为软键盘让位）。
  ///
  /// 与 [PlatformUtils.isMobile] 的唯一区别在 Linux：接物理键盘的桌面 Linux
  /// 不需要键盘避让；短边 ≥ 600 的 Linux 平板跑 phosh 一类移动合成器，软键盘
  /// 会盖住窗口底部，必须按移动端处理。只在需要键盘的路径上用它，不要替代
  /// isMobile（媒体通知、权限、文件路径等仍按 OS 区分）。
  static bool get usesOnScreenKeyboard =>
      PlatformUtils.isMobile || (Platform.isLinux && isTablet);

  static String get platformName => PlatformUtils.isDesktop
      ? 'desktop'
      : isTablet
      ? 'pad'
      : 'phone';

  /// 正常退出路径：先关本进程播放缓存代理并删掉会话目录，再退出。
  ///
  /// 桌面关窗（`WindowController.onClose`）与定时关闭的「退出 APP」都走这里；
  /// 直接调 [exitApp] 的同步硬退出（`exit(0)` / `TerminateProcess`）清不了
  /// 会话目录，靠下次启动时 `PlayCacheProxyServer` 首次清理按死 pid 扫描删除。
  static Future<void> shutdownAndExit() async {
    try {
      await PlayCacheProxyServer.instance.shutdown();
    } catch (_) {}
    exitApp();
  }

  /// 同步硬退出进程；需要清理播放缓存时用 [shutdownAndExit]。
  static void exitApp() {
    if (Platform.isWindows) {
      // flutter_inappwebview
      // 6.2.0-beta.2+ https://github.com/pichillilorenzo/flutter_inappwebview/issues/2482
      // 6.1.5 https://github.com/pichillilorenzo/flutter_inappwebview/issues/2512#issuecomment-3031039587
      final hProcess = kernel32.GetCurrentProcess();
      kernel32.TerminateProcess(hProcess, 0);
    } else {
      exit(0);
    }
  }

  static const desktopMinSize = nativeapi.Size(width: 400, height: 720);
}
