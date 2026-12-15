import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/app_config.dart';

typedef Json = Map<String, dynamic>;

class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.status});

  final String message;
  final int? status;
}

class BookingApi {
  BookingApi({FlutterSecureStorage? storage, Dio? dio})
    : _storage = storage ?? const FlutterSecureStorage(),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/+$'), ''),
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 25),
              headers: {'Accept': 'application/json'},
            ),
          );

  static const _sessionKey = 'booking_hub_session';
  final FlutterSecureStorage _storage;
  final Dio _dio;
  String? _token;
  String? _pushToken;
  Future<void> _deviceOperation = Future<void>.value();

  String get _pushTokenKey => 'booking_hub_push_token:${_dio.options.baseUrl}';

  Future<Json?> restore() async {
    _token = await _storage.read(key: _sessionKey);
    if (_token == null) return null;
    try {
      return await object('/auth/me');
    } on ApiFailure catch (error) {
      if (error.status != 401) rethrow;
      await clear();
      return null;
    }
  }

  Future<Json> startSession(String endpoint, Json fields) async {
    final data = await object(
      endpoint,
      method: 'POST',
      data: {...fields, 'device_name': 'Booking Hub mobile'},
    );
    final token = data['token'] as String;
    await _storage.write(key: _sessionKey, value: token);
    _token = token;
    return data['user'] as Json;
  }

  Future<void> registerPushToken(String token, String platform) =>
      _deviceOperationInOrder(() async {
        if (_token == null) return;
        await request(
          '/devices',
          method: 'POST',
          data: {'fcm_token': token, 'platform': platform},
        );
        _pushToken = token;
        await _storage.write(key: _pushTokenKey, value: token);
      });

  Future<void> endSession() => _deviceOperationInOrder(() async {
    try {
      final token = _pushToken ?? await _storage.read(key: _pushTokenKey);
      if (token != null) {
        await request('/devices', method: 'DELETE', data: {'fcm_token': token});
      }
      await request('/auth/logout', method: 'POST');
    } on ApiFailure catch (error) {
      if (error.status != 401) rethrow;
    }
    await clear();
  });

  Future<void> _deviceOperationInOrder(Future<void> Function() operation) {
    final next = _deviceOperation.then((_) => operation());
    _deviceOperation = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> clear() async {
    _token = null;
    _pushToken = null;
    await _storage.delete(key: _sessionKey);
    await _storage.delete(key: _pushTokenKey);
  }

  Future<Json> object(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async =>
      (await request(path, method: method, data: data, query: query))['data']
          as Json;

  Future<List<Json>> list(String path, {Json? query}) async =>
      ((await request(path, query: query))['data'] as List<dynamic>)
          .cast<Json>();

  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async {
    try {
      final response = await _dio.request<Json>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {if (_token != null) 'Authorization': 'Bearer $_token'},
          followRedirects: false,
        ),
      );
      return response.data!;
    } on DioException catch (error) {
      final body = error.response?.data;
      final message = body is Map ? body['message'] : null;
      throw ApiFailure(
        message is String
            ? message
            : 'Could not reach the server. Check your connection and retry.',
        status: error.response?.statusCode,
      );
    }
  }
}
