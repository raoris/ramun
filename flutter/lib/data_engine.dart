import 'dart:convert';
import 'package:http/http.dart' as http;

/// Generic data engine. No endpoints invented; host registers named sources/methods
/// (local DB adapters now, REST adapters later via config).
typedef DataSourceHandler = Future<List<Map<String, Object?>>> Function(Map<String, dynamic> params);
typedef MethodHandler = Future<dynamic> Function(Map<String, dynamic> args);

class DataEngine {
  DataEngine({http.Client? client, Duration? timeout}) : _client = client ?? http.Client(), _timeout = timeout ?? const Duration(seconds: 15);
  final http.Client _client; final Duration _timeout;
  final Map<String, DataSourceHandler> _sources = {};
  final Map<String, MethodHandler> _methods = {};
  final Map<String, dynamic> _cache = {};

  void registerSource(String name, DataSourceHandler h) => _sources[name] = h;
  void registerMethod(String name, MethodHandler h) => _methods[name] = h;

  Future<List<Map<String, Object?>>> read(String source, {Map<String, dynamic> params = const {}}) async {
    final h = _sources[source];
    if (h != null) return h(params);
    if (source.startsWith('cache:')) {
      final v = _cache[source.substring(6)];
      if (v is List) return v.whereType<Map>().map((e) => Map<String, Object?>.from(e)).toList();
    }
    return const [];
  }

  Future<dynamic> call(String name, Map<String, dynamic> args) async {
    final h = _methods[name];
    if (h == null) return null;
    return h(args);
  }

  Future<dynamic> request(Map<String, dynamic> spec, {Map<String, String> auth = const {}}) async {
    final url = (spec['url'] ?? '').toString();
    if (url.isEmpty) throw Exception('Missing url');
    final method = (spec['method'] ?? 'GET').toString().toUpperCase();
    final headers = <String, String>{};
    final rawH = spec['headers'];
    if (rawH is Map) rawH.forEach((k, v) => headers[k.toString()] = v.toString());
    headers.addAll(auth);
    final uri = Uri.parse(url);
    http.Response res;
    final body = spec['body'] == null ? null : jsonEncode(spec['body']);
    if (body != null) headers.putIfAbsent('Content-Type', () => 'application/json');
    switch (method) {
      case 'POST': res = await _client.post(uri, headers: headers, body: body).timeout(_timeout); break;
      case 'PUT': res = await _client.put(uri, headers: headers, body: body).timeout(_timeout); break;
      case 'PATCH': res = await _client.patch(uri, headers: headers, body: body).timeout(_timeout); break;
      case 'DELETE': res = await _client.delete(uri, headers: headers, body: body).timeout(_timeout); break;
      default: res = await _client.get(uri, headers: headers).timeout(_timeout);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) throw Exception('HTTP ${res.statusCode}');
    final decoded = jsonDecode(res.body);
    final path = spec['path']?.toString();
    final data = (path == null || path.isEmpty) ? decoded : _extract(decoded, path);
    final cacheKey = spec['cacheKey']?.toString();
    if (cacheKey != null && cacheKey.isNotEmpty) _cache[cacheKey] = data;
    return data;
  }

  dynamic _extract(dynamic data, String path) {
    dynamic cur = data;
    for (final part in path.split('.')) {
      if (cur is Map) { cur = cur[part]; }
      else if (cur is List) { final i = int.tryParse(part); cur = (i != null && i >= 0 && i < cur.length) ? cur[i] : null; }
      else { return null; }
    }
    return cur;
  }
}
