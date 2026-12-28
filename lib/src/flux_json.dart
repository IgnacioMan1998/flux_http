/// Turns the usual `fromJson` constructors into `onSuccess` callbacks.
///
/// ```dart
/// client.request<User>('users/1', onSuccess: FluxJson.object(User.fromJson));
/// client.request<List<User>>('users', onSuccess: FluxJson.list(User.fromJson));
/// ```
abstract final class FluxJson {
  /// For responses whose body is a JSON object.
  static T Function(dynamic responseBody) object<T>(
    T Function(Map<String, dynamic> json) fromJson,
  ) =>
      (responseBody) => fromJson(_asMap(responseBody));

  /// For responses whose body is a JSON array of objects.
  static List<T> Function(dynamic responseBody) list<T>(
    T Function(Map<String, dynamic> json) fromJson,
  ) =>
      (responseBody) => [
            for (final item in responseBody as List) fromJson(_asMap(item)),
          ];

  static Map<String, dynamic> _asMap(Object? value) =>
      Map<String, dynamic>.from(value! as Map);
}
