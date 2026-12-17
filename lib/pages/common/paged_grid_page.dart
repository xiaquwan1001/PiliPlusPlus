import 'package:piliplusplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:piliplusplus/common/widgets/loading_widget/http_error.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicatorState;

typedef PagedGridItemBuilder<T> = Widget Function(
  BuildContext context,
  T item,
  int index,
);

typedef PagedGridTailBuilder = Widget Function(BuildContext context);

/// member 从属列表页 / fav 列表页 / history / later / 榜单等共用的三态网格页骨架。
///
/// 只收口模板：refreshIndicator + CustomScrollView + SliverPadding + Obx 三态
/// （Loading → [skeleton] / Success 非空 → SliverGrid.builder /
/// 空或 Error → HttpError）+ 末项触发 `onLoadMore`。
/// scaffold、AppBar、gridDelegate、item 内容、空/错文案仍由调用页决定。
class PagedGridPage<T> extends StatefulWidget {
  const PagedGridPage({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.padding,
    this.gridDelegate,
    this.skeleton,
    this.header,
    this.scrollController,
    this.physics,
    this.refreshable = true,
    this.isClampingScrollPhysics = false,
    this.refreshKey,
    this.leading,
    this.loadMoreOnLastItem = true,
    this.emptyAsError = true,
    this.headerOnEmpty = false,
    this.wantKeepAlive = true,
    this.reverseItems = false,
    this.onRefresh,
    this.tail,
  });

  final CommonListController<dynamic, T> controller;
  final PagedGridItemBuilder<T> itemBuilder;

  /// SliverPadding 内边距（各页 top / safeSpace / 左右 viewPadding 各不相同）。
  final EdgeInsets padding;

  /// 为空时沿用 [GridMixin.gridDelegate]。
  final SliverGridDelegate? gridDelegate;

  /// Loading 态 sliver；为空时沿用 [GridMixin.gridSkeleton]。
  /// 传入自定义 [gridDelegate] 时应同时传入 skeleton，否则默认骨架会用默认 delegate。
  final Widget? skeleton;

  /// 网格之前的额外 sliver（如 audio 的浮动头）；默认只在 Success 非空时
  /// 渲染，传 `headerOnEmpty: true` 时空 Success 也保留。
  final Widget Function()? header;

  final ScrollController? scrollController;
  final ScrollPhysics? physics;
  final bool refreshable;
  final bool isClampingScrollPhysics;

  /// 可选：RefreshIndicator 的 key（榜单页用 controller.refreshKey 支持外部触发刷新）。
  final GlobalKey<RefreshIndicatorState>? refreshKey;

  /// 可选：SliverPadding 之前的常驻 sliver（如订阅详情 / 收藏夹详情页的 SliverAppBar）。
  final Widget? leading;

  /// 末项是否触发 `onLoadMore`（不翻页的榜单/必刷页传 false）。
  final bool loadMoreOnLastItem;

  /// Success 为空列表时是否按空态 HttpError 处理；false 时渲染 0 项网格。
  final bool emptyAsError;

  /// 空 Success 渲染 HttpError 时是否也保留 [header]（每周必看页）。
  final bool headerOnEmpty;

  /// 是否申请 keep-alive；原页面未用 AutomaticKeepAliveClientMixin 时传 false。
  final bool wantKeepAlive;

  /// 条目是否按倒序渲染（对齐 `SliverGridReverse`；只影响显示顺序，itemBuilder
  /// 收到的 index 仍为数据原下标）。
  final bool reverseItems;

  /// 可选：覆盖 RefreshIndicator 的 `onRefresh`（如 member_video 的「加载上一页并
  /// 保持位置」分支）；为空时用 `controller.onRefresh`。
  final Future<void> Function()? onRefresh;

  /// 可选：所有数据项之后的额外网格尾项（如收藏夹详情页的「没有更多了/加载中...」）。
  /// 存在时 `loadMoreOnLastItem` 在尾项渲染时触发（与旧 `index == response.length` 一致）。
  final PagedGridTailBuilder? tail;

  @override
  State<PagedGridPage<T>> createState() => _PagedGridPageState<T>();
}

class _PagedGridPageState<T> extends State<PagedGridPage<T>>
    with AutomaticKeepAliveClientMixin, GridMixin {
  @override
  bool get wantKeepAlive => widget.wantKeepAlive;

  @override
  void didUpdateWidget(covariant PagedGridPage<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wantKeepAlive != widget.wantKeepAlive) {
      updateKeepAlive();
    }
  }

  CommonListController<dynamic, T> get _controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scrollView = CustomScrollView(
      controller: widget.scrollController,
      physics: widget.physics ?? const AlwaysScrollableScrollPhysics(),
      slivers: [
        ?widget.leading,
        SliverPadding(
          padding: widget.padding,
          sliver: Obx(() => _buildBody(_controller.loadingState.value)),
        ),
      ],
    );
    if (!widget.refreshable) return scrollView;
    return refreshIndicator(
      key: widget.refreshKey,
      isClampingScrollPhysics: widget.isClampingScrollPhysics,
      onRefresh: widget.onRefresh ?? _controller.onRefresh,
      child: scrollView,
    );
  }

  Widget _buildBody(LoadingState<List<T>?> loadingState) {
    return switch (loadingState) {
      Loading() => widget.skeleton ?? gridSkeleton,
      Success(:final response) => _buildSuccessState(response),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _buildSuccessState(List<T>? response) {
    if (response != null && response.isNotEmpty) {
      return _buildSuccess(response);
    }
    if (!widget.emptyAsError) {
      return _buildSuccess(response ?? <T>[]);
    }
    final error = HttpError(onReload: _controller.onReload);
    if (widget.headerOnEmpty) {
      if (widget.header case final header?) {
        return SliverMainAxisGroup(slivers: [header(), error]);
      }
    }
    return error;
  }

  Widget _buildSuccess(List<T> response) {
    final tail = widget.tail;
    final grid = SliverGrid.builder(
      gridDelegate: widget.gridDelegate ?? gridDelegate,
      itemBuilder: (context, index) {
        if (tail != null && index == response.length) {
          if (widget.loadMoreOnLastItem) {
            _controller.onLoadMore();
          }
          return tail(context);
        }
        if (tail == null &&
            widget.loadMoreOnLastItem &&
            index == response.length - 1) {
          _controller.onLoadMore();
        }
        final itemIndex = widget.reverseItems
            ? response.length - 1 - index
            : index;
        return widget.itemBuilder(context, response[itemIndex], itemIndex);
      },
      itemCount: response.length + (tail != null ? 1 : 0),
    );
    if (widget.header case final header?) {
      return SliverMainAxisGroup(slivers: [header(), grid]);
    }
    return grid;
  }
}
