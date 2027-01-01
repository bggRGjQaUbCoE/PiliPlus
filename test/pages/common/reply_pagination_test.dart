import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliPlus/grpc/bilibili/pagination.pb.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/main_reply/controller.dart';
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
}
