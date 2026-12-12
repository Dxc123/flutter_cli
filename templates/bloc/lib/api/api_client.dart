import 'package:dio/dio.dart';

import 'package:app_template/core/constants/app_constants.dart';
import 'package:app_template/models/models.dart';
import 'api_exception.dart';

/// dio 封装：baseUrl、超时、统一响应解析。失败一律抛出 [ApiException]。
class ApiClient {
  ApiClient(this.dio);

  final Dio dio;

  static Dio createDio({required List<Interceptor> interceptors}) {
    return Dio(
      BaseOptions(
        baseUrl: AppConstants.apiBaseUrl,
        connectTimeout: AppConstants.connectTimeout,
        receiveTimeout: AppConstants.receiveTimeout,
        contentType: Headers.jsonContentType,
      ),
    )..interceptors.addAll(interceptors);
  }

  Future<T> get<T>(
    String path, {
    required T Function(Object? json) parser,
    Map<String, dynamic>? queryParameters,
  }) =>
      _request(path, method: 'GET', parser: parser, queryParameters: queryParameters);

  Future<T> post<T>(
    String path, {
    required T Function(Object? json) parser,
    Object? data,
  }) =>
      _request(path, method: 'POST', parser: parser, data: data);

  Future<T> _request<T>(
    String path, {
    required String method,
    required T Function(Object? json) parser,
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final res = await dio.request<Object?>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: Options(method: method),
      );
      final body = res.data;
      if (body is! Map<String, dynamic>) {
        throw const ApiException(-1, 'Invalid response body', type: ApiErrorType.server);
      }
      final resp = BaseResponse<T>.fromJson(body, parser);
      if (!resp.isSuccess) throw ApiException(resp.code, resp.message);
      final result = resp.data;
      if (result is T) return result;
      if (null is T) return null as T;
      throw ApiException(resp.code, 'Empty data', type: ApiErrorType.server);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    } on ApiException {
      rethrow;
    } catch (error) {
      // 解析失败（开启 checked: true 后错误信息包含具体字段名）
      throw ApiException(-1, error.toString(), type: ApiErrorType.server);
    }
  }
}
