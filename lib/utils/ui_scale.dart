import 'package:piliplusplus/common/widgets/scale_app.dart';
import 'package:piliplusplus/utils/device_utils.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

/// 全局界面缩放（`uiScale`）的运行时唯一出口。
///
/// 缩放**同时**要落两处，且必须是同一个数：
/// 1. binding 层：[ScaledWidgetsFlutterBinding.scaleFactor] 改 ViewConfiguration
///    （逻辑约束 = 物理 / (dpr × scale)），整棵树的布局、字号、触控靶一起变；
/// 2. 内容层：`MyApp.contentMediaQuery` 把 `MediaQuery` 的 size / padding /
///    viewInsets / dpr 按同一份缩放折算（`MediaQueryData.fromView` 读的是原始
///    `view.devicePixelRatio`，不会自己跟随 ViewConfiguration）。
///
/// 本文件只做「一个数 + 一条应用路径」，两处消费者都读它：
/// - 启动时 `main()` 从 `Pref.uiScale` 播一次；
/// - 设置页保存/重置时调 [applyUiScale]（立刻生效，不需要重启）。
final ValueNotifier<double> uiScaleNotifier = ValueNotifier<double>(1.0);

/// 应用一档全局缩放（自动 clamp 到 `[minSupportedUiScale, fixedMaxUiScale]`）。
///
/// 返回实际生效的值，方便设置页/测试核对 clamp 结果。
double applyUiScale(double value) {
  final scale = DeviceUtils.clampUiScale(value);
  uiScaleNotifier.value = scale;
  // 纯 Dart/widget 测试里没有 ScaledWidgetsFlutterBinding，只更新通知值。
  ScaledWidgetsFlutterBinding.maybeInstance?.scaleFactor = scale;
  return scale;
}

/// 启动时把存量偏好播到 binding 与内容层（`GStorage` 就绪之后调用）。
void initUiScale() => applyUiScale(Pref.uiScale);
