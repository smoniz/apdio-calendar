import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'feed_cache.dart';

/// The cache of the phone app: a private folder of the app.
Future<FeedCache> openFeedCache() async {
  final dir = await getApplicationSupportDirectory();
  return FileFeedCache(Directory('${dir.path}/feed'));
}

/// Stores each entry as a file under [dir].
class FileFeedCache implements FeedCache {
  const FileFeedCache(this.dir);

  final Directory dir;

  File _file(String name) => File('${dir.path}/$name');

  @override
  Future<List<int>?> read(String name) async {
    try {
      return await _file(name).readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  /// Writes to a temporary file first, so a crash never leaves half a file.
  @override
  Future<void> write(String name, List<int> bytes) async {
    final file = _file(name);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> delete(String name) async {
    try {
      await _file(name).delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  @override
  Future<List<String>> list(String folder) async {
    try {
      return [
        await for (final entry in Directory('${dir.path}/$folder').list())
          if (entry is File) '$folder/${entry.uri.pathSegments.last}',
      ];
    } on FileSystemException {
      return const [];
    }
  }
}
