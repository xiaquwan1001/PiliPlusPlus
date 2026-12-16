import 'package:piliplusplus/common/widgets/video_card/video_card_h.dart';
import 'package:piliplusplus/models/model_hot_video_item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/rank/zone/controller.dart';
import 'package:piliplusplus/pages/rank/zone/widget/pgc_rank_item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class ZonePage extends StatefulWidget {
  const ZonePage({super.key, this.rid, this.seasonType});

  final int? rid;
  final int? seasonType;

  @override
  State<ZonePage> createState() => _ZonePageState();
}

class _ZonePageState extends State<ZonePage>
    with AutomaticKeepAliveClientMixin {
  late final ZoneController controller;

  @override
  void initState() {
    controller = Get.put(
      ZoneController(rid: widget.rid, seasonType: widget.seasonType),
      tag: '${widget.rid}${widget.seasonType}',
    );
    super.initState();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PagedGridPage<dynamic>(
      controller: controller,
      padding: const EdgeInsets.only(top: 7, bottom: 100),
      scrollController: controller.scrollController,
      refreshKey: controller.refreshKey,
      loadMoreOnLastItem: false,
      wantKeepAlive: false,
      itemBuilder: (context, item, index) {
        if (item is HotVideoItemModel) {
          return VideoCardH(
            videoItem: item,
            onRemove: () => controller.loadingState
              ..value.dataOrNull?.removeAt(index)
              ..refresh(),
          );
        }
        return PgcRankItem(item: item);
      },
    );
  }
}
