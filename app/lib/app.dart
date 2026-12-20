import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'router.dart';

/// Root widget of DartVision.
class DartVisionApp extends StatefulWidget {
  /// Creates the app.
  const DartVisionApp({super.key});

  @override
  State<DartVisionApp> createState() => _DartVisionAppState();
}

class _DartVisionAppState extends State<DartVisionApp> {
  late final GoRouter _router = createRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      // Dark is the default: less glare, and the phone sits far from the
      // thrower next to the board.
      themeMode: ThemeMode.dark,
      locale: const Locale('de'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: _router,
    );
  }

  static ThemeData _theme(Brightness brightness) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF1E8A43),
      brightness: brightness,
    ),
  );
}
