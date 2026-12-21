import 'package:apdio_calendar/src/app_state.dart';
import 'package:apdio_calendar/src/feed_cache.dart';
import 'package:apdio_calendar/src/feed_repository.dart';
import 'package:apdio_calendar/src/models.dart';
import 'package:apdio_calendar/src/reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class FakeScheduler implements ReminderScheduler {
  var permissionRequests = 0;
  List<Reminder> pending = const [];

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return true;
  }

  @override
  Future<void> replaceAll(List<Reminder> reminders) async => pending = reminders;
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

final now = DateTime(2027, 1, 10, 12);

Feed feed() => Feed.from({
  'schema': 1,
  'generated': '2026-12-21T12:00:00Z',
  'taxonomies': {
    'important_date': {
      'abstract': {'pt': 'Submissão de resumos', 'en': 'Abstract deadline'},
    },
  },
  'events': [
    {
      'id': 'congress',
      'title': {'pt': 'Congresso', 'en': 'Congress'},
      'type': 'national-congress',
      'format': 'in-person',
      'status': 'scheduled',
      'all_day': true,
      'start': '2027-03-21',
      'end': '2027-03-23',
      'organiser': {'name': 'APDIO', 'type': 'apdio'},
      'venue': {'city': 'Leiria', 'region': 'centro'},
      'language': ['pt'],
      'important_dates': [
        {'kind': 'abstract', 'date': '2027-01-31'},
        {'kind': 'abstract', 'date': '2027-01-05'}, // already past
      ],
    },
    {
      'id': 'seminar',
      'title': {'pt': 'Seminário'},
      'type': 'seminar',
      'format': 'online',
      'status': 'scheduled',
      'all_day': false,
      'start_utc': '2027-02-01T15:00:00Z',
      'end_utc': '2027-02-01T16:00:00Z',
      'organiser': {'name': 'APDIO', 'type': 'apdio'},
      'language': ['pt'],
    },
    {
      'id': 'cancelled',
      'title': {'pt': 'Cancelado'},
      'type': 'seminar',
      'format': 'online',
      'status': 'cancelled',
      'all_day': true,
      'start': '2027-02-10',
      'end': '2027-02-10',
      'organiser': {'name': 'APDIO', 'type': 'apdio'},
      'language': ['pt'],
    },
  ],
});

List<Reminder> plan(
  Set<String> favourites, {
  Duration offset = const Duration(days: 1),
  String lang = 'en',
}) {
  final data = feed();
  return plannedReminders(
    events: data.events,
    favourites: favourites,
    offset: offset,
    now: now,
    lang: lang,
    taxonomies: data.taxonomies,
  );
}

void main() {
  setUpAll(initializeDateFormatting);

  group('plannedReminders', () {
    test('only saved events get reminders', () {
      expect(plan({}), isEmpty);
      expect(plan({'seminar'}), hasLength(1));
    });

    test('all-day events and deadlines count from 09:00, soonest first, past ones dropped', () {
      final reminders = plan({'congress'});
      expect(reminders.map((r) => r.at), [DateTime(2027, 1, 30, 9), DateTime(2027, 3, 20, 9)]);
      expect(reminders.first.title, 'Abstract deadline: Congress');
      expect(reminders.last.title, 'Congress');
      expect(reminders.last.body, contains('Leiria'));
    });

    test('timed events are reminded before their start instant', () {
      final reminder = plan({'seminar'}, offset: const Duration(hours: 1)).single;
      expect(reminder.at.toUtc(), DateTime.utc(2027, 2, 1, 14));
    });

    test('cancelled events get no reminder', () {
      expect(plan({'cancelled'}), isEmpty);
    });

    test('text follows the language', () {
      expect(plan({'congress'}, lang: 'pt').first.title, 'Submissão de resumos: Congresso');
    });

    test('ids are stable, positive and distinct', () {
      final ids = plan({'congress', 'seminar'}).map((r) => r.id).toSet();
      expect(ids, hasLength(3));
      expect(ids.every((id) => id > 0 && id <= 0x7fffffff), isTrue);
      expect(reminderId('event:congress'), reminderId('event:congress'));
    });

    test('never plans more than the iOS limit', () {
      final many = [
        for (var i = 0; i < 100; i++)
          Event.from({
            'id': 'e$i',
            'title': {'pt': 'Evento $i'},
            'type': 'seminar',
            'format': 'online',
            'status': 'scheduled',
            'all_day': true,
            'start': '2028-01-01',
            'end': '2028-01-01',
            'organiser': {'name': 'APDIO', 'type': 'apdio'},
            'language': ['pt'],
          }),
      ];
      final reminders = plannedReminders(
        events: many,
        favourites: {for (final e in many) e.id},
        offset: defaultReminderOffset,
        now: now,
        lang: 'pt',
        taxonomies: feed().taxonomies,
      );
      expect(reminders, hasLength(maxReminders));
    });
  });

  group('AppState reminders', () {
    late FakeScheduler scheduler;
    late MemoryStore store;
    late AppState state;
    // Dates relative to today, so the reminders are still ahead.
    Event future(String id) {
      final day = DateTime.now().add(const Duration(days: 30));
      final iso =
          '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      return Event.from({
        'id': id,
        'title': {'pt': 'Evento $id'},
        'type': 'seminar',
        'format': 'online',
        'status': 'scheduled',
        'all_day': true,
        'start': iso,
        'end': iso,
        'organiser': {'name': 'APDIO', 'type': 'apdio'},
        'language': ['pt'],
      });
    }

    setUp(() {
      scheduler = FakeScheduler();
      store = MemoryStore();
      state =
          AppState(
              repository: FeedRepository(
                baseUrl: Uri.parse('https://calendar.example/'),
                publicKey: List.filled(32, 0),
                cache: MemoryFeedCache(),
              ),
              store: store,
              scheduler: scheduler,
            )
            ..feed = Feed(
              generated: DateTime.utc(2026),
              taxonomies: const Taxonomies({}),
              events: [future('a'), future('b')],
            );
    });

    test('permission is asked once, when the first event is saved', () async {
      expect(scheduler.permissionRequests, 0);
      await state.toggleFavourite(state.events[0]);
      await state.toggleFavourite(state.events[1]);
      expect(scheduler.permissionRequests, 1);
      expect(scheduler.pending, hasLength(2));
    });

    test('removing a favourite removes its reminder', () async {
      await state.toggleFavourite(state.events[0]);
      await state.toggleFavourite(state.events[0]);
      expect(scheduler.pending, isEmpty);
    });

    test('turning reminders off clears them and is remembered', () async {
      await state.toggleFavourite(state.events[0]);
      await state.setReminderOffset(null);
      expect(scheduler.pending, isEmpty);
      expect(store.values['reminder_minutes'], '0');
      await state.setReminderOffset(const Duration(days: 7));
      expect(scheduler.pending, hasLength(1));
    });

    test('with reminders off, saving an event does not ask for permission', () async {
      await state.setReminderOffset(null);
      await state.toggleFavourite(state.events[0]);
      expect(scheduler.permissionRequests, 0);
    });

    test('deleting my data cancels every reminder', () async {
      await state.toggleFavourite(state.events[0]);
      await state.deleteMyData();
      expect(scheduler.pending, isEmpty);
      expect(store.values, isEmpty);
    });
  });
}
