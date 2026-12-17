part of 'chat_item.dart';

extension ChatItemContentParts on ChatItem {
  Widget msgTypeCommonShareCard_14(dynamic content, Color textColor) {
    if (content['source'] == '直播') {
      return GestureDetector(
        behavior: .opaque,
        onTap: () {
          dynamic roomId = content['sourceID'];
          if (roomId is String) {
            roomId = int.parse(roomId);
          }
          PageUtils.toLiveRoom(roomId);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NetworkImgLayer(
              width: 220,
              height: 123.75,
              src: content['cover'],
            ),
            const SizedBox(height: 6),
            Text(
              content['title'] ?? "",
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${content['author']} · 直播',
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    } else {
      return def(textColor);
    }
  }

  Widget msgTypeArticleCard_12(dynamic content, Color textColor) {
    return GestureDetector(
      behavior: .opaque,
      onTap: () => ArticlePage.toArticlePage(
        id: content['rid'].toString(),
        type: .read,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (content['image_urls'] case final List urls
              when urls.isNotEmpty) ...[
            Row(
              children: [
                for (final url in urls)
                  NetworkImgLayer(
                    width: 130,
                    height: 73.125,
                    src: url,
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (content['title'] case final String title when title.isNotEmpty)
            Text(
              title,
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          if (content['summary'] case final String summary
              when summary.isNotEmpty) ...[
            const SizedBox(height: 1),
            Text(
              summary,
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor.withValues(alpha: 0.6),
                fontSize: 12,
                overflow: TextOverflow.ellipsis,
              ),
              maxLines: 2,
            ),
          ],
        ],
      ),
    );
  }

  Widget msgType_16(ThemeData theme, content, Color textColor) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        decoration: BoxDecoration(
          color: theme.colorScheme.onInverseSurface,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              content['main_title'],
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: FontWeight.bold,
              ),
            ),
            for (final i in content['sub_cards'])
              GestureDetector(
                onTap: () async {
                  String? bvid = IdUtils.bvRegex
                      .firstMatch(i['jump_url'])
                      ?.group(0);
                  if (bvid != null) {
                    try {
                      SmartDialog.showLoading();
                      final res = await SearchHttp.ab2cWithDimension(
                        bvid: bvid,
                      );
                      final cid = res?.cid;
                      SmartDialog.dismiss();
                      if (cid != null) {
                        PageUtils.toVideoPage(
                          bvid: bvid,
                          cid: cid,
                          cover: i['cover_url'],
                          dimension: res!.dimension,
                          // title: res.title,
                        );
                      }
                    } catch (err) {
                      SmartDialog.dismiss();
                      SmartDialog.showToast(err.toString());
                    }
                  } else {
                    SmartDialog.showToast('未匹配到 BV 号');
                    PageUtils.handleWebview(i['jump_url']);
                  }
                },
                child: Row(
                  spacing: 6,
                  children: [
                    NetworkImgLayer(
                      width: 130,
                      height: 73.125,
                      src: i['cover_url'],
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i['field1'],
                            maxLines: 2,
                            style: TextStyle(
                              letterSpacing: 0.6,
                              height: 1.5,
                              color: textColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            i['field2'],
                            style: TextStyle(
                              letterSpacing: 0.6,
                              height: 1.5,
                              color: textColor.withValues(alpha: 0.6),
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            i['field3'],
                            style: TextStyle(
                              letterSpacing: 0.6,
                              height: 1.5,
                              color: textColor.withValues(alpha: 0.6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget msgTypeVideoCard_11(ThemeData theme, content, Color textColor) {
    String? attachMsg;
    try {
      attachMsg = content['attach_msg']?['content'];
    } catch (_) {}

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400.0),
        decoration: BoxDecoration(
          borderRadius: Style.mdRadius,
          color: theme.colorScheme.onInverseSurface,
        ),
        child: LayoutBuilder(
          builder: (_, constrains) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                try {
                  SmartDialog.showLoading();
                  final bvid = content["bvid"];
                  final res = await SearchHttp.ab2cWithDimension(bvid: bvid);
                  final cid = res?.cid;
                  SmartDialog.dismiss();
                  if (cid != null) {
                    PageUtils.toVideoPage(
                      bvid: bvid,
                      cid: cid,
                      cover: content['cover'],
                      dimension: res!.dimension,
                      // title: res.title,
                    );
                  }
                } catch (err) {
                  SmartDialog.dismiss();
                  SmartDialog.showToast(err.toString());
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      NetworkImgLayer(
                        width: constrains.maxWidth,
                        height: constrains.maxWidth / Style.aspectRatio16x9,
                        src: content['cover'],
                        borderRadius: const .vertical(top: Style.imgRadius),
                      ),
                      PBadge(
                        left: 6,
                        bottom: 6,
                        type: .gray,
                        text: content['times'] == 0
                            ? '--:--'
                            : DurationUtils.formatDuration(content['times']),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      content['times'] == 0 ? '内容已失效' : content['title'],
                      style: TextStyle(
                        letterSpacing: 0.6,
                        height: 1.5,
                        color: textColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (attachMsg?.isNotEmpty ?? false)
                    Container(
                      margin: const .fromLTRB(12, 0, 12, 8),
                      padding: const .symmetric(horizontal: 11, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: const .all(.circular(6)),
                      ),
                      child: msgTypeText_1(
                        theme,
                        content: content['attach_msg'],
                        textColor: textColor,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget msgTypeShareV2_7(dynamic content, Color textColor) {
    String? type;
    GestureTapCallback onTap;
    switch (content['source']) {
      // album
      case 2:
        type = '相簿';
        onTap = () => PageUtils.pushDynFromId(rid: content['id']);
        break;

      // video
      case 5:
        type = '视频';
        onTap = () async {
          dynamic aid = content['id'];
          if (aid is String) {
            aid = int.tryParse(aid);
          }
          dynamic bvid = content["bvid"];
          if (aid == null && bvid == null) {
            SmartDialog.showToast('null');
          }
          bvid ??= IdUtils.av2bv(aid);
          SmartDialog.showLoading();
          final res = await SearchHttp.ab2cWithDimension(
            bvid: bvid,
          );
          final cid = res?.cid;
          SmartDialog.dismiss();
          if (cid != null) {
            PageUtils.toVideoPage(
              aid: aid,
              bvid: bvid,
              cid: cid,
              cover: content['thumb'],
              dimension: res!.dimension,
              // title: res.title,
            );
          }
        };
        break;

      // article
      case 6:
        type = '专栏';
        onTap = () => ArticlePage.toArticlePage(
          id: content['id'].toString(),
          type: .read,
        );
        break;

      // dynamic
      case 11:
        type = '动态';
        onTap = () => PageUtils.pushDynFromId(id: content['id']);
        break;

      // pgc
      case 16:
        onTap = () => PageUtils.viewPgc(epId: content['id']);
        break;

      default:
        onTap = () => SmartDialog.showToast(
          'unsupported source type: ${content['source']}',
        );
    }
    return GestureDetector(
      onTap: onTap,
      behavior: .opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetworkImgLayer(
            width: 220,
            height: 123.75,
            src: content['thumb'],
          ),
          const SizedBox(height: 6),
          Text(
            content['title'] ?? "",
            style: TextStyle(
              letterSpacing: 0.6,
              height: 1.5,
              color: textColor,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (content['source'] == 6 &&
              (content['headline'] as String?)?.isNotEmpty == true) ...[
            const SizedBox(height: 1),
            Text(
              content['headline'],
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          if (content['author'] != null) ...[
            const SizedBox(height: 1),
            Text(
              '${content['author']}${type != null ? ' · $type' : ''}',
              style: TextStyle(
                letterSpacing: 0.6,
                height: 1.5,
                color: textColor.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget msgTypePic_2(Map content) {
    final url = content['url'];
    final imgWidth = (content['width'] as num).toDouble();
    final imgHeight = (content['height'] as num).toDouble();
    final width = math.min(220.0, imgWidth);
    final ratio = imgHeight / imgWidth;
    Widget child = NetworkImgLayer(
      width: width,
      height: width * ratio,
      src: url,
    );
    if (ratio <= Style.imgMaxRatio) {
      child = fromHero(
        tag: url,
        child: child,
      );
    }
    return GestureDetector(
      onTap: () => PageUtils.imageView(imgList: [SourceModel(url: url)]),
      child: child,
    );
  }

  Widget msgTypeTipMessage_18(ThemeData theme, content) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        jsonDecode(content['content']).map((e) => e['text']).join("\n"),
        textAlign: TextAlign.center,
        style: TextStyle(
          height: 1.5,
          letterSpacing: 0.6,
          color: theme.colorScheme.outline.withValues(alpha: 0.8),
        ),
      ),
    );
  }

  Widget msgTypeText_1(
    ThemeData theme, {
    required dynamic content,
    required Color textColor,
  }) {
    final style = TextStyle(color: textColor, letterSpacing: 0.6, height: 1.5);
    final List<InlineSpan> children = [];
    late final Map<String, Map> emojiMap = {};
    final List<String> patterns = [Constants.urlRegex.pattern];
    if (eInfos != null) {
      for (final e in eInfos!) {
        emojiMap[e.text] ??= {
          'url': e.hasGifUrl() ? e.gifUrl : e.url,
          'size': e.size * 22.0,
        };
      }
      patterns.addAll(emojiMap.keys.map(RegExp.escape));
    }
    final regex = RegExp(patterns.join('|'));
    content['content'].splitMapJoin(
      regex,
      onMatch: (Match match) {
        final matchStr = match[0]!;
        if (matchStr.startsWith('[')) {
          final emoji = emojiMap[matchStr];
          if (emoji != null) {
            final size = emoji['size'];
            final url = emoji['url'];
            children.add(
              WidgetSpan(
                rawText: matchStr,
                child: emoteTooltipBuilder(
                  url: url,
                  emote: matchStr,
                  triggerMode: .tap,
                  colorScheme: theme.colorScheme,
                  child: NetworkImgLayer(
                    width: size,
                    height: size,
                    src: url,
                    type: .emote,
                  ),
                ),
              ),
            );
          } else {
            children.add(TextSpan(text: matchStr, style: style));
          }
        } else {
          children.add(
            TextSpan(
              text: matchStr,
              style: style.copyWith(color: theme.colorScheme.primary),
              recognizer: NoDeadlineTapGestureRecognizer()
                ..onTap = () => PiliScheme.routePushFromUrl(matchStr),
            ),
          );
        }
        return '';
      },
      onNonMatch: (String text) {
        children.add(TextSpan(text: text, style: style));
        return '';
      },
    );
    return SelectionText.rich(TextSpan(children: children));
  }

  Widget msgTypeNotifyMsg_10(ThemeData theme, content) {
    List? modules = content['modules'] as List?;
    List<Widget>? jumpItem([String index = '']) {
      final String? uri = content['jump_uri$index'];
      if (uri != null && uri.isNotEmpty) {
        final String? text = content['jump_text$index'];
        return [
          Divider(color: theme.colorScheme.primary.withValues(alpha: 0.05)),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => PiliScheme.routePushFromUrl(uri),
            child: Text(
              text != null && text.isNotEmpty ? text : '查看详情',
            ),
          ),
        ];
      }
      return null;
    }

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        decoration: BoxDecoration(
          color: theme.colorScheme.onInverseSurface,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              content['title'],
              style: theme.textTheme.titleMedium!.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Divider(color: theme.colorScheme.primary.withValues(alpha: 0.05)),
            if ((content['text'] as String?)?.isNotEmpty == true)
              Text(content['text']),
            if (modules != null && modules.isNotEmpty) ...[
              const SizedBox(height: 4),
              ...modules.map(
                (e) => Row(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 80,
                      child: Text(
                        e['title'],
                        style: TextStyle(color: theme.colorScheme.outline),
                      ),
                    ),
                    Expanded(child: Text(e['detail'])),
                  ],
                ),
              ),
            ],
            ...?jumpItem(),
            ...?jumpItem('_2'),
            ...?jumpItem('_3'),
          ],
        ),
      ),
    );
  }

  Widget msgTypePictureCard_13(dynamic content) {
    final String? url = content['jump_url'];
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = math.max(400.0, constraints.maxWidth);
        Widget child = ClipRRect(
          borderRadius: Style.mdRadius,
          child: CachedNetworkImage(
            width: maxWidth,
            gaplessPlayback: true,
            memCacheWidth: maxWidth.cacheSize(context),
            imageUrl: ImageUtils.thumbnailUrl(content['pic_url']),
            placeholder: (_, _) => const SizedBox.shrink(),
          ),
        );
        if (url != null && url.isNotEmpty) {
          child = GestureDetector(
            onTap: () => PiliScheme.routePushFromUrl(url),
            child: child,
          );
        }
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: maxWidth,
            child: child,
          ),
        );
      },
    );
  }

  Widget def(Color textColor, {err}) {
    return Text(
      '${item.content}${err != null ? '\n\ntype: ${ChatItem.msgTypeFromValue(item.msgType)}\nerr: $err' : ''}',
      style: TextStyle(
        letterSpacing: 0.6,
        height: 1.5,
        color: textColor,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}
