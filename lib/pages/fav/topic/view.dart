import 'package:piliplusplus/common/style.dart';
import 'package:piliplusplus/common/widgets/dialog/dialog.dart';
import 'package:piliplusplus/common/widgets/loading_widget/loading_widget.dart'
    show m3eLoading;
import 'package:piliplusplus/models_new/fav/fav_topic/topic_item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/fav/topic/controller.dart';
import 'package:piliplusplus/utils/grid.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart'
    hide SliverGridDelegateWithMaxCrossAxisExtent;

class FavTopicPage extends StatefulWidget {
  const FavTopicPage({super.key});

  @override
  State<FavTopicPage> createState() => _FavTopicPageState();
}

class _FavTopicPageState extends State<FavTopicPage>
    with AutomaticKeepAliveClientMixin {
  final FavTopicController _controller = Get.put(FavTopicController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return PagedGridPage<FavTopicItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        left: Style.safeSpace,
        right: Style.safeSpace,
        top: Style.safeSpace,
        bottom: padding.bottom + 100,
      ),
      gridDelegate: gridDelegate,
      skeleton: const SliverToBoxAdapter(
        child: SizedBox(
          height: 125,
          child: m3eLoading,
        ),
      ),
      scrollController: _controller.scrollController,
      wantKeepAlive: false,
      itemBuilder: (context, item, index) {
        final theme = Theme.of(context);

        void onLongPress() => showConfirmDialog(
          context: context,
          title: const Text('确定取消收藏？'),
          onConfirm: () => _controller.onRemove(index, item.id!),
        );

        return Material(
          color: theme.colorScheme.onInverseSurface,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          child: InkWell(
            onTap: () => Get.toNamed(
              '/dynTopic',
              parameters: {
                'id': item.id!.toString(),
                'name': item.name!,
              },
            ),
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              child: Text(
                '# ${item.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  late final gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
    mainAxisSpacing: 12,
    crossAxisSpacing: 12,
    maxCrossAxisExtent: Grid.smallCardWidth,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(30),
  );
}
