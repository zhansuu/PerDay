/// A user-safe error. Server responses, credentials and URLs are excluded.
class SyncException implements Exception {
  const SyncException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}
