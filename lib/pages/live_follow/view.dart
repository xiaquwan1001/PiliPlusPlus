import 'package:piliplusplus/common/skeleton/video_card_v.dart';
import 'package:piliplusplus/common/sliver_single_child_delegate.dart';
import 'package:piliplusplus/common/style.dart';
import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/models_new/live/live_follow/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/live_follow/controller.dart';
import 'package:piliplusplus/pages/live_follow/widgets/live_item_follow.dart';
import 'package:piliplusplus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveFollowPage extends StatefulWidget {
  const LiveFollowPage({super.key});

  @override
  State<LiveFollowPage> createState() => _LiveFollowPageState();
}

class _LiveFollowPageState extends State<LiveFollowPage> {
  final _controller = Get.put(LiveFollowController());

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: AppBar(
        title: Obx(
          () {
            final count = _controller.count.value;
            return Text(count != null ? '$count人正在直播' : '关注直播');
          },
        ),
      ),
      body: PagedGridPage<LiveFollowItem>(
        controller: _controller,
        padding: EdgeInsets.only(
          left: Style.safeSpace + padding.left,
          right: Style.safeSpace + padding.right,
          bottom: padding.bottom + 100,
        ),
        gridDelegate: gridDelegate,
        skeleton: SliverGrid(
          gridDelegate: gridDelegate,
          delegate: const SliverSingleChildDelegate(
            count: 10,
            child: VideoCardVSkeleton(),
          ),
        ),
        wantKeepAlive: false,
        itemBuilder: (context, item, index) => LiveCardVFollow(
          liveItem: item,
        ),
      ),
    );
  }

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Grid.smallCardWidth,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
  );
}
