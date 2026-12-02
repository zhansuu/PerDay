import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A real loopback HTTP server implementing the WebDAV operations used by the
/// app. Deliberate protocol faults exercise the actual HTTP transport.
class FakeWebDavServer {
  FakeWebDavServer._(this._server) {
    _server.listen((request) async {
      try {
        await _handle(request);
      } catch (_) {
        try {
          request.response.statusCode = 500;
          await request.response.close();
        } catch (_) {}
      }
    });
  }

  static Future<FakeWebDavServer> start() async => FakeWebDavServer._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
  );

  final HttpServer _server;
  final directories = <String>{'/dav/'};
  final files = <String, List<int>>{};
  final requests = <DavRequest>[];
  final deletedPaths = <String>[];
  final redirects = <String, String>{};
  String? extraHref;
  bool relativeHrefs = false;
  String? collectionHrefOverride;
  bool absoluteUrlHrefs = false;
  bool defaultNamespace = false;
  bool ignoreConditionalPut = false;
  bool lieAboutConditionalPut = false;
  bool requireAuthentication = true;
  int failBatchPuts = 0;
  int? failBatchPutNumber;
  int _batchPutAttempts = 0;
  bool omitContentLength = false;
  int failAfterBatchWrites = 0;
  int? forceStatus;
  Duration responseDelay = Duration.zero;
  Future<void> Function(String path, List<int> body)? beforePut;
  Future<void> Function(String path, List<int> body)? afterPut;

  String get url => 'http://127.0.0.1:${_server.port}/dav/';
  String get origin => 'http://127.0.0.1:${_server.port}';
  static const username = 'demo';
  static const password = 'app-secret';
  static const vaultPath = '/dav/AssetDesk/vault.json';
  static const changesPath = '/dav/AssetDesk/changes/';

  int count(String method, {String? pathPrefix}) => requests
      .where(
        (request) =>
            request.method == method &&
            (pathPrefix == null || request.path.startsWith(pathPrefix)),
      )
      .length;

  List<String> get batchPaths =>
      files.keys.where((path) => path.startsWith(changesPath)).toList()..sort();

  Future<void> close() async {
    await _server.close(force: true);
  }

  String _parent(String path) {
    final trimmed = path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    return trimmed.substring(0, trimmed.lastIndexOf('/') + 1);
  }

  Future<void> _respond(
    HttpRequest request,
    int status, [
    List<int>? bytes,
  ]) async {
    request.response.statusCode = status;
    if (bytes != null) {
      if (!omitContentLength) request.response.contentLength = bytes.length;
      request.response.add(bytes);
    }
    await request.response.close();
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    final authorization = request.headers.value(
      HttpHeaders.authorizationHeader,
    );
    requests.add(DavRequest(request.method, path, authorization));
    if (responseDelay > Duration.zero) {
      await Future<void>.delayed(responseDelay);
    }
    final expected =
        'Basic ${base64Encode(utf8.encode('$username:$password'))}';
    if (requireAuthentication && authorization != expected) {
      request.response.headers.set(
        HttpHeaders.wwwAuthenticateHeader,
        'Basic realm="test"',
      );
      await _respond(
        request,
        401,
        utf8.encode('Private server error: $password'),
      );
      return;
    }
    final redirect = redirects['${request.method} $path'];
    if (redirect != null) {
      request.response.headers.set(HttpHeaders.locationHeader, redirect);
      await _respond(request, 302);
      return;
    }
    if (forceStatus != null) {
      await _respond(request, forceStatus!);
      return;
    }

    switch (request.method) {
      case 'MKCOL':
        if (directories.contains(path)) {
          await _respond(request, 405);
        } else if (!directories.contains(_parent(path))) {
          await _respond(request, 409);
        } else {
          directories.add(path);
          await _respond(request, 201);
        }
      case 'PROPFIND':
        if (!directories.contains(path)) {
          await _respond(request, 404);
          return;
        }
        final depth = request.headers.value('Depth');
        final entries = <String>[path];
        if (depth == '1') {
          entries.addAll(
            directories.where((item) => item != path && _parent(item) == path),
          );
          entries.addAll(files.keys.where((item) => _parent(item) == path));
        }
        final prefix = defaultNamespace ? '' : 'd:';
        final buffer = StringBuffer(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<${prefix}multistatus ${defaultNamespace ? 'xmlns' : 'xmlns:d'}="DAV:">',
        );
        void entry(String href, bool collection, int size) {
          final escaped = href
              .replaceAll('&', '&amp;')
              .replaceAll('<', '&lt;')
              .replaceAll('>', '&gt;');
          buffer.write(
            '<${prefix}response><${prefix}href>$escaped</${prefix}href>'
            '<${prefix}propstat><${prefix}prop><${prefix}resourcetype>',
          );
          if (collection) buffer.write('<${prefix}collection/>');
          buffer.write(
            '</${prefix}resourcetype><${prefix}getcontentlength>$size</${prefix}getcontentlength>'
            '</${prefix}prop><${prefix}status>HTTP/1.1 200 OK</${prefix}status>'
            '</${prefix}propstat></${prefix}response>',
          );
        }
        for (final item in entries) {
          var href = item;
          if (item == path && collectionHrefOverride != null) {
            href = collectionHrefOverride!;
          }
          if (absoluteUrlHrefs) href = '$origin$item';
          if (relativeHrefs && item != path) href = item.substring(path.length);
          entry(href, directories.contains(item), files[item]?.length ?? 0);
        }
        if (depth == '1' && path == changesPath && extraHref != null) {
          entry(extraHref!, false, 128);
        }
        buffer.write('</${prefix}multistatus>');
        request.response.headers.contentType = ContentType(
          'application',
          'xml',
          charset: 'utf-8',
        );
        await _respond(request, 207, utf8.encode(buffer.toString()));
      case 'PUT':
        if (!directories.contains(_parent(path))) {
          await _respond(request, 409);
          return;
        }
        final body = await request.fold<List<int>>(
          [],
          (bytes, chunk) => bytes..addAll(chunk),
        );
        await beforePut?.call(path, body);
        final exists = files.containsKey(path);
        final conditional = request.headers.value('If-None-Match') == '*';
        if (exists && conditional && !ignoreConditionalPut) {
          if (lieAboutConditionalPut) files[path] = List<int>.of(body);
          await _respond(request, 412);
          return;
        }
        if (path.startsWith(changesPath)) {
          _batchPutAttempts++;
          if (_batchPutAttempts == failBatchPutNumber) {
            await _respond(request, 500);
            return;
          }
        }
        if (path.startsWith(changesPath) && failBatchPuts > 0) {
          failBatchPuts--;
          await _respond(
            request,
            500,
            utf8.encode('Private upload error: $password'),
          );
          return;
        }
        files[path] = List<int>.of(body);
        await afterPut?.call(path, body);
        if (path.startsWith(changesPath) && failAfterBatchWrites > 0) {
          failAfterBatchWrites--;
          await _respond(request, 500);
          return;
        }
        await _respond(request, exists ? 204 : 201);
      case 'GET':
        final bytes = files[path];
        if (bytes == null) {
          await _respond(request, 404);
        } else {
          await _respond(request, 200, bytes);
        }
      case 'DELETE':
        deletedPaths.add(path);
        final existed = files.remove(path) != null;
        await _respond(request, existed ? 204 : 404);
      default:
        await _respond(request, 405);
    }
  }
}

class DavRequest {
  const DavRequest(this.method, this.path, this.authorization);
  final String method;
  final String path;
  final String? authorization;
}
