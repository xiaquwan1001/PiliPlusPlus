import 'package:piliplusplus/common/widgets/dialog/dialog.dart';
import 'package:piliplusplus/models_new/fav/fav_article/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/fav/article/controller.dart';
import 'package:piliplusplus/pages/fav/article/widget/item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavArticlePage extends StatefulWidget {
  const FavArticlePage({super.key});

  @override
  State<FavArticlePage> createState() => _FavArticlePageState();
}

class _FavArticlePageState extends State<FavArticlePage> {
  final FavArticleController _favArticleController = Get.put(
    FavArticleController(),
  );

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<FavArticleItemModel>(
      controller: _favArticleController,
      padding: EdgeInsets.only(
        top: 7,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      scrollController: _favArticleController.scrollController,
      itemBuilder: (context, item, index) => FavArticleItem(
        item: item,
        onDelete: () => showConfirmDialog(
          context: context,
          title: const Text('确定取消收藏？'),
          onConfirm: () => _favArticleController.onRemove(index, item.opusId!),
        ),
      ),
    );
  }
}
