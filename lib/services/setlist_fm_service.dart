import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef SetlistFmHttpGet =
    Future<http.Response> Function(Uri uri, {Map<String, String>? headers});
typedef SetlistFmKeyProvider = Future<String?> Function();

/// setlist.fm 오류 종류(화면에서 안내·설정 이동을 고르는 데 쓴다)
enum SetlistFmErrorKind { missingKey, auth, rateLimit, network }

class SetlistFmException implements Exception {
  const SetlistFmException(this.kind, this.message);
  final SetlistFmErrorKind kind;
  final String message;

  @override
  String toString() => message;
}

/// 검색 결과 셋리스트 하나. 화면 표시와 곡 목록 불러오기에만 쓰고 원본 응답은 저장하지 않는다.
class SetlistSummary {
  const SetlistSummary({
    required this.artist,
    required this.date,
    required this.venue,
    required this.city,
    required this.songs,
    required this.url,
    this.tour,
  });

  final String artist;

  /// 'YYYY-MM-DD'
  final String date;
  final String venue;
  final String city;
  final String? tour;
  final List<String> songs;

  /// setlist.fm 셋리스트 주소(출처 링크)
  final String url;
}

/// setlist.fm API(비상업 무료, API 키는 사용자가 설정에서 입력). 약관상
/// 데이터 사본은 짧은 캐시만 허용돼 결과를 저장하지 않는다(PRD 6장).
class SetlistFmService {
  SetlistFmService({
    SetlistFmHttpGet? get,
    SetlistFmKeyProvider? keyProvider,
    Duration timeout = const Duration(seconds: 15),
  }) : _get = get ?? http.get,
       _keyProvider = keyProvider ?? readApiKey,
       _timeout = timeout;

  static const String prefsKey = 'setlistfm_api_key';
  static const String _baseUrl = 'https://api.setlist.fm/rest/1.0';

  final SetlistFmHttpGet _get;
  final SetlistFmKeyProvider _keyProvider;
  final Duration _timeout;

  static Future<String?> readApiKey() async =>
      (await SharedPreferences.getInstance()).getString(prefsKey);

  static Future<void> saveApiKey(String key) async =>
      (await SharedPreferences.getInstance()).setString(prefsKey, key.trim());

  Future<bool> hasApiKey() async =>
      (await _keyProvider())?.trim().isNotEmpty ?? false;

  /// 아티스트(필수)와 날짜(선택, YYYY-MM-DD)로 셋리스트를 찾는다. 없으면 빈 목록.
  Future<List<SetlistSummary>> search({
    required String artist,
    String date = '',
  }) async {
    final key = (await _keyProvider())?.trim();
    if (key == null || key.isEmpty) {
      throw const SetlistFmException(
        SetlistFmErrorKind.missingKey,
        '설정에서 setlist.fm API 키를 넣어 주세요',
      );
    }
    if (artist.trim().isEmpty) return const [];

    final query = {'artistName': artist.trim(), 'p': '1'};
    final apiDate = _toApiDate(date);
    if (apiDate != null) query['date'] = apiDate;
    final uri = Uri.parse(
      '$_baseUrl/search/setlists',
    ).replace(queryParameters: query);
    final headers = {'x-api-key': key, 'Accept': 'application/json'};

    return _parse(await _fetch(uri, headers));
  }

  /// 타임아웃 15초, 지연되면 한 번 더 시도한다(다른 외부 API와 같은 규칙)
  Future<http.Response> _fetch(Uri uri, Map<String, String> headers) async {
    try {
      try {
        return await _get(uri, headers: headers).timeout(_timeout);
      } on TimeoutException {
        return await _get(uri, headers: headers).timeout(_timeout);
      }
    } on TimeoutException {
      throw const SetlistFmException(
        SetlistFmErrorKind.network,
        'setlist.fm 응답이 늦어요. 잠시 뒤 다시 시도해 주세요',
      );
    } catch (e) {
      debugPrint('setlist.fm 요청 오류: $e');
      throw const SetlistFmException(
        SetlistFmErrorKind.network,
        '네트워크를 확인한 뒤 다시 시도해 주세요',
      );
    }
  }

  List<SetlistSummary> _parse(http.Response response) {
    switch (response.statusCode) {
      case 200:
        break;
      case 404:
        return const []; // setlist.fm은 결과 없음을 404로 알린다
      case 401 || 403:
        throw const SetlistFmException(
          SetlistFmErrorKind.auth,
          'setlist.fm API 키를 확인해 주세요',
        );
      case 429:
        throw const SetlistFmException(
          SetlistFmErrorKind.rateLimit,
          '요청이 많아요. 잠시 뒤 다시 시도해 주세요',
        );
      default:
        throw SetlistFmException(
          SetlistFmErrorKind.network,
          'setlist.fm 요청에 실패했어요(상태 ${response.statusCode})',
        );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final list = data is Map ? data['setlist'] : null;
    if (list is! List) return const [];
    return [
      for (final item in list.whereType<Map>())
        if (_summaryOf(item) case final summary?) summary,
    ];
  }

  /// 경계 검사: 곡이 하나도 없는 셋리스트는 불러올 것이 없어 뺀다
  static SetlistSummary? _summaryOf(Map item) {
    final songs = <String>[];
    final sets = item['sets'];
    final setList = sets is Map ? sets['set'] : null;
    if (setList is List) {
      for (final set in setList.whereType<Map>()) {
        final songList = set['song'];
        if (songList is! List) continue;
        for (final song in songList.whereType<Map>()) {
          final name = song['name']?.toString().trim() ?? '';
          // 공연 중 틀어 준 녹음(tape)은 곡 목록에서 뺀다
          if (name.isNotEmpty && song['tape'] != true) songs.add(name);
        }
      }
    }
    if (songs.isEmpty) return null;
    final venue = item['venue'];
    final city = venue is Map ? venue['city'] : null;
    final artist = item['artist'];
    final tour = item['tour'];
    return SetlistSummary(
      artist: artist is Map ? artist['name']?.toString() ?? '' : '',
      date: _fromApiDate(item['eventDate']?.toString() ?? ''),
      venue: venue is Map ? venue['name']?.toString() ?? '' : '',
      city: city is Map ? city['name']?.toString() ?? '' : '',
      tour: tour is Map ? tour['name']?.toString() : null,
      songs: songs,
      url: item['url']?.toString() ?? 'https://www.setlist.fm/',
    );
  }

  /// 'YYYY-MM-DD' → setlist.fm 'dd-MM-yyyy'. 형식이 아니면 null(날짜 없이 찾기).
  static String? _toApiDate(String date) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date.trim());
    return m == null ? null : '${m[3]}-${m[2]}-${m[1]}';
  }

  static String _fromApiDate(String date) {
    final m = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$').firstMatch(date);
    return m == null ? date : '${m[3]}-${m[2]}-${m[1]}';
  }
}
