import 'package:piliplusplus/common/widgets/dialog/dialog.dart';
import 'package:piliplusplus/models_new/space/space_cheese/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/fav/cheese/controller.dart';
import 'package:piliplusplus/pages/member_cheese/widgets/item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavCheesePage extends StatefulWidget {
  const FavCheesePage({super.key});

  @override
  State<FavCheesePage> createState() => _FavCheesePageState();
}

class _FavCheesePageState extends State<FavCheesePage> {
  final FavCheeseController _controller = Get.put(FavCheeseController());

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<SpaceCheeseItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        top: 7,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      scrollController: _controller.scrollController,
      itemBuilder: (context, item, index) => MemberCheeseItem(
        item: item,
        onRemove: () => showConfirmDialog(
          context: context,
          title: const Text('确定取消收藏该课堂？'),
          onConfirm: () => _controller.onRemove(index, item.seasonId!),
        ),
      ),
    );
  }
}
