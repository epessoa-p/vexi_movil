import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'core/api_client.dart';
import 'core/appearance.dart';
import 'core/session.dart';
import 'screens/auth_screens.dart';
import 'screens/shell.dart';
import 'ui/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');

  // El tema se lee antes de mostrar nada, para no abrir en claro y saltar a oscuro.
  final appearance = Appearance();
  await appearance.load();

  final session = Session(ApiClient());
  runApp(VexiApp(session: session, appearance: appearance));
  session.restore();
}

class VexiApp extends StatelessWidget {
  const VexiApp({super.key, required this.session, required this.appearance});

  final Session session;
  final Appearance appearance;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: appearance),
      ],
      child: Consumer<Appearance>(
        builder: (context, appearance, _) => MaterialApp(
          title: 'Vexi',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: appearance.mode,
          locale: const Locale('es'),
          supportedLocales: const [Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const _Root(),
        ),
      ),
    );
  }
}

/// Elige la pantalla según el estado de la sesión.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: switch (session.status) {
        SessionStatus.loading => const SplashScreen(),
        SessionStatus.offline => const OfflineScreen(),
        SessionStatus.signedOut => const LoginScreen(),
        SessionStatus.choosingCompany => const CompanyPickerScreen(),
        // La clave fuerza a reconstruir todo al cambiar de veterinaria.
        SessionStatus.ready => AppShell(key: ValueKey(session.profile!.company!.id)),
      },
    );
  }
}
