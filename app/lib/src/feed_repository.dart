import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:http/http.dart' as http;

import 'feed_verifier.dart';
import 'models.dart';

/// Downloads the signed feed over HTTPS and keeps the last verified copy on
/// the device, so the app works offline. Only public data is cached.
class FeedRepository {
  FeedRepository({
    required this.baseUrl,
    required this.publicKey,
    required this.cacheDir,
    http.Client? client,
    this.allowInsecureHost = false,
  }) : _client = client ?? http.Client();

  /// Folder of the published feed, for example `https://calendar.example/`.
  final Uri baseUrl;
  final List<int> publicKey;
  final Directory cacheDir;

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

  File _imageFile(ImageFile image) => File('${cacheDir.path}/img/${image.sha256}.jpg');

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
    final file = _imageFile(image);
    try {
      if (await file.exists()) {
        final cached = await file.readAsBytes();
        if (matches(cached)) return cached;
        await file.delete();
      }
      if (baseUrl.scheme != 'https' && !allowInsecureHost) return null;
      final bytes = Uint8List.fromList(await _download(image.path, _maxImageBytes));
      if (!matches(bytes)) return null;
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
      return bytes;
    } on IOException {
      return null;
    } on TimeoutException {
      return null;
    } on FeedRejected {
      return null;
    } on http.ClientException {
      return null;
    }
  }

  /// Deletes cached images that [feed] no longer uses.
  Future<void> pruneImages(Feed feed) async {
    final wanted = {
      for (final event in feed.events)
        if (event.image != null) ...[event.image!.large.sha256, event.image!.thumb.sha256],
    };
    final dir = Directory('${cacheDir.path}/img');
    try {
      await for (final entry in dir.list()) {
        final name = entry.uri.pathSegments.last;
        if (entry is File && !wanted.contains(name.split('.').first)) await entry.delete();
      }
    } on FileSystemException {
      // No image cache yet, or a file vanished: nothing to prune.
    }
  }

  /// The last verified feed on the device, or null when there is none.
  Future<Feed?> cached() async {
    try {
      final parts = [
        for (final name in _files.keys) await File('${cacheDir.path}/$name').readAsBytes(),
      ];
      return await _verify(parts);
    } on FileSystemException {
      return null;
    } on FeedRejected {
      return null; // A damaged cache is ignored and replaced on the next refresh.
    }
  }

  /// Downloads, verifies and caches the current feed.
  ///
  /// Throws [FeedRejected] when a check fails and [IOException] or
  /// [TimeoutException] when the network does.
  Future<Feed> refresh() async {
    if (baseUrl.scheme != 'https' && !allowInsecureHost) {
      throw const FeedRejected('feed address must use https');
    }
    final parts = [
      for (final entry in _files.entries) await _download(entry.key, entry.value),
    ];
    final feed = await _verify(parts);
    final previous = await cached();
    if (previous != null && feed.generated.isBefore(previous.generated)) {
      // Stops an attacker from replaying an old, validly signed feed.
      throw const FeedRejected('feed is older than the one on this device');
    }
    await cacheDir.create(recursive: true);
    var i = 0;
    for (final name in _files.keys) {
      final temp = File('${cacheDir.path}/$name.tmp');
      await temp.writeAsBytes(parts[i++], flush: true);
      await temp.rename('${cacheDir.path}/$name');
    }
    await pruneImages(feed);
    return feed;
  }

  Future<void> clearCache() async {
    for (final name in _files.keys) {
      final file = File('${cacheDir.path}/$name');
      if (await file.exists()) await file.delete();
    }
  }

  Future<Feed> _verify(List<List<int>> parts) => verifyFeed(
    manifest: parts[0],
    signature: parts[1],
    events: parts[2],
    publicKey: publicKey,
  );

  Future<List<int>> _download(String name, int maxBytes) async {
    final request = http.Request('GET', fileUrl(name))..followRedirects = false;
    final response = await _client.send(request).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw HttpException('$name: HTTP ${response.statusCode}');
    }
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 20))) {
      bytes.addAll(chunk);
      if (bytes.length > maxBytes) throw FeedRejected('$name is too large');
    }
    return bytes;
  }
}
