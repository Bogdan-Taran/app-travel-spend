import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/models.dart';

class AppFailure implements Exception {
  final String message;
  final String? code;
  const AppFailure(this.message, [this.code]);
  @override
  String toString() => message;
}

class ApiClient {
  static const configuredUrl = String.fromEnvironment('API_BASE_URL');
  static String get baseUrl => configuredUrl.isNotEmpty
      ? configuredUrl
      : kIsWeb
      ? '${Uri.base.origin}/api/v1'
      : 'https://apitravelspend.maket-taran.tech/api/v1';
  final Dio dio;
  final FlutterSecureStorage secure;
  Json? session;
  Future<void>? _refreshing;
  ApiClient({Dio? dio, FlutterSecureStorage? secure})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 25),
            ),
          ),
      secure = secure ?? const FlutterSecureStorage();
  String get owner => session?['owner'] as String? ?? 'guest';
  bool get authenticated => session?['access_token'] != null;
  Future<void> restore() async {
    final raw = await secure.read(key: 'travelspend.session');
    if (raw != null) {
      session = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    }
  }

  Future<void> persist(Json value) async {
    await secure.write(key: 'travelspend.session', value: jsonEncode(value));
    session = value;
  }

  Future<void> login(
    String username,
    String password, {
    bool register = false,
  }) async {
    final tokens = await request(
      'POST',
      register ? '/auth/register' : '/auth/login',
      data: {'username': username, 'password': password},
      public: true,
    );
    await _acceptTokens(tokens);
  }

  Future<void> google(String idToken) async => _acceptTokens(
    await request(
      'POST',
      '/auth/google',
      data: {'id_token': idToken},
      public: true,
    ),
  );
  Future<void> _acceptTokens(Json tokens) async {
    final profileResponse = await dio.get<Json>(
      '/me',
      options: Options(
        headers: {'Authorization': 'Bearer ${tokens['access_token']}'},
      ),
    );
    final profile = profileResponse.data!;
    await persist({
      ...tokens,
      'owner': profile['id'],
      'username': profile['username'],
      'base_currency': profile['base_currency'],
    });
  }

  Future<void> logout() async {
    try {
      if (authenticated) {
        await request(
          'POST',
          '/auth/logout',
          data: {'refresh_token': session!['refresh_token']},
        );
      }
    } catch (_) {
      /* The local session is removed even when the server is unavailable. */
    }
    await secure.delete(key: 'travelspend.session');
    session = null;
  }

  Future<void> _refresh() async {
    try {
      final value = await dio.post<Json>(
        '/auth/refresh',
        data: {'refresh_token': session?['refresh_token']},
      );
      await persist({...session!, ...value.data!});
    } on DioException {
      throw const AppFailure(
        'Сессия истекла. Войдите снова; локальные данные сохранены.',
        'session_expired',
      );
    }
  }

  Future<Json> request(
    String method,
    String path, {
    Json? data,
    Json? query,
    bool public = false,
    bool retry = true,
  }) async {
    final sentAccess = public ? null : session?['access_token'];
    try {
      final r = await dio.request<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {
            if (!public && authenticated) 'Authorization': 'Bearer $sentAccess',
          },
        ),
      );
      return Map<String, dynamic>.from(r.data as Map);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 && !public && retry && authenticated) {
        if (sentAccess != session?['access_token']) {
          return request(
            method,
            path,
            data: data,
            query: query,
            public: public,
            retry: false,
          );
        }
        final future = _refreshing ??= _refresh();
        try {
          await future;
        } finally {
          if (identical(future, _refreshing)) _refreshing = null;
        }
        return request(
          method,
          path,
          data: data,
          query: query,
          public: public,
          retry: false,
        );
      }
      final body = e.response?.data;
      final error = body is Map ? body['error'] : null;
      final code = error is Map ? error['code']?.toString() : null;
      final message = switch (code) {
        'invalid_credentials' => 'Неверный логин или пароль',
        'username_taken' => 'Этот логин уже занят',
        'google_not_configured' =>
          'Вход через Google пока не настроен на сервере',
        'invalid_cursor' => 'Нужно обновить локальный снимок данных',
        _ =>
          e.response == null
              ? 'Нет связи с сервером. Данные на устройстве сохранены.'
              : (error is Map ? error['message']?.toString() : null) ??
                    'Не удалось выполнить запрос (${e.response?.statusCode})',
      };
      throw AppFailure(message, code);
    }
  }
}
