import 'package:piliplusplus/common/widgets/image/network_img_layer.dart';
import 'package:piliplusplus/models/common/image_type.dart';
import 'package:piliplusplus/models_new/music/bgm_recommend_list.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/music/video/controller.dart';
import 'package:piliplusplus/pages/music/widget/music_video_card_h.dart';
import 'package:piliplusplus/utils/extension/get_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MusicRecommendPage extends StatefulWidget {
  const MusicRecommendPage({super.key});

  @override
  State<MusicRecommendPage> createState() => _MusicRecommendPageState();
}

class _MusicRecommendPageState extends State<MusicRecommendPage> {
  final MusicRecommendController _controller = Get.putOrFind(
    MusicRecommendController.new,
    tag: (Get.arguments as MusicRecommendArgs).id,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return Material(
      color: theme.colorScheme.surface,
      child: PagedGridPage<BgmRecommend>(
        controller: _controller,
        leading: _buildAppBar(theme, padding),
        padding: EdgeInsets.only(
          top: 7,
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom + 100,
        ),
        loadMoreOnLastItem: false,
        wantKeepAlive: false,
        itemBuilder: (context, item, index) =>
            MusicVideoCardH(videoItem: item),
      ),
    );
  }

  Widget _buildAppBar(ThemeData theme, EdgeInsets padding) {
    final info = _controller.musicDetail;
    return SliverAppBar(
      pinned: true,
      title: Row(
        spacing: 12,
        children: [
          NetworkImgLayer(
            width: 40,
            height: 40,
            src: info.mvCover,
            type: ImageType.avatar,
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                info.musicTitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              Obx(() {
                final count = _controller.loadingState.value.dataOrNull?.length;
                return count == null
                    ? const SizedBox.shrink()
                    : Text(
                        '共$count条视频',
                        style: theme.textTheme.labelMedium,
                      );
              }),
            ],
          ),
        ],
      ),
    );
  }
}
