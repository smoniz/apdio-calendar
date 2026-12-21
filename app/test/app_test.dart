import 'dart:convert';

import 'package:apdio_calendar/src/app.dart';
import 'package:apdio_calendar/src/app_state.dart';
import 'package:apdio_calendar/src/feed_cache.dart';
import 'package:apdio_calendar/src/feed_repository.dart';
import 'package:apdio_calendar/src/models.dart';
import 'package:apdio_calendar/src/strings.dart';
import 'package:apdio_calendar/src/ui/common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Serves one tiny real PNG for every image, without network or disk.
class PictureRepository extends FeedRepository {
  PictureRepository()
    : super(
        baseUrl: Uri.parse('https://calendar.example/'),
        publicKey: List.filled(32, 0),
        cache: MemoryFeedCache(),
      );

  final requested = <String>[];

  static final _png = base64.decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  @override
  Future<Uint8List?> image(ImageFile image) {
    requested.add(image.path);
    return SynchronousFuture(_png);
  }
}

class MemoryStore implements LocalStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> clear() async => values.clear();
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Feed feed() {
  final year = DateTime.now().year + 1;
  final today = _iso(DateTime.now());
  return Feed.from({
    'schema': 1,
    'generated': '2026-12-21T12:00:00Z',
    'taxonomies': {
      'type': {
        'national-congress': {'pt': 'Congresso nacional (IO)', 'en': 'National congress (IO)'},
        'workshop': {'pt': 'Workshop', 'en': 'Workshop'},
      },
    },
    'events': [
      {
        'id': 'old',
        'title': {'pt': 'Encontro antigo', 'en': 'Old meeting'},
        'type': 'workshop',
        'format': 'online',
        'status': 'scheduled',
        'all_day': true,
        'start': '${year - 3}-02-01',
        'end': '${year - 3}-02-01',
        'organiser': {'name': 'APDIO', 'type': 'apdio'},
        'language': ['pt'],
      },
      {
        'id': 'today',
        'title': {'pt': 'Seminário de hoje', 'en': 'Seminar today'},
        'type': 'workshop',
        'format': 'online',
        'status': 'scheduled',
        'all_day': true,
        'start': today,
        'end': today,
        'organiser': {'name': 'APDIO', 'type': 'apdio'},
        'language': ['pt'],
      },
      {
        'id': 'congress',
        'title': {
          'pt': 'Congresso de Investigação Operacional',
          'en': 'Operational Research Congress',
        },
        'type': 'national-congress',
        'format': 'in-person',
        'status': 'scheduled',
        'all_day': true,
        'start': '$year-03-21',
        'end': '$year-03-23',
        'organiser': {'name': 'APDIO', 'type': 'apdio'},
        'venue': {'city': 'Leiria', 'region': 'centro'},
        'registration_url': 'https://www.apdio.pt/',
        'language': ['pt', 'en'],
        'featured': true,
        'image': {
          'large': {
            'path': 'img/congress.large.aaaaaaaaaaaa.jpg',
            'sha256': 'a' * 64,
            'width': 1280,
            'height': 720,
          },
          'thumb': {
            'path': 'img/congress.thumb.bbbbbbbbbbbb.jpg',
            'sha256': 'b' * 64,
            'width': 256,
            'height': 256,
          },
          'alt': {'pt': 'Castelo de Leiria', 'en': 'Leiria Castle'},
          'credit': 'APDIO',
        },
      },
      {
        'id': 'workshop',
        'title': {'pt': 'Oficina de Saúde'},
        'type': 'workshop',
        'format': 'in-person',
        'status': 'cancelled',
        'all_day': true,
        'start': '$year-05-10',
        'end': '$year-05-10',
        'organiser': {'name': 'APDIO', 'type': 'apdio'},
        'venue': {'city': 'Coimbra', 'region': 'centro'},
        'language': ['pt'],
      },
    ],
  });
}

AppState appState(MemoryStore store, {String? language}) =>
    AppState(repository: PictureRepository(), store: store)
      ..feed = feed()
      ..language = language;

void main() {
  testWidgets('lists events, searches, saves a favourite and opens the detail', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryStore();
    final state = appState(store, language: 'pt');
    await tester.pumpWidget(ApdioApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('Calendário APDIO'), findsOneWidget);
    expect(find.text('Em destaque'), findsOneWidget);
    expect(find.text('Oficina de Saúde'), findsOneWidget);
    expect(find.textContaining('CANCELADO'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'saude');
    await tester.pumpAndSettle();
    expect(find.text('Oficina de Saúde'), findsOneWidget);
    expect(find.text('Congresso de Investigação Operacional'), findsNothing);

    await tester.enterText(find.byType(TextField), 'congresso');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Guardar'));
    await tester.pumpAndSettle();
    expect(state.favourites, {'congress'});
    expect(store.values['favourites'], '["congress"]');

    await tester.tap(find.text('Congresso de Investigação Operacional'));
    await tester.pumpAndSettle();
    expect(find.text('Inscrição'), findsOneWidget);
    expect(find.text('Adicionar ao calendário'), findsOneWidget);
    expect(find.textContaining('Leiria'), findsWidgets);
    expect(find.byTooltip('Guardado'), findsOneWidget);
  });

  testWidgets('past events stay hidden until their section is opened', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ApdioApp(state: appState(MemoryStore(), language: 'en')));
    await tester.pumpAndSettle();
    expect(find.text('Old meeting'), findsNothing);

    await tester.tap(find.text('Past events (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Old meeting'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'congress');
    await tester.pumpAndSettle();
    expect(find.textContaining('Past events'), findsNothing);
  });

  testWidgets('featured card without a picture fits a long title', (tester) async {
    final year = DateTime.now().year + 1;
    final state = AppState(repository: PictureRepository(), store: MemoryStore())
      ..language = 'en'
      ..feed = Feed.from({
        'schema': 1,
        'generated': '2026-12-21T12:00:00Z',
        'taxonomies': {
          'type': {
            'workshop': {'pt': 'Workshop', 'en': 'Workshop'},
          },
        },
        'events': [
          {
            'id': 'long',
            'title': {'pt': 'Um título muito comprido ' * 8},
            'type': 'workshop',
            'format': 'online',
            'status': 'scheduled',
            'all_day': true,
            'start': '$year-03-21',
            'end': '$year-03-23',
            'organiser': {'name': 'APDIO', 'type': 'apdio'},
            'language': ['pt'],
            'featured': true,
          },
        ],
      });
    await tester.pumpWidget(ApdioApp(state: state));
    await tester.pumpAndSettle();
    expect(find.text('Featured'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Propose an event" shows only when a proposal address is configured', (
    tester,
  ) async {
    await tester.pumpWidget(ApdioApp(state: appState(MemoryStore(), language: 'en')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Propose an event'), findsNothing);

    final state =
        AppState(
            repository: PictureRepository(),
            store: MemoryStore(),
            proposalEmail: 'events@example.org',
          )
          ..feed = feed()
          ..language = 'en';
    await tester.pumpWidget(ApdioApp(state: state));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Propose an event'), findsOneWidget);

    // A mailto link does nothing on a computer without an email program, so
    // the button first shows the address and a way to copy the message.
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    await tester.tap(find.byTooltip('Propose an event'));
    await tester.pumpAndSettle();
    expect(find.text('events@example.org'), findsOneWidget);
    expect(find.text('Open email'), findsOneWidget);
    await tester.tap(find.text('Copy text'));
    await tester.pumpAndSettle();
    expect(find.text('Text copied.'), findsOneWidget);
    expect(copied, startsWith('To: events@example.org\nSubject: Event proposal\n\n'));
    expect(copied, contains('Title: '));
  });

  test('the proposal link is an email draft with the fields to fill in', () {
    final uri = proposalUri('events@example.org', const S('pt'));
    expect(uri.scheme, 'mailto');
    expect(uri.path, 'events@example.org');
    expect(uri.toString(), isNot(contains('+')), reason: 'spaces must be %20 in mailto links');
    expect(uri.queryParameters['subject'], 'Proposta de evento');
    expect(uri.queryParameters['body'], contains('Título: '));
    expect(uri.queryParameters['body'], contains('Data e hora de início: '));

    expect(validProposalEmail('events@example.org'), 'events@example.org');
    expect(validProposalEmail(''), isNull);
    expect(validProposalEmail('a@b.pt?cc=x@y.z'), isNull);
    expect(validProposalEmail('not an address'), isNull);
  });

  testWidgets(
    'event pictures: thumbnail in the agenda, large picture with alt text on the event page',
    (tester) async {
      final repository = PictureRepository();
      final state = AppState(repository: repository, store: MemoryStore())
        ..feed = feed()
        ..language = 'en';
      await tester.pumpWidget(ApdioApp(state: state));
      await tester.pumpAndSettle();
      expect(repository.requested, contains('img/congress.thumb.bbbbbbbbbbbb.jpg'));
      // The event without a picture shows a placeholder, not a broken image.
      expect(find.byIcon(Icons.event), findsWidgets);

      await tester.tap(find.text('Operational Research Congress').last);
      await tester.pumpAndSettle();
      expect(repository.requested, contains('img/congress.large.aaaaaaaaaaaa.jpg'));
      expect(find.bySemanticsLabel('Leiria Castle'), findsOneWidget);
      expect(find.text('© APDIO'), findsOneWidget);
    },
  );

  testWidgets('favourites tab, English, and deleting local data', (tester) async {
    final store = MemoryStore();
    final state = appState(store, language: 'en')..favourites = {'congress'};
    await tester.pumpWidget(ApdioApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('APDIO Calendar'), findsOneWidget);
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.text('Operational Research Congress'), findsWidgets);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete my data'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(state.favourites, isEmpty);
    expect(store.values, isEmpty);
  });

  testWidgets('month view shows the events of the chosen day', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = appState(MemoryStore(), language: 'en');
    await tester.pumpWidget(ApdioApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    // Today is selected at first; its event is listed under the grid.
    expect(find.text('Seminar today'), findsOneWidget);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('Seminar today'), findsNothing);
    expect(find.text('No events found.'), findsOneWidget);
  });

  testWidgets('a build without feed address and key shows a message, not data', (tester) async {
    await tester.pumpWidget(const ApdioApp(state: null));
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
