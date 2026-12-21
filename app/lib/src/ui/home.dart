import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../event_filter.dart';
import '../feed_verifier.dart';
import '../models.dart';
import '../reminders.dart';
import '../strings.dart';
import 'common.dart';
import 'event_detail.dart';
import 'filter_sheet.dart';
import 'month_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final state = AppScope.of(context);
    final Widget body;
    if (state.feed == null) {
      body = state.loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmptyMessage(s.loadFailed),
                  FilledButton(onPressed: state.refresh, child: Text(s.retry)),
                ],
              ),
            );
    } else {
      body = IndexedStack(
        index: _tab,
        children: const [AgendaPage(), MonthPage(), FavouritesPage(), SettingsPage()],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ExcludeSemantics(child: Image.asset('assets/apdio_symbol.png', height: 32)),
            const SizedBox(width: 12),
            Flexible(child: Text(s.appName, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          if (state.proposalEmail case final address?)
            IconButton(
              tooltip: s.proposeEvent,
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => proposeEvent(context, address),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (state.feed != null && state.refreshError != null)
              MaterialBanner(
                content: Text(state.refreshError is FeedRejected ? s.rejected : s.offline),
                leading: const Icon(Icons.cloud_off),
                actions: [TextButton(onPressed: state.refresh, child: Text(s.retry))],
              ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.view_agenda_outlined), label: s.agenda),
          NavigationDestination(icon: const Icon(Icons.calendar_month_outlined), label: s.month),
          NavigationDestination(icon: const Icon(Icons.star_border), label: s.favourites),
          NavigationDestination(icon: const Icon(Icons.settings_outlined), label: s.settings),
        ],
      ),
    );
  }
}

class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key});

  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  var _filter = const EventFilter();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final state = AppScope.of(context);
    final now = DateTime.now();
    final matching = _filter.apply(state.events);
    final results = matching.where((e) => e.localEnd.isAfter(now)).toList();
    // Most recent first.
    final past = matching.reversed.where((e) => !e.localEnd.isAfter(now)).toList();
    final browsing = _filter.query.isEmpty && _filter.activeCount == 0;
    final featured = browsing ? results.where((e) => e.featured).toList() : const <Event>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: s.search,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: (text) => setState(() => _filter = _filter.copyWith(query: text)),
                ),
              ),
              IconButton(
                tooltip: s.filters,
                icon: Badge(
                  isLabelVisible: _filter.activeCount > 0,
                  label: Text('${_filter.activeCount}'),
                  child: const Icon(Icons.tune),
                ),
                onPressed: () async {
                  final chosen = await showFilterSheet(context, _filter, state.feed!.taxonomies);
                  if (chosen != null) setState(() => _filter = chosen);
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: state.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (featured.isNotEmpty) ...[
                  _SectionTitle(s.featured),
                  SizedBox(
                    // Room for a picture only when a featured event has one.
                    height: featured.any((e) => e.image != null) ? 188 : 144,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      children: [for (final event in featured) _FeaturedCard(event: event)],
                    ),
                  ),
                  _SectionTitle(s.upcoming),
                ],
                if (results.isEmpty) EmptyMessage(s.noEvents),
                for (final event in results) EventTile(event: event),
                if (past.isNotEmpty)
                  ExpansionTile(
                    title: Text(s.past(past.length)),
                    shape: const Border(),
                    children: [for (final event in past) EventTile(event: event)],
                  ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.event});

  final Event event;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return SizedBox(
      width: 280,
      child: Card(
        color: theme.colorScheme.primaryContainer,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => EventDetailPage(eventId: event.id))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (event.image != null)
                Expanded(child: EventPicture(file: event.image!.large, decodeWidth: 840)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title.of(s.lang),
                      maxLines: event.image == null ? 4 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${s.when(event)} · ${event.venue?.city ?? s.online}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FavouritesPage extends StatelessWidget {
  const FavouritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final events = AppScope.of(context).favouriteEvents..sort(byStart);
    if (events.isEmpty) return EmptyMessage(S.of(context).noFavourites);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [for (final event in events) EventTile(event: event)],
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final state = AppScope.of(context);
    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.language),
          title: Text(s.language),
          trailing: DropdownButton<String>(
            value: state.language ?? '',
            underline: const SizedBox.shrink(),
            items: [
              DropdownMenuItem(value: '', child: Text(s.systemLanguage)),
              const DropdownMenuItem(value: 'pt', child: Text('Português')),
              const DropdownMenuItem(value: 'en', child: Text('English')),
            ],
            onChanged: (value) => state.setLanguage(value == '' ? null : value),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: Text(s.reminders),
          // A browser cannot fire a reminder while the page is closed.
          subtitle: Text(kIsWeb ? s.remindersPhoneOnly : s.remindersHint),
          trailing: kIsWeb
              ? null
              : DropdownButton<int>(
                  value: state.reminderOffset?.inMinutes ?? 0,
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(value: 0, child: Text(s.remindersOff)),
                    for (final offset in reminderOffsets)
                      DropdownMenuItem(
                        value: offset.inMinutes,
                        child: Text(s.reminderOffset(offset)),
                      ),
                  ],
                  onChanged: (minutes) => state.setReminderOffset(
                    reminderOffsets.where((o) => o.inMinutes == minutes).firstOrNull,
                  ),
                ),
        ),
        ListTile(
          leading: const Icon(Icons.rss_feed),
          title: Text(s.subscribe),
          subtitle: Text(s.subscribeHint),
          onTap: () => openLink(context, state.repository.fileUrl('calendar.${s.lang}.ics')),
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: Text(s.deleteData),
          subtitle: Text(s.deleteDataHint),
          onTap: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                content: Text(s.deleteConfirm),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(s.cancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(s.delete),
                  ),
                ],
              ),
            );
            if (confirmed == true) await state.deleteMyData();
          },
        ),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: Text(s.privacy),
          subtitle: Text(s.privacyText),
        ),
        if (state.feed != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              s.updated(state.feed!.generated),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
