import 'package:material_ui/material_ui.dart';

import '../event_filter.dart';
import '../strings.dart';
import 'common.dart';

/// Month grid with a dot on days that have events; tap a day to list them.
class MonthPage extends StatefulWidget {
  const MonthPage({super.key});

  @override
  State<MonthPage> createState() => _MonthPageState();
}

class _MonthPageState extends State<MonthPage> {
  late DateTime _selected = _today();
  late DateTime _month = DateTime(_selected.year, _selected.month);

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _move(int months) => setState(() {
    _month = DateTime(_month.year, _month.month + months);
    _selected = _month;
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final events = AppScope.of(context).events;
    final theme = Theme.of(context);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final blanks = _month.weekday - 1; // Weeks start on Monday.
    final today = _today();

    return ListView(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: MaterialLocalizations.of(context).previousMonthTooltip,
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _move(-1),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  s.monthTitle(_month),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _move(1),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final name in s.weekdayInitials)
                Expanded(
                  child: Text(name, textAlign: TextAlign.center, style: theme.textTheme.labelSmall),
                ),
            ],
          ),
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
            for (var d = 1; d <= daysInMonth; d++)
              _DayCell(
                day: DateTime(_month.year, _month.month, d),
                count: eventsOn(events, DateTime(_month.year, _month.month, d)).length,
                selected: _selected.day == d && _selected.month == _month.month,
                today: today == DateTime(_month.year, _month.month, d),
                onTap: () => setState(() => _selected = DateTime(_month.year, _month.month, d)),
              ),
          ],
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(s.day(_selected), style: theme.textTheme.titleSmall),
        ),
        if (eventsOn(events, _selected).isEmpty) EmptyMessage(s.noEvents),
        for (final event in eventsOn(events, _selected)) EventTile(event: event),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.count,
    required this.selected,
    required this.today,
    required this.onTap,
  });

  final DateTime day;
  final int count;
  final bool selected;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '${S.of(context).day(day)}, $count',
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? colors.primary : null,
            border: today ? Border.all(color: colors.primary) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(color: selected ? colors.onPrimary : colors.onSurface),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: count == 0
                      ? Colors.transparent
                      : (selected ? colors.onPrimary : colors.primary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
