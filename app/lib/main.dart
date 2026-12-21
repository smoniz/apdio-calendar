import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/app_state.dart';
import 'src/feed_repository.dart';
import 'src/reminders.dart';

// Set at build time:
//   flutter build ... --dart-define=FEED_URL=https://.../ --dart-define=FEED_PUBLIC_KEY=<base64>
// The key is public (it only verifies signatures), so it is safe in the binary.
const _feedUrl = String.fromEnvironment('FEED_URL');
const _feedPublicKey = String.fromEnvironment('FEED_PUBLIC_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting(); // Reminder texts are built outside the widget tree.
  AppState? state;
  final repository = await _repository();
  if (repository != null) {
    state = AppState(
      repository: repository,
      store: const SecureLocalStore(),
      scheduler: LocalNotificationScheduler(),
    );
    unawaited(state.start());
  }
  runApp(ApdioApp(state: state));
}

/// Null when the feed address or key is missing or malformed: the app then
/// shows a configuration message instead of loading unverified data.
Future<FeedRepository?> _repository() async {
  final List<int> key;
  try {
    key = base64.decode(_feedPublicKey);
  } on FormatException {
    return null;
  }
  final url = Uri.tryParse(_feedUrl.endsWith('/') ? _feedUrl : '$_feedUrl/');
  if (key.length != 32 || url == null || url.host.isEmpty) return null;
  if (url.scheme != 'https' && !(kDebugMode && url.scheme == 'http')) return null;
  final dir = await getApplicationSupportDirectory();
  return FeedRepository(
    baseUrl: url,
    publicKey: key,
    cacheDir: Directory('${dir.path}/feed'),
    allowInsecureHost: kDebugMode,
  );
}
