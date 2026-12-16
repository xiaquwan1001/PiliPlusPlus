import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/common/style/app_metrics.dart';

/// 选集工具栏的单个入口。
class EpisodeToolbarAction {
  const EpisodeToolbarAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
}

/// 选集面板工具栏（UIAUDIT-B B11）。
///
/// 上游固定 36 dp 图标且无间距：侧栏（`_isSidePanel`）padding 6×2 + 6×36
/// = 228 dp，侧栏宽 ≤228 dp 时余量 0，实测三分栏档（横向 660 dp ÷ 3 ≈ 216）
/// 直接溢出。收敛做法：
/// - 图标占位读 [AppMetrics]（紧凑档 32），相邻中心距由
///   [AppMetrics.gapForCenterDistance] 保证 ≥44 dp；
/// - 标题 [Expanded] + ellipsis，剩余宽度优先让给按钮；
/// - 直出个数按可用宽算，放不下的入口收进「更多」菜单（不横向滚动）。
class EpisodeToolbar extends StatelessWidget {
  const EpisodeToolbar({
    super.key,
    required this.isSidePanel,
    required this.title,
    required this.leading,
    required this.trailing,
    required this.borderColor,
  });

  final bool isSidePanel;
  final String? title;

  /// 左侧可压缩入口（订阅 / 跳转 / 数据倒序），按顺序优先直出。
  final List<EpisodeToolbarAction> leading;

  /// 右侧常驻入口（显式倒序 / 关闭）。
  final List<EpisodeToolbarAction> trailing;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final buttonWidth = AppMetrics.iconButton(context);
    final gap = AppMetrics.gapForCenterDistance(context);
    final padding = isSidePanel
        ? AppMetrics.spaceS(context)
        : AppMetrics.spaceM(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final avail = constraints.maxWidth - padding * 2;
        final trailingWidth = trailing.isEmpty
            ? 0.0
            : trailing.length * buttonWidth + (trailing.length - 1) * gap;
        // 标题至少留一个图标宽，否则「选集」只剩省略号。
        final titleReserve = title == null
            ? 0.0
            : AppMetrics.iconM(context) + gap;

        // 直出个数：从全直出往下试，直到「标题预留 + 左侧 + 边界间距 + 右侧」
        // 能装进可用宽。装不下的（含「更多」按钮本身）占一个槽位。
        bool fits(int direct) {
          final leftCount = direct + (direct < leading.length ? 1 : 0);
          final leftWidth = leftCount == 0
              ? 0.0
              : leftCount * buttonWidth + (leftCount - 1) * gap;
          final boundary = (leftCount == 0 || trailing.isEmpty) ? 0.0 : gap;
          return titleReserve + leftWidth + boundary + trailingWidth <= avail;
        }

        var direct = leading.length;
        while (direct > 0 && !fits(direct)) {
          direct--;
        }

        final leftArea = <Widget>[
          for (var i = 0; i < direct; i++) ...[
            if (i > 0) SizedBox(width: gap),
            _buildButton(context, leading[i]),
          ],
        ];
        if (direct < leading.length) {
          if (leftArea.isNotEmpty) leftArea.add(SizedBox(width: gap));
          leftArea.add(_buildMoreButton(context, leading.sublist(direct)));
        }

        return Container(
          height: AppMetrics.targetMin,
          padding: EdgeInsets.symmetric(horizontal: padding),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            children: [
              if (title != null)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: gap),
                    child: Text(
                      title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ...leftArea,
              if (title == null) const Spacer(),
              if (leftArea.isNotEmpty && trailing.isNotEmpty)
                SizedBox(width: gap),
              for (var i = 0; i < trailing.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                _buildButton(context, trailing[i]),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildButton(BuildContext context, EpisodeToolbarAction action) {
    return SizedBox(
      width: AppMetrics.iconButton(context),
      height: AppMetrics.targetMin,
      child: IconButton(
        tooltip: action.tooltip,
        onPressed: action.onPressed,
        iconSize: AppMetrics.iconM(context),
        style: IconButton.styleFrom(
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(action.icon),
      ),
    );
  }

  Widget _buildMoreButton(
    BuildContext context,
    List<EpisodeToolbarAction> hidden,
  ) {
    return SizedBox(
      width: AppMetrics.iconButton(context),
      height: AppMetrics.targetMin,
      child: PopupMenuButton<int>(
        tooltip: '更多',
        padding: EdgeInsets.zero,
        icon: Icon(Icons.more_horiz, size: AppMetrics.iconM(context)),
        onSelected: (index) => hidden[index].onPressed(),
        itemBuilder: (context) => [
          for (var i = 0; i < hidden.length; i++)
            PopupMenuItem<int>(
              value: i,
              height: AppMetrics.targetMin,
              child: Row(
                spacing: AppMetrics.spaceS(context),
                children: [
                  Icon(hidden[i].icon, size: AppMetrics.iconM(context)),
                  Text(hidden[i].tooltip),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
