import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../error/app_error.dart';
import '../logging/app_logger.dart';
import '../models/api_envelope.dart';
import 'api_exception.dart';
import 'dio_provider.dart';

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(ref.watch(dioProvider)));

/// 业务层统一通过 ApiClient 发请求，不直接使用 Dio。失败一律抛出 [AppError]。
class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  Future<ApiResponse<T>> request<T>(
    String path, {
    required T Function(Object? raw) parser,
    Object? data,
    Map<String, dynamic>? queryParameters,
    String method = 'POST',
  }) async {
    try {
      final response = await _dio.request<Object?>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: Options(method: method),
      );
      final body = response.data;
      if (body is! Map<String, dynamic>) {
        throw const AppError(AppErrorKind.server, message: 'Invalid response body');
      }
      final result = ApiResponse<T>.fromJson(body, parser);
      if (!result.isSuccess) {
        throw ApiException(result.code, result.message).toAppError();
      }
      return result;
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    } on AppError {
      rethrow;
    } catch (error, stack) {
      appLogger.warning('Parse response failed: $path', error, stack);
      throw AppError(AppErrorKind.server, message: error.toString());
    }
  }
}
