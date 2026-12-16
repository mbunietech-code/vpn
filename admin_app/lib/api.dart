import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'i18n.dart';

const _primary = 'https://vpn.mbuniehub.com';

// The Kuala Lumpur relay, for networks where Cloudflare is blocked (China).
// Self-signed, so its certificate is pinned (same pin as the VPN app).
const _relayHost = '187.52.115.154';
const _relayPort = 2096;
const _relayPin =
    'b15832e5e8b81291e631dfcd7b85de71d28f3dd7d9b96173a0a111567b886997';

class ApiError implements Exception {
  ApiError(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

http.Client pinnedClient() => IOClient(
      HttpClient()
        ..connectionTimeout = const Duration(seconds: 12)
        ..badCertificateCallback = (cert, host, port) =>
            host == _relayHost &&
            port == _relayPort &&
            sha256.convert(cert.der).toString() == _relayPin,
    );

class Api {
  Api({http.Client? client}) : _http = client ?? pinnedClient();

  final http.Client _http;
  final _store = const FlutterSecureStorage();
  String _base = _primary;
  String? _token;

  /// Called when the server no longer accepts this sign-in.
  void Function()? onSignedOut;

  bool get signedIn => _token != null;

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Uri _url(String path, [Map<String, String>? query]) =>
      Uri.parse('$_base/api/admin/$path').replace(
          queryParameters: query == null || query.isEmpty ? null : query);

  Future<void> restore() async {
    _token = await _store.read(key: 'token');
  }

  /// Picks the address that answers: the domain, else the relay. Done before
  /// anything that changes data, so a change is never sent twice.
  Future<void> _findServer() async {
    for (final base in [_primary, 'https://$_relayHost:$_relayPort']) {
      try {
        await _http
            .get(Uri.parse('$base/api/plans'),
                headers: const {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 10));
        _base = base;
        return;
      } catch (_) {}
    }
    throw ApiError(t('Server haipatikani. Angalia mtandao wako.', 'Cannot reach the server. Check your network.'));
  }

  Future<void> login(String email, String password) async {
    await _findServer();
    final data = await post('login', {
      'email': email,
      'password': password,
      'device_name': 'Mbunie Admin (${Platform.operatingSystem})',
    });
    _token = data['token'] as String;
    await _store.write(key: 'token', value: _token);
  }

  Future<void> logout() async {
    try {
      await post('logout');
    } catch (_) {}
    await forget();
  }

  Future<void> forget() async {
    _token = null;
    await _store.delete(key: 'token');
  }

  /// Reads are safe to repeat, so a dead address is replaced and tried again.
  Future<http.Response> _fetch(String path,
      [Map<String, String>? query,
      Duration timeout = const Duration(seconds: 30)]) async {
    Future<http.Response> send() =>
        _http.get(_url(path, query), headers: _headers).timeout(timeout);
    try {
      return await send();
    } catch (_) {
      await _findServer();
      try {
        return await send();
      } catch (_) {
        throw ApiError(t('Imeshindikana kuwasiliana na server.', 'Could not contact the server.'));
      }
    }
  }

  Future<Map<String, dynamic>> get(String path,
          [Map<String, String>? query]) async =>
      _read(await _fetch(path, query));

  Future<Uint8List> bytes(String path,
      {Duration timeout = const Duration(seconds: 30)}) async {
    final r = await _fetch(path, null, timeout);
    if (r.statusCode != 200) throw ApiError(t('Picha haipatikani', 'Image not available'), r.statusCode);
    return r.bodyBytes;
  }

  /// Changes are sent once only.
  Future<Map<String, dynamic>> post(String path,
      [Map<String, dynamic>? body]) async {
    final http.Response response;
    try {
      response = await _http
          .post(_url(path),
              headers: {..._headers, 'Content-Type': 'application/json'},
              body: jsonEncode(body ?? {}))
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw ApiError(
          t('Jibu halikufika. Vuta chini kuona kama mabadiliko yamefanyika kabla ya kurudia.', 'No answer arrived. Pull down to see whether the change was made before trying again.'));
    }
    return _read(response);
  }

  Map<String, dynamic> _read(http.Response r) {
    Map<String, dynamic> data = {};
    try {
      final decoded = jsonDecode(utf8.decode(r.bodyBytes));
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {}
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    if ((r.statusCode == 401 || r.statusCode == 403) &&
        _token != null &&
        (r.statusCode == 401 || data['message'] == 'Admins only.')) {
      forget();
      onSignedOut?.call();
    }
    if (r.statusCode == 429) {
      throw ApiError(t('Maombi mengi mno. Subiri dakika moja.', 'Too many requests. Wait a minute.'), 429);
    }
    throw ApiError(
        data['message']?.toString() ?? t('Hitilafu ya server (${r.statusCode})', 'Server error (${r.statusCode})'),
        r.statusCode);
  }
}
