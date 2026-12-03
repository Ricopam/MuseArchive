import 'package:flutter/foundation.dart';

import '../domain/song_album_candidates.dart';
import '../viewmodels/album_name_search_viewmodel.dart' show AlbumSearchSource;
import 'musicbrainz_service.dart';
import 'vocadb_service.dart';

/// 공연 곡이 실린 앨범을 MusicBrainz·VocaDB에서 함께 찾는다.
/// 한 곳이 실패해도 다른 곳 결과는 보이고, 실패한 곳이 있는데 결과가 하나도 없으면 오류를 낸다.
/// 같은 곡 시트를 다시 열 때 외부 요청(MusicBrainz 초당 1회 한도)을 아끼려고 최근 결과를 기억한다.
class SongAlbumFinder {
  SongAlbumFinder({
    required MusicBrainzService musicBrainz,
    required VocadbService vocadb,
  }) : _musicBrainz = musicBrainz,
       _vocadb = vocadb;

  final MusicBrainzService _musicBrainz;
  final VocadbService _vocadb;

  /// 최근 찾은 곡(넣은 순서 = 오래된 순). 실패한 찾기는 남기지 않아 다시 시도할 수 있다.
  final _recent = <String, Future<List<SongAlbumCandidate>>>{};
  static const _maxRecent = 30;

  /// 순서 없이 모은 후보(보이는 순서·내 앨범 빼기는 [rankSongAlbums])
  Future<List<SongAlbumCandidate>> find(String title, {String artist = ''}) {
    final key = '${title.trim().toLowerCase()}|${artist.trim().toLowerCase()}';
    final cached = _recent[key];
    if (cached != null) return cached;
    final search = _search(title, artist).then((r) {
      // 한 곳만 답한 결과는 다음에 열 때 다시 찾도록 기억하지 않는다
      if (r.isPartial) _recent.remove(key);
      return r.candidates;
    });
    if (_recent.length >= _maxRecent) _recent.remove(_recent.keys.first);
    _recent[key] = search;
    search.then(
      (_) {},
      onError: (Object _) {
        _recent.remove(key);
      },
    );
    return search;
  }

  Future<({List<SongAlbumCandidate> candidates, bool isPartial})> _search(
    String title,
    String artist,
  ) async {
    Object? firstError;
    Future<List<SongAlbumCandidate>?> tolerate(
      String source,
      Future<List<SongAlbumCandidate>> Function() run,
    ) async {
      try {
        return await run();
      } catch (e) {
        debugPrint('곡 수록 앨범 찾기 실패($source): $e');
        firstError ??= e;
        return null;
      }
    }

    final results = await Future.wait([
      tolerate('MusicBrainz', () => _fromMusicBrainz(title, artist)),
      tolerate('VocaDB', () => _fromVocadb(title, artist)),
    ]);
    final candidates = [for (final list in results.nonNulls) ...list];
    // 실패한 곳이 있는데 보일 것도 없으면 '없어요'가 아니라 오류로 알려 다시 시도하게 한다
    // (실측: MusicBrainz 연결 끊김 + VocaDB 0건이 '찾은 다른 앨범이 없어요'로 보임)
    if (firstError != null && candidates.isEmpty) throw firstError!;
    return (candidates: candidates, isPartial: firstError != null);
  }

  Future<List<SongAlbumCandidate>> _fromMusicBrainz(
    String title,
    String artist,
  ) async {
    final releases = await _musicBrainz.searchRecordingReleases(
      title,
      artist: artist,
    );
    return [
      for (final r in releases)
        // ID가 없으면 앨범 추가 화면이 불러올 수 없다
        if (r.id.isNotEmpty)
          SongAlbumCandidate(
            source: AlbumSearchSource.musicBrainz,
            id: r.id,
            title: r.title,
            year: r.date.length >= 4 ? r.date.substring(0, 4) : '',
            kind: r.type,
            extraKinds: r.secondaryTypes,
            isOfficial: r.isOfficial,
            format: r.format,
            country: r.country,
            thumbUrl: MusicBrainzService.coverThumbUrl(r.releaseGroupId),
          ),
    ];
  }

  Future<List<SongAlbumCandidate>> _fromVocadb(
    String title,
    String artist,
  ) async {
    final albums = await _vocadb.searchSongAlbums(title, artist: artist);
    return [
      for (final a in albums)
        SongAlbumCandidate(
          source: AlbumSearchSource.vocadb,
          id: a.id,
          title: a.title,
          year: a.year,
          kind: a.discType,
          thumbUrl: a.hasCover ? VocadbService.coverThumbUrl(a.id) : '',
        ),
    ];
  }
}
