/// Data read from the published feed (`events.json`).
///
/// Parsing is strict: a value of the wrong type or a link that is not https
/// throws [FormatException], and the whole feed is then rejected.
library;

class LocalText {
  const LocalText(this.pt, [this.en]);

  final String pt;
  final String? en;

  String of(String lang) => lang == 'en' ? (en ?? pt) : pt;

  static LocalText from(Object? json, String field) {
    final map = _map(json, field);
    return LocalText(_string(map, 'pt', field), _stringOrNull(map, 'en', field));
  }

  static LocalText? maybe(Object? json, String field) =>
      json == null ? null : from(json, field);
}

class Venue {
  const Venue({
    required this.city,
    required this.region,
    this.name,
    this.address,
    this.latitude,
    this.longitude,
  });

  final String city;
  final String region;
  final String? name;
  final String? address;
  final double? latitude;
  final double? longitude;

  /// One line for display and for map searches.
  String get label =>
      [name, address, city].whereType<String>().join(', ');

  static Venue from(Object? json) {
    final map = _map(json, 'venue');
    return Venue(
      city: _string(map, 'city', 'venue'),
      region: _string(map, 'region', 'venue'),
      name: _stringOrNull(map, 'name', 'venue'),
      address: _stringOrNull(map, 'address', 'venue'),
      latitude: _numOrNull(map, 'latitude', 'venue'),
      longitude: _numOrNull(map, 'longitude', 'venue'),
    );
  }
}

class ImportantDate {
  const ImportantDate({required this.kind, required this.date, this.note});

  final String kind;
  final DateTime date;
  final LocalText? note;

  static ImportantDate from(Object? json) {
    final map = _map(json, 'important_dates');
    return ImportantDate(
      kind: _string(map, 'kind', 'important_dates'),
      date: _day(_string(map, 'date', 'important_dates')),
      note: LocalText.maybe(map['note'], 'important_dates/note'),
    );
  }
}

class Prices {
  const Prices({this.free = false, this.member, this.nonMember, this.student});

  final bool free;
  final double? member;
  final double? nonMember;
  final double? student;

  static Prices from(Object? json) {
    final map = _map(json, 'prices');
    final free = map['free'];
    if (free != null && free is! bool) {
      throw const FormatException('prices/free must be true or false');
    }
    return Prices(
      free: free == true,
      member: _numOrNull(map, 'member', 'prices'),
      nonMember: _numOrNull(map, 'non_member', 'prices'),
      student: _numOrNull(map, 'student', 'prices'),
    );
  }
}

/// One published size of an event image, with the hash the bytes must have.
class ImageFile {
  const ImageFile({required this.path, required this.sha256, required this.width, required this.height});

  /// Relative to the feed folder, for example `img/io2027.thumb.0a1b2c3d4e5f.jpg`.
  final String path;
  final String sha256;
  final int width;
  final int height;

  static ImageFile from(Object? json, String field) {
    final map = _map(json, field);
    final path = _string(map, 'path', field);
    final sha256 = _string(map, 'sha256', field);
    final width = map['width'];
    final height = map['height'];
    // A fixed shape keeps the path inside the feed's img/ folder.
    if (!RegExp(r'^img/[a-z0-9]+([.-][a-z0-9]+)*\.jpg$').hasMatch(path) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256) ||
        width is! int || height is! int || width < 1 || height < 1) {
      throw FormatException('$field is not a valid image entry');
    }
    return ImageFile(path: path, sha256: sha256, width: width, height: height);
  }
}

class EventImage {
  const EventImage({required this.large, required this.thumb, this.alt, this.credit});

  final ImageFile large;
  final ImageFile thumb;
  final LocalText? alt;
  final String? credit;

  static EventImage from(Object? json, String field) {
    final map = _map(json, field);
    return EventImage(
      large: ImageFile.from(map['large'], '$field/large'),
      thumb: ImageFile.from(map['thumb'], '$field/thumb'),
      alt: LocalText.maybe(map['alt'], '$field/alt'),
      credit: _stringOrNull(map, 'credit', field),
    );
  }
}

class Event {
  const Event({
    required this.id,
    required this.title,
    required this.type,
    required this.format,
    required this.status,
    required this.start,
    required this.end,
    required this.allDay,
    required this.organiserName,
    required this.organiserType,
    required this.languages,
    this.summary,
    this.description,
    this.venue,
    this.onlineUrl,
    this.registrationUrl,
    this.website,
    this.prices,
    this.audience = const [],
    this.topics = const [],
    this.importantDates = const [],
    this.featured = false,
    this.image,
  });

  final String id;
  final LocalText title;
  final LocalText? summary;
  final LocalText? description;
  final String type;
  final String format;
  final String status;

  /// For all-day events these are calendar dates at local midnight and [end]
  /// is the last day, inclusive. Otherwise they are instants in UTC.
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String organiserName;
  final String organiserType;
  final Venue? venue;
  final Uri? onlineUrl;
  final Uri? registrationUrl;
  final Uri? website;
  final Prices? prices;
  final List<String> languages;
  final List<String> audience;
  final List<String> topics;
  final List<ImportantDate> importantDates;
  final bool featured;
  final EventImage? image;

  bool get cancelled => status == 'cancelled';

  /// First moment the event is over, in local time.
  DateTime get localEnd => allDay
      ? DateTime(end.year, end.month, end.day + 1)
      : end.toLocal();

  DateTime get localStart => allDay ? start : start.toLocal();

  static Event from(Object? json) {
    final map = _map(json, 'event');
    final id = _string(map, 'id', 'event');
    if (!RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(id)) {
      throw FormatException('event id "$id" is not valid');
    }
    final allDay = map['all_day'];
    if (allDay is! bool) {
      throw FormatException('$id: all_day must be true or false');
    }
    final organiser = _map(map['organiser'], '$id/organiser');
    return Event(
      id: id,
      title: LocalText.from(map['title'], '$id/title'),
      summary: LocalText.maybe(map['summary'], '$id/summary'),
      description: LocalText.maybe(map['description'], '$id/description'),
      type: _string(map, 'type', id),
      format: _string(map, 'format', id),
      status: _string(map, 'status', id),
      start: allDay
          ? _day(_string(map, 'start', id))
          : _instant(_string(map, 'start_utc', id)),
      end: allDay
          ? _day(_string(map, 'end', id))
          : _instant(_string(map, 'end_utc', id)),
      allDay: allDay,
      organiserName: _string(organiser, 'name', '$id/organiser'),
      organiserType: _string(organiser, 'type', '$id/organiser'),
      venue: map['venue'] == null ? null : Venue.from(map['venue']),
      onlineUrl: _httpsOrNull(map, 'online_url', id),
      registrationUrl: _httpsOrNull(map, 'registration_url', id),
      website: _httpsOrNull(map, 'website', id),
      prices: map['prices'] == null ? null : Prices.from(map['prices']),
      languages: _strings(map, 'language', id),
      audience: _strings(map, 'audience', id),
      topics: _strings(map, 'topics', id),
      importantDates: [
        for (final item in _list(map, 'important_dates', id))
          ImportantDate.from(item),
      ],
      featured: map['featured'] == true,
      image: map['image'] == null ? null : EventImage.from(map['image'], '$id/image'),
    );
  }
}

/// Labels for the values used to tag events, by group then by value.
class Taxonomies {
  const Taxonomies(this._groups);

  final Map<String, Map<String, LocalText>> _groups;

  /// Values of [group] with their labels, in feed order.
  Map<String, LocalText> group(String group) => _groups[group] ?? const {};

  /// Label of [value]; falls back to the value itself when unknown.
  String label(String group, String value, String lang) =>
      _groups[group]?[value]?.of(lang) ?? value;

  static Taxonomies from(Object? json) {
    final map = _map(json, 'taxonomies');
    return Taxonomies({
      for (final entry in map.entries)
        entry.key: {
          for (final item in _map(entry.value, entry.key).entries)
            item.key: LocalText.from(item.value, '${entry.key}/${item.key}'),
        },
    });
  }
}

class Feed {
  const Feed({required this.generated, required this.taxonomies, required this.events});

  final DateTime generated;
  final Taxonomies taxonomies;
  final List<Event> events;

  static Feed from(Object? json) {
    final map = _map(json, 'feed');
    if (map['schema'] != 1) {
      throw const FormatException('unsupported feed version; update the app');
    }
    return Feed(
      generated: _instant(_string(map, 'generated', 'feed')),
      taxonomies: Taxonomies.from(map['taxonomies']),
      events: [for (final item in _list(map, 'events', 'feed')) Event.from(item)],
    );
  }
}

// ------------------------------------------------------------ strict parsing

Map<String, Object?> _map(Object? json, String field) {
  if (json is Map<String, Object?>) return json;
  throw FormatException('$field must be an object');
}

String _string(Map<String, Object?> map, String key, String field) {
  final value = map[key];
  if (value is String && value.isNotEmpty) return value;
  throw FormatException('$field/$key must be text');
}

String? _stringOrNull(Map<String, Object?> map, String key, String field) =>
    map[key] == null ? null : _string(map, key, field);

double? _numOrNull(Map<String, Object?> map, String key, String field) {
  final value = map[key];
  if (value == null) return null;
  if (value is num) return value.toDouble();
  throw FormatException('$field/$key must be a number');
}

List<Object?> _list(Map<String, Object?> map, String key, String field) {
  final value = map[key];
  if (value == null) return const [];
  if (value is List<Object?>) return value;
  throw FormatException('$field/$key must be a list');
}

List<String> _strings(Map<String, Object?> map, String key, String field) => [
  for (final item in _list(map, key, field))
    if (item is String) item else throw FormatException('$field/$key must be a list of text'),
];

Uri? _httpsOrNull(Map<String, Object?> map, String key, String field) {
  final text = _stringOrNull(map, key, field);
  if (text == null) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    throw FormatException('$field/$key must be an https link');
  }
  return uri;
}

DateTime _day(String text) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
  if (match == null) throw FormatException('"$text" is not a date');
  return DateTime(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
}

DateTime _instant(String text) {
  final value = DateTime.tryParse(text);
  if (value == null || !value.isUtc) {
    throw FormatException('"$text" is not a UTC time');
  }
  return value;
}
