import 'package:piliplusplus/common/widgets/image/network_img_layer.dart';
import 'package:piliplusplus/http/constants.dart';
import 'package:piliplusplus/models/common/image_type.dart';
import 'package:piliplusplus/models_new/article/article_list/article.dart';
import 'package:piliplusplus/models_new/article/article_list/list.dart';
import 'package:piliplusplus/pages/article_list/controller.dart';
import 'package:piliplusplus/pages/article_list/widgets/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/utils/date_utils.dart';
import 'package:piliplusplus/utils/grid.dart';
import 'package:piliplusplus/utils/num_utils.dart';
import 'package:piliplusplus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

class ArticleListPage extends StatefulWidget {
  const ArticleListPage({super.key});

  @override
  State<ArticleListPage> createState() => _ArticleListPageState();
}

class _ArticleListPageState extends State<ArticleListPage> with GridMixin {
  final _controller = Get.put(
    ArticleListController(),
    tag: Get.parameters['id']!,
  );

  bool _reverse = false;
  late EdgeInsets padding;
  late ColorScheme colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
    padding = MediaQuery.viewPaddingOf(context);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colorScheme.surface,
      child: PagedGridPage<ArticleListItemModel>(
        controller: _controller,
        leading: Obx(() => _buildHeader(_controller.list.value)),
        padding: EdgeInsets.only(
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom + 100,
        ),
        gridDelegate: gridDelegate,
        skeleton: gridSkeleton,
        reverseItems: _reverse,
        loadMoreOnLastItem: false,
        wantKeepAlive: false,
        itemBuilder: (context, item, index) => ArticleListItem(item: item),
      ),
    );
  }

  @override
  Widget get gridSkeleton => SliverPadding(
    padding: EdgeInsets.only(
      top: padding.top + kToolbarHeight + 120,
    ),
    sliver: super.gridSkeleton,
  );

  Widget _buildHeader(ArticleListInfo? item) {
    if (item == null) {
      return const SliverToBoxAdapter();
    }
    late final style = TextStyle(color: colorScheme.onSurfaceVariant);
    late final divider = TextSpan(
      text: '  |  ',
      style: TextStyle(color: colorScheme.outline.withValues(alpha: 0.7)),
    );
    return SliverAppBar.medium(
      title: Text(item.name!),
      pinned: true,
      expandedHeight: kToolbarHeight + 127,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          height: 120,
          margin: EdgeInsets.only(
            left: 12 + padding.left,
            right: 12,
            top: padding.top + kToolbarHeight,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.imageUrl?.isNotEmpty == true) ...[
                NetworkImgLayer(
                  width: 91,
                  height: 120,
                  src: item.imageUrl,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(6),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (_controller.author != null) ...[
                    const SizedBox(height: 10),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          Get.toNamed('/member?mid=${_controller.author!.mid}'),
                      child: Row(
                        spacing: 10,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          NetworkImgLayer(
                            width: 30,
                            height: 30,
                            src: _controller.author!.face,
                            type: ImageType.avatar,
                          ),
                          Flexible(child: Text(_controller.author!.name!)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${NumUtils.numFormat(item.articlesCount)}篇专栏',
                        ),
                        divider,
                        TextSpan(text: '${NumUtils.numFormat(item.words)}个字'),
                        divider,
                        TextSpan(text: '${NumUtils.numFormat(item.read)}次阅读'),
                      ],
                      style: style,
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              '${DateFormatUtils.dateFormat(item.updateTime)}更新',
                        ),
                        divider,
                        TextSpan(text: '文集号: ${item.id}'),
                      ],
                      style: style,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        PopupMenuButton<bool>(
          icon: _reverse
              ? const Icon(MdiIcons.sortNumericDescending)
              : const Icon(MdiIcons.sortNumericAscending),
          initialValue: _reverse,
          tooltip: '排序方式',
          onSelected: (value) => setState(() => _reverse = value),
          itemBuilder: (context) => const [
            PopupMenuItem(value: false, child: Text('正序')),
            PopupMenuItem(value: true, child: Text('倒序')),
          ],
        ),
        IconButton(
          tooltip: '浏览器打开',
          onPressed: () => PageUtils.inAppWebview(
            '${HttpString.baseUrl}/read/mobile-readlist/rl${_controller.id}',
          ),
          icon: const Icon(Icons.open_in_browser_outlined, size: 19),
        ),
        const SizedBox(width: 10),
      ],
    );
  }
}
