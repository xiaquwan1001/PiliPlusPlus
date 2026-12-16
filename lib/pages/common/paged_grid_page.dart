import 'package:piliplusplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:piliplusplus/common/widgets/loading_widget/http_error.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

typedef PagedGridItemBuilder<T> = Widget Function(
  BuildContext context,
  T item,
  int index,
);

/// member 从属列表页 / fav 列表页共用的三态网格页骨架。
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

  /// Success 非空时网格之前的额外 sliver（如 audio 的浮动头）。
  final Widget Function()? header;

  final ScrollController? scrollController;
  final ScrollPhysics? physics;
  final bool refreshable;
  final bool isClampingScrollPhysics;

  @override
  State<PagedGridPage<T>> createState() => _PagedGridPageState<T>();
}

class _PagedGridPageState<T> extends State<PagedGridPage<T>>
    with AutomaticKeepAliveClientMixin, GridMixin {
  @override
  bool get wantKeepAlive => true;

  CommonListController<dynamic, T> get _controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scrollView = CustomScrollView(
      controller: widget.scrollController,
      physics: widget.physics ?? const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: widget.padding,
          sliver: Obx(() => _buildBody(_controller.loadingState.value)),
        ),
      ],
    );
    if (!widget.refreshable) return scrollView;
    return refreshIndicator(
      isClampingScrollPhysics: widget.isClampingScrollPhysics,
      onRefresh: _controller.onRefresh,
      child: scrollView,
    );
  }

  Widget _buildBody(LoadingState<List<T>?> loadingState) {
    return switch (loadingState) {
      Loading() => widget.skeleton ?? gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? _buildSuccess(response)
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _buildSuccess(List<T> response) {
    final grid = SliverGrid.builder(
      gridDelegate: widget.gridDelegate ?? gridDelegate,
      itemBuilder: (context, index) {
        if (index == response.length - 1) {
          _controller.onLoadMore();
        }
        return widget.itemBuilder(context, response[index], index);
      },
      itemCount: response.length,
    );
    if (widget.header case final header?) {
      return SliverMainAxisGroup(slivers: [header(), grid]);
    }
    return grid;
  }
}
