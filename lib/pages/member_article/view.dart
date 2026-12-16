import 'package:piliplusplus/models_new/space/space_article/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/member_article/controller.dart';
import 'package:piliplusplus/pages/member_article/widget/item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberArticle extends StatefulWidget {
  const MemberArticle({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberArticle> createState() => _MemberArticleState();
}

class _MemberArticleState extends State<MemberArticle> {
  late final MemberArticleCtr _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberArticleCtr(mid: widget.mid),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<SpaceArticleItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        top: 7,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      isClampingScrollPhysics: true,
      itemBuilder: (context, item, index) => MemberArticleItem(item),
    );
  }
}
