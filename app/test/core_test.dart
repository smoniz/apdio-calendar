import 'dart:convert';
import 'dart:io';

import 'package:apdio_calendar/src/event_filter.dart';
import 'package:apdio_calendar/src/feed_cache_io.dart';
import 'package:apdio_calendar/src/feed_repository.dart';
import 'package:apdio_calendar/src/feed_verifier.dart';
import 'package:apdio_calendar/src/models.dart';
import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A feed signed by the Python pipeline (tools/build.py) with a throwaway key.
List<int> fixture(String name) => File('test/fixtures/$name').readAsBytesSync();
List<int> get fixtureKey =>
    base64.decode(File('test/fixtures/public_key.txt').readAsStringSync().trim());

Map<String, Object?> eventJson({
  String id = 'or-healthcare',
  String start = '2026-11-06T09:30:00Z',
  String end = '2026-11-06T17:00:00Z',
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'title': {'pt': 'Aplicações de IO na Saúde', 'en': 'OR Applications in Healthcare'},
  'type': 'workshop',
  'format': 'in-person',
  'status': 'scheduled',
  'all_day': false,
  'start_utc': start,
  'end_utc': end,
  'organiser': {'name': 'APDIO', 'type': 'apdio'},
  'venue': {'city': 'Coimbra', 'region': 'centro'},
  'language': ['pt'],
  'topics': ['healthcare'],
  ...extra,
};

/// Signs a feed the way the pipeline does, with a key made for the test.
Future<({List<int> manifest, List<int> signature, List<int> events, List<int> publicKey})>
signedFeed(
  SimpleKeyPair key, {
  String generated = '2026-12-21T12:00:00Z',
  List<Map<String, Object?>>? events,
}) async {
  final body = utf8.encode(
    jsonEncode({
      'schema': 1,
      'generated': generated,
      'taxonomies': <String, Object?>{},
      'events': events ?? [eventJson()],
    }),
  );
  final manifest = utf8.encode(
    jsonEncode({
      'files': {
        'events.json': {'sha256': hash.sha256.convert(body).toString()},
      },
    }),
  );
  final signature = await Ed25519().sign(manifest, keyPair: key);
  return (
    manifest: manifest,
    signature: utf8.encode('${base64.encode(signature.bytes)}\n'),
    events: body,
    publicKey: (await key.extractPublicKey()).bytes,
  );
}

void main() {
  group('verifyFeed', () {
    test('accepts a feed signed by the Python pipeline', () async {
      final feed = await verifyFeed(
        manifest: fixture('manifest.json'),
        signature: fixture('manifest.json.sig'),
        events: fixture('events.json'),
        publicKey: fixtureKey,
      );
      final event = feed.events.singleWhere((e) => e.id == 'io2027');
      expect(event.allDay, isTrue);
      expect(event.start, DateTime(2027, 3, 21));
      expect(event.venue!.city, 'Leiria');
      expect(feed.taxonomies.label('type', event.type, 'en'), 'National congress (IO)');
      expect(event.image!.thumb.width, 256);
      expect(event.image!.alt!.of('en'), 'Test picture');
    });

    test('rejects changed events, changed manifest and a different key', () async {
      final events = fixture('events.json');
      final tampered = [...events]..[events.length ~/ 2] ^= 1;
      await expectLater(
        verifyFeed(
          manifest: fixture('manifest.json'),
          signature: fixture('manifest.json.sig'),
          events: tampered,
          publicKey: fixtureKey,
        ),
        throwsA(isA<FeedRejected>()),
      );
      final manifest = fixture('manifest.json');
      await expectLater(
        verifyFeed(
          manifest: [...manifest]..[10] ^= 1,
          signature: fixture('manifest.json.sig'),
          events: events,
          publicKey: fixtureKey,
        ),
        throwsA(isA<FeedRejected>()),
      );
      final other = await Ed25519().newKeyPair();
      await expectLater(
        verifyFeed(
          manifest: manifest,
          signature: fixture('manifest.json.sig'),
          events: events,
          publicKey: (await other.extractPublicKey()).bytes,
        ),
        throwsA(isA<FeedRejected>()),
      );
    });

    test('rejects a signed feed with a link that is not https', () async {
      final key = await Ed25519().newKeyPair();
      for (final link in ['http://example.org/', 'javascript:alert(1)', 'intent://x']) {
        final feed = await signedFeed(
          key,
          events: [
            eventJson(extra: {'registration_url': link}),
          ],
        );
        await expectLater(
          verifyFeed(
            manifest: feed.manifest,
            signature: feed.signature,
            events: feed.events,
            publicKey: feed.publicKey,
          ),
          throwsA(isA<FeedRejected>()),
          reason: link,
        );
      }
    });

    test('rejects an unreadable signature', () async {
      await expectLater(
        verifyFeed(
          manifest: fixture('manifest.json'),
          signature: utf8.encode('not base64!'),
          events: fixture('events.json'),
          publicKey: fixtureKey,
        ),
        throwsA(isA<FeedRejected>()),
      );
    });
  });

  group('FeedRepository', () {
    late Directory dir;
    late SimpleKeyPair key;
    late Map<String, List<int>> served;

    Future<void> serve({String generated = '2026-12-21T12:00:00Z'}) async {
      final feed = await signedFeed(key, generated: generated);
      served = {
        '/feed/manifest.json': feed.manifest,
        '/feed/manifest.json.sig': feed.signature,
        '/feed/events.json': feed.events,
      };
    }

    Future<FeedRepository> repository({Uri? baseUrl}) async => FeedRepository(
      baseUrl: baseUrl ?? Uri.parse('https://calendar.example/feed/'),
      publicKey: (await key.extractPublicKey()).bytes,
      cache: FileFeedCache(dir),
      client: MockClient((request) async {
        final body = served[request.url.path];
        return body == null ? http.Response('', 404) : http.Response.bytes(body, 200);
      }),
    );

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('apdio_test');
      key = await Ed25519().newKeyPair();
      await serve();
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('refresh caches the feed for offline use', () async {
      final repo = await repository();
      expect(await repo.cached(), isNull);
      expect((await repo.refresh()).events, hasLength(1));
      served = {};
      await expectLater(repo.refresh(), throwsA(isA<http.ClientException>()));
      expect((await repo.cached())!.events.single.id, 'or-healthcare');
    });

    test('keeps the cached feed when the new one is tampered', () async {
      final repo = await repository();
      await repo.refresh();
      served['/feed/events.json'] = utf8.encode('{"schema":1,"events":[]}');
      await expectLater(repo.refresh(), throwsA(isA<FeedRejected>()));
      expect((await repo.cached())!.events, hasLength(1));
    });

    test('rejects a replayed older feed', () async {
      final repo = await repository();
      await repo.refresh();
      await serve(generated: '2026-12-01T00:00:00Z');
      await expectLater(repo.refresh(), throwsA(isA<FeedRejected>()));
    });

    test('refuses a feed address that is not https', () async {
      final repo = await repository(baseUrl: Uri.parse('http://calendar.example/feed/'));
      await expectLater(repo.refresh(), throwsA(isA<FeedRejected>()));
    });

    test('serves an image only when it matches the hash in the signed feed', () async {
      // Thumbnail and feed both come from the Python pipeline.
      final feed = await verifyFeed(
        manifest: fixture('manifest.json'),
        signature: fixture('manifest.json.sig'),
        events: fixture('events.json'),
        publicKey: fixtureKey,
      );
      final thumb = feed.events.singleWhere((e) => e.id == 'io2027').image!.thumb;
      final bytes = fixture(thumb.path);
      final repo = await repository();

      served = {
        '/feed/${thumb.path}': [...bytes]..[bytes.length ~/ 2] ^= 1,
      };
      expect(await repo.image(thumb), isNull, reason: 'tampered image');

      served = {'/feed/${thumb.path}': bytes};
      expect(await repo.image(thumb), bytes);

      served = {};
      final offline = await repository();
      expect(await offline.image(thumb), bytes, reason: 'from the device cache');

      File('${dir.path}/img/${thumb.sha256}.jpg').writeAsBytesSync([1, 2, 3]);
      expect(await (await repository()).image(thumb), isNull, reason: 'damaged cache, no network');

      File('${dir.path}/img/${thumb.sha256}.jpg').writeAsBytesSync(bytes);
      await offline.pruneImages(
        Feed(generated: DateTime.utc(2026), taxonomies: const Taxonomies({}), events: const []),
      );
      expect(File('${dir.path}/img/${thumb.sha256}.jpg').existsSync(), isFalse);
    });

    test('ignores a damaged cache', () async {
      final repo = await repository();
      await repo.refresh();
      File('${dir.path}/events.json').writeAsStringSync('{}');
      expect(await repo.cached(), isNull);
    });
  });

  group('models', () {
    test('timed events are instants shown in local time', () {
      final event = Event.from(eventJson());
      expect(event.start, DateTime.utc(2026, 11, 6, 9, 30));
      expect(event.localEnd, DateTime.utc(2026, 11, 6, 17).toLocal());
    });

    test('all-day end is inclusive', () {
      final event = Event.from({
        ...eventJson(),
        'all_day': true,
        'start': '2027-03-21',
        'end': '2027-03-23',
      });
      expect(event.localEnd, DateTime(2027, 3, 24));
    });

    test('wrong types are rejected', () {
      expect(() => Event.from({...eventJson(), 'title': 'text'}), throwsFormatException);
      expect(() => Event.from({...eventJson(), 'id': '../x'}), throwsFormatException);
      expect(
        () => Event.from({
          ...eventJson(),
          'topics': [1],
        }),
        throwsFormatException,
      );
      expect(() => Event.from({...eventJson(), 'all_day': 'yes'}), throwsFormatException);
      expect(() => Feed.from({'schema': 2}), throwsFormatException);
    });

    test('image entries must stay inside the feed img folder', () {
      Map<String, Object?> image(String path, {String? sha}) {
        final file = {'path': path, 'sha256': sha ?? 'a' * 64, 'width': 256, 'height': 256};
        return {
          ...eventJson(),
          'image': {'large': file, 'thumb': file},
        };
      }

      expect(Event.from(image('img/io2027.thumb.0a1b2c3d4e5f.jpg')).image, isNotNull);
      for (final path in [
        '../secret.jpg',
        'img/../../x.jpg',
        '/etc/passwd',
        'https://evil.example/x.jpg',
        'img/x.svg',
        'img/sub/x.jpg',
      ]) {
        expect(() => Event.from(image(path)), throwsFormatException, reason: path);
      }
      expect(() => Event.from(image('img/x.jpg', sha: 'short')), throwsFormatException);
    });
  });

  group('EventFilter', () {
    final workshop = Event.from(eventJson());
    final congress = Event.from({
      ...eventJson(id: 'io2027'),
      'title': {'pt': 'IO2027 – Congresso de Investigação Operacional'},
      'type': 'national-congress',
      'all_day': true,
      'start': '2027-03-21',
      'end': '2027-03-23',
      'venue': {'city': 'Leiria', 'region': 'centro'},
      'topics': ['optimisation'],
      'prices': {'free': true},
    });
    final webinar = Event.from({
      ...eventJson(id: 'webinar', start: '2026-10-01T18:00:00Z', end: '2026-10-01T19:00:00Z'),
      'format': 'online',
      'venue': null,
      'language': ['en'],
    });
    final all = [congress, workshop, webinar];
    List<String> ids(EventFilter filter) => filter.apply(all).map((e) => e.id).toList();

    test('no filter returns everything, soonest first', () {
      expect(ids(const EventFilter()), ['webinar', 'or-healthcare', 'io2027']);
    });

    test('search ignores case and accents and needs every word', () {
      expect(ids(const EventFilter(query: 'investigacao OPERACIONAL')), ['io2027']);
      expect(ids(const EventFilter(query: 'saude coimbra')), ['or-healthcare']);
      expect(ids(const EventFilter(query: 'healthcare leiria')), isEmpty);
    });

    test('filters combine with AND', () {
      expect(ids(const EventFilter(types: {'workshop'})), ['webinar', 'or-healthcare']);
      expect(ids(const EventFilter(types: {'workshop'}, formats: {'online'})), ['webinar']);
      expect(ids(const EventFilter(topics: {'optimisation'}, regions: {'norte'})), isEmpty);
      expect(ids(const EventFilter(regions: {'online'})), ['webinar']);
      expect(ids(const EventFilter(languages: {'en'})), ['webinar']);
      expect(ids(const EventFilter(freeOnly: true)), ['io2027']);
    });

    test('date range is inclusive', () {
      EventFilter range(DateTime from, DateTime to) => EventFilter(from: from, to: to);
      expect(ids(range(DateTime(2027, 3, 23), DateTime(2027, 3, 23))), ['io2027']);
      expect(ids(range(DateTime(2027, 3, 24), DateTime(2027, 3, 30))), isEmpty);
      expect(ids(range(DateTime(2027, 3, 1), DateTime(2027, 3, 20))), isEmpty);
      expect(ids(range(DateTime(2027, 3, 1), DateTime(2027, 3, 21))), ['io2027']);
    });

    test('activeCount and clearing dates', () {
      final filter = EventFilter(
        types: const {'workshop'},
        from: DateTime(2027),
        to: DateTime(2027, 2),
      );
      expect(filter.activeCount, 2);
      expect(filter.copyWith(from: () => null, to: () => null).activeCount, 1);
    });

    test('eventsOn covers every day of a multi-day event', () {
      expect(eventsOn(all, DateTime(2027, 3, 22)).single.id, 'io2027');
      expect(eventsOn(all, DateTime(2027, 3, 24)), isEmpty);
    });
  });
}
