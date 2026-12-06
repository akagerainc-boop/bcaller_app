import 'package:dio/dio.dart';

import 'session_store.dart';

class ApiClient {
  ApiClient({required String baseUrl, required SessionStore sessionStore})
      : _sessionStore = sessionStore,
        isConfigured = baseUrl.trim().isNotEmpty,
        dio = Dio(
          BaseOptions(
            baseUrl: baseUrl.trim().isEmpty
                ? 'https://bcall.invalid/'
                : baseUrl.endsWith('/')
                    ? baseUrl
                    : '$baseUrl/',
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 25),
            sendTimeout: const Duration(seconds: 25),
            contentType: Headers.jsonContentType,
            responseType: ResponseType.json,
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (!isConfigured) {
            handler.reject(
              DioException(
                requestOptions: options,
                message: 'Configure BCALL_BASE_URL before using the live service.',
              ),
            );
            return;
          }
          final token = await _sessionStore.readAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode != 401 ||
              error.requestOptions.extra['didRefresh'] == true) {
            handler.next(error);
            return;
          }
          try {
            final refreshToken = await _sessionStore.readRefreshToken();
            if (refreshToken == null || refreshToken.isEmpty) {
              await _sessionStore.clear();
              handler.next(error);
              return;
            }
            final refreshDio = Dio(
              BaseOptions(
                baseUrl: dio.options.baseUrl,
                connectTimeout: dio.options.connectTimeout,
                receiveTimeout: dio.options.receiveTimeout,
                contentType: Headers.jsonContentType,
              ),
            );
            final response = await refreshDio.post<Map<String, dynamic>>(
              'v1/auth/refresh',
              data: {'refreshToken': refreshToken},
            );
            final data = response.data;
            if (data == null ||
                data['accessToken'] is! String ||
                data['refreshToken'] is! String) {
              throw const FormatException('Invalid token refresh response.');
            }
            await _sessionStore.saveTokens(
              data['accessToken'] as String,
              data['refreshToken'] as String,
            );
            final request = error.requestOptions;
            request.extra['didRefresh'] = true;
            request.headers['Authorization'] =
                'Bearer ${data['accessToken']}';
            handler.resolve(await dio.fetch<dynamic>(request));
          } catch (_) {
            await _sessionStore.clear();
            handler.next(error);
          }
        },
      ),
    );
  }

  final Dio dio;
  final SessionStore _sessionStore;
  final bool isConfigured;

  String path(String endpoint) => endpoint.startsWith('/')
      ? 'v1${endpoint}'
      : 'v1/$endpoint';
}
