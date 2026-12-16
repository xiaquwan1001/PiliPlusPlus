import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/models_new/sub/sub/list.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/subscription/controller.dart';
import 'package:piliplusplus/pages/subscription/widgets/item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SubPage extends StatefulWidget {
  const SubPage({super.key});

  @override
  State<SubPage> createState() => _SubPageState();
}

class _SubPageState extends State<SubPage> {
  final SubController _subController = Get.put(SubController());

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: AppBar(title: const Text('我的订阅')),
      body: PagedGridPage<SubItemModel>(
        controller: _subController,
        padding: EdgeInsets.only(
          left: padding.left,
          right: padding.right,
          bottom: padding.bottom + 100,
        ),
        wantKeepAlive: false,
        itemBuilder: (context, item, index) => SubItem(
          item: item,
          cancelSub: () => _subController.cancelSub(item),
        ),
      ),
    );
  }
}
