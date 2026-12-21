import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'src/app.dart';
import 'src/app_state.dart';
import 'src/feed_cache_web.dart' if (dart.library.io) 'src/feed_cache_io.dart';
import 'src/feed_repository.dart';
import 'src/reminders.dart';
import 'src/ui/common.dart';

// Set at build time:
//   flutter build ... --dart-define=FEED_URL=https://.../ --dart-define=FEED_PUBLIC_KEY=<base64>
// The key is public (it only verifies signatures), so it is safe in the binary.
const _feedUrl = String.fromEnvironment('FEED_URL');
const _feedPublicKey = String.fromEnvironment('FEED_PUBLIC_KEY');

// Optional: --dart-define=PROPOSAL_EMAIL=<address that receives event proposals>.
const _proposalEmail = String.fromEnvironment('PROPOSAL_EMAIL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting(); // Reminder texts are built outside the widget tree.
  AppState? state;
  final repository = await _repository();
  if (repository != null) {
    state = AppState(
      repository: repository,
      store: const SecureLocalStore(),
      // A browser cannot fire a reminder while the page is closed.
      scheduler: kIsWeb ? null : LocalNotificationScheduler(),
      proposalEmail: validProposalEmail(_proposalEmail),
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
  return FeedRepository(
    baseUrl: url,
    publicKey: key,
    cache: await openFeedCache(),
    allowInsecureHost: kDebugMode,
  );
}
