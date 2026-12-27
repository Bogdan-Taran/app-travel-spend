import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'domain/models.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;

import 'app/router.dart';
import 'core/theme.dart';
import 'data/database.dart';
import 'presentation/view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoRouter.optionURLReflectsImperativeAPIs = true;
  tz.initializeTimeZones();
  try {
    await initializeDateFormatting();
    CurrencyCatalog.values = Map<String, dynamic>.from(
      jsonDecode(await rootBundle.loadString('assets/data/currencies.json'))
          as Map,
    );
    final store = await openStore(),
        preferences = await SharedPreferences.getInstance();
    runApp(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: TravelSpendApp(
          router: createRouter(
            started: preferences.getBool('started') ?? false,
          ),
        ),
      ),
    );
  } catch (_) {
    runApp(
      MaterialApp(
        theme: travelTheme(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.storage_outlined, size: 48),
                  const SizedBox(height: 20),
                  const Text(
                    'Не удалось открыть локальное хранилище. Проверьте свободное место и разрешения браузера.',
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: main, child: const Text('Повторить')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TravelSpendApp extends ConsumerWidget {
  final GoRouter router;
  const TravelSpendApp({super.key, required this.router});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ledgerProvider);
    Intl.defaultLocale = state.language;
    return MaterialApp.router(
      title: 'TravelSpend',
      debugShowCheckedModeBanner: false,
      theme: travelTheme(),
      locale: Locale(state.language),
      supportedLocales: const [
        Locale('ru'),
        Locale('en'),
        Locale('th'),
        Locale('es'),
        Locale('zh'),
        Locale('de'),
        Locale('fr'),
      ],
      darkTheme: travelTheme(dark: true),
      themeMode: state.theme == 'dark'
          ? ThemeMode.dark
          : state.theme == 'light'
          ? ThemeMode.light
          : ThemeMode.system,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      builder: (ctx, child) => state.ready
          ? child!
          : Scaffold(
              backgroundColor: AppColors.bg,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.near_me_outlined,
                      color: AppColors.brand,
                      size: 48,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Берём всё с собой',
                      style: Theme.of(ctx).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 24),
                    const CircularProgressIndicator(),
                  ],
                ),
              ),
            ),
    );
  }
}
