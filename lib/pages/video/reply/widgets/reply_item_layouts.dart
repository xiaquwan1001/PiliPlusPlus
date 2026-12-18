part of 'reply_item_grpc.dart';

const _replyTextButtonStyle = ButtonStyle(
  visualDensity: VisualDensity.compact,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  padding: WidgetStatePropertyAll(EdgeInsets.zero),
);

final _colorsLight = [
  Colors.redAccent,
  Colors.orangeAccent,
  Colors.yellowAccent.shade400,
  Colors.greenAccent,
  Colors.cyanAccent,
  Colors.blueAccent,
  Colors.purpleAccent,
];

final _colorsDark = [
  Colors.red.shade900,
  Colors.orange.shade900,
  Colors.yellow.shade800,
  Colors.green.shade900,
  Colors.cyan.shade900,
  Colors.blue.shade900,
  Colors.deepPurple.shade900,
];

Widget _replyItemLayout({
  required BuildContext context,
  required Widget content,
  int depth = -1,
  bool needDivider = true,
  VoidCallback? onTap,
  VoidCallback? onLongPress,
  VoidCallback? onTapLine,
  VoidCallback? onScrollLeft,
}) {
  final colorScheme = ColorScheme.of(context);
  Widget child = Padding(
    padding: const EdgeInsets.fromLTRB(12, 14, 8, 5),
    child: content,
  );

  if (depth >= 0) {
    child = ReplyThreadedIndentBox(
      depth: depth,
      colors: colorScheme.isLight ? _colorsLight : _colorsDark,
      divColor: colorScheme.outline.withValues(alpha: 0.08),
      onTapLine: onTapLine,
      // onTapDot: (i) => debugPrint('onTapDot: $i'),
      onScrollLeft: onScrollLeft,
      child: child,
    );
  }

  if (needDivider) {
    child = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        Divider(
          indent: 55,
          endIndent: 15,
          height: 0.3,
          color: colorScheme.outline.withValues(alpha: 0.08),
        ),
      ],
    );
  }

  return Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
      child: child,
    ),
  );
}

Widget _replyContentLayout({
  required Widget header,
  required Widget message,
  bool noPad = false,
  Widget? voteOption,
  Widget? pictures,
  Widget? actions,
  Widget? subReplies,
}) {
  final EdgeInsets padding = noPad
      ? const .symmetric(horizontal: 6)
      : const .only(left: 45, right: 6);

  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      header,
      const SizedBox(height: 10),
      if (voteOption != null) Padding(padding: padding, child: voteOption),
      Padding(padding: padding, child: message),
      if (pictures != null) ...[
        Padding(padding: padding, child: pictures),
        const SizedBox(height: 4),
      ],
      if (actions != null) ...[
        const SizedBox(height: 4),
        actions,
      ],
      if (subReplies != null)
        Padding(padding: const .only(top: 5, bottom: 12), child: subReplies),
    ],
  );
}

Widget _replyHeaderLayout({
  required BuildContext context,
  required Widget avatar,
  required Widget userInfo,
  VoidCallback? onTap,
  String? cardImage,
  String? cardNumber,
  Color? cardFanColor,
}) {
  final header = GestureDetector(
    onTap: onTap,
    child: TranslucentRow(
      spacing: 12,
      extraWidth: 46,
      children: [
        avatar,
        Flexible(child: userInfo),
      ],
    ),
  );

  if (cardImage == null) return header;

  const double cardHeight = 38;

  return Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        top: 0,
        right: 0,
        height: cardHeight,
        child: CachedNetworkImage(
          height: cardHeight,
          memCacheHeight: cardHeight.cacheSize(context),
          imageUrl: ImageUtils.safeThumbnailUrl(cardImage),
          placeholder: (_, _) => const SizedBox.shrink(),
        ),
      ),
      if (cardNumber != null)
        Positioned(
          top: 0,
          right: 0,
          height: cardHeight,
          child: Center(
            child: Text(
              cardNumber,
              style: TextStyle(
                fontSize: 8,
                fontFamily: Assets.digitalNum,
                color: cardFanColor,
              ),
            ),
          ),
        ),
      Padding(padding: const .only(right: 80), child: header),
    ],
  );
}

Widget _replyUserInfoLayout({
  required Widget nameRow,
  required Widget timeLine,
}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [nameRow, timeLine],
  );
}

Widget _replyUserNameRow({
  required Widget name,
  Widget? level,
  Widget? trailing,
}) {
  return Row(
    spacing: 6,
    mainAxisSize: .min,
    children: [
      Flexible(child: name),
      ?level,
      ?trailing,
    ],
  );
}

Widget _replyTextButton({
  required String label,
  required TextStyle textStyle,
  required VoidCallback? onPressed,
  Widget? icon,
}) {
  return SizedBox(
    height: 32,
    child: TextButton(
      style: _replyTextButtonStyle,
      onPressed: onPressed,
      // 单行 + ellipsis：dialogBtn 包 Flexible 后（上游缺陷 #17 残余，
      // 「展开 N 条评论」在 262dp 机溢出 ~42dp），超宽文案截断而不是换行/溢出。
      child: icon == null
          ? Text(
              label,
              style: textStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          : Row(
              spacing: 3,
              mainAxisSize: .min,
              children: [
                icon,
                Flexible(
                  child: Text(
                    label,
                    style: textStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
    ),
  );
}

Widget _replyTranslateButton({
  required String label,
  required Color color,
  required TextStyle textStyle,
  required VoidCallback onPressed,
}) {
  return SizedBox(
    height: 32,
    child: TextButton(
      style: _replyTextButtonStyle,
      onPressed: onPressed,
      child: Row(
        spacing: 3,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.translate, size: 16, color: color),
          Flexible(
            child: Text(
              label,
              style: textStyle.copyWith(color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );
}

/// 楼中楼操作行：左侧 回复/翻译|cardLabels/查看对话 + 右侧 ZanButtonGrpc。
///
/// 上游为裸 `Row + ...leftButtons + Spacer + rightButton`（上游缺陷 #17）：左段
/// 均不收缩，服务端 cardLabels（如「UP主觉得很赞」）较长时 Spacer 剩余空间为负，
/// 右端点赞/点踩被顶出屏幕裁切。这里把 cardLabels 文本包 `Flexible` + 单行
/// ellipsis —— cardLabels 是左段唯一语义上可截断的块，截断后右侧按钮恒在
/// 可视区内；无 cardLabels 时布局与旧行为一致（Spacer 弹性不变）。
/// 抽成公开 widget 以便 `test/pages/reply_action_bar_overflow_test.dart` 直接
/// pump 生产布局做几何断言（真实 ReplyItemGrpc 依赖 gRPC 模型/存储，测试不可达）。
class ReplyActionBar extends StatelessWidget {
  const ReplyActionBar({
    super.key,
    required this.leftButtons,
    required this.cardLabels,
    required this.cardLabelsStyle,
    this.flexButtons = const [],
    this.rightButton,
    this.noPad = false,
  });

  /// 回复 / 翻译按钮 / 查看对话 等不参与截断的左侧按钮。
  final List<Widget> leftButtons;

  /// 可收缩按钮（如「展开 N 条评论」长文案），逐个包 `Flexible`；空间不足时
  /// 收缩（配合按钮内部单行 ellipsis），zan/Spacer 右对齐不变（UIAUDIT-A A2）。
  final List<Widget> flexButtons;

  /// 服务端 `replyControl.cardLabels` 的 textContent；dialogBtn 非空时调用方
  /// 只传 first（保持 cdd9289e6 的语义）。
  final List<String> cardLabels;
  final TextStyle cardLabelsStyle;
  final Widget? rightButton;
  final bool noPad;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 2,
      children: [
        if (!noPad) const SizedBox(width: 36),
        // 左侧可收缩区单独成 Row 并整体 Expanded：若 Flexible 直接留在外层
        // Row，它会和 Spacer 平分剩余宽度（各 flex 1），「查看对话」被压成
        // 「查...」（262dp 机实测）。去掉 Spacer、左侧 Expanded 吃满
        // rightButton 以外的宽度，Flexible 只在自身超宽时才截断。
        Expanded(
          child: Row(
            spacing: 2,
            children: [
              ...leftButtons,
              for (final button in flexButtons) Flexible(child: button),
              if (cardLabels.isNotEmpty)
                Flexible(
                  child: Text(
                    cardLabels.join('  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: cardLabelsStyle,
                  ),
                ),
            ],
          ),
        ),
        if (rightButton != null) rightButton!,
        const SizedBox(width: 5),
      ],
    );
  }
}

Widget _replySubReplyListLayout({
  required BuildContext context,
  required List<Widget> items,
}) {
  final colorScheme = ColorScheme.of(context);
  return Padding(
    padding: const EdgeInsets.only(left: 42, right: 4),
    child: Material(
      animationDuration: Duration.zero,
      color: colorScheme.onInverseSurface,
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    ),
  );
}

(EdgeInsets, BorderRadius?) _subReplyDecoration(int index, int length) {
  if (length == 1) {
    return const (.fromLTRB(8, 5, 8, 5), .all(.circular(6)));
  }
  if (index == 0) {
    return const (.fromLTRB(8, 8, 8, 4), .vertical(top: .circular(6)));
  }
  if (index == length - 1) {
    return const (.fromLTRB(8, 4, 8, 8), .vertical(bottom: .circular(6)));
  }
  return const (.fromLTRB(8, 4, 8, 4), null);
}

Widget _morePanelLayout({
  required BuildContext context,
  required List<Widget> items,
}) {
  final colorScheme = ColorScheme.of(context);
  return Padding(
    padding: EdgeInsets.only(
      bottom: MediaQuery.viewPaddingOf(context).bottom + 20,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: Get.back,
          borderRadius: Style.bottomSheetRadius,
          child: SizedBox(
            height: 35,
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.outline,
                  borderRadius: const .all(.circular(3)),
                ),
                child: const SizedBox(width: 32, height: 3),
              ),
            ),
          ),
        ),
        ...items,
      ],
    ),
  );
}
