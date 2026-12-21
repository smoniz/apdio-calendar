import 'feed_cache.dart';

/// The cache of the browser version: memory only, see [MemoryFeedCache].
Future<FeedCache> openFeedCache() async => MemoryFeedCache();
