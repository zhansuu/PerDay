import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'sync_crypto.dart';
import 'sync_exception.dart';
import 'sync_settings.dart';

/// Strict WebDAV transport. Authorization is sent only to the configured
/// origin; redirects and DAV hrefs outside the requested directory are refused.
class WebDavClient {
  WebDavClient({
    required this.settings,
    http.Client? client,
    Duration timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout,
       _baseUri = _normalizeBase(settings) {
    if (timeout <= Duration.zero || settings.username.contains(':')) {
      throw const SyncException('invalid_settings', 'WebDAV 配置无效。');
    }
    _authorization =
        'Basic ${base64Encode(utf8.encode('${settings.username}:${settings.password}'))}';
    _assetUri = _baseUri.resolve('AssetDesk/');
    _changesUri = _assetUri.resolve('changes/');
  }

  static const _maxXmlBytes = 2 * 1024 * 1024;
  static const _maxListEntries = 10000;
  static final _batchName = RegExp(r'^batch-[0-9a-f]{32}\.json$');
  static final _probeName = RegExp(r'^probe-[0-9a-f]{32}\.json$');
  static final _unsafeCharacters = RegExp(r'[\x00-\x1f\x7f\\]');
  static final _nestedEscapes = RegExp(
    r'%(?:2e|2f|5c|00)',
    caseSensitive: false,
  );

  final SyncSettings settings;
  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  final Uri _baseUri;
  late final Uri _assetUri;
  late final Uri _changesUri;
  late final String _authorization;
  bool _closed = false;
  bool? _supportsConditionalCreate;

  static bool _sameBytes(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  static Uri _normalizeBase(SyncSettings settings) {
    try {
      final input = settings.serverUrl.trim();
      if (input.isEmpty || input.contains('\\')) throw const FormatException();
      final uri = Uri.parse(input);
      if (!uri.hasAuthority ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          (uri.scheme != 'https' && uri.scheme != 'http')) {
        throw const FormatException();
      }
      if (uri.scheme == 'http' && !settings.allowInsecure) {
        throw const SyncException(
          'https_required',
          '请使用 HTTPS WebDAV 地址；仅在明确允许不安全连接时使用 HTTP。',
        );
      }
      _validateSegments(uri.pathSegments);
      final segments = _segments(uri);
      if (segments.any((segment) => segment.isEmpty)) {
        throw const FormatException();
      }
      return uri.replace(pathSegments: [...segments, '']);
    } on SyncException {
      rethrow;
    } catch (_) {
      throw const SyncException(
        'invalid_settings',
        '请填写完整、现有的 WebDAV 目录 URL，不要在 URL 中包含账号、查询参数或片段。',
      );
    }
  }

  static List<String> _segments(Uri uri) {
    final segments = uri.pathSegments.toList();
    while (segments.isNotEmpty && segments.last.isEmpty) {
      segments.removeLast();
    }
    return segments;
  }

  static void _validateSegments(List<String> segments) {
    for (final segment in segments) {
      if (segment == '.' ||
          segment == '..' ||
          segment.contains('/') ||
          _unsafeCharacters.hasMatch(segment) ||
          _nestedEscapes.hasMatch(segment)) {
        throw const SyncException('unsafe_remote_path', 'WebDAV 返回了不安全的目录路径。');
      }
    }
  }

  static bool _sameOrigin(Uri left, Uri right) =>
      left.scheme == right.scheme &&
      left.host.toLowerCase() == right.host.toLowerCase() &&
      left.port == right.port;

  static bool _within(Uri uri, Uri directory) {
    final path = _segments(uri);
    final prefix = _segments(directory);
    if (path.length < prefix.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (path[index] != prefix[index]) return false;
    }
    return true;
  }

  static bool _samePath(Uri left, Uri right) {
    final a = _segments(left);
    final b = _segments(right);
    return a.length == b.length &&
        List<bool>.generate(
          a.length,
          (index) => a[index] == b[index],
        ).every((value) => value);
  }

  Uri _resolveHref(String href, Uri directory) {
    try {
      if (href == '.' || href == './') return directory;
      if (href.isEmpty || href.length > 8192) throw const FormatException();
      final parsed = Uri.parse(href);
      _validateSegments(parsed.pathSegments);
      final resolved = directory.resolveUri(parsed);
      _validateSegments(resolved.pathSegments);
      if (resolved.userInfo.isNotEmpty ||
          resolved.hasQuery ||
          resolved.hasFragment ||
          !_sameOrigin(resolved, _baseUri) ||
          !_within(resolved, directory)) {
        throw const FormatException();
      }
      final depth = _segments(resolved).length - _segments(directory).length;
      if (depth > 1) throw const FormatException();
      return resolved;
    } catch (_) {
      throw const SyncException(
        'unsafe_remote_path',
        'WebDAV 返回了跨站、越界或不安全的文件路径，已停止同步。',
      );
    }
  }

  void _guardRequest(Uri uri) {
    if (_closed) throw const SyncException('client_closed', '同步连接已经关闭。');
    if (!_sameOrigin(uri, _baseUri) ||
        !_within(uri, _baseUri) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const SyncException('unsafe_remote_path', '已拒绝不安全的 WebDAV 请求路径。');
    }
    _validateSegments(uri.pathSegments);
  }

  Future<_DavResponse> _request(
    String method,
    Uri uri, {
    List<int>? body,
    Map<String, String> headers = const {},
    int maxBytes = SyncCipher.maxEncryptedBytes,
  }) async {
    _guardRequest(uri);
    try {
      final deadline = DateTime.now().add(_timeout);
      final request = http.Request(method, uri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers.addAll({
          'Authorization': _authorization,
          'Accept': '*/*',
          ...headers,
        });
      if (body != null) request.bodyBytes = body;
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode >= 300 && response.statusCode < 400) {
        await response.stream.listen((_) {}).cancel();
        throw const SyncException(
          'redirect_blocked',
          'WebDAV 返回了重定向，已停止请求。请填写服务提供的最终目录 URL。',
        );
      }
      final contentLength = int.tryParse(
        response.headers['content-length'] ?? '',
      );
      if (contentLength != null && contentLength > maxBytes) {
        await response.stream.listen((_) {}).cancel();
        throw const SyncException('remote_file_too_large', 'WebDAV 响应超过大小限制。');
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        await response.stream.listen((_) {}).cancel();
        throw TimeoutException('WebDAV request timed out');
      }
      final bytes = await _readLimited(response.stream, maxBytes, remaining);
      return _DavResponse(response.statusCode, bytes);
    } on SyncException {
      rethrow;
    } on TimeoutException {
      throw const SyncException('timeout', 'WebDAV 请求超时，请检查网络后重试。');
    } catch (_) {
      throw const SyncException('network_error', '无法连接 WebDAV，请检查网络、证书和服务地址。');
    }
  }

  Future<List<int>> _readLimited(
    Stream<List<int>> stream,
    int maxBytes,
    Duration remaining,
  ) async {
    final completer = Completer<List<int>>();
    final builder = BytesBuilder(copy: false);
    late StreamSubscription<List<int>> subscription;
    Timer? timer;
    subscription = stream.listen(
      (chunk) {
        if (completer.isCompleted) return;
        if (builder.length + chunk.length > maxBytes) {
          completer.completeError(
            const SyncException('remote_file_too_large', 'WebDAV 响应超过大小限制。'),
          );
          unawaited(subscription.cancel());
        } else {
          builder.add(chunk);
        }
      },
      onError: (Object error) {
        if (!completer.isCompleted) completer.completeError(error);
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete(builder.takeBytes());
      },
      cancelOnError: true,
    );
    timer = Timer(remaining, () {
      if (!completer.isCompleted) {
        completer.completeError(TimeoutException('WebDAV response timed out'));
        unawaited(subscription.cancel());
      }
    });
    try {
      return await completer.future;
    } finally {
      timer.cancel();
    }
  }

  Never _statusError(int status) {
    switch (status) {
      case 401:
        throw const SyncException(
          'authentication_failed',
          'WebDAV 认证失败，请检查用户名和密码。',
        );
      case 403:
        throw const SyncException(
          'permission_denied',
          'WebDAV 拒绝访问，请检查目录读写权限。',
        );
      case 404:
      case 409:
        throw const SyncException(
          'directory_not_found',
          'WebDAV 目录不存在，请填写已有目录的完整 URL。',
        );
      case 429:
        throw const SyncException('rate_limited', 'WebDAV 请求过于频繁，请稍后重试。');
      case 507:
        throw const SyncException('storage_full', 'WebDAV 存储空间不足。');
      default:
        throw SyncException('http_error', 'WebDAV 请求失败（HTTP $status），请稍后重试。');
    }
  }

  bool _isDav(XmlElement element, String localName) =>
      element.name.local == localName && element.name.namespaceUri == 'DAV:';

  List<XmlElement> _children(XmlElement parent, String name) =>
      parent.childElements.where((element) => _isDav(element, name)).toList();

  Future<List<_DavResource>> _propfind(Uri directory, int depth) async {
    final response = await _request(
      'PROPFIND',
      directory,
      body: utf8.encode(
        '<?xml version="1.0" encoding="utf-8"?>'
        '<d:propfind xmlns:d="DAV:"><d:prop>'
        '<d:resourcetype/><d:getcontentlength/>'
        '</d:prop></d:propfind>',
      ),
      headers: {
        'Depth': '$depth',
        'Content-Type': 'application/xml; charset=utf-8',
      },
      maxBytes: _maxXmlBytes,
    );
    if (response.status != 207) _statusError(response.status);
    try {
      final document = XmlDocument.parse(utf8.decode(response.bytes));
      final root = document.rootElement;
      if (!_isDav(root, 'multistatus')) throw const FormatException();
      final responses = _children(root, 'response');
      if (responses.length > _maxListEntries) {
        throw const SyncException('too_many_batches', '远端同步文件过多，超过当前版本的安全限制。');
      }
      final resources = <_DavResource>[];
      for (final item in responses) {
        final hrefs = _children(item, 'href');
        if (hrefs.length != 1) throw const FormatException();
        final uri = _resolveHref(hrefs.single.innerText.trim(), directory);
        var foundProperties = false;
        var isCollection = false;
        int? contentLength;
        for (final propstat in _children(item, 'propstat')) {
          final statuses = _children(propstat, 'status');
          if (statuses.length != 1) continue;
          final match = RegExp(
            r'\s(\d{3})(?:\s|$)',
          ).firstMatch(statuses.single.innerText);
          if (match?.group(1) != '200') continue;
          for (final prop in _children(propstat, 'prop')) {
            foundProperties = true;
            for (final type in _children(prop, 'resourcetype')) {
              if (_children(type, 'collection').isNotEmpty) isCollection = true;
            }
            for (final length in _children(prop, 'getcontentlength')) {
              contentLength = int.tryParse(length.innerText.trim());
              if (contentLength != null && contentLength < 0) {
                throw const FormatException();
              }
            }
          }
        }
        if (foundProperties) {
          resources.add(_DavResource(uri, isCollection, contentLength));
        }
      }
      return resources;
    } on SyncException {
      rethrow;
    } catch (_) {
      throw const SyncException('invalid_dav_response', 'WebDAV 返回的目录 XML 无效。');
    }
  }

  Future<void> _assertCollection(Uri directory) async {
    final resources = await _propfind(directory, 0);
    if (!resources.any(
      (resource) => resource.isCollection && _samePath(resource.uri, directory),
    )) {
      throw const SyncException('not_a_directory', 'WebDAV URL 必须指向已存在的目录。');
    }
  }

  Future<void> _ensureCollection(Uri directory) async {
    final response = await _request('MKCOL', directory, maxBytes: 8192);
    if (response.status != 201 &&
        response.status != 200 &&
        response.status != 204 &&
        response.status != 405) {
      _statusError(response.status);
    }
    await _assertCollection(directory);
  }

  Future<void> verifyBaseDirectory() => _assertCollection(_baseUri);

  Future<void> ensureDirectories() async {
    await _assertCollection(_baseUri);
    await _ensureCollection(_assetUri);
    await _ensureCollection(_changesUri);
  }

  /// Probes basic read/write support and checks whether If-None-Match: * is
  /// enforced. Servers like Jianguoyun or Alist that overwrite without 412 run
  /// in compatibility mode rather than blocking connection.
  Future<bool> probeWriteCapabilities() async {
    final cached = _supportsConditionalCreate;
    if (cached != null) return cached;
    final name = 'probe-${SyncCipher.randomId()}.json';
    if (!_probeName.hasMatch(name)) {
      throw const SyncException('invalid_probe', '无法验证 WebDAV 写入。');
    }
    final uri = _assetUri.resolve(name);
    final original = utf8.encode(
      jsonEncode({'format': 'assetdesk-probe', 'value': 'original'}),
    );
    final replacement = utf8.encode(
      jsonEncode({'format': 'assetdesk-probe', 'value': 'replacement'}),
    );
    var created = false;
    try {
      final first = await _request(
        'PUT',
        uri,
        body: original,
        headers: {'If-None-Match': '*', 'Content-Type': 'application/json'},
        maxBytes: 8192,
      );
      if (first.status < 200 || first.status >= 300) _statusError(first.status);
      created = true;
      final firstCheck = await _request('GET', uri, maxBytes: 8192);
      if (firstCheck.status != 200 || !_sameBytes(firstCheck.bytes, original)) {
        throw const SyncException(
          'probe_read_failed',
          'WebDAV 写入校验失败，目录无法正常读写。',
        );
      }
      final second = await _request(
        'PUT',
        uri,
        body: replacement,
        headers: {'If-None-Match': '*', 'Content-Type': 'application/json'},
        maxBytes: 8192,
      );
      final bool supportsConditional;
      if (second.status == 412) {
        final secondCheck = await _request('GET', uri, maxBytes: 8192);
        supportsConditional =
            secondCheck.status == 200 &&
            _sameBytes(secondCheck.bytes, original);
      } else if (second.status == 401 ||
          second.status == 403 ||
          second.status == 429 ||
          second.status == 507 ||
          (second.status >= 500 && second.status != 501)) {
        _statusError(second.status);
      } else {
        supportsConditional = false;
      }
      _supportsConditionalCreate = supportsConditional;
      return supportsConditional;
    } finally {
      if (created) {
        try {
          await _request('DELETE', uri, maxBytes: 8192);
        } catch (_) {
          // Leaving our harmless probe is safer than deleting another path or
          // hiding the actual capability-check failure with a cleanup error.
        }
      }
    }
  }

  Future<bool> testConnection() async {
    await ensureDirectories();
    return probeWriteCapabilities();
  }

  Future<List<int>?> readVault() async {
    final response = await _request('GET', _assetUri.resolve('vault.json'));
    if (response.status == 404) return null;
    if (response.status != 200) _statusError(response.status);
    return response.bytes;
  }

  Future<bool> createVault(List<int> encrypted) =>
      _createImmutable(_assetUri.resolve('vault.json'), encrypted);

  Future<bool> _createImmutable(Uri uri, List<int> bytes) async {
    if (bytes.length > SyncCipher.maxEncryptedBytes) {
      throw const SyncException('batch_too_large', '同步文件超过大小限制。');
    }
    final response = await _request(
      'PUT',
      uri,
      body: bytes,
      headers: {'If-None-Match': '*', 'Content-Type': 'application/json'},
      maxBytes: 8192,
    );
    if (response.status == 412) return false;
    if (response.status < 200 || response.status >= 300) {
      _statusError(response.status);
    }
    return true;
  }

  Uri _batchUri(String path) {
    if (!path.startsWith('changes/')) {
      throw const SyncException('unsafe_remote_path', '已拒绝无效的同步批次路径。');
    }
    final name = path.substring('changes/'.length);
    if (!_batchName.hasMatch(name)) {
      throw const SyncException('unsafe_remote_path', '已拒绝无效的同步批次路径。');
    }
    return _changesUri.resolve(name);
  }

  Future<List<String>> listBatchPaths() async {
    final resources = await _propfind(_changesUri, 1);
    final paths = <String>{};
    for (final resource in resources) {
      if (resource.isCollection || _samePath(resource.uri, _changesUri)) {
        continue;
      }
      final name = _segments(resource.uri).last;
      if (!_batchName.hasMatch(name)) continue;
      if ((resource.contentLength ?? 0) > SyncCipher.maxEncryptedBytes) {
        throw const SyncException('remote_file_too_large', '远端同步批次超过大小限制。');
      }
      paths.add('changes/$name');
    }
    return paths.toList()..sort();
  }

  Future<List<int>> readBatch(String path) async {
    final response = await _request('GET', _batchUri(path));
    if (response.status != 200) _statusError(response.status);
    return response.bytes;
  }

  Future<bool> createBatch(String path, List<int> encrypted) async =>
      _createImmutable(_batchUri(path), encrypted);

  void close() {
    if (_closed) return;
    _closed = true;
    if (_ownsClient) _client.close();
  }
}

class _DavResponse {
  const _DavResponse(this.status, this.bytes);
  final int status;
  final List<int> bytes;
}

class _DavResource {
  const _DavResource(this.uri, this.isCollection, this.contentLength);
  final Uri uri;
  final bool isCollection;
  final int? contentLength;
}
