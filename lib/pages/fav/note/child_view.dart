import 'package:piliplusplus/common/widgets/button/icon_button.dart';
import 'package:piliplusplus/common/widgets/dialog/dialog.dart';
import 'package:piliplusplus/models_new/fav/fav_note/list.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/fav/note/controller.dart';
import 'package:piliplusplus/pages/fav/note/widget/item.dart';
import 'package:piliplusplus/pages/fav/pgc/pgc_layout.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FavNoteChildPage extends StatefulWidget {
  const FavNoteChildPage({super.key, required this.isPublish});

  final bool isPublish;

  @override
  State<FavNoteChildPage> createState() => _FavNoteChildPageState();
}

class _FavNoteChildPageState extends State<FavNoteChildPage>
    with AutomaticKeepAliveClientMixin {
  late final FavNoteController _favNoteController;

  @override
  void initState() {
    super.initState();
    _favNoteController = Get.put(
      FavNoteController(widget.isPublish),
      tag: widget.isPublish.toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return PgcLayout(
      body: PagedGridPage<FavNoteItemModel>(
        controller: _favNoteController,
        padding: EdgeInsets.only(bottom: padding.bottom + 100),
        scrollController: _favNoteController.scrollController,
        wantKeepAlive: false,
        itemBuilder: (context, item, index) => FavNoteItem(
          item: item,
          ctr: _favNoteController,
          onSelect: () => _favNoteController.onSelect(item),
        ),
      ),
      toolbar: Obx(
        () => AnimatedSlide(
          offset: _favNoteController.enableMultiSelect.value
              ? const Offset(0, -1)
              : Offset.zero,
          duration: const Duration(milliseconds: 150),
          child: Container(
            padding: .only(bottom: padding.bottom),
            decoration: BoxDecoration(
              color: theme.colorScheme.onInverseSurface,
              border: Border(
                top: BorderSide(
                  width: 0.5,
                  color: theme.colorScheme.outline.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 16),
                iconButton(
                  size: 32,
                  tooltip: '取消',
                  context: context,
                  icon: const Icon(Icons.clear),
                  onPressed: _favNoteController.onDisable,
                ),
                const SizedBox(width: 12),
                Obx(
                  () => Checkbox(
                    value: _favNoteController.allSelected.value,
                    onChanged: (value) {
                      _favNoteController.handleSelect(
                        checked: !_favNoteController.allSelected.value,
                        disableSelect: false,
                      );
                    },
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _favNoteController.handleSelect(
                    checked: !_favNoteController.allSelected.value,
                    disableSelect: false,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.only(
                      top: 14,
                      bottom: 14,
                      right: 12,
                    ),
                    child: Text('全选'),
                  ),
                ),
                const Spacer(),
                FilledButton.tonal(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    if (_favNoteController.checkedCount != 0) {
                      showConfirmDialog(
                        context: context,
                        title: const Text('确定删除已选中的笔记吗？'),
                        onConfirm: _favNoteController.onRemove,
                      );
                    }
                  },
                  child: const Text('删除'),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}
