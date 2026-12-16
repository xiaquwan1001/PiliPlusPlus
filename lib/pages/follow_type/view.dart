import 'package:piliplusplus/common/skeleton/msg_feed_top.dart';
import 'package:piliplusplus/common/sliver_single_child_delegate.dart';
import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/models_new/follow/list.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/follow/widgets/follow_item.dart';
import 'package:piliplusplus/pages/follow_type/controller.dart';
import 'package:piliplusplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart'
    hide SliverGridDelegateWithMaxCrossAxisExtent;

abstract class FollowTypePageState<T extends StatefulWidget> extends State<T> {
  FollowTypeController get controller;

  PreferredSizeWidget? get appBar;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: appBar,
      body: PagedGridPage<FollowItemModel>(
        controller: controller,
        padding: EdgeInsets.only(
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom + 100,
        ),
        gridDelegate: gridDelegate,
        skeleton: SliverGrid(
          gridDelegate: gridDelegate,
          delegate: const SliverSingleChildDelegate(
            count: 16,
            child: MsgFeedTopSkeleton(),
          ),
        ),
        wantKeepAlive: false,
        itemBuilder: (context, item, index) => buildItem(index, item),
      ),
    );
  }

  late final gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: Grid.smallCardWidth * 2,
    mainAxisExtent: 66,
  );

  Widget buildItem(int index, FollowItemModel item) => FollowItem(item: item);
}
