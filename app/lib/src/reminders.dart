import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'strings.dart';

/// A notification the phone shows by itself at [at]; no server is involved.
class Reminder {
  const Reminder({required this.id, required this.at, required this.title, required this.body});

  final int id;
  final DateTime at;
  final String title;
  final String body;
}

/// How long before an event the reminder fires. Null in the app means "off".
const reminderOffsets = [Duration(hours: 1), Duration(days: 1), Duration(days: 7)];
const defaultReminderOffset = Duration(days: 1);

/// iOS keeps at most 64 pending notifications, so only the soonest are planned.
const maxReminders = 60;

/// Reminders for the saved events and their deadlines that are still ahead.
///
/// Timed events are reminded [offset] before they start. All-day events and
/// deadlines count from 09:00 local time on their day.
List<Reminder> plannedReminders({
  required Iterable<Event> events,
  required Set<String> favourites,
  required Duration offset,
  required DateTime now,
  required String lang,
  required Taxonomies taxonomies,
}) {
  final s = S(lang);
  final reminders = <Reminder>[];
  DateTime morning(DateTime day) => DateTime(day.year, day.month, day.day, 9);

  for (final event in events) {
    if (!favourites.contains(event.id) || event.cancelled) continue;
    final title = event.title.of(lang);
    reminders.add(
      Reminder(
        id: reminderId('event:${event.id}'),
        at: (event.allDay ? morning(event.start) : event.localStart).subtract(offset),
        title: title,
        body: '${s.when(event)} · ${event.venue?.city ?? s.online}',
      ),
    );
    for (final date in event.importantDates) {
      reminders.add(
        Reminder(
          id: reminderId('date:${event.id}:${date.kind}:${date.date.toIso8601String()}'),
          at: morning(date.date).subtract(offset),
          title: '${taxonomies.label('important_date', date.kind, lang)}: $title',
          body: s.day(date.date),
        ),
      );
    }
  }
  final ahead = reminders.where((r) => r.at.isAfter(now)).toList()
    ..sort((a, b) => a.at.compareTo(b.at));
  return ahead.take(maxReminders).toList();
}

/// Stable 31-bit id (FNV-1a), so the same reminder always replaces itself.
int reminderId(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

abstract class ReminderScheduler {
  /// Asks the user to allow notifications. Returns whether they are allowed.
  Future<bool> requestPermission();

  /// Makes the pending reminders exactly [reminders].
  Future<void> replaceAll(List<Reminder> reminders);
}

/// Schedules reminders with the operating system's local notifications.
class LocalNotificationScheduler implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_stat_apdio'),
      // Permission is asked later, when the user first saves an event.
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );

  @override
  Future<bool> requestPermission() async {
    await _init();
    final bool? granted;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      granted = await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true);
    } else {
      granted = await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }
    return granted ?? false;
  }

  @override
  Future<void> replaceAll(List<Reminder> reminders) async {
    await _init();
    await _plugin.cancelAll();
    for (final reminder in reminders) {
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        // An absolute instant, so the device time zone database is not needed.
        scheduledDate: tz.TZDateTime.from(reminder.at.toUtc(), tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'reminders',
            'Lembretes / Reminders',
            channelDescription: 'Eventos guardados e prazos / Saved events and deadlines',
          ),
          iOS: DarwinNotificationDetails(),
        ),
        // Inexact alarms need no special permission; a few minutes of drift is fine here.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
