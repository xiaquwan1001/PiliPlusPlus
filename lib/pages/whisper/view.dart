import 'dart:math' as math;

import 'package:piliplusplus/common/skeleton/whisper_item.dart';
import 'package:piliplusplus/common/sliver_single_child_delegate.dart';
import 'package:piliplusplus/common/style/app_metrics.dart';
import 'package:piliplusplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:piliplusplus/common/widgets/loading_widget/http_error.dart';
import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/grpc/bilibili/app/im/v1.pb.dart' show Session;
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/whisper/controller.dart';
import 'package:piliplusplus/pages/whisper/widgets/item.dart';
import 'package:piliplusplus/utils/extension/theme_ext.dart';
import 'package:piliplusplus/utils/extension/three_dot_ext.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        ContainerRenderObjectMixin,
        MultiChildLayoutParentData,
        RenderBoxContainerDefaultsMixin;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class WhisperPage extends StatefulWidget {
  const WhisperPage({super.key});

  @override
  State<WhisperPage> createState() => _WhisperPageState();
}

class _WhisperPageState extends State<WhisperPage> {
  final _controller = Get.put(WhisperController());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('消息'),
        actions: [
          IconButton(
            tooltip: '新增粉丝',
            onPressed: () => Get.toNamed(
              '/webview',
              parameters: {
                'url':
                    'https://www.bilibili.com/h5/follow/newFans?navhide=1&${ThemeUtils.themeUrl(theme.isDark)}',
              },
            ),
            icon: const Icon(Icons.account_circle_outlined),
          ),
          Obx(() {
            final outsideItem = _controller.outsideItem.value;
            if (outsideItem != null && outsideItem.isNotEmpty) {
              return Row(
                mainAxisSize: .min,
                children: outsideItem.map((e) {
                  return IconButton(
                    tooltip: e.hasTitle() ? e.title : null,
                    onPressed: () => e.type.action(
                      context: context,
                      controller: _controller,
                      item: e,
                    ),
                    icon: e.type.icon,
                  );
                }).toList(),
              );
            }
            return const SizedBox.shrink();
          }),
          Obx(() {
            final threeDotItems = _controller.threeDotItems.value;
            if (threeDotItems != null && threeDotItems.isNotEmpty) {
              return PopupMenuButton(
                itemBuilder: (context) {
                  return threeDotItems
                      .map(
                        (e) => PopupMenuItem(
                          onTap: () => e.type.action(
                            context: context,
                            controller: _controller,
                            item: e,
                          ),
                          child: Row(
                            children: [
                              e.type.icon,
                              Text('  ${e.title}'),
                            ],
                          ),
                        ),
                      )
                      .toList();
                },
              );
            }
            return const SizedBox.shrink();
          }),
          const SizedBox(width: 5),
        ],
      ),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildTopItems(padding),
            SliverPadding(
              padding: EdgeInsets.only(bottom: padding.bottom + 100),
              sliver: Obx(() => _buildBody(_controller.loadingState.value)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<Session>?> loadingState) {
    switch (loadingState) {
      case Loading():
        return const SliverPrototypeExtentList(
          prototypeItem: WhisperItemSkeleton(),
          delegate: SliverSingleChildDelegate(
            count: 12,
            child: WhisperItemSkeleton(),
          ),
        );
      case Success(:final response):
        if (response != null && response.isNotEmpty) {
          final divider = Divider(
            indent: 72,
            endIndent: 20,
            height: 0,
            color: Colors.grey.withValues(alpha: 0.1),
          );
          return SliverList.separated(
            itemCount: response.length,
            itemBuilder: (context, index) {
              if (index == response.length - 1) {
                _controller.onLoadMore();
              }
              final item = response[index];
              return WhisperSessionItem(
                item: item,
                onSetTop: (isTop, id) =>
                    _controller.onSetTop(item, index, isTop, id),
                onSetMute: (isMuted, talkerUid) =>
                    _controller.onSetMute(item, isMuted, talkerUid),
                onRemove: (talkerId) => _controller.onRemove(index, talkerId),
              );
            },
            separatorBuilder: (context, index) => divider,
          );
        }
        return HttpError(onReload: _controller.onReload);
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: _controller.onReload,
        );
    }
  }

  Widget _buildTopItems(EdgeInsets padding) {
    return SliverPadding(
      padding: EdgeInsets.only(left: padding.left, right: padding.right),
      sliver: SliverToBoxAdapter(
        child: WhisperTopItemsWrap(
          children: List.generate(_controller.msgFeedTopItems.length, (index) {
            final item = _controller.msgFeedTopItems[index];
            return Obx(
              () => WhisperTopItem(
                icon: item.icon,
                name: item.name,
                count: _controller.unreadCounts[index],
                onTap: () {
                  if (!item.enabled) {
                    SmartDialog.showToast('已禁用');
                    return;
                  }
                  _controller.unreadCounts[index] = 0;
                  Get.toNamed(item.route);
                },
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// 私信首页顶部入口条（UIAUDIT-B B12）。
///
/// 上游是 `Row(spaceEvenly)`：4 个入口各 10 padding × 2 + max(44, 44/文本宽)。
/// textScale 2.0 时 13sp 文本翻倍 ⇒ 总宽 ≈460 dp > 360 dp，最后一个入口被
/// 推出屏幕（Row 不裁切）。
///
/// 换行口径（2026-12-14 修正回归）：**不缩字号**，够宽时一行均分；放不下时
/// 按「均分」折行（4 个 ⇒ 2+2），不用 `Wrap` 的贪心装箱（4 个会挤成 3+1，
/// 最后一行只剩一个孤零零的入口）。横向间距从 10 dp 收到 [AppMetrics.spaceXs]
/// （4 dp），让 300 dp 机开常见缩放/中等字号后仍尽量留在同一行。
class WhisperTopItemsWrap extends StatelessWidget {
  const WhisperTopItemsWrap({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return _WhisperEntryRows(
      runSpacing: AppMetrics.spaceXs(context),
      children: children,
    );
  }
}

class _WhisperEntryRows extends MultiChildRenderObjectWidget {
  const _WhisperEntryRows({
    required this.runSpacing,
    required super.children,
  });

  final double runSpacing;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWhisperEntryRows(runSpacing);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderWhisperEntryRows renderObject,
  ) {
    renderObject.runSpacing = runSpacing;
  }
}

/// 行内 `spaceEvenly` + 跨行均分折行的多子布局（[WhisperTopItemsWrap] 的实现）。
///
/// 行数取「能放下的最少行数」：先试 1 行；放不下就把 n 个子项**尽量均分**到
/// R 行（n=4、R=2 ⇒ 2+2；若某个 R 行仍有行超宽则继续加行，最差 1 列/行）。
/// 每行内部水平 `spaceEvenly`（与上游 `Row(spaceEvenly)` 视觉一致）、
/// 垂直居中（原 `WrapCrossAlignment.center`）。
class _RenderWhisperEntryRows extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MultiChildLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MultiChildLayoutParentData> {
  _RenderWhisperEntryRows(this._runSpacing);

  double _runSpacing;
  double get runSpacing => _runSpacing;
  set runSpacing(double value) {
    if (_runSpacing == value) {
      return;
    }
    _runSpacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MultiChildLayoutParentData) {
      child.parentData = MultiChildLayoutParentData();
    }
  }

  /// 把 [count] 个子项尽量均分到 [rowCount] 行：前 `count % rowCount` 行多 1 个。
  static List<List<int>> _balancedRows(int count, int rowCount) {
    final base = count ~/ rowCount;
    final extra = count % rowCount;
    final rows = <List<int>>[];
    var index = 0;
    for (var r = 0; r < rowCount; r++) {
      final len = base + (r < extra ? 1 : 0);
      rows.add([for (var i = 0; i < len; i++) index++]);
    }
    return rows;
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final children = <RenderBox>[];
    for (
      RenderBox? child = firstChild;
      child != null;
      child = childAfter(child)
    ) {
      child.layout(BoxConstraints(maxWidth: constraints.maxWidth),
          parentUsesSize: true);
      children.add(child);
    }
    if (children.isEmpty) {
      size = constraints.smallest;
      return;
    }

    final maxWidth = constraints.maxWidth;
    late List<List<int>> rows;
    for (var rowCount = 1; rowCount <= children.length; rowCount++) {
      rows = _balancedRows(children.length, rowCount);
      final fits = rows.every((row) {
        var extent = 0.0;
        for (final i in row) {
          extent += children[i].size.width;
        }
        return extent <= maxWidth + 0.001;
      });
      if (fits) {
        break;
      }
    }

    final rowWidths = <double>[];
    final rowHeights = <double>[];
    for (final row in rows) {
      var extent = 0.0;
      var height = 0.0;
      for (final i in row) {
        extent += children[i].size.width;
        height = math.max(height, children[i].size.height);
      }
      rowWidths.add(extent);
      rowHeights.add(height);
    }
    final contentWidth = rowWidths.reduce(math.max);
    final totalHeight =
        rowHeights.fold<double>(0.0, (sum, h) => sum + h) +
        _runSpacing * (rows.length - 1);
    size = constraints.constrain(Size(contentWidth, totalHeight));

    var y = 0.0;
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      final rowHeight = rowHeights[r];
      final free = math.max(0.0, size.width - rowWidths[r]);
      final gap = free / (row.length + 1);
      var x = gap;
      for (final i in row) {
        final child = children[i];
        final dy = (rowHeight - child.size.height) / 2;
        (child.parentData as MultiChildLayoutParentData).offset = Offset(
          x,
          y + dy,
        );
        x += child.size.width + gap;
      }
      y += rowHeight + _runSpacing;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}

/// 私信顶部入口单元（UIAUDIT-B B12）。宽高由内容决定，入口条的换行由
/// [WhisperTopItemsWrap] 负责。
class WhisperTopItem extends StatelessWidget {
  const WhisperTopItem({
    super.key,
    required this.icon,
    required this.name,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String name;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppMetrics.spaceXs(context),
          vertical: 10,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: count > 0,
              label: Text(" $count "),
              alignment: Alignment.topRight,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.onInverseSurface,
                ),
                child: Icon(icon, size: 20, color: theme.colorScheme.primary),
              ),
            ),
            const SizedBox(height: 6),
            Text(name, style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
