import 'package:flutter/foundation.dart';
import 'package:add_2_calendar/add_2_calendar.dart' as calendar;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../strings.dart';
import 'common.dart';

class EventDetailPage extends StatelessWidget {
  const EventDetailPage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S.of(context);
    final event = state.events.where((e) => e.id == eventId).firstOrNull;
    if (event == null) {
      // The event was removed from the feed while this page was open.
      return Scaffold(appBar: AppBar(), body: EmptyMessage(s.noEvents));
    }
    final taxonomies = state.feed!.taxonomies;
    final theme = Theme.of(context);
    final venue = event.venue;
    final prices = event.prices;
    String labels(String group, List<String> values) =>
        values.map((v) => taxonomies.label(group, v, s.lang)).join(', ');

    return Scaffold(
      appBar: AppBar(
        actions: [
          FavouriteButton(event: event),
          Builder(
            builder: (context) => IconButton(
              tooltip: s.share,
              icon: const Icon(Icons.share),
              onPressed: () => _share(context, event, state.repository.fileUrl('e/${event.id}/')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (event.image case final image?) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                // Very tall pictures are limited to a square, very wide ones to 5:1.
                aspectRatio: (image.large.width / image.large.height).clamp(1.0, 5.0),
                child: EventPicture(file: image.large, alt: image.alt?.of(s.lang)),
              ),
            ),
            if (image.credit != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('© ${image.credit}', style: theme.textTheme.bodySmall),
              ),
            const SizedBox(height: 12),
          ],
          if (event.status != 'scheduled')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Chip(
                backgroundColor: theme.colorScheme.errorContainer,
                label: Text(event.cancelled ? s.cancelled : s.postponed),
              ),
            ),
          Text(event.title.of(s.lang), style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            '${taxonomies.label('type', event.type, s.lang)} · ${s.formatLabel(event.format)}',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          _Row(Icons.event, s.when(event)),
          if (venue != null) _Row(Icons.place, venue.label),
          _Row(Icons.groups, '${s.organiser}: ${event.organiserName}'),
          if (event.topics.isNotEmpty) _Row(Icons.label, labels('topic', event.topics)),
          if (event.audience.isNotEmpty) _Row(Icons.person, labels('audience', event.audience)),
          _Row(Icons.language, event.languages.map(s.languageLabel).join(', ')),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (event.registrationUrl != null && !event.cancelled)
                FilledButton.icon(
                  icon: const Icon(Icons.how_to_reg),
                  label: Text(s.register),
                  onPressed: () => openLink(context, event.registrationUrl!),
                ),
              // The browser version has no access to a calendar app.
              if (!kIsWeb)
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.event_available),
                  label: Text(s.addToCalendar),
                  onPressed: () => _addToCalendar(event, s),
                ),
              if (venue != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.map),
                  label: Text(s.directions),
                  onPressed: () => openLink(context, mapsLink(venue, Theme.of(context).platform)),
                ),
              if (event.onlineUrl != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.videocam),
                  label: Text(s.joinOnline),
                  onPressed: () => openLink(context, event.onlineUrl!),
                ),
              if (event.website != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: Text(s.website),
                  onPressed: () => openLink(context, event.website!),
                ),
            ],
          ),
          // Text is shown as plain text: nothing from the feed is run or rendered as markup.
          if (event.summary != null) ...[
            const SizedBox(height: 16),
            SelectableText(event.summary!.of(s.lang), style: theme.textTheme.bodyLarge),
          ],
          if (event.description != null) ...[
            const SizedBox(height: 12),
            SelectableText(event.description!.of(s.lang)),
          ],
          if (event.importantDates.isNotEmpty) ...[
            _Heading(s.importantDates),
            for (final item in event.importantDates)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.flag_outlined),
                title: Text(taxonomies.label('important_date', item.kind, s.lang)),
                subtitle: Text([s.day(item.date), ?item.note?.of(s.lang)].join(' · ')),
              ),
          ],
          if (prices != null) ...[
            _Heading(s.prices),
            if (prices.free) Text(s.free),
            if (prices.member != null) Text('${s.member}: ${s.price(prices.member!)}'),
            if (prices.nonMember != null) Text('${s.nonMember}: ${s.price(prices.nonMember!)}'),
            if (prices.student != null) Text('${s.student}: ${s.price(prices.student!)}'),
          ],
        ],
      ),
    );
  }
}

/// Google Maps on Android, Apple Maps on iOS; both open the installed app.
Uri mapsLink(Venue venue, TargetPlatform platform) {
  final query = venue.latitude != null && venue.longitude != null
      ? '${venue.latitude},${venue.longitude}'
      : venue.label;
  return platform == TargetPlatform.iOS
      ? Uri.https('maps.apple.com', '/', {'q': query})
      : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query});
}

Future<void> _addToCalendar(Event event, S s) => calendar.Add2Calendar.addEvent2Cal(
  calendar.Event(
    title: event.title.of(s.lang),
    description: [
      event.summary?.of(s.lang),
      (event.website ?? event.registrationUrl)?.toString(),
    ].whereType<String>().join('\n\n'),
    location: event.venue?.label,
    startDate: event.localStart,
    endDate: event.allDay ? event.end : event.end.toLocal(),
    allDay: event.allDay,
  ),
);

Future<void> _share(BuildContext context, Event event, Uri link) {
  final box = context.findRenderObject() as RenderBox?;
  return SharePlus.instance.share(
    ShareParams(
      uri: link,
      // Anchor for the share popover on iPad.
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icon, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}
