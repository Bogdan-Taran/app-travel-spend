import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../presentation/auth_pages.dart';
import '../presentation/trips_pages.dart';
import '../presentation/trip_pages.dart';
import '../presentation/forms.dart';
import '../presentation/exchange_page.dart';
import '../presentation/cover_page.dart';
import '../presentation/settings_pages.dart';

GoRouter createRouter({required bool started}) => GoRouter(
  initialLocation: started ? '/trips' : '/welcome',
  errorBuilder: (ctx, state) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => ctx.go('/trips'),
        child: const Text('Вернуться к путешествиям'),
      ),
    ),
  ),
  routes: [
    GoRoute(path: '/', redirect: (ctx, state) => '/trips'),
    for (final mode in ['welcome', 'login', 'register', 'guest'])
      GoRoute(
        path: '/$mode',
        builder: (ctx, state) => AuthPage(mode: mode),
      ),
    GoRoute(path: '/trips', builder: (ctx, state) => const TripsPage()),
    GoRoute(path: '/trip/new', builder: (ctx, state) => const TripForm()),
    GoRoute(
      path: '/trip/:id/edit',
      builder: (ctx, state) => TripForm(id: state.pathParameters['id']!),
    ),
    ShellRoute(
      builder: (ctx, state, child) => TripShell(
        tripId: state.pathParameters['id']!,
        tab: state.uri.pathSegments.last,
        child: child,
      ),
      routes: [
        GoRoute(
          path: '/trips/:id/overview',
          builder: (ctx, state) =>
              TripOverview(tripId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/trips/:id/expenses',
          builder: (ctx, state) =>
              ExpensesPage(tripId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/trips/:id/analytics',
          builder: (ctx, state) =>
              AnalyticsPage(tripId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/trips/:id/participants',
          builder: (ctx, state) =>
              ParticipantsPage(tripId: state.pathParameters['id']!),
        ),
      ],
    ),
    GoRoute(
      path: '/trips/:id/expense/new',
      builder: (ctx, state) => ExpenseForm(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/expense/:expense/edit',
      builder: (ctx, state) => ExpenseForm(
        tripId: state.pathParameters['id']!,
        id: state.pathParameters['expense']!,
      ),
    ),
    GoRoute(
      path: '/trips/:id/expense/:expense',
      builder: (ctx, state) => ExpenseDetail(
        tripId: state.pathParameters['id']!,
        id: state.pathParameters['expense']!,
      ),
    ),
    GoRoute(
      path: '/trips/:id/participant/new',
      builder: (ctx, state) => EntityForm(
        entity: 'participant',
        tripId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/trips/:id/participant/:person',
      builder: (ctx, state) => EntityForm(
        entity: 'participant',
        tripId: state.pathParameters['id']!,
        id: state.pathParameters['person']!,
      ),
    ),
    GoRoute(
      path: '/trips/:id/settings',
      builder: (ctx, state) =>
          SettingsPage(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/cover',
      builder: (ctx, state) => CoverPage(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/exchanges',
      builder: (ctx, state) =>
          ExchangePage(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/rates',
      builder: (ctx, state) => RatesPage(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/trips/:id/base-currency',
      builder: (ctx, state) =>
          BaseCurrencyPage(tripId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/categories',
      builder: (ctx, state) => const CategoriesPage(),
    ),
    GoRoute(
      path: '/category/new',
      builder: (ctx, state) => const EntityForm(entity: 'category'),
    ),
    GoRoute(
      path: '/category/:id',
      builder: (ctx, state) =>
          EntityForm(entity: 'category', id: state.pathParameters['id']!),
    ),
    GoRoute(path: '/profile', builder: (ctx, state) => const SettingsPage()),
    GoRoute(
      path: '/app-settings',
      builder: (ctx, state) => const SettingsPage(section: 'app'),
    ),
    GoRoute(
      path: '/about',
      builder: (ctx, state) => const SettingsPage(section: 'about'),
    ),
    GoRoute(path: '/sync', builder: (ctx, state) => const SyncPage()),
    GoRoute(path: '/import', builder: (ctx, state) => const ImportPage()),
    GoRoute(
      path: '/conflict/:seq',
      builder: (ctx, state) =>
          ConflictPage(seq: int.tryParse(state.pathParameters['seq']!) ?? -1),
    ),
  ],
);
