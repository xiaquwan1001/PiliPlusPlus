import 'dart:async' show scheduleMicrotask;
import 'dart:collection' show Queue;
import 'dart:ui' show PointerDataPacket;

import 'package:flutter/gestures.dart' show PointerEventConverter;
import 'package:flutter/rendering.dart' show RenderView, ViewConfiguration;
import 'package:flutter/widgets.dart';

/// 全局界面缩放（`uiScale`）的 binding 侧实现。
///
/// ref https://github.com/LastMonopoly/scaled_app
///
/// 缩放作用在 **ViewConfiguration** 上：逻辑约束 = 物理尺寸 / (dpr ×
/// [scaleFactor])，于是 300 dp 宽的机器在 1.5 倍下拿到 200 dp 的逻辑宽，整棵树
/// （布局、字号、触控靶）一起放大。`MediaQuery.size` 不会自动跟随（`MediaQueryData
/// .fromView` 读的是原始 `view.devicePixelRatio`），所以 `MyApp.contentMediaQuery`
/// 必须做同一份除法，两处口径由 [uiScaleNotifier] 保证同源（见
/// `lib/utils/ui_scale.dart`）。
class ScaledWidgetsFlutterBinding extends WidgetsFlutterBinding {
  ScaledWidgetsFlutterBinding._({this._scaleFactor = 1.0});

  /// Calculate scale factor from device size.
  double _scaleFactor;

  double get scaleFactor => _scaleFactor;

  /// 修改缩放系数并立刻重排：`handleMetricsChanged()` 会为每个 RenderView
  /// 重建 ViewConfiguration（`createViewConfigurationFor`），整棵树按新逻辑宽
  /// 重排，不需要重启。
  set scaleFactor(double scaleFactor) {
    if (_scaleFactor == scaleFactor) return;
    _scaleFactor = scaleFactor;
    handleMetricsChanged();
  }

  /// 缩放后的 dpr（`createViewConfigurationFor` 里随每次配置更新）。
  /// 初值取 1 而不是 0：指针事件若早于首个 ViewConfiguration 到达，
  /// 0 会让 `PointerEventConverter` 除出 NaN 坐标。
  double devicePixelRatioScaled = 1;

  static ScaledWidgetsFlutterBinding? _binding;

  static ScaledWidgetsFlutterBinding get instance => _binding!;

  /// 已初始化时返回 binding，否则 null（纯 widget 测试里 binding 是
  /// `TestWidgetsFlutterBinding`，缩放只影响 MediaQuery 一侧）。
  static ScaledWidgetsFlutterBinding? get maybeInstance => _binding;

  /// Scaling will be applied based on [scaleFactor] callback.
  ///
  static WidgetsBinding ensureInitialized({double scaleFactor = 1.0}) =>
      _binding ??= ScaledWidgetsFlutterBinding._(scaleFactor: scaleFactor);

  /// 覆盖 [RendererBinding.createViewConfigurationFor]：把 [scaleFactor] 折进
  /// dpr，逻辑约束因此变成 `物理 / (dpr × scale)`。
  @override
  ViewConfiguration createViewConfigurationFor(RenderView renderView) {
    final view = renderView.flutterView;
    final devicePixelRatio = view.devicePixelRatio;
    devicePixelRatioScaled = devicePixelRatio * _scaleFactor;
    final BoxConstraints physicalConstraints =
        BoxConstraints.fromViewConstraints(view.physicalConstraints);
    return ViewConfiguration(
      physicalConstraints: physicalConstraints,
      logicalConstraints: physicalConstraints / devicePixelRatioScaled,
      devicePixelRatio: devicePixelRatioScaled,
    );
  }

  /// Adapted from [GestureBinding.initInstances]
  @override
  void initInstances() {
    super.initInstances();
    platformDispatcher.onPointerDataPacket = _handlePointerDataPacket;
  }

  @override
  void unlocked() {
    super.unlocked();
    _flushPointerEventQueue();
  }

  final Queue<PointerEvent> _pendingPointerEvents = Queue<PointerEvent>();

  /// When we scale UI using [ViewConfiguration], [ui.window] stays the same.
  ///
  /// [GestureBinding] uses [platformDispatcher.implicitView.devicePixelRatio] for calculations,
  /// so we override corresponding methods.
  ///
  void _handlePointerDataPacket(PointerDataPacket packet) {
    // We convert pointer data to logical pixels so that e.g. the touch slop can be
    // defined in a device-independent manner.
    try {
      _pendingPointerEvents.addAll(
        PointerEventConverter.expand(packet.data, _devicePixelRatioForView),
      );
      if (!locked) {
        _flushPointerEventQueue();
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'gestures library',
          context: ErrorDescription('while handling a pointer data packet'),
        ),
      );
    }
  }

  double? _devicePixelRatioForView(int viewId) =>
      devicePixelRatioScaled > 0 ? devicePixelRatioScaled : null;

  /// Dispatch a [PointerCancelEvent] for the given pointer soon.
  ///
  /// The pointer event will be dispatched before the next pointer event and
  /// before the end of the microtask but not within this function.
  @override
  void cancelPointer(int pointer) {
    if (_pendingPointerEvents.isEmpty && !locked) {
      scheduleMicrotask(_flushPointerEventQueue);
    }
    _pendingPointerEvents.addFirst(PointerCancelEvent(pointer: pointer));
  }

  void _flushPointerEventQueue() {
    assert(!locked);

    while (_pendingPointerEvents.isNotEmpty) {
      handlePointerEvent(_pendingPointerEvents.removeFirst());
    }
  }
}
