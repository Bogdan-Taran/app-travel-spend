import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../data/api_client.dart';
import '../data/local_store.dart';
import '../data/sync_engine.dart';
import '../domain/models.dart';

final storeProvider = Provider<LocalStore>((ref) => throw UnimplementedError());
final apiProvider = Provider<ApiClient>((ref) => ApiClient());
final ledgerProvider = NotifierProvider<TravelViewModel, TravelState>(
  TravelViewModel.new,
);

class TravelState {
  final LedgerSnapshot ledger;
  final String owner;
  final bool ready, syncing, offline;
  final String profileCurrency;
  final String? error;
  const TravelState({
    this.ledger = const LedgerSnapshot([], []),
    this.owner = 'guest',
    this.ready = false,
    this.syncing = false,
    this.offline = false,
    this.error,
    this.profileCurrency = 'RUB',
  });
  TravelState copy({
    LedgerSnapshot? ledger,
    String? owner,
    bool? ready,
    bool? syncing,
    bool? offline,
    String? error,
    String? profileCurrency,
  }) => TravelState(
    ledger: ledger ?? this.ledger,
    owner: owner ?? this.owner,
    ready: ready ?? this.ready,
    syncing: syncing ?? this.syncing,
    offline: offline ?? this.offline,
    error: error,
    profileCurrency: profileCurrency ?? this.profileCurrency,
  );
}

class TravelViewModel extends Notifier<TravelState>
    with WidgetsBindingObserver {
  LocalStore get store => ref.read(storeProvider);
  ApiClient get api => ref.read(apiProvider);
  late SyncEngine engine;
  Timer? _timer;
  @override
  TravelState build() {
    engine = SyncEngine(store, api);
    WidgetsBinding.instance.addObserver(this);
    final connection = Connectivity().onConnectivityChanged.listen((values) {
      state = state.copy(
        offline: values.every((v) => v == ConnectivityResult.none),
      );
      if (!state.offline) unawaited(sync());
    });
    _timer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => unawaited(sync()),
    );
    ref.onDispose(() {
      _timer?.cancel();
      connection.cancel();
      WidgetsBinding.instance.removeObserver(this);
    });
    Future.microtask(initialize);
    return const TravelState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(sync());
  }

  Future<void> initialize() async {
    try {
      await api.restore();
      await store.seedGuest();
      await reload();
      unawaited(sync());
    } catch (e) {
      state = state.copy(ready: true, error: e.toString());
    }
  }

  Future<void> reload() async {
    final ledger = await store.load(api.owner);
    final profile = ledger.of('profile');
    final currency =
        await store.meta(api.owner, 'pending_profile_currency') ??
        (profile.isEmpty ? null : profile.first.text('base_currency')) ??
        await store.meta(api.owner, 'base_currency') ??
        api.session?['base_currency'] as String? ??
        'RUB';
    state = state.copy(
      ledger: ledger,
      owner: api.owner,
      ready: true,
      profileCurrency: currency,
    );
  }

  Future<String> save(
    String entity,
    Json data, {
    String? id,
    String? tripId,
    bool delete = false,
  }) async {
    final result = await store.save(
      api.owner,
      entity,
      data,
      id: id,
      tripId: tripId,
      delete: delete,
    );
    await reload();
    unawaited(sync());
    return result;
  }

  Future<void> login(
    String name,
    String password, {
    bool register = false,
  }) async {
    if (state.syncing) {
      throw const AppFailure(
        'Дождитесь завершения синхронизации перед сменой аккаунта',
      );
    }
    await api.login(name, password, register: register);
    await reload();
    await sync();
  }

  Future<void> google() async {
    const clientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
    const serverId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
    if (clientId.isEmpty && serverId.isEmpty) {
      throw const AppFailure(
        'Google-вход пока не настроен. Используйте логин и пароль или гостевой режим.',
      );
    }
    await GoogleSignIn.instance.initialize(
      clientId: clientId.isEmpty ? null : clientId,
      serverClientId: serverId.isEmpty ? null : serverId,
    );
    final account = await GoogleSignIn.instance.authenticate();
    final token = account.authentication.idToken;
    if (token == null) {
      throw const AppFailure(
        'Google не вернул токен входа. Повторите попытку.',
      );
    }
    await api.google(token);
    await reload();
    await sync();
  }

  Future<void> logout() async {
    if (state.syncing) {
      throw const AppFailure('Дождитесь завершения синхронизации');
    }
    await api.logout();
    await reload();
  }

  Future<void> sync() async {
    if (!api.authenticated || state.syncing || !state.ready) return;
    state = state.copy(syncing: true);
    try {
      final preference = await store.meta(
        api.owner,
        'pending_profile_currency',
      );
      if (preference != null) {
        await api.request(
          'PATCH',
          '/me/preferences',
          data: {'base_currency': preference},
        );
        await store.db.transaction((tx) async {
          final pending = await tx.query(
            'metadata',
            where: 'owner=? AND key=?',
            whereArgs: [api.owner, 'pending_profile_currency'],
          );
          if (pending.isNotEmpty && pending.first['value'] == preference) {
            await tx.delete(
              'metadata',
              where: 'owner=? AND key=?',
              whereArgs: [api.owner, 'pending_profile_currency'],
            );
          }
        });
      }
      await engine.sync();
      final current = await store.load(api.owner);
      final pendingTrips = current
          .of('expense')
          .where((e) => e.converted == null)
          .map((e) => e.text('trip_id'))
          .toSet();
      for (final trip in pendingTrips) {
        final attempted = await store.meta(api.owner, 'rate_attempt:$trip');
        if (attempted != null &&
            DateTime.now().difference(DateTime.parse(attempted)).inMinutes <
                5) {
          continue;
        }
        await store.putMeta(
          api.owner,
          'rate_attempt:$trip',
          DateTime.now().toUtc().toIso8601String(),
        );
        try {
          await api.request('POST', '/trips/$trip/resolve-rates');
        } on AppFailure {
          /* Missing quotes remain visible as pending; purchases stay saved. */
        }
      }
      if (pendingTrips.isNotEmpty) await engine.pull(api.owner);
      await reload();
      state = state.copy(syncing: false);
    } catch (e) {
      await reload();
      state = state.copy(syncing: false, error: e.toString());
    }
  }

  String get username => api.session?['username']?.toString() ?? 'Гость';
  Future<String?> readPreference(String key) => store.meta(state.owner, key);
  Future<void> writePreference(String key, String value) =>
      store.putMeta(state.owner, key, value);
  Future<void> removePreference(String key) => store.db
      .delete(
        'metadata',
        where: 'owner=? AND key=?',
        whereArgs: [state.owner, key],
      )
      .then((_) {});
  Future<LedgerSnapshot> guestLedger() => store.load('guest');
  Future<void> setProfileCurrency(String code) async {
    await writePreference(
      state.owner == 'guest' ? 'base_currency' : 'pending_profile_currency',
      code,
    );
    await reload();
    unawaited(sync());
  }

  Future<Json> quote(String currency, String base, String date) async {
    final q = await api.request(
      'GET',
      '/exchange-rates/quote',
      query: {'currency': currency, 'base_currency': base, 'date': date},
    );
    await writePreference('quote:$currency:$base:$date', jsonEncode(q));
    return q;
  }

  Future<Json> previewCurrency(
    String trip,
    String currency,
    bool allowAuto,
  ) async {
    if (state.ledger.operations.isNotEmpty) {
      throw const AppFailure(
        'Сначала отправьте локальные изменения в центре синхронизации',
      );
    }
    return api.request(
      'POST',
      '/trips/$trip/base-currency/preview',
      data: {'base_currency': currency, 'allow_auto_for_manual': allowAuto},
    );
  }

  Future<void> commitCurrency(String trip, String preview) async {
    await api.request(
      'POST',
      '/trips/$trip/base-currency/commit',
      data: {'preview_id': preview},
    );
    await sync();
  }

  Future<void> importGuest() async {
    await store.importGuest(api.owner);
    await reload();
    await sync();
  }

  Future<void> resolve(Json row, bool keep, {Json? edited}) async {
    await engine.resolve(row, keepLocal: keep, edited: edited);
    await reload();
    await sync();
  }
}
