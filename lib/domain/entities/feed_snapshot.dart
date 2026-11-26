/// 仅保存可信在线首页，归属与查询键由存储封套校验。
library;

import 'feed.dart';

class FeedSnapshot {
  const FeedSnapshot({required this.page, required this.acquiredAt});
  final FeedPage page;
  final DateTime acquiredAt;
}
