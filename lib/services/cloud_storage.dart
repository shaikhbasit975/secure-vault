import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class CloudException implements Exception {
  const CloudException(this.message);
  final String message;

  @override
  String toString() => message;
}

class CloudFile {
  const CloudFile({required this.id, required this.name, this.size});
  final String id;
  final String name;
  final int? size;
}

/// A private, per-app file store in the user's cloud account.
abstract class CloudStorage {
  /// All files by name.
  Future<Map<String, CloudFile>> list();

  /// Creates the file or replaces its content.
  Future<void> put(String name, Uint8List bytes);

  /// Null when the file does not exist.
  Future<Uint8List?> get(String name);

  Future<void> remove(String name);
}

typedef AuthHeaders = Future<Map<String, String>> Function();

/// Google Drive "appDataFolder": a hidden folder that only this app can read
/// (scope `drive.appdata`). Nothing appears in the user's normal Drive.
class DriveAppDataStorage implements CloudStorage {
  DriveAppDataStorage(this._headers);

  final AuthHeaders _headers;
  static const _api = 'https://www.googleapis.com/drive/v3';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3';
  Map<String, CloudFile>? _cache;

  Future<_Response> _send(
    String method,
    Uri uri, {
    Map<String, String> extraHeaders = const {},
    List<int>? body,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.openUrl(method, uri);
      (await _headers()).forEach(request.headers.set);
      extraHeaders.forEach(request.headers.set);
      if (body != null) {
        request.contentLength = body.length;
        request.add(body);
      }
      final response = await request.close().timeout(const Duration(minutes: 2));
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      final result = _Response(response.statusCode, builder.takeBytes());
      if (result.status == 401 || result.status == 403) {
        throw const CloudException(
          'Google denied access. Reconnect your Google account and try again.',
        );
      }
      return result;
    } on CloudException {
      rethrow;
    } on SocketException {
      throw const CloudException('No internet connection.');
    } on HttpException {
      throw const CloudException('Could not reach Google Drive.');
    } on Exception {
      throw const CloudException('Could not reach Google Drive.');
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic> _json(_Response r) {
    if (r.status < 200 || r.status >= 300) {
      throw CloudException('Google Drive error (${r.status}).');
    }
    return jsonDecode(utf8.decode(r.body)) as Map<String, dynamic>;
  }

  @override
  Future<Map<String, CloudFile>> list() async {
    final files = <String, CloudFile>{};
    String? pageToken;
    do {
      final uri = Uri.parse('$_api/files').replace(queryParameters: {
        'spaces': 'appDataFolder',
        'pageSize': '1000',
        'fields': 'nextPageToken,files(id,name,size)',
        if (pageToken != null) 'pageToken': pageToken,
      });
      final json = _json(await _send('GET', uri));
      for (final f in (json['files'] as List<dynamic>? ?? const [])) {
        final map = f as Map<String, dynamic>;
        final name = map['name'] as String;
        files[name] = CloudFile(
          id: map['id'] as String,
          name: name,
          size: int.tryParse('${map['size']}'),
        );
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null);
    _cache = files;
    return files;
  }

  Future<String?> _idOf(String name) async {
    final files = _cache ?? await list();
    return files[name]?.id;
  }

  @override
  Future<void> put(String name, Uint8List bytes) async {
    final existing = await _idOf(name);
    if (existing != null) {
      final uri = Uri.parse('$_upload/files/$existing?uploadType=media');
      final r = await _send('PATCH', uri,
          extraHeaders: {'Content-Type': 'application/octet-stream'}, body: bytes);
      if (r.status < 200 || r.status >= 300) {
        throw CloudException('Upload failed (${r.status}).');
      }
      return;
    }
    const boundary = 'securevault-boundary-7f3a';
    final meta = jsonEncode({
      'name': name,
      'parents': ['appDataFolder'],
    });
    final body = BytesBuilder(copy: false)
      ..add(utf8.encode(
          '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
          '--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n'))
      ..add(bytes)
      ..add(utf8.encode('\r\n--$boundary--'));
    final uri = Uri.parse('$_upload/files?uploadType=multipart&fields=id');
    final r = await _send('POST', uri,
        extraHeaders: {'Content-Type': 'multipart/related; boundary=$boundary'},
        body: body.takeBytes());
    final json = _json(r);
    _cache = {
      ...?_cache,
      name: CloudFile(id: json['id'] as String, name: name, size: bytes.length),
    };
  }

  @override
  Future<Uint8List?> get(String name) async {
    final id = await _idOf(name);
    if (id == null) return null;
    final r = await _send('GET', Uri.parse('$_api/files/$id?alt=media'));
    if (r.status == 404) return null;
    if (r.status < 200 || r.status >= 300) {
      throw CloudException('Download failed (${r.status}).');
    }
    return r.body;
  }

  @override
  Future<void> remove(String name) async {
    final id = await _idOf(name);
    if (id == null) return;
    final r = await _send('DELETE', Uri.parse('$_api/files/$id'));
    if (r.status != 404 && (r.status < 200 || r.status >= 300)) {
      throw CloudException('Delete failed (${r.status}).');
    }
    _cache = {...?_cache}..remove(name);
  }
}

class _Response {
  const _Response(this.status, this.body);
  final int status;
  final Uint8List body;
}
