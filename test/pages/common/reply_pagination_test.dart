import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliPlus/grpc/bilibili/pagination.pb.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/main_reply/controller.dart';
import 'package:PiliPlus/pages/video/reply_reply/controller.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

ReplyInfo _reply(int id) => ReplyInfo(
  id: Int64(id),
  content: Content(message: 'same text'),
);

Success<MainListReply> _page(List<int> ids, String next) => Success(
  MainListReply(
    replies: ids.map(_reply),
    subjectControl: SubjectControl(count: Int64(6)),
    paginationReply: FeedPaginationReply(nextOffset: next),
  ),
);

class _Comments extends MainReplyController {
  _Comments(this.pages);
  final Map<String?, LoadingState<MainListReply>> pages;

  @override
  Future<LoadingState<MainListReply>> customGetData() async =>
      pages[nextOffset]!;

  Iterable<int> get ids => loadingState.value.data!.map((r) => r.id.toInt());
}

class _Thread extends VideoReplyReplyController {
  _Thread()
    : super(hasRoot: true, id: 3, oid: 1, rpid: 42, dialog: null, replyType: 1);

  @override
  Future<LoadingState> customGetData() async => Success(
    DetailListReply(
      root: ReplyInfo(
        count: Int64(4),
        replies: (nextOffset == null ? [1, 1, 2, 3] : [3, 4]).map(_reply),
      ),
      paginationReply: FeedPaginationReply(nextOffset: 'next'),
    ),
  );

  @override
  void jumpToItem(int index) {}
}

void main() {
  test(
    'an ignored refresh does not rewind a failed page to the start',
    () async {
      final c = _Comments({
        null: _page([1, 2], 'a'),
        'a': const Error('offline'),
      });
      addTearDown(c.onClose);
      await c.queryData();
      final pending = c.onLoadMore();
      await c.onRefresh();
      await pending;
      expect(c.nextOffset, 'a');
      c.pages['a'] = _page([3], '');
      await c.onLoadMore();
      expect(c.ids, [1, 2, 3]);
      expect(c.isEnd, isTrue);
    },
  );

  test('overlapping pages do not repeat rows or exhaust the count', () async {
    final c = _Comments({
      null: _page([1, 2, 3], 'a'),
      'a': _page([2, 3, 4, 4], 'b'),
      'b': _page([1, 2, 3, 4], 'c'),
      'c': _page([5, 6], 'd'),
    });
    addTearDown(c.onClose);
    await c.queryData();
    final first = c.loadingState.value.data!.first;
    await c.onLoadMore();
    expect(c.ids, [1, 2, 3, 4]);
    expect(c.isEnd, isFalse);
    await c.onLoadMore();
    expect(c.ids, [1, 2, 3, 4]);
    expect(c.nextOffset, 'c');
    expect(c.loadingState.value.data!.first, same(first));
    await c.onLoadMore();
    expect(c.ids, [1, 2, 3, 4, 5, 6]);
    expect(c.isEnd, isTrue);
  });

  test('pinned copy wins and a refresh accepts the same IDs again', () async {
    final pinned = _reply(2)..like = Int64(10);
    final page = _page([1, 2, 1], 'a');
    page.response.upTop = pinned;
    final c = _Comments({null: page});
    addTearDown(c.onClose);
    await c.queryData();
    expect(c.ids, [2, 1]);
    expect(c.loadingState.value.data!.first, same(pinned));
    c.pages[null] = _page([1, 2], '');
    await c.onRefresh();
    expect(c.ids, [1, 2]);
    expect(c.loadingState.value.data!.last, isNot(same(pinned)));
  });

  test('thread locates the target in the deduplicated list', () async {
    final c = _Thread();
    addTearDown(c.onClose);
    await c.queryData();
    expect(c.index.value, 2);
    await c.onLoadMore();
    expect(c.loadingState.value.data!.map((r) => r.id.toInt()), [1, 2, 3, 4]);
  });
}
