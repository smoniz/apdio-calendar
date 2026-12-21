import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'feed_repository.dart';
import 'models.dart';
import 'reminders.dart';

/// Small key-value store for the user's own data. It never leaves the device.
abstract class LocalStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> clear();
}

/// Stores values encrypted with the iOS Keychain or the Android Keystore.
class SecureLocalStore implements LocalStore {
  const SecureLocalStore();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> clear() => _storage.deleteAll();
}

/// Feed, favourites and preferences shared by all screens.
class AppState extends ChangeNotifier {
  AppState({required this.repository, required this.store, this.scheduler, this.proposalEmail});

  final FeedRepository repository;
  final LocalStore store;

  /// Null where notifications are not available (for example in tests).
  final ReminderScheduler? scheduler;

  /// Where event proposals are sent; null hides "Propose an event".
  final String? proposalEmail;

  Feed? feed;
  bool loading = false;

  /// Why the last refresh failed; null after a successful one.
  Object? refreshError;
  Set<String> favourites = {};

  /// 'pt', 'en', or null to follow the device language.
  String? language;

  /// How long before a saved event to remind; null turns reminders off.
  Duration? reminderOffset = defaultReminderOffset;

  List<Event> get events => feed?.events ?? const [];

  List<Event> get favouriteEvents => events.where((e) => favourites.contains(e.id)).toList();

  /// Shows what is on the device first, then fetches the current feed.
  Future<void> start() async {
    try {
      final saved = await store.read('favourites');
      if (saved != null) {
        favourites = (jsonDecode(saved) as List).whereType<String>().toSet();
      }
      final lang = await store.read('language');
      language = lang == 'pt' || lang == 'en' ? lang : null;
      final minutes = int.tryParse(await store.read('reminder_minutes') ?? '');
      if (minutes != null) {
        reminderOffset = reminderOffsets.where((o) => o.inMinutes == minutes).firstOrNull;
      }
    } on Object catch (error) {
      debugPrint('Could not read saved data: $error');
    }
    feed = await repository.cached();
    notifyListeners();
    await refresh();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      feed = await repository.refresh();
      refreshError = null;
    } on Object catch (error) {
      refreshError = error;
    }
    loading = false;
    notifyListeners();
    await _syncReminders(); // Dates may have changed, or an event was cancelled.
  }

  bool isFavourite(Event event) => favourites.contains(event.id);

  Future<void> toggleFavourite(Event event) async {
    favourites = {...favourites};
    final added = !favourites.remove(event.id);
    if (added) favourites.add(event.id);
    notifyListeners();
    await store.write('favourites', jsonEncode(favourites.toList()..sort()));
    // The system permission prompt appears only when the user first saves an event.
    if (added && reminderOffset != null && await store.read('asked_notifications') == null) {
      await store.write('asked_notifications', '1');
      await _guard(() async => await scheduler?.requestPermission());
    }
    await _syncReminders();
  }

  Future<void> setReminderOffset(Duration? value) async {
    reminderOffset = value;
    notifyListeners();
    await store.write('reminder_minutes', '${value?.inMinutes ?? 0}');
    if (value != null) await _guard(() async => await scheduler?.requestPermission());
    await _syncReminders();
  }

  Future<void> _syncReminders() => _guard(() async {
    final feed = this.feed;
    final offset = reminderOffset;
    if (scheduler == null || feed == null) return;
    await scheduler!.replaceAll(
      offset == null
          ? const []
          : plannedReminders(
              events: feed.events,
              favourites: favourites,
              offset: offset,
              now: DateTime.now(),
              lang:
                  language ??
                  (PlatformDispatcher.instance.locale.languageCode == 'en' ? 'en' : 'pt'),
              taxonomies: feed.taxonomies,
            ),
    );
  });

  /// Reminders are a convenience: a failure there must not break the app.
  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      debugPrint('Reminders: $error');
    }
  }

  Future<void> setLanguage(String? value) async {
    language = value;
    notifyListeners();
    await store.write('language', value ?? '');
    await _syncReminders();
  }

  /// Removes everything the user saved on this device.
  Future<void> deleteMyData() async {
    favourites = {};
    language = null;
    reminderOffset = defaultReminderOffset;
    notifyListeners();
    await store.clear();
    await _syncReminders();
  }
}
