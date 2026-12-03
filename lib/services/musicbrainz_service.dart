import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../models/album.dart';
import '../models/track.dart';
import '../models/value_objects/release_date.dart';

typedef MusicBrainzHttpGet =
    Future<http.Response> Function(Uri uri, {Map<String, String>? headers});

/// MusicBrainz 요청 실패를 UI 계층까지 전달하기 위한 예외
class MusicBrainzServiceException implements Exception {
  const MusicBrainzServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// MusicBrainz API 서비스
class MusicBrainzService {
  // region 싱글톤 패턴
  static final MusicBrainzService _instance = MusicBrainzService._internal();
  factory MusicBrainzService() => _instance;
  MusicBrainzService._internal()
    : _httpGet = http.get,
      _apiTimeout = const Duration(seconds: 15),
      _minRequestInterval = const Duration(milliseconds: 1100);

  @visibleForTesting
  MusicBrainzService.forTesting({
    MusicBrainzHttpGet? get,
    Duration apiTimeout = const Duration(seconds: 15),
    Duration minRequestInterval = Duration.zero,
  }) : _httpGet = get ?? http.get,
       _apiTimeout = apiTimeout,
       _minRequestInterval = minRequestInterval;

  final MusicBrainzHttpGet _httpGet;
  final Duration _apiTimeout;

  /// MusicBrainz는 IP당 초당 1회를 넘기면 503으로 거절한다.
  /// 이름으로 찾기·곡의 수록 앨범 등 여러 화면이 동시에 불러도 요청을 줄 세워 간격을 지킨다.
  final Duration _minRequestInterval;

  /// 기기 시계를 바꿔도 흔들리지 않는 경과 시간 기준
  final Stopwatch _clock = Stopwatch()..start();

  /// 다음 요청을 보내도 되는 가장 이른 경과 시간(요청마다 미리 자리를 예약한다)
  Duration _nextRequestAt = Duration.zero;
  //endregion

  // region 상수
  static const String _baseUrl = 'https://musicbrainz.org/ws/2';
  static const String _coverArtBaseUrl = 'https://coverartarchive.org';

  /// 목록 썸네일용 표지 주소(Cover Art Archive 250px).
  /// 발매반마다 표지가 없을 때가 많아 같은 앨범 묶음(release-group)의 대표 표지를 쓴다.
  /// 표지가 없으면 404라 화면은 빈 칸으로 둔다. ID가 비면 빈 문자열.
  static String coverThumbUrl(String releaseGroupId) => releaseGroupId.isEmpty
      ? ''
      : '$_coverArtBaseUrl/release-group/$releaseGroupId/front-250';
  static const String _userAgent = 'MuseArchiveApp/1.0 (museArchive@app.com)';
  static const Duration _defaultRetryDelay = Duration(seconds: 2);
  static const int _maxRetryAfterSeconds = 5;
  //endregion

  // region API 요청 헬퍼
  /// 매 요청마다 새 연결 생성 (VocaDB/Discogs와 동일 패턴, stale 연결 방지)
  Future<http.Response> _get(
    String endpoint, {
    Map<String, String>? queryParams,
  }) async {
    final params = {'fmt': 'json', ...?queryParams};
    final uri = Uri.parse(
      '$_baseUrl$endpoint',
    ).replace(queryParameters: params);
    final headers = {'User-Agent': _userAgent, 'Accept': 'application/json'};

    await _waitForTurn();
    try {
      // 타임아웃이 없으면 응답 지연 시 UI가 무한 로딩에 빠진다.
      // 간헐적 연결 지연은 새 요청으로 한 번 더 시도해 흡수한다.
      Future<http.Response> send() async {
        try {
          return await _httpGet(uri, headers: headers).timeout(_apiTimeout);
        } on TimeoutException {
          return await _httpGet(uri, headers: headers).timeout(_apiTimeout);
        }
      }

      // 서버가 바쁘면(503) 알려 준 시간만큼 기다렸다 한 번만 다시 요청한다
      final response = await send();
      if (response.statusCode != 503) return response;
      await Future<void>.delayed(_retryDelayOf(response));
      // 다시 보낼 때도 자리를 예약해 다른 요청과 겹치지 않게 한다
      await _waitForTurn();
      return await send();
    } on TimeoutException {
      throw const MusicBrainzServiceException(
        'MusicBrainz 응답이 지연되고 있습니다. 잠시 후 다시 시도해주세요.',
      );
    } catch (e) {
      debugPrint('MusicBrainz 요청 오류: $e');
      throw const MusicBrainzServiceException(
        'MusicBrainz 요청 중 오류가 발생했습니다. 네트워크 상태를 확인한 뒤 다시 시도해주세요.',
      );
    }
  }

  /// 앞 요청과 [_minRequestInterval] 이상 떨어지도록 차례를 기다린다.
  /// 기다림을 사슬로 잇지 않고 보낼 시각을 동기적으로 예약해, 한 요청이 멈춰도 뒤 요청이 막히지 않는다.
  Future<void> _waitForTurn() async {
    final now = _clock.elapsed;
    final sendAt = now > _nextRequestAt ? now : _nextRequestAt;
    _nextRequestAt = sendAt + _minRequestInterval;
    final wait = sendAt - now;
    if (wait > Duration.zero) await Future<void>.delayed(wait);
  }

  /// 503 응답의 Retry-After(초)를 따르되, 없거나 너무 길면 기본값을 쓴다
  static Duration _retryDelayOf(http.Response response) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    if (seconds == null || seconds < 0 || seconds > _maxRetryAfterSeconds) {
      return _defaultRetryDelay;
    }
    return Duration(seconds: seconds);
  }

  static String _messageForStatusCode(int statusCode) {
    if (statusCode == 429) {
      return 'MusicBrainz 요청 한도를 초과했습니다. 잠시 후 다시 시도해주세요.';
    }
    if (statusCode >= 500) {
      return 'MusicBrainz 서버 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
    }
    return 'MusicBrainz 요청에 실패했습니다. 상태 코드: $statusCode';
  }
  //endregion

  // region 검색
  /// 앨범 검색 (검색 결과 목록 반환)
  Future<List<Map<String, dynamic>>> searchAlbums(String query) async {
    if (query.trim().isEmpty) return [];

    try {
      final response = await _get(
        '/release/',
        queryParams: {'query': query, 'limit': '20'},
      );
      if (response.statusCode != 200) {
        throw MusicBrainzServiceException(
          _messageForStatusCode(response.statusCode),
        );
      }

      final searchData = jsonDecode(response.body);
      if (searchData is! Map<String, dynamic>) {
        throw const FormatException('MusicBrainz 검색 응답 형식이 올바르지 않습니다.');
      }
      final releases = searchData['releases'];
      if (releases is! List) {
        throw const FormatException('MusicBrainz 검색 결과 목록이 없습니다.');
      }

      return releases.map(_releaseToSearchResult).toList();
    } on MusicBrainzServiceException {
      rethrow;
    } catch (e) {
      debugPrint('MusicBrainz 검색 오류: $e');
      throw const MusicBrainzServiceException(
        'MusicBrainz 검색 응답을 처리할 수 없습니다. 네트워크 상태를 확인한 뒤 다시 시도해주세요.',
      );
    }
  }

  Map<String, dynamic> _releaseToSearchResult(dynamic item) {
    if (item is! Map<String, dynamic>) {
      throw const FormatException('MusicBrainz 검색 항목 형식이 올바르지 않습니다.');
    }

    final id = item['id'] ?? '';
    final title = item['title'] ?? '';

    // 아티스트 파싱
    String artist = '';
    final artistCredits = item['artist-credit'];
    if (artistCredits is List && artistCredits.isNotEmpty) {
      artist = artistCredits
          .whereType<Map<String, dynamic>>()
          .map((ac) => ac['name']?.toString() ?? '')
          .where((name) => name.isNotEmpty)
          .join(', ');
    }

    // 발매일에서 연도 추출
    String year = '';
    final date = item['date']?.toString() ?? '';
    if (date.isNotEmpty) {
      year = date.length >= 4 ? date.substring(0, 4) : date;
    }

    // 포맷 (media에서 추출)
    String format = '';
    final media = item['media'];
    if (media is List && media.isNotEmpty) {
      final firstMedia = media.first;
      if (firstMedia is Map<String, dynamic>) {
        format = firstMedia['format']?.toString() ?? '';
      }
    }

    // 표지는 묶음 대표라 판마다 같을 수 있어, 판을 가를 정보(국가·곡 수·카탈로그 번호)도 함께 넘긴다
    final labelInfo = item['label-info'];
    final catalogNumber = labelInfo is List
        ? labelInfo
              .whereType<Map<String, dynamic>>()
              .map((li) => li['catalog-number']?.toString() ?? '')
              .firstWhere((c) => c.isNotEmpty, orElse: () => '')
        : '';

    return {
      'id': id,
      'title': title,
      'artist': artist,
      'year': year,
      // 표지는 화면이 따로 불러온다(API 요청 줄과 무관한 coverartarchive.org)
      'thumb': coverThumbUrl(_releaseGroupId(item)),
      'format': format,
      'country': item['country']?.toString() ?? '',
      'trackCount': item['track-count'] is int ? item['track-count'] : null,
      'catalogNumber': catalogNumber,
    };
  }
  //endregion

  /// 발매반 JSON의 앨범 묶음 ID(없으면 빈 문자열)
  static String _releaseGroupId(Map<dynamic, dynamic> release) {
    final group = release['release-group'];
    return group is Map ? group['id']?.toString() ?? '' : '';
  }

  /// 같은 제목의 새 판이 남겨 둔 판보다 나은지: 정식판 우선, 같으면 더 이른 발매일(모르면 뒤로)
  static bool _isBetterRelease(
    bool isOfficial,
    String date,
    RecordingRelease kept,
  ) {
    if (isOfficial != kept.isOfficial) return isOfficial;
    if (date.isEmpty) return false;
    return kept.date.isEmpty || date.compareTo(kept.date) < 0;
  }

  // region 곡의 수록 앨범
  /// 곡(녹음)이 실린 발매반 제목 목록. 공연 곡의 '다른 앨범'에 쓴다.
  /// 결과는 MusicBrainz에 등록된 것만이라 전체 목록이 아닐 수 있다(PRD 9장).
  Future<List<RecordingRelease>> searchRecordingReleases(
    String title, {
    String artist = '',
  }) async {
    if (title.trim().isEmpty) return const [];
    final escaped = title.replaceAll('"', ' ');
    final query = artist.trim().isEmpty
        ? 'recording:"$escaped"'
        : 'recording:"$escaped" AND artist:"${artist.replaceAll('"', ' ')}"';
    // 녹음마다 발매반이 따로 오고 라이브·영상판이 앞에 오기 쉬워(실측: 5개면 라이브만) 넉넉히 받는다.
    // 요청 1번이라 초당 1회 한도에는 영향이 없다.
    final response = await _get(
      '/recording/',
      queryParams: {'query': query, 'limit': '50'},
    );
    if (response.statusCode != 200) {
      throw MusicBrainzServiceException(
        _messageForStatusCode(response.statusCode),
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final recordings = data is Map ? data['recordings'] : null;
    if (recordings is! List) return const [];

    // 같은 제목의 발매반이 여러 판(국가·포맷)으로 겹쳐 나와 제목 기준으로 하나만 남긴다.
    // 남길 판은 정식판, 그중 가장 이른 발매일(원래 발매반)로 고른다
    // (실측: Queen 'A Night at the Opera'가 2005년 DVD판으로 남아 순위·불러올 MBID가 어긋남).
    final indexByTitle = <String, int>{};
    final result = <RecordingRelease>[];
    for (final rec in recordings.whereType<Map>()) {
      final releases = rec['releases'];
      if (releases is! List) continue;
      for (final rel in releases.whereType<Map>()) {
        final relTitle = rel['title']?.toString().trim() ?? '';
        if (relTitle.isEmpty) continue;
        final titleKey = relTitle.toLowerCase();
        final existing = indexByTitle[titleKey];
        final isOfficial =
            (rel['status']?.toString() ?? 'Official') == 'Official';
        final date = rel['date']?.toString() ?? '';
        if (existing != null &&
            !_isBetterRelease(isOfficial, date, result[existing])) {
          continue;
        }
        final group = rel['release-group'];
        final media = rel['media'];
        final secondary = group is Map ? group['secondary-types'] : null;
        final release = RecordingRelease(
          title: relTitle,
          releaseGroupId: _releaseGroupId(rel),
          date: date,
          type: group is Map ? group['primary-type']?.toString() ?? '' : '',
          id: rel['id']?.toString() ?? '',
          secondaryTypes: secondary is List
              ? [for (final s in secondary) s.toString()]
              : const [],
          isOfficial: isOfficial,
          format: media is List && media.isNotEmpty && media.first is Map
              ? media.first['format']?.toString() ?? ''
              : '',
          country: rel['country']?.toString() ?? '',
        );
        if (existing != null) {
          result[existing] = release;
        } else {
          indexByTitle[titleKey] = result.length;
          result.add(release);
        }
      }
    }
    return result;
  }
  //endregion

  // region 앨범 상세 조회
  /// MBID로 앨범 상세 정보 조회
  Future<Album?> fetchAlbumById(String mbid) async {
    try {
      // API 데이터는 필수 — 조회 실패 시 커버아트 다운로드를 시작하지 않음
      final rawData = await _fetchReleaseData(mbid);
      if (rawData == null) {
        return null;
      }

      // 이미지는 API 완료 후 추가 3초만 대기, 초과 시 이미지 없이 진행
      String? localImagePath;
      try {
        localImagePath = await downloadAndSaveImage(
          mbid,
        ).timeout(const Duration(seconds: 3));
      } on TimeoutException {
        debugPrint('MusicBrainz 커버아트 다운로드 타임아웃 — 이미지 없이 진행');
      }

      return _createAlbumFromRawData(rawData, localImagePath, mbid);
    } on MusicBrainzServiceException {
      rethrow;
    } catch (e) {
      debugPrint('MusicBrainz ID 검색 오류: $e');
      throw const MusicBrainzServiceException(
        'MusicBrainz 앨범 응답을 처리할 수 없습니다. 네트워크 상태를 확인한 뒤 다시 시도해주세요.',
      );
    }
  }

  /// 릴리스 상세 데이터 조회 (503 재시도는 _get이 맡는다)
  Future<Map<String, dynamic>?> _fetchReleaseData(String mbid) async {
    final response = await _get(
      '/release/$mbid',
      queryParams: {'inc': 'recordings+artists+labels+media'},
    );

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode != 200) {
      throw MusicBrainzServiceException(
        _messageForStatusCode(response.statusCode),
      );
    }

    final rawData = jsonDecode(response.body);
    if (rawData is! Map<String, dynamic>) {
      throw const FormatException('MusicBrainz 앨범 응답 형식이 올바르지 않습니다.');
    }

    return rawData;
  }
  //endregion

  // region 데이터 변환
  Album _createAlbumFromRawData(
    Map<String, dynamic> data,
    String? localImagePath,
    String mbid,
  ) {
    // 아티스트 파싱
    List<String> parsedArtists = [];
    if (data['artist-credit'] != null) {
      for (var ac in (data['artist-credit'] as List)) {
        final name = ac['name']?.toString() ?? '';
        if (name.isNotEmpty) {
          parsedArtists.add(name.trim());
        }
      }
    }

    // 레이블 및 카탈로그 번호 파싱
    List<String> labels = [];
    String? catalogNumber;
    if (data['label-info'] != null) {
      for (var li in (data['label-info'] as List)) {
        if (li['label'] != null) {
          final labelName = li['label']['name']?.toString() ?? '';
          if (labelName.isNotEmpty && !labels.contains(labelName)) {
            labels.add(labelName);
          }
        }
        if (catalogNumber == null) {
          final catNo = li['catalog-number']?.toString().trim() ?? '';
          if (catNo.isNotEmpty) {
            catalogNumber = catNo;
          }
        }
      }
    }

    // 포맷 및 트랙 리스트 파싱
    List<String> formats = [];
    List<Track> tracks = [];
    if (data['media'] != null) {
      final mediaList = data['media'] as List;
      bool hasMultipleDiscs = mediaList.length > 1;

      for (var media in mediaList) {
        final mediaFormat = media['format']?.toString() ?? '';
        if (mediaFormat.isNotEmpty && !formats.contains(mediaFormat)) {
          formats.add(mediaFormat);
        }

        final discNum = media['position'] ?? 1;
        if (hasMultipleDiscs) {
          tracks.add(
            Track(title: 'Disc $discNum', isHeader: true, titleKr: ''),
          );
        }

        if (media['tracks'] != null) {
          for (var track in (media['tracks'] as List)) {
            final trackTitle = track['title']?.toString() ?? '';
            tracks.add(Track(title: trackTitle, titleKr: '', isHeader: false));
          }
        }
      }
    }

    // 발매일 (YYYY-MM-DD → YYYY.MM.DD)
    String releaseDate = '';
    final date = data['date']?.toString() ?? '';
    if (date.isNotEmpty) {
      releaseDate = date.replaceAll('-', '.');
    }

    String linkUrl = 'https://musicbrainz.org/release/$mbid';

    return Album(
      title: data['title'] ?? '',
      artists: parsedArtists,
      catalogNumber: catalogNumber,
      description: '',
      labels: labels,
      imagePath: localImagePath,
      formats: formats.isNotEmpty ? formats : ['CD'],
      releaseDate: ReleaseDate.parse(releaseDate),
      genres: [],
      styles: [],
      tracks: tracks,
      linkUrl: linkUrl,
      isLimited: false,
    );
  }
  //endregion

  // region 이미지 다운로드
  /// Cover Art Archive에서 프론트 커버 다운로드
  Future<String?> downloadAndSaveImage(String mbid) async {
    try {
      final response = await _httpGet(
        Uri.parse('$_coverArtBaseUrl/release/$mbid/front-500'),
        headers: {'User-Agent': _userAgent},
      );

      if (response.statusCode == 200) {
        if (!await _isDecodableImage(response.bodyBytes)) {
          debugPrint('MusicBrainz 이미지 다운로드 실패: 디코딩할 수 없는 이미지 데이터');
          return null;
        }

        final directory = await getTemporaryDirectory();
        final localPath = path.join(directory.path, 'musicbrainz_$mbid.jpg');
        final imageFile = File(localPath);
        await imageFile.writeAsBytes(response.bodyBytes);
        return localPath;
      }
    } catch (e) {
      debugPrint("MusicBrainz 이미지 다운로드 실패: $e");
    }

    return null;
  }

  Future<bool> _isDecodableImage(Uint8List imageBytes) async {
    if (imageBytes.isEmpty) {
      return false;
    }

    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(imageBytes);
      return true;
    } catch (e) {
      debugPrint('MusicBrainz 이미지 디코딩 실패: $e');
      return false;
    } finally {
      codec?.dispose();
    }
  }

  //endregion
}

/// 곡이 실린 발매반 한 줄(제목·발매일·종류)
class RecordingRelease {
  const RecordingRelease({
    required this.title,
    required this.date,
    required this.type,
    this.id = '',
    this.releaseGroupId = '',
    this.secondaryTypes = const [],
    this.isOfficial = true,
    this.format = '',
    this.country = '',
  });

  final String title;
  final String date;

  /// MusicBrainz release-group 종류(Album·Single·EP 등)
  final String type;

  /// 발매반 MBID(앨범 추가 화면이 이 ID로 앨범 정보를 불러온다)
  final String id;

  /// 앨범 묶음 MBID(표지 썸네일 주소에 쓴다, 모르면 빈 값)
  final String releaseGroupId;

  /// release-group 덧붙은 종류(Live·Compilation 등)
  final List<String> secondaryTypes;

  /// 정식 발매반(status Official)인지
  final bool isOfficial;
  final String format;
  final String country;
}
