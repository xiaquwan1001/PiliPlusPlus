import 'package:piliplusplus/common/widgets/image/network_img_layer.dart';
import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/common/widgets/video_card/video_card_h.dart';
import 'package:piliplusplus/common/widgets/view_safe_area.dart';
import 'package:piliplusplus/models/common/home_tab_type.dart';
import 'package:piliplusplus/models/model_hot_video_item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/home/controller.dart';
import 'package:piliplusplus/pages/hot/controller.dart';
import 'package:piliplusplus/pages/rank/view.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class HotPage extends StatefulWidget {
  const HotPage({super.key});

  @override
  State<HotPage> createState() => _HotPageState();
}

class _HotPageState extends State<HotPage>
    with AutomaticKeepAliveClientMixin {
  final HotController controller = Get.put(HotController());

  @override
  bool get wantKeepAlive => true;

  Widget _buildEntranceItem({
    required String iconUrl,
    required String title,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        spacing: 4,
        mainAxisSize: MainAxisSize.min,
        children: [
          NetworkImgLayer(
            width: 35,
            height: 35,
            type: .emote,
            src: iconUrl,
          ),
          Text(
            title,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PagedGridPage<HotVideoItemModel>(
      controller: controller,
      padding: const EdgeInsets.only(top: 7, bottom: 100),
      scrollController: controller.scrollController,
      refreshKey: controller.refreshKey,
      wantKeepAlive: false,
      leading: Pref.showHotRcmd
          ? SliverToBoxAdapter(
              child: Padding(
                padding: const .only(left: 12, top: 12, right: 12),
                child: Row(
                  mainAxisAlignment: .spaceEvenly,
                  children: [
                    _buildEntranceItem(
                      iconUrl: 'https://i0.hdslb.com/bfs/archive/a3f11218aaf4521b4967db2ae164ecd3052586b9.png',
                      title: '排行榜',
                      onTap: () {
                        try {
                          final homeController = Get.find<HomeController>();
                          final index = homeController.tabs.indexOf(
                            HomeTabType.rank,
                          );
                          if (index != -1) {
                            homeController.tabController.animateTo(index);
                          } else {
                            Get.to(
                              SimpleScaffold(
                                appBar: AppBar(title: const Text('排行榜')),
                                body: const ViewSafeArea(child: RankPage()),
                              ),
                            );
                          }
                        } catch (_) {}
                      },
                    ),
                    _buildEntranceItem(
                      iconUrl: 'https://i0.hdslb.com/bfs/archive/552ebe8c4794aeef30ebd1568b59ad35f15e21ad.png',
                      title: '每周必看',
                      onTap: () => Get.toNamed('/popularSeries'),
                    ),
                    _buildEntranceItem(
                      iconUrl: 'https://i0.hdslb.com/bfs/archive/3693ec9335b78ca57353ac0734f36a46f3d179a9.png',
                      title: '入站必刷',
                      onTap: () => Get.toNamed('/popularPrecious'),
                    ),
                  ],
                ),
              ),
            )
          : null,
      itemBuilder: (context, item, index) => VideoCardH(
        videoItem: item,
        onRemove: () => controller.loadingState
          ..value.dataOrNull?.removeAt(index)
          ..refresh(),
      ),
    );
  }
}
