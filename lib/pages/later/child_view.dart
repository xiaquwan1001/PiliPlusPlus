import 'package:piliplusplus/models/common/later_view_type.dart';
import 'package:piliplusplus/models/common/video/source_type.dart';
import 'package:piliplusplus/models_new/later/list.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/later/base_controller.dart';
import 'package:piliplusplus/pages/later/controller.dart';
import 'package:piliplusplus/pages/later/widgets/video_card_h_later.dart';
import 'package:piliplusplus/utils/extension/get_ext.dart';
import 'package:piliplusplus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LaterViewChildPage extends StatefulWidget {
  const LaterViewChildPage({
    super.key,
    required this.laterViewType,
  });

  final LaterViewType laterViewType;

  @override
  State<LaterViewChildPage> createState() => _LaterViewChildPageState();
}

class _LaterViewChildPageState extends State<LaterViewChildPage>
    with AutomaticKeepAliveClientMixin {
  late final LaterController _laterController;
  late final _baseCtr = Get.putOrFind(LaterBaseController.new);

  @override
  void initState() {
    super.initState();
    _laterController = Get.put(
      LaterController(widget.laterViewType),
      tag: widget.laterViewType.type.toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return PagedGridPage<LaterItemModel>(
      controller: _laterController,
      padding: EdgeInsets.only(
        top: 7,
        bottom: padding.bottom + 85,
      ),
      scrollController: _laterController.scrollController,
      wantKeepAlive: false,
      itemBuilder: (context, videoItem, index) => VideoCardHLater(
        index: index,
        videoItem: videoItem,
        ctr: _laterController,
        onViewLater: (cid) => PageUtils.toVideoPage(
          bvid: videoItem.bvid,
          cid: cid,
          cover: videoItem.pic,
          title: videoItem.title,
          dimension: videoItem.dimension,
          extraArguments: _baseCtr.isPlayAll.value
              ? {
                  'oid': videoItem.aid,
                  'sourceType': SourceType.watchLater,
                  'count': _laterController
                      .baseCtr
                      .counts[LaterViewType.all.index],
                  'favTitle': '稍后再看',
                  'mediaId': _laterController.mid,
                  'desc': _laterController.asc.value,
                  'isContinuePlaying': index != 0,
                }
              : const {'viewLater': true},
        ),
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}
