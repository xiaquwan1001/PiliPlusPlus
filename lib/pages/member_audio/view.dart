import 'package:piliplusplus/common/style.dart';
import 'package:piliplusplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:piliplusplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:piliplusplus/models_new/space/space_audio/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/member_audio/controller.dart';
import 'package:piliplusplus/pages/member_audio/widgets/item.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MemberAudio extends StatefulWidget {
  const MemberAudio({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberAudio> createState() => _MemberAudioState();
}

class _MemberAudioState extends State<MemberAudio> {
  late final MemberAudioController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberAudioController(widget.mid),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return PagedGridPage<SpaceAudioItem>(
      controller: _controller,
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
      ),
      skeleton: linearLoading,
      isClampingScrollPhysics: true,
      header: () => SliverFloatingHeaderWidget(
        backgroundColor: colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 2.5, 8, 2.5),
          child: Row(
            children: [
              Text(
                '共${_controller.totalSize ?? 0}首',
                style: const TextStyle(fontSize: 13),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: TextButton.icon(
                  style: Style.buttonStyle,
                  onPressed: _controller.toViewPlayAll,
                  icon: Icon(
                    Icons.play_circle_outline_rounded,
                    size: 16,
                    color: colorScheme.secondary,
                  ),
                  label: Text(
                    '播放全部',
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.secondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      itemBuilder: (context, item, index) => MemberAudioItem(item),
    );
  }
}
