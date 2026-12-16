import 'package:piliplusplus/models_new/fav/fav_folder/list.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/fav/video/controller.dart';
import 'package:piliplusplus/pages/fav/video/widgets/item.dart';
import 'package:piliplusplus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavVideoPage extends StatefulWidget {
  const FavVideoPage({super.key});

  @override
  State<FavVideoPage> createState() => _FavVideoPageState();
}

class _FavVideoPageState extends State<FavVideoPage> {
  final FavController _favController = Get.find<FavController>();

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<FavFolderInfo>(
      controller: _favController,
      padding: EdgeInsets.only(
        top: 7,
        bottom: 100 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      scrollController: _favController.scrollController,
      itemBuilder: (context, item, index) {
        String heroTag = Utils.makeHeroTag(item.fid);
        return FavVideoItem(
          heroTag: heroTag,
          item: item,
          onTap: () async {
            final res = await Get.toNamed(
              '/favDetail',
              arguments: item,
              parameters: {
                'heroTag': heroTag,
                'mediaId': item.id.toString(),
              },
            );
            if (res == true) {
              _favController.loadingState
                ..value.dataOrNull?.removeAt(index)
                ..refresh();
            }
          },
        );
      },
    );
  }
}
