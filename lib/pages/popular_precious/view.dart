import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/common/widgets/video_card/video_card_h.dart';
import 'package:piliplusplus/models/common/video/source_type.dart';
import 'package:piliplusplus/models/model_hot_video_item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/popular_precious/controller.dart';
import 'package:piliplusplus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class PopularPreciousPage extends StatefulWidget {
  const PopularPreciousPage({super.key});

  @override
  State<PopularPreciousPage> createState() => _PopularPreciousPageState();
}

class _PopularPreciousPageState extends State<PopularPreciousPage> {
  final _controller = Get.put(PopularPreciousController());

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: AppBar(title: const Text('入站必刷')),
      body: PagedGridPage<HotVideoItemModel>(
        controller: _controller,
        padding: EdgeInsets.only(
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom + 100,
        ),
        emptyAsError: false,
        loadMoreOnLastItem: false,
        wantKeepAlive: false,
        itemBuilder: (context, item, index) => VideoCardH(
          videoItem: item,
          onTap: () {
            PageUtils.toVideoPage(
              bvid: item.bvid,
              cid: item.cid!,
              dimension: item.dimension,
              extraArguments: {
                'sourceType': SourceType.playlist,
                'favTitle': '入站必刷',
                'mediaId': _controller.mediaId,
                'desc': true,
                'oid': item.aid,
                'isContinuePlaying': index != 0,
              },
            );
          },
        ),
      ),
    );
  }
}
