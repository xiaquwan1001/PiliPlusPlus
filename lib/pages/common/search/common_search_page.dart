import 'package:piliplusplus/common/widgets/appbar/appbar.dart';
import 'package:piliplusplus/common/widgets/flutter/pop_scope.dart';
import 'package:piliplusplus/common/widgets/loading_widget/http_error.dart';
import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/common/widgets/view_insets_safe_area.dart';
import 'package:piliplusplus/common/widgets/view_sliver_safe_area.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/common/multi_select/base.dart';
import 'package:piliplusplus/pages/common/search/common_search_controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

abstract class CommonSearchPageState<S extends StatefulWidget, R, T>
    extends State<S> {
  CommonSearchController<R, T> get controller;

  List<Widget>? get extraActions => null;

  List<Widget>? get multiSelectActions => null;

  @override
  Widget build(BuildContext context) {
    if (controller case final MultiSelectBase multiCtr) {
      final body = _buildScaffoldBody();
      return Obx(() {
        final enableMultiSelect = multiCtr.enableMultiSelect.value;
        return popScope(
          canPop: !enableMultiSelect,
          onPopInvokedWithResult: (didPop, result) {
            if (enableMultiSelect) {
              multiCtr.handleSelect();
            }
          },
          child: SimpleScaffold(
            appBar: _buildBar(true),
            body: body,
          ),
        );
      });
    }
    return _build(false);
  }

  Widget _build(bool multiSelect) {
    return SimpleScaffold(
      appBar: _buildBar(multiSelect),
      body: _buildScaffoldBody(),
    );
  }

  Widget _buildScaffoldBody() {
    return ViewInsetsSafeArea(
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: controller.scrollController,
        slivers: [
          ViewSliverSafeArea(
            sliver: Obx(() {
              // 列表项在 build 中读取 controller.enableMultiSelect（点击/长按语义），
              // 因此网格随多选开关刷新；外层 Obx 只包 popScope 与 AppBar。
              if (controller case final MultiSelectBase multiCtr) {
                final _ = multiCtr.enableMultiSelect.value;
              }
              return _buildBody(controller.loadingState.value);
            }),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildBar(bool multiSelect) {
    final AppBar bar = AppBar(
      actions: [
        IconButton(
          tooltip: '搜索',
          onPressed: controller.onRefresh,
          icon: const Icon(Icons.search_outlined, size: 22),
        ),
        ...?extraActions,
        const SizedBox(width: 10),
      ],
      title: TextField(
        autofocus: true,
        focusNode: controller.focusNode,
        controller: controller.editController,
        textInputAction: TextInputAction.search,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: '搜索',
          visualDensity: .standard,
          border: InputBorder.none,
          suffixIcon: IconButton(
            tooltip: '清空',
            icon: const Icon(Icons.clear, size: 22),
            onPressed: () => controller
              ..loadingState.value = LoadingState.loading()
              ..onClear()
              ..focusNode.requestFocus(),
          ),
        ),
        onSubmitted: (value) => controller.onRefresh(),
      ),
    );
    if (multiSelect) {
      return MultiSelectAppBarWidget(
        ctr: controller as MultiSelectBase,
        actions: multiSelectActions,
        child: bar,
      );
    }
    return bar;
  }

  Widget _buildBody(LoadingState<List<T>?> loadingState) {
    return switch (loadingState) {
      Loading() => const HttpError(),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? buildList(response)
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget buildList(List<T> list);
}
