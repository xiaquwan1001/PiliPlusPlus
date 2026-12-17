import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/common/widgets/flutter/pop_scope.dart' as ps;
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/common/multi_select/base.dart';
import 'package:piliplusplus/pages/common/search/common_search_controller.dart';
import 'package:piliplusplus/pages/common/search/common_search_page.dart';
import 'package:piliplusplus/utils/storage.dart';

import '../../utils/fake_box.dart';

/// A2-02：`CommonSearchPageState.build` 的 MultiSelectBase 分支整页 Obx 收窄后
/// 的回归 + 重建域探针（popScope / AppBar 在外层 Obx；列表网格单独随
/// enableMultiSelect 重建，body 的 CustomScrollView 不重建）。

class _ProbeItem with MultiSelectData {
  _ProbeItem(this.name);

  final String name;
}

class _ProbeSearchController extends CommonSearchController<String, _ProbeItem>
    with CommonMultiSelectMixin<_ProbeItem> {
  @override
  Future<LoadingState<String>> customGetData() async => const Error('unused');

  @override
  void onRemove() {}
}

class _ProbeSearchPage extends StatefulWidget {
  const _ProbeSearchPage({required this.controller});

  final _ProbeSearchController controller;

  @override
  State<_ProbeSearchPage> createState() => _ProbeSearchPageState();
}

class _ProbeSearchPageState
    extends CommonSearchPageState<_ProbeSearchPage, String, _ProbeItem> {
  @override
  _ProbeSearchController get controller => widget.controller;

  @override
  Widget buildList(List<_ProbeItem> list) {
    return SliverList.builder(
      itemCount: list.length,
      itemBuilder: (context, index) {
        final item = list[index];
        // 与真实列表项（DetailItem / VideoCardHLater / HistoryItem 等）同口径：
        // build 时读取 enableMultiSelect 并捕获到点击闭包。
        final enableMultiSelect = controller.enableMultiSelect.value;
        return InkWell(
          onTap: () {
            if (enableMultiSelect) {
              controller.onSelect(item);
            }
          },
          child: SizedBox(
            height: 40,
            child: Text('${item.name}:$enableMultiSelect:${item.checked}'),
          ),
        );
      },
    );
  }
}

bool _canPop(WidgetTester tester) => tester
    .widget<ps.PopScope>(
      find.byWidgetPredicate((widget) => widget is ps.PopScope),
    )
    .canPop;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GStorage.setting = FakeBox<dynamic>('setting');
  });

  late _ProbeSearchController controller;

  setUp(() {
    Get.testMode = true;
    controller = _ProbeSearchController();
    controller.loadingState.value = Success<List<_ProbeItem>?>([
      _ProbeItem('a'),
      _ProbeItem('b'),
    ]);
  });

  tearDown(() {
    controller.dispose();
    Get.reset();
    Get.routing.args = null;
    Get.parameters = {};
  });

  testWidgets('切多选：popScope/AppBar 更新、body 未重建、列表项随开关重建', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(home: _ProbeSearchPage(controller: controller)),
    );
    await tester.pump();

    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('a:false:false'), findsOneWidget);
    expect(find.text('b:false:false'), findsOneWidget);
    expect(_canPop(tester), isTrue);
    expect(find.text('已选: 0'), findsNothing);
    final scrollBefore = tester.widget<CustomScrollView>(
      find.byType(CustomScrollView),
    );

    controller.enableMultiSelect.value = true;
    await tester.pump();

    expect(_canPop(tester), isFalse);
    expect(find.text('已选: 0'), findsOneWidget);
    expect(find.text('a:true:false'), findsOneWidget);
    expect(find.text('b:true:false'), findsOneWidget);
    expect(
      identical(
        tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
        scrollBefore,
      ),
      isTrue,
      reason: 'body 子树在重建域外（同一 CustomScrollView 实例）',
    );

    // 列表项闭包拿到新的 enableMultiSelect=true：点条目应触发多选而非空操作。
    await tester.tap(find.text('a:true:false'));
    await tester.pump();

    expect(find.text('a:true:true'), findsOneWidget);
    expect(find.text('已选: 1'), findsOneWidget);
  });

  testWidgets('非 MultiSelectBase 控制器：保持原路径（无 popScope/多选栏）', (tester) async {
    final plain = _PlainSearchController()
      ..loadingState.value = Success<List<_ProbeItem>?>([_ProbeItem('c')]);
    addTearDown(plain.dispose);

    await tester.pumpWidget(
      GetMaterialApp(home: _PlainSearchPage(controller: plain)),
    );
    await tester.pump();

    expect(find.text('c'), findsOneWidget);
    expect(find.text('已选: 0'), findsNothing);
    expect(find.byType(ps.PopScope), findsNothing);
  });
}

class _PlainSearchController
    extends CommonSearchController<String, _ProbeItem> {
  @override
  Future<LoadingState<String>> customGetData() async => const Error('unused');
}

class _PlainSearchPage extends StatefulWidget {
  const _PlainSearchPage({required this.controller});

  final _PlainSearchController controller;

  @override
  State<_PlainSearchPage> createState() => _PlainSearchPageState();
}

class _PlainSearchPageState
    extends CommonSearchPageState<_PlainSearchPage, String, _ProbeItem> {
  @override
  _PlainSearchController get controller => widget.controller;

  @override
  Widget buildList(List<_ProbeItem> list) {
    return SliverList.builder(
      itemCount: list.length,
      itemBuilder: (context, index) => Text(list[index].name),
    );
  }
}
