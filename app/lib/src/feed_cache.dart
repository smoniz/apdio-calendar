/// Where the last verified feed and its pictures are kept between launches.
///
/// Names are relative paths such as `events.json` or `img/<sha256>.jpg`.
/// Everything stored here is public data that is checked again when read.
abstract class FeedCache {
  /// The stored bytes, or null when there are none or they cannot be read.
  Future<List<int>?> read(String name);

  Future<void> write(String name, List<int> bytes);

  Future<void> delete(String name);

  /// Names of the entries directly inside [folder].
  Future<List<String>> list(String folder);
}

/// Keeps the feed only while the app is open.
///
/// Used in the browser, where there is no app folder: the feed is downloaded
/// and verified again on every visit, and there is no offline copy.
class MemoryFeedCache implements FeedCache {
  final _entries = <String, List<int>>{};

  @override
  Future<List<int>?> read(String name) async => _entries[name];

  @override
  Future<void> write(String name, List<int> bytes) async => _entries[name] = List.of(bytes);

  @override
  Future<void> delete(String name) async => _entries.remove(name);

  @override
  Future<List<String>> list(String folder) async => [
    for (final name in _entries.keys)
      if (name.startsWith('$folder/') && !name.substring(folder.length + 1).contains('/')) name,
  ];
}
