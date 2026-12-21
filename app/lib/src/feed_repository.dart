import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:http/http.dart' as http;

import 'feed_cache.dart';
import 'feed_verifier.dart';
import 'models.dart';

/// Downloads the signed feed over HTTPS and keeps the last verified copy on
/// the device, so the app works offline. Only public data is cached.
class FeedRepository {
  FeedRepository({
    required this.baseUrl,
    required this.publicKey,
    required this.cache,
    http.Client? client,
    this.allowInsecureHost = false,
  }) : _client = client ?? http.Client();

  /// Folder of the published feed, for example `https://calendar.example/`.
  final Uri baseUrl;
  final List<int> publicKey;
  final FeedCache cache;

  /// Lets a debug build read a feed served from the developer's machine.
  final bool allowInsecureHost;
  final http.Client _client;

  static const _files = {
    'manifest.json': 1 << 20,
    'manifest.json.sig': 1 << 10,
    'events.json': 20 << 20,
  };

  Uri fileUrl(String path) => baseUrl.resolve(path);

  final _images = <String, Future<Uint8List?>>{};
  static const _maxImageBytes = 3 << 20;

  String _imageName(ImageFile image) => 'img/${image.sha256}.jpg';

  /// The bytes of an event image, or null when it cannot be had right now.
  ///
  /// Bytes are returned only when their SHA-256 equals the one in the signed
  /// feed, whether they come from the network or from the device cache.
  Future<Uint8List?> image(ImageFile image) =>
      _images[image.sha256] ??= _loadImage(image).then((bytes) {
        if (bytes == null) _images.remove(image.sha256); // try again next time
        return bytes;
      });

  Future<Uint8List?> _loadImage(ImageFile image) async {
    bool matches(List<int> bytes) => hash.sha256.convert(bytes).toString() == image.sha256;
    final name = _imageName(image);
    try {
      final cached = await cache.read(name);
      if (cached != null) {
        if (matches(cached)) return Uint8List.fromList(cached);
        await cache.delete(name);
      }
      if (baseUrl.scheme != 'https' && !allowInsecureHost) return null;
      final bytes = Uint8List.fromList(await _download(image.path, _maxImageBytes));
      if (!matches(bytes)) return null;
      await cache.write(name, bytes);
      return bytes;
    } on Exception {
      return null; // No network, a rejected file or a full disk: show no picture.
    }
  }

  /// Deletes cached images that [feed] no longer uses.
  Future<void> pruneImages(Feed feed) async {
    final wanted = {
      for (final event in feed.events)
        if (event.image != null) ...[event.image!.large.sha256, event.image!.thumb.sha256],
    };
    for (final name in await cache.list('img')) {
      if (!wanted.contains(name.split('/').last.split('.').first)) await cache.delete(name);
    }
  }

  /// The last verified feed on the device, or null when there is none.
  Future<Feed?> cached() async {
    final parts = <List<int>>[];
    for (final name in _files.keys) {
      final bytes = await cache.read(name);
      if (bytes == null) return null;
      parts.add(bytes);
    }
    try {
      return await _verify(parts);
    } on FeedRejected {
      return null; // A damaged cache is ignored and replaced on the next refresh.
    }
  }

  /// Downloads, verifies and caches the current feed.
  ///
  /// Throws [FeedRejected] when a check fails, and [http.ClientException] or
  /// [TimeoutException] when the network does.
  Future<Feed> refresh() async {
    if (baseUrl.scheme != 'https' && !allowInsecureHost) {
      throw const FeedRejected('feed address must use https');
    }
    final parts = [for (final entry in _files.entries) await _download(entry.key, entry.value)];
    final feed = await _verify(parts);
    final previous = await cached();
    if (previous != null && feed.generated.isBefore(previous.generated)) {
      // Stops an attacker from replaying an old, validly signed feed.
      throw const FeedRejected('feed is older than the one on this device');
    }
    var i = 0;
    for (final name in _files.keys) {
      await cache.write(name, parts[i++]);
    }
    await pruneImages(feed);
    return feed;
  }

  Future<void> clearCache() async {
    for (final name in _files.keys) {
      await cache.delete(name);
    }
  }

  Future<Feed> _verify(List<List<int>> parts) =>
      verifyFeed(manifest: parts[0], signature: parts[1], events: parts[2], publicKey: publicKey);

  Future<List<int>> _download(String name, int maxBytes) async {
    final request = http.Request('GET', fileUrl(name))..followRedirects = false;
    final response = await _client.send(request).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw http.ClientException('$name: HTTP ${response.statusCode}', request.url);
    }
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 20))) {
      bytes.addAll(chunk);
      if (bytes.length > maxBytes) throw FeedRejected('$name is too large');
    }
    return bytes;
  }
}
