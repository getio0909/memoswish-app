import 'community.dart';
import 'feed.dart';

/// 仅内存保留混排序列。继承的学习页序列化只保存可复习的私人项。
class CommunityFeedPage extends FeedPage {
  CommunityFeedPage(MixedFeedPage page)
    : entries = page.items,
      super(
        sessionId: page.sessionId,
        nextCursor: page.nextCursor,
        generatedAt: page.generatedAt,
        prefetch: page.prefetch,
        mode: page.mode,
        policyVersion: page.policyVersion,
        items: [
          for (final entry in page.items)
            if (entry is MixedLearningItem) entry.learning,
        ],
      );
  final List<MixedFeedItem> entries;
}
