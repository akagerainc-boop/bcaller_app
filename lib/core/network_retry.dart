import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

bool isNetworkRequestFailure(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is HandshakeException) {
    return true;
  }
  if (error is DioException) {
    return switch (error.type) {
      DioExceptionType.connectionError ||
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => true,
      _ => false,
    };
  }
  return false;
}

Future<T> retryNetworkRequest<T>(Future<T> Function() request) async {
  try {
    return await request();
  } catch (error) {
    if (!isNetworkRequestFailure(error)) rethrow;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return request();
  }
}
