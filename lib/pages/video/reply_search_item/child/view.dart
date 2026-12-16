import 'package:piliplusplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show SearchItem;
import 'package:piliplusplus/models/common/reply/reply_search_type.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/video/reply_search_item/child/controller.dart';
import 'package:piliplusplus/pages/video/reply_search_item/child/widgets/item.dart';
import 'package:material_ui/material_ui.dart';

class ReplySearchChildPage extends StatefulWidget {
  const ReplySearchChildPage({
    super.key,
    required this.controller,
    required this.searchType,
  });

  final ReplySearchChildController controller;
  final ReplySearchType searchType;

  @override
  State<ReplySearchChildPage> createState() => _ReplySearchChildPageState();
}

class _ReplySearchChildPageState extends State<ReplySearchChildPage>
    with AutomaticKeepAliveClientMixin {
  ReplySearchChildController get _controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PagedGridPage<SearchItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        top: 7,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      scrollController: _controller.scrollController,
      wantKeepAlive: false,
      itemBuilder: (context, item, index) => ReplySearchItem(
        item: item,
        type: widget.searchType,
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}
