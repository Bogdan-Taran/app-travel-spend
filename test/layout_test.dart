import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelspend/core/theme.dart';
import 'package:travelspend/domain/models.dart';
import 'package:travelspend/presentation/view_model.dart';
import 'package:travelspend/presentation/auth_pages.dart';
import 'package:travelspend/presentation/trips_pages.dart';
import 'package:travelspend/presentation/trip_pages.dart';

final fixture = LedgerSnapshot([
  TravelRecord('trip', {
    'id': 'trip',
    'name': 'Тай и Филиппины',
    'base_currency': 'RUB',
    'start_date': '2026-11-18',
    'end_date': '2026-11-23',
    'timezone': 'Asia/Bangkok',
  }),
  TravelRecord('category', {'id': 'food', 'name': 'Еда', 'icon': 'food'}),
  TravelRecord('participant', {
    'id': 'anna',
    'trip_id': 'trip',
    'first_name': 'Анна',
    'last_name': 'Иванова',
  }),
  TravelRecord('expense', {
    'id': 'expense',
    'trip_id': 'trip',
    'category_id': 'food',
    'amount': '450',
    'currency': 'THB',
    'converted_amount': '1125',
    'expense_date': '2026-11-18',
    'participant_ids': ['anna'],
    'note': 'Обед на двоих',
  }),
], []);

class LayoutVM extends TravelViewModel {
  @override
  Future<String?> coverPhoto(String trip) async => null;
  @override
  TravelState build() => TravelState(ready: true, ledger: fixture);
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto.ttf'));
    await loader.load();
  });
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'layout $width text $scale: welcome, ledger, analytics and navigation',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          for (final page in [
            const AuthPage(),
            const TripsPage(),
            const TripShell(
              tripId: 'trip',
              tab: 'overview',
              child: TripOverview(tripId: 'trip'),
            ),
            const TripShell(
              tripId: 'trip',
              tab: 'expenses',
              child: ExpensesPage(tripId: 'trip'),
            ),
            const TripShell(
              tripId: 'trip',
              tab: 'analytics',
              child: AnalyticsPage(tripId: 'trip'),
            ),
            const TripShell(
              tripId: 'trip',
              tab: 'participants',
              child: ParticipantsPage(tripId: 'trip'),
            ),
          ]) {
            await tester.pumpWidget(
              ProviderScope(
                overrides: [ledgerProvider.overrideWith(LayoutVM.new)],
                child: MaterialApp(
                  theme: travelTheme(),
                  locale: const Locale('ru'),
                  supportedLocales: const [Locale('ru')],
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: page,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '${page.runtimeType} at $width / $scale',
            );
            await tester.pumpWidget(const SizedBox());
          }
        },
      );
    }
  }
}
