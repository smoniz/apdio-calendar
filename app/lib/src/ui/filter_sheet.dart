import 'package:material_ui/material_ui.dart';

import '../event_filter.dart';
import '../models.dart';
import '../strings.dart';

/// Bottom sheet to edit the filters. Returns the new filter, or null if closed.
Future<EventFilter?> showFilterSheet(
  BuildContext context,
  EventFilter filter,
  Taxonomies taxonomies,
) => showModalBottomSheet<EventFilter>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _FilterSheet(filter: filter, taxonomies: taxonomies),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.filter, required this.taxonomies});

  final EventFilter filter;
  final Taxonomies taxonomies;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late EventFilter _filter = widget.filter;

  Set<String> _toggled(Set<String> values, String value) =>
      values.contains(value) ? ({...values}..remove(value)) : {...values, value};

  Widget _group(
    String title,
    Map<String, String> options,
    Set<String> selected,
    EventFilter Function(Set<String>) update,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final option in options.entries)
            FilterChip(
              label: Text(option.value),
              selected: selected.contains(option.key),
              onSelected: (_) =>
                  setState(() => _filter = update(_toggled(selected, option.key))),
            ),
        ],
      ),
    ],
  );

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _filter.from != null && _filter.to != null
          ? DateTimeRange(start: _filter.from!, end: _filter.to!)
          : null,
    );
    if (range != null) {
      setState(() => _filter = _filter.copyWith(from: () => range.start, to: () => range.end));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Map<String, String> labels(String group) => {
      for (final entry in widget.taxonomies.group(group).entries)
        entry.key: entry.value.of(s.lang),
    };
    final hasDates = _filter.from != null && _filter.to != null;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          Expanded(
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.date_range),
                  title: Text(s.dates),
                  subtitle: Text(
                    hasDates ? '${s.day(_filter.from!)} – ${s.day(_filter.to!)}' : s.anyDate,
                  ),
                  trailing: hasDates
                      ? IconButton(
                          tooltip: s.clear,
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(
                            () => _filter = _filter.copyWith(from: () => null, to: () => null),
                          ),
                        )
                      : null,
                  onTap: _pickDates,
                ),
                _group(s.type, labels('type'), _filter.types, (v) => _filter.copyWith(types: v)),
                _group(s.topic, labels('topic'), _filter.topics, (v) => _filter.copyWith(topics: v)),
                _group(
                  s.format,
                  {for (final f in const ['in-person', 'online', 'hybrid']) f: s.formatLabel(f)},
                  _filter.formats,
                  (v) => _filter.copyWith(formats: v),
                ),
                _group(
                  s.audience,
                  labels('audience'),
                  _filter.audiences,
                  (v) => _filter.copyWith(audiences: v),
                ),
                _group(s.region, labels('region'), _filter.regions, (v) => _filter.copyWith(regions: v)),
                _group(
                  s.organiserType,
                  labels('organiser_type'),
                  _filter.organiserTypes,
                  (v) => _filter.copyWith(organiserTypes: v),
                ),
                _group(
                  s.eventLanguage,
                  {for (final l in const ['pt', 'en']) l: s.languageLabel(l)},
                  _filter.languages,
                  (v) => _filter.copyWith(languages: v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.freeOnly),
                  value: _filter.freeOnly,
                  onChanged: (v) => setState(() => _filter = _filter.copyWith(freeOnly: v)),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() => _filter = EventFilter(query: _filter.query)),
                    child: Text(s.clear),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_filter),
                    child: Text(s.apply),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
