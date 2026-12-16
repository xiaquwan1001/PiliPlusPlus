part of 'user_info_card.dart';

Widget _buildBanWidget(ColorScheme colorScheme, bool isLight) {
  return Container(
    width: .infinity,
    decoration: BoxDecoration(
      borderRadius: const .all(.circular(6)),
      color: isLight ? colorScheme.errorContainer : colorScheme.error,
    ),
    margin: const .only(left: 20, top: 8, right: 20),
    padding: const .symmetric(horizontal: 8, vertical: 4),
    child: Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: .middle,
            child: Icon(
              Icons.info,
              size: 17,
              color: isLight
                  ? colorScheme.onErrorContainer
                  : colorScheme.onError,
            ),
          ),
          TextSpan(
            text: ' 该账号封禁中',
            style: TextStyle(
              color: isLight
                  ? colorScheme.onErrorContainer
                  : colorScheme.onError,
            ),
          ),
        ],
      ),
    ),
  );
}

extension _UserInfoCardAvatarPart on UserInfoCard {
  Widget _buildAvatar(ColorScheme scheme) {
    final pendant = card.pendant?.image;
    Widget child = PendantAvatar(
      card.face,
      size: kAvatarSize,
      pendentOffset: 12,
      badgeSize: 20,
      officialType: card.officialVerify?.type,
      vipStatus: card.vip?.status,
      pendantImage: pendant,
      roomId: live?.liveStatus == 1 ? live!.roomid : null,
      onTap: () => PageUtils.imageView(
        tag: hashCode.toString(),
        imgList: [SourceModel(url: card.face.http2https)],
      ),
    );
    if (pendant == null || pendant.isEmpty) {
      child = DecoratedBox(
        decoration: BoxDecoration(
          border: .all(width: 2, color: scheme.surface),
          shape: .circle,
        ),
        child: Padding(padding: const .all(2), child: child),
      );
    }
    return fromHero(
      tag: '${card.face}$hashCode',
      child: child,
    );
  }
}
