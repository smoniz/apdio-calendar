import 'models.dart';

/// Search text and filters; all active conditions must match (AND).
class EventFilter {
  const EventFilter({
    this.query = '',
    this.types = const {},
    this.topics = const {},
    this.audiences = const {},
    this.regions = const {},
    this.formats = const {},
    this.organiserTypes = const {},
    this.languages = const {},
    this.freeOnly = false,
    this.from,
    this.to,
  });

  final String query;
  final Set<String> types;
  final Set<String> topics;
  final Set<String> audiences;
  final Set<String> regions;
  final Set<String> formats;
  final Set<String> organiserTypes;
  final Set<String> languages;
  final bool freeOnly;

  /// Inclusive range of local days; null means open on that side.
  final DateTime? from;
  final DateTime? to;

  int get activeCount =>
      types.length +
      topics.length +
      audiences.length +
      regions.length +
      formats.length +
      organiserTypes.length +
      languages.length +
      (freeOnly ? 1 : 0) +
      (from != null || to != null ? 1 : 0);

  EventFilter copyWith({
    String? query,
    Set<String>? types,
    Set<String>? topics,
    Set<String>? audiences,
    Set<String>? regions,
    Set<String>? formats,
    Set<String>? organiserTypes,
    Set<String>? languages,
    bool? freeOnly,
    DateTime? Function()? from,
    DateTime? Function()? to,
  }) => EventFilter(
    query: query ?? this.query,
    types: types ?? this.types,
    topics: topics ?? this.topics,
    audiences: audiences ?? this.audiences,
    regions: regions ?? this.regions,
    formats: formats ?? this.formats,
    organiserTypes: organiserTypes ?? this.organiserTypes,
    languages: languages ?? this.languages,
    freeOnly: freeOnly ?? this.freeOnly,
    from: from == null ? this.from : from(),
    to: to == null ? this.to : to(),
  );

  bool matches(Event event) {
    if (types.isNotEmpty && !types.contains(event.type)) return false;
    if (formats.isNotEmpty && !formats.contains(event.format)) return false;
    if (organiserTypes.isNotEmpty && !organiserTypes.contains(event.organiserType)) {
      return false;
    }
    if (regions.isNotEmpty && !regions.contains(event.venue?.region ?? 'online')) {
      return false;
    }
    if (topics.isNotEmpty && !event.topics.any(topics.contains)) return false;
    if (audiences.isNotEmpty && !event.audience.any(audiences.contains)) return false;
    if (languages.isNotEmpty && !event.languages.any(languages.contains)) return false;
    if (freeOnly && event.prices?.free != true) return false;
    if (from != null && event.localEnd.isBefore(from!) ||
        from != null && event.localEnd.isAtSameMomentAs(from!)) {
      return false;
    }
    if (to != null && !event.localStart.isBefore(DateTime(to!.year, to!.month, to!.day + 1))) {
      return false;
    }
    final words = fold(query).split(' ').where((w) => w.isNotEmpty);
    if (words.isEmpty) return true;
    final haystack = fold(
      [
        event.title.pt,
        event.title.en,
        event.summary?.pt,
        event.summary?.en,
        event.description?.pt,
        event.description?.en,
        event.organiserName,
        event.venue?.label,
      ].whereType<String>().join(' '),
    );
    return words.every(haystack.contains);
  }

  /// Events that match, soonest first.
  List<Event> apply(Iterable<Event> events) =>
      events.where(matches).toList()..sort(byStart);
}

int byStart(Event a, Event b) {
  final order = a.localStart.compareTo(b.localStart);
  return order != 0 ? order : a.id.compareTo(b.id);
}

/// Events on [day] (local calendar day).
List<Event> eventsOn(Iterable<Event> events, DateTime day) {
  final start = DateTime(day.year, day.month, day.day);
  final next = DateTime(day.year, day.month, day.day + 1);
  return events
      .where((e) => e.localStart.isBefore(next) && e.localEnd.isAfter(start))
      .toList()
    ..sort(byStart);
}

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

/// Lower case without accents, so "otimizacao" finds "Otimização".
String fold(String text) {
  final out = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    out.write(_accents[char] ?? char);
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
