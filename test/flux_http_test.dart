import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flux_http/flux_http.dart';
import 'package:test/test.dart';

const _baseUrls = {
  'test': {'main': 'https://mock/'},
};

/// Accepts only [validToken]; anything else gets a 401.
class _AuthServer implements FluxAdapter {
  _AuthServer(this.validToken);

  final String validToken;
  int calls = 0;

  @override
  Future<FluxAdapterResponse> send(FluxAdapterRequest request) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final ok = request.headers['Authorization'] == 'Bearer $validToken';
    return FluxAdapterResponse(statusCode: ok ? 200 : 401, data: 'body');
  }

  @override
  Future<FluxAdapterResponse> sendMultipart(
    FluxAdapterMultipartRequest request,
  ) =>
      throw UnimplementedError();
}

/// Makes Dio fail with a fixed exception type.
class _FailingDio extends Interceptor {
  _FailingDio(this.type);

  final DioExceptionType type;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    handler.reject(DioException(requestOptions: options, type: type));
  }
}

FluxHttp _client(
  FluxAdapter adapter, [
  List<FluxInterceptor> interceptors = const [],
]) =>
    FluxHttp(
      environment: 'test',
      baseUrls: _baseUrls,
      adapter: adapter,
      interceptors: interceptors,
    );

Future<FluxResult<String>> _get(FluxHttp client, [String path = 'items']) =>
    client.request<String>(path, onSuccess: (data) => '$data');

class _User {
  const _User(this.name);

  factory _User.fromJson(Map<String, dynamic> json) =>
      _User(json['name'] as String);

  final String name;
}

void main() {
  group('FluxHttp', () {
    test('returns FluxOk on 200', () async {
      final mock = FluxMockAdapter()..onGet('items', body: 'hello');
      expect((await _get(_client(mock))).valueOrNull, 'hello');
    });

    test('returns FluxErr with the status code on 404', () async {
      final mock = FluxMockAdapter()
        ..onGet('items', statusCode: 404, body: null);
      expect((await _get(_client(mock))).failureOrNull?.statusCode, 404);
    });
  });

  group('shortcuts', () {
    test('get and getList accept a standard fromJson', () async {
      final mock = FluxMockAdapter()
        ..onGet('users/1', body: {'name': 'Ana'})
        ..onGet('users', body: [
          {'name': 'Ana'},
          {'name': 'Luis'},
        ]);
      final client = _client(mock);

      final user = await client.get('users/1', fromJson: _User.fromJson);
      final users = await client.getList('users', fromJson: _User.fromJson);

      expect(user.valueOrNull?.name, 'Ana');
      expect(users.valueOrNull?.map((u) => u.name), ['Ana', 'Luis']);
    });

    test('post sends any JSON body', () async {
      final bodies = <String?>[];
      final mock = FluxMockAdapter()
        ..onAny((request) {
          bodies.add('${request.method} ${request.body}');
          return const FluxAdapterResponse(
            statusCode: 201,
            data: {'name': 'Ana'},
          );
        });
      final client = _client(mock);

      await client.post('users', body: [1, 2], fromJson: _User.fromJson);
      await client.delete('users/1');

      expect(bodies, ['POST [1,2]', 'DELETE null']);
    });

    test('an error in fromJson is reported as a parse error', () async {
      final mock = FluxMockAdapter()..onGet('users/1', body: {'name': 5});

      final result = await _client(mock).get(
        'users/1',
        fromJson: _User.fromJson,
      );
      final failure = result.failureOrNull!;

      expect(failure.isParseError, isTrue);
      expect(failure.isNetworkError, isFalse);
      expect(failure.statusCode, 200);
      expect(failure.data, {'name': 5});
      expect(failure.exception, isA<TypeError>());
      expect(failure.stackTrace, isNotNull);
    });
  });

  test('joins base URL and path with exactly one slash', () async {
    for (final base in ['https://mock/api', 'https://mock/api/']) {
      for (final path in ['items', '/items']) {
        String? url;
        final client = FluxHttp(
          environment: 'test',
          baseUrls: {
            'test': {'main': base},
          },
          adapter: FluxMockAdapter()
            ..onAny((request) {
              url = request.url;
              return const FluxAdapterResponse(statusCode: 200, data: 'ok');
            }),
        );

        await _get(client, path);

        expect(url, 'https://mock/api/items');
      }
    }
  });

  group('FluxDioAdapter', () {
    test('maps every Dio exception type', () async {
      for (final type in DioExceptionType.values) {
        final dio = Dio()..interceptors.add(_FailingDio(type));
        final result = await _get(_client(FluxDioAdapter(dio: dio)));
        final expected = switch (type.name) {
          'cancel' => 'cancelled',
          'transformTimeout' => 'receiveTimeout',
          final name => name,
        };
        expect(result.failureOrNull?.errorType?.name, expected);
      }
    });
  });

  group('FluxAuthInterceptor', () {
    test('parallel 401s share one refresh and are all retried', () async {
      var token = 'old';
      var refreshes = 0;
      final client = _client(_AuthServer('new'), [
        FluxAuthInterceptor(
          getToken: () async => token,
          refreshToken: () async {
            refreshes++;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return token = 'new';
          },
        ),
      ]);

      final results = await Future.wait(List.generate(5, (_) => _get(client)));

      expect(refreshes, 1);
      expect(results.every((r) => r.isOk), isTrue);
    });

    test('failed refresh notifies once and surfaces the 401', () async {
      var failures = 0;
      final client = _client(_AuthServer('new'), [
        FluxAuthInterceptor(
          getToken: () async => 'old',
          refreshToken: () async {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return null;
          },
          onRefreshFailed: () => failures++,
        ),
      ]);

      final results = await Future.wait(List.generate(3, (_) => _get(client)));

      expect(failures, 1);
      expect(results.map((r) => r.failureOrNull?.statusCode), [401, 401, 401]);
    });

    test('refreshing through the same client does not deadlock', () async {
      late final FluxHttp client;
      client = _client(_AuthServer('new'), [
        FluxAuthInterceptor(
          getToken: () async => 'old',
          refreshToken: () async => (await _get(client)).valueOrNull,
        ),
      ]);

      final result = await _get(client).timeout(const Duration(seconds: 2));

      expect(result.failureOrNull?.statusCode, 401);
    });
  });

  test('FluxLogInterceptor hides sensitive headers', () async {
    final logs = <String>[];
    final mock = FluxMockAdapter()..onGet('items', body: 'ok');
    final client = _client(mock, [FluxLogInterceptor(logger: logs.add)]);

    await client.request<String>(
      'items',
      headers: {'Authorization': 'Bearer secret'},
      onSuccess: (data) => '$data',
    );

    expect(logs.join(), isNot(contains('secret')));
    expect(logs.join(), contains('***'));
  });
}
