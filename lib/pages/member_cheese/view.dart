import 'package:piliplusplus/models_new/space/space_cheese/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/member_cheese/controller.dart';
import 'package:piliplusplus/pages/member_cheese/widgets/item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberCheese extends StatefulWidget {
  const MemberCheese({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberCheese> createState() => _MemberCheeseState();
}

class _MemberCheeseState extends State<MemberCheese> {
  late final MemberCheeseController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberCheeseController(widget.mid),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PagedGridPage<SpaceCheeseItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        top: 7,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      isClampingScrollPhysics: true,
      itemBuilder: (context, item, index) => MemberCheeseItem(item: item),
    );
  }
}
