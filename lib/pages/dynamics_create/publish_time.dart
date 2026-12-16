import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/common/style/app_metrics.dart';
import 'package:piliplusplus/utils/date_utils.dart';

/// 发布页「定时发布 / 回复选项 / 私密」行（UIAUDIT-A A3）。
///
/// 上游是 `Row(spaceBetween)`：左按钮固定宽（已设定时 ≈180 dp）+ 右列
/// ≈108 dp + 左右 16 padding ≈ 320 dp，300 dp 机（缩放 1.15 后有效宽 ≈261）
/// 溢出 ≈58 dp。收敛做法：左按钮包 [Flexible]（日期文本 ellipsis 兜住），
/// 右侧两个开关是功能入口不可压；padding/间距读 [AppMetrics] 紧凑档。
class PublishTimeRow extends StatelessWidget {
  const PublishTimeRow({
    super.key,
    required this.pubTime,
    required this.replyOption,
    required this.privateOption,
  });

  /// 定时发布按钮（[PublishTimeButton]）。
  final Widget pubTime;
  final Widget replyOption;
  final Widget privateOption;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppMetrics.spaceL(context)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: AppMetrics.spaceS(context),
        children: [
          Flexible(child: pubTime),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [replyOption, const SizedBox(height: 5), privateOption],
          ),
        ],
      ),
    );
  }
}

/// 定时发布按钮（UIAUDIT-A A3）：未设时是「定时发布」，已设时显示日期并可
/// 点击清除。宽度由 [PublishTimeRow] 的 [Flexible] 约束——窄屏只压按钮、
/// 不压右侧开关；日期文本 `maxLines: 1` + ellipsis。
class PublishTimeButton extends StatelessWidget {
  const PublishTimeButton({
    super.key,
    required this.publishTime,
    required this.enabled,
    required this.onPick,
    required this.onClear,
  });

  final DateTime? publishTime;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final padding = EdgeInsets.symmetric(
      horizontal: AppMetrics.spaceL(context),
      vertical: 10,
    );
    final publishTime = this.publishTime;
    if (publishTime == null) {
      return FilledButton.tonal(
        style: FilledButton.styleFrom(
          padding: padding,
          visualDensity: VisualDensity.compact,
        ),
        onPressed: enabled ? onPick : null,
        child: const Text('定时发布'),
      );
    }
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: padding,
        visualDensity: VisualDensity.compact,
      ),
      onPressed: onClear,
      label: Text(
        DateFormatUtils.longFormatD.format(publishTime),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      icon: const Icon(Icons.clear, size: 20),
      iconAlignment: IconAlignment.end,
    );
  }
}
