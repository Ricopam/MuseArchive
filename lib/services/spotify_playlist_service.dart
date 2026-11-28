import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/sha256.dart';
import 'spotify_service.dart';

/// Spotify 불러오기 오류 종류(화면 안내를 고른다)
enum SpotifyImportErrorKind {
  missingClientId,
  needsLogin,
  notOwner,
  notFound,
  invalidLink,
  network,
}

class SpotifyImportException implements Exception {
  const SpotifyImportException(this.kind, this.message);
  final SpotifyImportErrorKind kind;
  final String message;

  @override
  String toString() => message;
}

/// 불러온 플레이리스트(곡 제목만 쓰고 원본 응답은 저장하지 않는다)
class SpotifyPlaylist {
  const SpotifyPlaylist({
    required this.name,
    required this.titles,
    required this.url,
  });
  final String name;
  final List<String> titles;
  final String url;
}

/// 사용자 로그인 토큰(기기에만 저장)
class SpotifyUserToken {
  const SpotifyUserToken({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
}

typedef SpotifyHttpGet =
    Future<http.Response> Function(Uri uri, {Map<String, String>? headers});
typedef SpotifyHttpPost =
    Future<http.Response> Function(
      Uri uri, {
      Map<String, String>? headers,
      Object? body,
    });

/// 로그인 창을 열고 돌아온 인증 코드를 받는다. 취소·시간 초과면 예외.
typedef SpotifyAuthorizer =
    Future<Uri> Function(Uri authorizeUrl, Uri redirectUri);

/// Spotify 플레이리스트 불러오기(사용자 로그인, PKCE).
///
/// 2026년 개발 모드 규칙: 곡 목록은 사용자가 소유하거나 공동 편집하는 플레이리스트만
/// 돌려준다(그 밖은 403). 앱 로그인 없는 기존 인증(client credentials)으로는 읽을 수 없다.
/// Android 설정 파일을 바꾸지 않도록 로그인 결과는 기기 안 로컬 주소(127.0.0.1)로 받는다.
class SpotifyPlaylistService {
  SpotifyPlaylistService({
    SpotifyHttpGet? get,
    SpotifyHttpPost? post,
    Future<String?> Function()? clientIdProvider,
    Future<SpotifyUserToken?> Function()? loadToken,
    Future<void> Function(SpotifyUserToken token)? saveToken,
    SpotifyAuthorizer? authorizer,
    DateTime Function()? now,
  }) : _get = get ?? http.get,
       _post = post ?? http.post,
       _clientId = clientIdProvider ?? _readClientId,
       _loadToken = loadToken ?? _readToken,
       _saveToken = saveToken ?? _writeToken,
       _authorize = authorizer ?? loopbackAuthorizer,
       _now = now ?? DateTime.now;

  /// Spotify 대시보드에 등록할 리디렉션 주소
  static final Uri redirectUri = Uri.parse('http://127.0.0.1:8898/callback');
  static const _scopes = 'playlist-read-private playlist-read-collaborative';
  static const _timeout = Duration(seconds: 15);

  final SpotifyHttpGet _get;
  final SpotifyHttpPost _post;
  final Future<String?> Function() _clientId;
  final Future<SpotifyUserToken?> Function() _loadToken;
  final Future<void> Function(SpotifyUserToken token) _saveToken;
  final SpotifyAuthorizer _authorize;
  final DateTime Function() _now;

  /// 링크·URI에서 플레이리스트 id를 꺼낸다(open.spotify.com/playlist/{id}, spotify:playlist:{id})
  static String? playlistIdFrom(String input) {
    final match = RegExp(
      r'(?:playlist[/:])([A-Za-z0-9]{10,})',
    ).firstMatch(input.trim());
    return match?.group(1);
  }

  Future<bool> isLoggedIn() async => (await _loadToken()) != null;

  /// PKCE 로그인: 브라우저에서 동의 → 로컬 주소로 코드 수신 → 토큰 교환·저장
  Future<void> login() async {
    final clientId = await _requireClientId();
    final verifier = _randomString(64);
    final challenge = base64Url
        .encode(sha256(ascii.encode(verifier)))
        .replaceAll('=', '');
    final state = _randomString(16);
    final authorizeUrl = Uri.https('accounts.spotify.com', '/authorize', {
      'client_id': clientId,
      'response_type': 'code',
      'redirect_uri': redirectUri.toString(),
      'code_challenge_method': 'S256',
      'code_challenge': challenge,
      'scope': _scopes,
      'state': state,
    });

    final callback = await _authorize(authorizeUrl, redirectUri);
    final error = callback.queryParameters['error'];
    final code = callback.queryParameters['code'];
    if (error != null || code == null) {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.needsLogin,
        'Spotify 로그인을 마치지 못했어요. 다시 시도해 주세요',
      );
    }
    if (callback.queryParameters['state'] != state) {
      // 다른 요청의 응답이 섞이면 받지 않는다(CSRF 방지)
      throw const SpotifyImportException(
        SpotifyImportErrorKind.needsLogin,
        '로그인 응답이 올바르지 않아요. 다시 시도해 주세요',
      );
    }
    await _requestToken({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri.toString(),
      'client_id': clientId,
      'code_verifier': verifier,
    });
  }

  /// 플레이리스트 이름과 곡 제목을 불러온다
  Future<SpotifyPlaylist> fetch(String input) async {
    try {
      return await _fetch(input);
    } on SpotifyImportException {
      rethrow;
    } on Object catch (e) {
      // 응답 형식이 예상과 다르면(필드 누락·JSON 아님) 다시 시도 안내로 바꾼다
      debugPrint('Spotify 플레이리스트 응답 해석 실패: $e');
      throw const SpotifyImportException(
        SpotifyImportErrorKind.network,
        'Spotify 응답을 읽지 못했어요. 잠시 뒤 다시 시도해 주세요',
      );
    }
  }

  Future<SpotifyPlaylist> _fetch(String input) async {
    final id = playlistIdFrom(input);
    if (id == null) {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.invalidLink,
        'Spotify 플레이리스트 링크를 붙여 주세요',
      );
    }
    final meta = await _authorizedGet(
      Uri.https('api.spotify.com', '/v1/playlists/$id', {'fields': 'name'}),
    );
    final name =
        (jsonDecode(utf8.decode(meta.bodyBytes)) as Map)['name']?.toString() ??
        '';

    final titles = <String>[];
    Uri? next = Uri.https('api.spotify.com', '/v1/playlists/$id/items', {
      'limit': '50',
      'fields': 'items(item(name,type)),next',
    });
    while (next != null) {
      final page = jsonDecode(
        utf8.decode((await _authorizedGet(next)).bodyBytes),
      );
      final items = page is Map ? page['items'] : null;
      if (items is List) {
        for (final entry in items.whereType<Map>()) {
          final item = entry['item'];
          // 팟캐스트 회차는 곡이 아니라서 뺀다
          if (item is Map && item['type'] != 'episode') {
            final title = item['name']?.toString().trim() ?? '';
            if (title.isNotEmpty) titles.add(title);
          }
        }
      }
      final nextUrl = page is Map ? page['next'] : null;
      next = nextUrl is String ? Uri.parse(nextUrl) : null;
    }
    return SpotifyPlaylist(
      name: name,
      titles: titles,
      url: 'https://open.spotify.com/playlist/$id',
    );
  }

  /// 저장된 토큰으로 요청하고, 만료(401)면 한 번 갱신해 다시 요청한다
  Future<http.Response> _authorizedGet(Uri uri) async {
    var token = await _validToken();
    var response = await _send(() => _get(uri, headers: _bearer(token)));
    if (response.statusCode == 401) {
      token = await _refresh(token);
      response = await _send(() => _get(uri, headers: _bearer(token)));
    }
    switch (response.statusCode) {
      case 200:
        return response;
      case 401:
        throw const SpotifyImportException(
          SpotifyImportErrorKind.needsLogin,
          'Spotify에 다시 로그인해 주세요',
        );
      case 403:
        throw const SpotifyImportException(
          SpotifyImportErrorKind.notOwner,
          '내가 만들었거나 공동 편집하는 플레이리스트만 불러올 수 있어요. '
          'Spotify 앱에서 "다른 플레이리스트에 추가"로 내 플레이리스트에 복사한 뒤 링크를 붙여 주세요',
        );
      case 404:
        throw const SpotifyImportException(
          SpotifyImportErrorKind.notFound,
          '플레이리스트를 찾지 못했어요. 링크를 확인해 주세요',
        );
      default:
        throw SpotifyImportException(
          SpotifyImportErrorKind.network,
          'Spotify 요청에 실패했어요(상태 ${response.statusCode})',
        );
    }
  }

  Future<SpotifyUserToken> _validToken() async {
    final token = await _loadToken();
    if (token == null) {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.needsLogin,
        'Spotify에 로그인해 주세요',
      );
    }
    // 만료 1분 전부터는 미리 갱신한다
    if (_now().isAfter(token.expiresAt.subtract(const Duration(minutes: 1)))) {
      return _refresh(token);
    }
    return token;
  }

  Future<SpotifyUserToken> _refresh(SpotifyUserToken token) async =>
      _requestToken({
        'grant_type': 'refresh_token',
        'refresh_token': token.refreshToken,
        'client_id': await _requireClientId(),
      }, previousRefresh: token.refreshToken);

  Future<SpotifyUserToken> _requestToken(
    Map<String, String> form, {
    String? previousRefresh,
  }) async {
    final response = await _send(
      () => _post(
        Uri.https('accounts.spotify.com', '/api/token'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: form,
      ),
    );
    if (response.statusCode != 200) {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.needsLogin,
        'Spotify에 다시 로그인해 주세요',
      );
    }
    // 경계 검사: 토큰 응답 형식이 다르면 다시 로그인하도록 안내한다
    final SpotifyUserToken token;
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      token = SpotifyUserToken(
        accessToken: data['access_token'] as String,
        // 갱신 응답에 새 refresh_token이 없으면 이전 것을 계속 쓴다
        refreshToken: data['refresh_token'] as String? ?? previousRefresh ?? '',
        expiresAt: _now().add(
          Duration(seconds: (data['expires_in'] as num).toInt()),
        ),
      );
    } on Object catch (e) {
      debugPrint('Spotify 토큰 응답 해석 실패: $e');
      throw const SpotifyImportException(
        SpotifyImportErrorKind.needsLogin,
        'Spotify에 다시 로그인해 주세요',
      );
    }
    await _saveToken(token);
    return token;
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on TimeoutException {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.network,
        'Spotify 응답이 늦어요. 잠시 뒤 다시 시도해 주세요',
      );
    } on SocketException {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.network,
        '네트워크를 확인한 뒤 다시 시도해 주세요',
      );
    } on http.ClientException {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.network,
        '네트워크를 확인한 뒤 다시 시도해 주세요',
      );
    }
  }

  Future<String> _requireClientId() async {
    final id = (await _clientId())?.trim();
    if (id == null || id.isEmpty) {
      throw const SpotifyImportException(
        SpotifyImportErrorKind.missingClientId,
        '설정에서 Spotify Client ID를 넣어 주세요',
      );
    }
    return id;
  }

  static Map<String, String> _bearer(SpotifyUserToken token) => {
    'Authorization': 'Bearer ${token.accessToken}',
  };

  static String _randomString(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }

  // region 기본 저장(기기 SharedPreferences, 기존 Spotify 설정과 같은 위치)
  static const _accessKey = 'spotify_user_access_token';
  static const _refreshKey = 'spotify_user_refresh_token';
  static const _expiryKey = 'spotify_user_token_expiry';

  static Future<String?> _readClientId() async =>
      (await SharedPreferences.getInstance()).getString(
        SpotifyService.clientIdPrefsKey,
      );

  static Future<SpotifyUserToken?> _readToken() async {
    final prefs = await SharedPreferences.getInstance();
    final access = prefs.getString(_accessKey);
    final refresh = prefs.getString(_refreshKey);
    final expiry = DateTime.tryParse(prefs.getString(_expiryKey) ?? '');
    if (access == null || refresh == null || expiry == null) return null;
    return SpotifyUserToken(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiry,
    );
  }

  static Future<void> _writeToken(SpotifyUserToken token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessKey, token.accessToken);
    await prefs.setString(_refreshKey, token.refreshToken);
    await prefs.setString(_expiryKey, token.expiresAt.toIso8601String());
  }
  // endregion
}

/// 기본 로그인 창: 브라우저를 열고 기기 안 로컬 주소에서 돌아온 요청을 3분까지 기다린다
Future<Uri> loopbackAuthorizer(Uri authorizeUrl, Uri redirectUri) async {
  final HttpServer server;
  try {
    server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      redirectUri.port,
    );
  } on SocketException catch (e) {
    // 다른 앱이 같은 포트를 쓰는 경우
    debugPrint('Spotify 로그인 수신 포트 열기 실패: $e');
    throw const SpotifyImportException(
      SpotifyImportErrorKind.network,
      '로그인 준비에 실패했어요. 잠시 뒤 다시 시도해 주세요',
    );
  }
  try {
    final opened = await launchUrl(
      authorizeUrl,
      mode: LaunchMode.externalApplication,
    );
    if (!opened) throw const SocketException('브라우저를 열지 못함');
    final request = await server
        .firstWhere((r) => r.uri.path == redirectUri.path)
        .timeout(const Duration(minutes: 3));
    request.response
      ..statusCode = 200
      ..headers.contentType = ContentType.html
      ..write(
        '<html><body style="font-family:sans-serif;padding:24px">'
        '<p>MuseArchive로 돌아가 주세요.</p></body></html>',
      );
    await request.response.close();
    return request.uri;
  } on TimeoutException {
    throw const SpotifyImportException(
      SpotifyImportErrorKind.needsLogin,
      '로그인 시간이 지났어요. 다시 시도해 주세요',
    );
  } on SocketException catch (e) {
    debugPrint('Spotify 로그인 창 오류: $e');
    throw const SpotifyImportException(
      SpotifyImportErrorKind.network,
      '로그인 창을 열지 못했어요. 다시 시도해 주세요',
    );
  } finally {
    await server.close(force: true);
  }
}
