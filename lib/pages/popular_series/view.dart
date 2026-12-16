import 'dart:math';

import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/common/widgets/scroll_physics.dart'
    show ReloadScrollPhysics;
import 'package:piliplusplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:piliplusplus/common/widgets/video_card/video_card_h.dart';
import 'package:piliplusplus/models/common/video/source_type.dart';
import 'package:piliplusplus/models/model_hot_video_item.dart';
import 'package:piliplusplus/models_new/popular/popular_series_one/config.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/popular_series/controller.dart';
import 'package:piliplusplus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class PopularSeriesPage extends StatefulWidget {
  const PopularSeriesPage({super.key});

  @override
  State<PopularSeriesPage> createState() => _PopularSeriesPageState();
}

class _PopularSeriesPageState extends State<PopularSeriesPage> {
  final _controller = Get.put(PopularSeriesController());

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: AppBar(
        title: Obx(() {
          final config = _controller.config.value;
          if (config != null) {
            return Text(config.name!);
          }
          return const Text('每周必看');
        }),
      ),
      body: PagedGridPage<HotVideoItemModel>(
        controller: _controller,
        padding: EdgeInsets.only(
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom + 100,
        ),
        physics: ReloadScrollPhysics(controller: _controller),
        header: () {
          if (_controller.config.value case final config?) {
            return _buildSeriesList(config);
          }
          return const SliverToBoxAdapter();
        },
        headerOnEmpty: true,
        loadMoreOnLastItem: false,
        wantKeepAlive: false,
        itemBuilder: (context, item, index) => VideoCardH(
          videoItem: item,
          onTap: () {
            final config = _controller.config.value;
            PageUtils.toVideoPage(
              bvid: item.bvid,
              cid: item.cid!,
              dimension: item.dimension,
              extraArguments: {
                'sourceType': SourceType.playlist,
                'favTitle': '每周必看 ${config?.label ?? ''}',
                'mediaId': config?.mediaId,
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

  Widget _buildSeriesList(PopularSeriesConfig config) {
    final colorScheme = ColorScheme.of(context);
    Widget child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        final number = _controller.number;
        final seriesList = _controller.seriesList!;
        final size = MediaQuery.sizeOf(context);
        final padding = MediaQuery.viewPaddingOf(context);
        final width = min(
          min(
            size.width - padding.horizontal - 80,
            size.height - padding.vertical - 48,
          ),
          525.0,
        );
        final currIndex = seriesList.indexWhere((e) => e.number == number);
        final controller = ScrollController(
          initialScrollOffset: max(0, currIndex * 44 + 34 - width / 2),
        );
        showDialog(
          context: context,
          builder: (context) => Dialog(
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: width,
              height: width,
              child: ListView.builder(
                controller: controller,
                padding: const EdgeInsets.symmetric(vertical: 12),
                itemCount: seriesList.length,
                itemExtent: 44,
                itemBuilder: (context, index) {
                  final item = seriesList[index];
                  final isCurr = index == currIndex;
                  return ListTile(
                    dense: true,
                    minTileHeight: 44,
                    enabled: !isCurr,
                    onTap: () {
                      Get.back();
                      if (!isCurr) {
                        _controller
                          ..number = item.number!
                          ..onReload();
                      }
                    },
                    title: Text(
                      item.name!,
                      style: const TextStyle(fontSize: 14),
                    ),
                    trailing: isCurr ? const Icon(Icons.check, size: 20) : null,
                    contentPadding: const EdgeInsetsGeometry.symmetric(
                      horizontal: 16,
                    ),
                  );
                },
              ),
            ),
          ),
        ).whenComplete(controller.dispose);
      },
      child: Text.rich(
        style: TextStyle(
          height: 1,
          fontSize: 14,
          color: colorScheme.onSurfaceVariant,
        ),
        strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 14),
        TextSpan(
          children: [
            TextSpan(text: config.label!),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(
                size: 18,
                Icons.keyboard_arrow_down,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
    if (_controller.reminder case final reminder?) {
      child = Row(
        spacing: 16,
        children: [
          child,
          Text(
            reminder,
            style: TextStyle(color: colorScheme.outline),
          ),
        ],
      );
    }
    return SliverFloatingHeaderWidget(
      backgroundColor: colorScheme.surface,
      child: Padding(
        padding: const .only(left: 14, bottom: 7),
        child: child,
      ),
    );
  }
}
