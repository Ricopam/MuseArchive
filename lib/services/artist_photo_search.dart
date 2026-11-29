import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

typedef ArtistPhotoHttpGet =
    Future<http.Response> Function(Uri uri, {Map<String, String>? headers});
typedef ArtistPhotoHttpSend =
    Future<http.StreamedResponse> Function(http.BaseRequest request);

/// 아티스트 사진 후보를 가져오는 곳(키 없이 쓰는 공개 API)
enum ArtistPhotoSource {
  vocadb('VocaDB'),
  deezer('Deezer');

  const ArtistPhotoSource(this.label);
  final String label;
}

/// 사진 후보 한 장: 출처·이름·구분 정보(종류·팬 수)·이미지 주소
@immutable
class ArtistPhotoCandidate {
  const ArtistPhotoCandidate({
    required this.source,
    required this.name,
    required this.detail,
    required this.imageUrl,
  });

  final ArtistPhotoSource source;
  final String name;
  final String detail;
  final String imageUrl;
}

/// 후보 검색·내려받기 실패를 화면까지 전달하는 예외
class ArtistPhotoSearchException implements Exception {
  const ArtistPhotoSearchException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 아티스트 이름으로 VocaDB·Deezer에서 사진 후보를 찾고, 고른 사진을 내려받는다.
/// 자동 적용하지 않는다: 동명이인·다른 가수가 섞일 수 있어 사용자가 고른다.
class ArtistPhotoSearch {
  ArtistPhotoSearch({
    ArtistPhotoHttpGet? get,
    ArtistPhotoHttpSend? send,
    Future<Directory> Function()? tempDir,
    Duration timeout = const Duration(seconds: 15),
  }) : _get = get ?? http.get,
       _send = send ?? http.Client().send,
       _tempDir = tempDir ?? getTemporaryDirectory,
       _timeout = timeout;

  final ArtistPhotoHttpGet _get;

  /// 사진은 스트림으로 받아 크기 상한을 넘으면 받는 도중에 끊는다
  final ArtistPhotoHttpSend _send;
  final Future<Directory> Function() _tempDir;
  final Duration _timeout;

  static const int maxCandidates = 6;
  static const int _maxImageBytes = 10 * 1024 * 1024;
  static const Map<String, String> _headers = {
    'User-Agent': 'MuseArchiveApp/1.0',
    'Accept': 'application/json',
  };

  /// 한 출처에서 후보를 찾는다(출처마다 따로 불러 한쪽이 실패해도 다른 쪽은 보인다)
  Future<List<ArtistPhotoCandidate>> search(
    ArtistPhotoSource source,
    String name,
  ) async {
    final query = name.trim();
    if (query.isEmpty) return const [];
    return switch (source) {
      ArtistPhotoSource.vocadb => _searchVocadb(query),
      ArtistPhotoSource.deezer => _searchDeezer(query),
    };
  }

  Future<List<ArtistPhotoCandidate>> _searchVocadb(String query) async {
    final data = await _getJson(
      Uri.https('vocadb.net', '/api/artists', {
        'query': query,
        'maxResults': '$maxCandidates',
        'fields': 'MainPicture',
        'nameMatchMode': 'Auto',
        'sort': 'FollowerCount',
      }),
      ArtistPhotoSource.vocadb,
    );
    final items = data['items'];
    if (items is! List) return const [];
    return [
      for (final item in items.whereType<Map>())
        if (_text((item['mainPicture'] as Map?)?['urlOriginal']) case final url
            when url.isNotEmpty)
          ArtistPhotoCandidate(
            source: ArtistPhotoSource.vocadb,
            name: _text(item['name']),
            detail: _vocadbType(_text(item['artistType'])),
            imageUrl: url,
          ),
    ];
  }

  Future<List<ArtistPhotoCandidate>> _searchDeezer(String query) async {
    final data = await _getJson(
      Uri.https('api.deezer.com', '/search/artist', {
        'q': query,
        'limit': '$maxCandidates',
      }),
      ArtistPhotoSource.deezer,
    );
    final items = data['data'];
    if (items is! List) return const [];
    return [
      for (final item in items.whereType<Map>())
        // 사진이 없는 아티스트는 '/artist//'로 끝나는 기본 그림 주소를 준다
        if (_text(item['picture_xl']) case final url
            when url.isNotEmpty && !url.contains('/artist//'))
          ArtistPhotoCandidate(
            source: ArtistPhotoSource.deezer,
            name: _text(item['name']),
            detail: _fans(item['nb_fan']),
            imageUrl: url,
          ),
    ];
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri,
    ArtistPhotoSource source,
  ) async {
    final http.Response response;
    try {
      response = await _get(uri, headers: _headers).timeout(_timeout);
    } catch (e) {
      debugPrint('[ArtistPhotoSearch] ${source.label} 요청 실패: $e');
      throw ArtistPhotoSearchException('${source.label}를 불러오지 못했어요');
    }
    if (response.statusCode != 200) {
      debugPrint(
        '[ArtistPhotoSearch] ${source.label} 상태 ${response.statusCode}',
      );
      throw ArtistPhotoSearchException('${source.label}를 불러오지 못했어요');
    }
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map<String, dynamic>) return data;
    } on FormatException catch (e) {
      debugPrint('[ArtistPhotoSearch] ${source.label} 응답 형식 오류: $e');
    }
    throw ArtistPhotoSearchException('${source.label}를 불러오지 못했어요');
  }

  /// 고른 사진을 임시 파일로 내려받는다. 저장소가 앱 폴더로 복사한 뒤 지운다.
  /// https만, 리다이렉트 없이, 10MB 이하의 열리는 이미지만 받는다.
  Future<File> download(ArtistPhotoCandidate candidate) async {
    const failed = ArtistPhotoSearchException('사진을 내려받지 못했어요');
    final uri = Uri.tryParse(candidate.imageUrl);
    if (uri == null || uri.scheme != 'https') throw failed;
    try {
      final request = http.Request('GET', uri)
        // 리다이렉트로 http 주소에 넘어가는 것을 막는다(두 출처 모두 바로 200을 준다)
        ..followRedirects = false
        ..headers['User-Agent'] = _headers['User-Agent']!;
      final response = await _send(request).timeout(_timeout);
      final type = response.headers['content-type'] ?? '';
      final isAcceptable =
          response.statusCode == 200 &&
          type.startsWith('image/') &&
          (response.contentLength ?? 0) <= _maxImageBytes;
      if (!isAcceptable) {
        await response.stream.listen(null).cancel();
        debugPrint(
          '[ArtistPhotoSearch] 사진 거부: ${response.statusCode} $type '
          '${response.contentLength}B',
        );
        throw failed;
      }
      final bytes = await _readCapped(response.stream).timeout(_timeout);
      if (bytes == null || bytes.isEmpty || !await _isDecodable(bytes)) {
        debugPrint('[ArtistPhotoSearch] 사진 거부: 크기 초과 또는 열 수 없음');
        throw failed;
      }
      final dir = await _tempDir();
      final file = File(
        '${dir.path}/artist_pick_${DateTime.now().millisecondsSinceEpoch}'
        '${_extensionOf(type)}',
      );
      return await file.writeAsBytes(bytes, flush: true);
    } on ArtistPhotoSearchException {
      rethrow;
    } catch (e) {
      // 네트워크·타임아웃·임시 폴더 쓰기 실패를 모두 같은 안내로 바꾼다
      debugPrint('[ArtistPhotoSearch] 사진 내려받기 실패: $e');
      throw failed;
    }
  }

  /// 상한을 넘으면 null(구독을 끊어 더 받지 않는다)
  static Future<Uint8List?> _readCapped(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      builder.add(chunk);
      if (builder.length > _maxImageBytes) return null;
    }
    return builder.takeBytes();
  }

  static String _extensionOf(String contentType) => switch (contentType) {
    final t when t.contains('png') => '.png',
    final t when t.contains('webp') => '.webp',
    final t when t.contains('gif') => '.gif',
    _ => '.jpg',
  };

  /// 이미지로 열리는지 확인한다(깨진 파일·HTML 오류 페이지 거르기)
  static Future<bool> _isDecodable(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      codec.dispose();
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _text(Object? value) => value?.toString().trim() ?? '';

  static String _vocadbType(String type) => switch (type) {
    'Band' => '밴드',
    'Producer' => '프로듀서',
    'Vocaloid' || 'UTAU' || 'CeVIO' || 'SynthesizerV' => '가상 가수',
    'OtherVocalist' || 'OtherIndividual' => '가수',
    'OtherGroup' || 'Circle' || 'Label' => '그룹',
    'Illustrator' => '일러스트레이터',
    _ => '아티스트',
  };

  static String _fans(Object? count) {
    final n = count is num ? count.toInt() : int.tryParse('$count') ?? 0;
    if (n >= 10000) {
      final man = n / 10000;
      return '팬 ${man >= 10 ? man.round() : man.toStringAsFixed(1)}만';
    }
    return '팬 $n';
  }
}
