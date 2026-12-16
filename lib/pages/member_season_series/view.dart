import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/common/widgets/scroll_physics.dart';
import 'package:piliplusplus/common/widgets/view_safe_area.dart';
import 'package:piliplusplus/models/common/member/contribute_type.dart';
import 'package:piliplusplus/models_new/space/space_season_series/season.dart'
    show SpaceSsModel;
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/member_season_series/controller.dart';
import 'package:piliplusplus/pages/member_season_series/widget/season_series_card.dart';
import 'package:piliplusplus/pages/member_video/view.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SeasonSeriesPage extends StatefulWidget {
  const SeasonSeriesPage({
    super.key,
    required this.mid,
    this.heroTag,
  });

  final int mid;
  final String? heroTag;

  @override
  State<SeasonSeriesPage> createState() => _SeasonSeriesPageState();
}

class _SeasonSeriesPageState extends State<SeasonSeriesPage> {
  late final SeasonSeriesController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      SeasonSeriesController(widget.mid),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<SpaceSsModel>(
      controller: _controller,
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      physics: platformAlwaysClampingPhysics,
      refreshable: false,
      itemBuilder: (context, item, index) => SeasonSeriesCard(
        item: item,
        onTap: () {
          bool isSeason = item.meta!.seasonId != null;
          dynamic id = isSeason ? item.meta!.seasonId : item.meta!.seriesId;
          Get.to(
            SimpleScaffold(
              appBar: AppBar(title: Text(item.meta!.name!)),
              body: ViewSafeArea(
                child: MemberVideo(
                  type: isSeason
                      ? ContributeType.season
                      : ContributeType.series,
                  heroTag: widget.heroTag,
                  mid: widget.mid,
                  seasonId: isSeason ? id : null,
                  seriesId: isSeason ? null : id,
                  title: item.meta!.name,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
