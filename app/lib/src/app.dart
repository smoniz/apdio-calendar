import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'strings.dart';
import 'ui/common.dart';
import 'ui/home.dart';

// Magenta of the APDIO logo.
const _seed = Color(0xFFED008E);

class ApdioApp extends StatelessWidget {
  const ApdioApp({super.key, required this.state});

  /// Null when the build has no feed address or public key.
  final AppState? state;

  @override
  Widget build(BuildContext context) {
    final state = this.state;
    if (state == null) return _app(null, const _NotConfigured());
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => _app(state.language, const HomeShell()),
      ),
    );
  }

  Widget _app(String? language, Widget home) => MaterialApp(
    onGenerateTitle: (context) => S.of(context).appName,
    locale: language == null ? null : Locale(language),
    supportedLocales: const [Locale('pt', 'PT'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: _seed)),
    darkTheme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark),
    ),
    home: home,
  );
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(S.of(context).notConfigured, textAlign: TextAlign.center),
      ),
    ),
  );
}
