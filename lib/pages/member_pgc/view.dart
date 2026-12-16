import 'package:piliplusplus/common/style.dart';
import 'package:piliplusplus/models_new/space/space_archive/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/member_pgc/controller.dart';
import 'package:piliplusplus/pages/member_pgc/widgets/pgc_card_v_member_pgc.dart';
import 'package:piliplusplus/utils/grid.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberBangumi extends StatefulWidget {
  const MemberBangumi({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberBangumi> createState() => _MemberBangumiState();
}

class _MemberBangumiState extends State<MemberBangumi> {
  late final MemberBangumiCtr _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberBangumiCtr(
        heroTag: widget.heroTag,
        mid: widget.mid,
      ),
      tag: widget.heroTag,
    );
  }

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Grid.smallCardWidth * 0.6,
    childAspectRatio: 0.75,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(52),
  );

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<SpaceArchiveItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        left: Style.safeSpace,
        right: Style.safeSpace,
        top: Style.safeSpace,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      gridDelegate: gridDelegate,
      skeleton: const SliverToBoxAdapter(),
      isClampingScrollPhysics: true,
      itemBuilder: (context, item, index) => PgcCardVMemberPgc(item),
    );
  }
}
