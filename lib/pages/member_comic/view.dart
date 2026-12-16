import 'package:piliplusplus/models_new/space/space_archive/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/member_comic/controller.dart';
import 'package:piliplusplus/pages/member_comic/widgets/item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberComic extends StatefulWidget {
  const MemberComic({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberComic> createState() => _MemberComicState();
}

class _MemberComicState extends State<MemberComic> {
  late final MemberComicController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberComicController(widget.mid),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<SpaceArchiveItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      isClampingScrollPhysics: true,
      itemBuilder: (context, item, index) => MemberComicItem(item),
    );
  }
}
