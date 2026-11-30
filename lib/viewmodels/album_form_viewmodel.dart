import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../models/album.dart';
import '../models/track.dart';
import '../models/value_objects/release_date.dart';
import '../services/i_album_repository.dart';
import '../services/discogs_service.dart';
import '../services/spotify_service.dart';
import '../services/vocadb_service.dart';
import '../services/musicbrainz_service.dart';

/// 앨범 폼 뷰모델
class AlbumFormViewModel extends ChangeNotifier {
  // region 의존성
  final IAlbumRepository _repository;
  final DiscogsService _discogsService;
  final SpotifyService _spotifyService;
  final VocadbService _vocadbService;
  final MusicBrainzService _musicBrainzService;
  //endregion

  // endregion

  // region 상태 필드
  Album? _currentAlbum;
  bool _isLoading = false;
  String? _errorMessage;
  String? _vocadbImageWarningMessage;
  bool _hasUnsavedChanges = false;
  //endregion

  // endregion

  // region Getter 메서드
  Album? get currentAlbum => _currentAlbum;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get vocadbImageWarningMessage => _vocadbImageWarningMessage;
  bool get hasUnsavedChanges => _hasUnsavedChanges;
  //endregion

  // endregion

  // region 생성자
  AlbumFormViewModel(
    this._repository,
    this._discogsService,
    this._spotifyService,
    this._vocadbService,
    this._musicBrainzService,
  );
  //endregion

  // endregion

  // region 초기화
  /// [prefillArtists]: 아티스트 페이지에서 '앨범 추가'로 들어오면 그 아티스트를 미리 채운다
  void initialize(
    Album? albumToEdit,
    bool isWishlist, {
    List<String> prefillArtists = const [],
  }) {
    if (albumToEdit != null) {
      _currentAlbum = albumToEdit;
    } else {
      _currentAlbum = Album(
        title: '',
        artists: [...prefillArtists],
        releaseDate: ReleaseDate(DateTime.now()),
        isWishlist: isWishlist,
        tracks: [],
        genres: [],
        styles: [],
        formats: [],
        labels: [],
      );
    }
    _hasUnsavedChanges = false;
    _errorMessage = null;
    _vocadbImageWarningMessage = null;
    Future.microtask(notifyListeners);
  }

  void setAlbum(Album album) {
    _currentAlbum = album;
    _hasUnsavedChanges = false;
    notifyListeners();
  }

  void updateCurrentAlbum(Album album) {
    _currentAlbum = album;
    _hasUnsavedChanges = true;
    notifyListeners();
  }
  //endregion

  // endregion

  // region 앨범 저장
  Future<void> saveAlbum(String? albumId) async {
    if (_currentAlbum == null) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      if (albumId == null) {
        await _repository.add(_currentAlbum!);
      } else {
        await _repository.update(albumId, _currentAlbum!);
      }
      _hasUnsavedChanges = false;
    } catch (e) {
      _errorMessage = '앨범 저장에 실패했습니다: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 찾은 정보로 채우면서 처음 저장된 기록을 버린다(되돌린 양식이 필수 칸을 못 채워 다시 저장할 수 없을 때).
  /// [keepCover]면 양식이 아직 쓰는 표지 파일을 남긴다. 버렸으면 true.
  Future<bool> discardSavedAlbum(
    String albumId, {
    required bool keepCover,
  }) async {
    try {
      await _repository.delete(albumId, preserveFiles: keepCover);
      return true;
    } catch (e) {
      _errorMessage = '채우기 전으로 되돌리지 못했습니다: $e';
      notifyListeners();
      return false;
    }
  }
  //endregion

  // endregion

  // region Spotify 연동
  Future<void> updateCoverFromUrl(String imageUrl) async {
    await updateFromSpotify(imageUrl: imageUrl);
  }

  Future<void> updateFromSpotify({
    required String imageUrl,
    String? linkUrl,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}';
      final savedPath = await _discogsService.downloadAndSaveImage(
        imageUrl,
        fileName,
      );

      if (savedPath != null) {
        _currentAlbum = _currentAlbum?.copyWith(
          imagePath: savedPath,
          linkUrl: (linkUrl != null && linkUrl.isNotEmpty)
              ? linkUrl
              : _currentAlbum?.linkUrl,
        );
        _hasUnsavedChanges = true;
      } else {
        if (linkUrl != null && linkUrl.isNotEmpty) {
          _currentAlbum = _currentAlbum?.copyWith(linkUrl: linkUrl);
          _hasUnsavedChanges = _currentAlbum != null;
          _errorMessage = '커버 이미지를 저장하지 못했습니다. Spotify 링크만 적용했습니다.';
        } else {
          _errorMessage = '이미지를 저장할 수 없습니다.';
        }
      }
    } catch (e) {
      _errorMessage = '이미지 업데이트 실패: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Map<String, String>>> searchSpotifyForConnect(
    String query,
  ) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      return await _spotifyService.searchAlbums(query);
    } catch (e) {
      _errorMessage = _spotifyErrorMessage(e);
      return [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> isSpotifyConfigured() async {
    return _spotifyService.hasConfiguredCredentials();
  }
  //endregion

  // endregion

  // region Discogs 연동
  Future<void> searchByBarcode(String barcode) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final album = await _discogsService.fetchAlbumByBarcode(barcode);
      if (album != null) {
        _currentAlbum =
            _currentAlbum?.copyWith(
              title: album.title,
              artists: album.artists,
              catalogNumber: album.catalogNumber,
              releaseDate: album.releaseDate,
              imagePath: album.imagePath,
              tracks: album.tracks,
              genres: album.genres,
              styles: album.styles,
              formats: album.formats,
              labels: album.labels,
              description: album.description,
            ) ??
            album;
        _hasUnsavedChanges = true;
      } else {
        _errorMessage = '앨범을 찾을 수 없습니다.';
      }
    } catch (e) {
      _errorMessage = _discogsErrorMessage(e, '검색 중 오류가 발생했습니다');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Map<String, dynamic>>> searchByTitleArtist({
    String? artist,
    String? title,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await _discogsService.searchAlbumsByTitleArtist(
        artist: artist,
        title: title,
      );
      return results;
    } catch (e) {
      _errorMessage = _discogsErrorMessage(e, '검색 중 오류가 발생했습니다');
      return [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadAlbumById(int releaseId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final album = await _discogsService.fetchAlbumById(releaseId);
      _currentAlbum =
          _currentAlbum?.copyWith(
            title: album.title,
            artists: album.artists,
            catalogNumber: album.catalogNumber,
            releaseDate: album.releaseDate,
            imagePath: album.imagePath,
            tracks: album.tracks,
            genres: album.genres,
            styles: album.styles,
            formats: album.formats,
            labels: album.labels,
            description:
                (album.description.isEmpty &&
                    _currentAlbum?.description.isNotEmpty == true)
                ? _currentAlbum!.description
                : album.description,
          ) ??
          album;
      _hasUnsavedChanges = true;
    } catch (e) {
      _errorMessage = _discogsErrorMessage(e, '앨범 로드 중 오류가 발생했습니다');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
  //endregion

  // endregion

  // region VocaDB 연동
  Future<List<Map<String, dynamic>>> searchVocadb(String query) async {
    _isLoading = true;
    _errorMessage = null;
    _vocadbImageWarningMessage = null;
    notifyListeners();

    try {
      final results = await _vocadbService.searchAlbums(query);
      return results;
    } catch (e) {
      _errorMessage = _vocadbErrorMessage(e, 'VocaDB 검색 중 오류가 발생했습니다');
      return [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadVocadbAlbumById(int id) async {
    _isLoading = true;
    _errorMessage = null;
    _vocadbImageWarningMessage = null;
    notifyListeners();

    try {
      final album = await _vocadbService.fetchAlbumById(id);
      if (album != null) {
        _currentAlbum =
            _currentAlbum?.copyWith(
              title: album.title,
              artists: album.artists,
              catalogNumber: album.catalogNumber,
              releaseDate: album.releaseDate,
              imagePath: album.imagePath,
              tracks: album.tracks,
              genres: album.genres,
              styles: album.styles,
              formats: album.formats,
              labels: album.labels,
              description:
                  (album.description.isEmpty &&
                      _currentAlbum?.description.isNotEmpty == true)
                  ? _currentAlbum!.description
                  : album.description,
            ) ??
            album;
        _vocadbImageWarningMessage = _vocadbService.lastImageDownloadWarning;
        _hasUnsavedChanges = true;
      } else {
        _errorMessage = 'VocaDB에서 해당 앨범을 찾을 수 없습니다.';
      }
    } catch (e) {
      _vocadbImageWarningMessage = null;
      _errorMessage = _vocadbErrorMessage(e, 'VocaDB 앨범 로드 중 오류가 발생했습니다');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
  //endregion

  // endregion

  // region MusicBrainz 연동
  Future<List<Map<String, dynamic>>> searchMusicBrainz(String query) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await _musicBrainzService.searchAlbums(query);
      return results;
    } catch (e) {
      _errorMessage = _musicBrainzErrorMessage(
        e,
        'MusicBrainz 검색 중 오류가 발생했습니다. 잠시 후 다시 시도해주세요.',
      );
      return [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMusicBrainzAlbumById(String mbid) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final album = await _musicBrainzService.fetchAlbumById(mbid);
      if (album != null) {
        _currentAlbum =
            _currentAlbum?.copyWith(
              title: album.title,
              artists: album.artists,
              catalogNumber: album.catalogNumber,
              releaseDate: album.releaseDate,
              imagePath: album.imagePath,
              tracks: album.tracks,
              genres: album.genres,
              styles: album.styles,
              formats: album.formats,
              labels: album.labels,
              description:
                  (album.description.isEmpty &&
                      _currentAlbum?.description.isNotEmpty == true)
                  ? _currentAlbum!.description
                  : album.description,
            ) ??
            album;
        _hasUnsavedChanges = true;
      } else {
        _errorMessage = 'MusicBrainz에서 해당 앨범을 찾을 수 없습니다.';
      }
    } catch (e) {
      _errorMessage = _musicBrainzErrorMessage(
        e,
        'MusicBrainz 앨범 로드 중 오류가 발생했습니다. 잠시 후 다시 시도해주세요.',
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
  //endregion

  // endregion

  // region 이미지 선택
  Future<String?> pickImage() async {
    final imagePicker = ImagePicker();
    final pickedFile = await imagePicker.pickImage(source: ImageSource.gallery);
    return pickedFile?.path;
  }
  //endregion

  // endregion

  // region 트랙 관리
  void addTrack(Track track) {
    if (_currentAlbum == null) return;
    final updatedTracks = [..._currentAlbum!.tracks, track];
    _currentAlbum = _currentAlbum!.copyWith(tracks: updatedTracks);
    _hasUnsavedChanges = true;
    notifyListeners();
  }

  void updateTrack(int index, Track track) {
    if (_currentAlbum == null ||
        index < 0 ||
        index >= _currentAlbum!.tracks.length) {
      return;
    }

    final updatedTracks = List<Track>.from(_currentAlbum!.tracks);
    updatedTracks[index] = track;

    _currentAlbum = _currentAlbum!.copyWith(tracks: updatedTracks);
    _hasUnsavedChanges = true;
    notifyListeners();
  }

  void removeTrack(int index) {
    if (_currentAlbum == null) return;
    final updatedTracks = List<Track>.from(_currentAlbum!.tracks);
    updatedTracks.removeAt(index);
    _currentAlbum = _currentAlbum!.copyWith(tracks: updatedTracks);
    _hasUnsavedChanges = true;
    notifyListeners();
  }

  void reorderTracks(int oldIndex, int newIndex) {
    if (_currentAlbum == null) return;
    final updatedTracks = List<Track>.from(_currentAlbum!.tracks);
    if (oldIndex < newIndex) newIndex -= 1;
    final track = updatedTracks.removeAt(oldIndex);
    updatedTracks.insert(newIndex, track);
    _currentAlbum = _currentAlbum!.copyWith(tracks: updatedTracks);
    _hasUnsavedChanges = true;
    notifyListeners();
  }

  void addNewDisc() {
    if (_currentAlbum == null) return;

    final discHeaders = _currentAlbum!.tracks.where((t) => t.isHeader);
    final nextDiscNum = discHeaders.length + 1;
    final newHeader = Track(title: 'Disc $nextDiscNum', isHeader: true);

    final updatedTracks = [..._currentAlbum!.tracks, newHeader];

    updateCurrentAlbum(_currentAlbum!.copyWith(tracks: updatedTracks));
  }
  //endregion

  // endregion

  // region 유틸리티 메서드
  String _discogsErrorMessage(Object error, String fallbackPrefix) {
    if (error is DiscogsServiceException) {
      return error.message;
    }

    final message = error.toString().replaceFirst('Exception: ', '');
    return '$fallbackPrefix: $message';
  }

  String _vocadbErrorMessage(Object error, String fallbackPrefix) {
    if (error is VocadbServiceException) {
      return error.message;
    }

    final message = error.toString().replaceFirst('Exception: ', '');
    return '$fallbackPrefix: $message';
  }

  String _spotifyErrorMessage(Object error) {
    if (error is SpotifyServiceException) {
      return error.message;
    }

    return 'Spotify 검색 중 오류가 발생했습니다. 잠시 후 다시 시도해주세요.';
  }

  String _musicBrainzErrorMessage(Object error, String fallbackMessage) {
    if (error is MusicBrainzServiceException) {
      return error.message;
    }

    return fallbackMessage;
  }

  // region 이름으로 찾기(출처별 동시 검색)
  // 화면 공용 로딩·오류 상태를 건드리지 않고, 실패는 예외로 돌려준다(출처마다 따로 보이기 위해).
  Future<List<Map<String, dynamic>>> findOnDiscogs(String query) =>
      _discogsService.searchAlbumsByTitleArtist(title: query);

  Future<List<Map<String, dynamic>>> findOnVocadb(String query) =>
      _vocadbService.searchAlbums(query);

  Future<List<Map<String, dynamic>>> findOnMusicBrainz(String query) =>
      _musicBrainzService.searchAlbums(query);

  Future<bool> hasDiscogsToken() => _discogsService.hasApiToken();

  /// MusicBrainz는 아티스트·제목을 나눠 주면 정확도가 높다(Lucene: artist:"…" AND release:"…").
  /// 둘 다 비면 null.
  static String? musicBrainzFieldQuery({String? artist, String? title}) {
    final parts = [
      if (artist != null && artist.trim().isNotEmpty)
        'artist:"${artist.trim()}"',
      if (title != null && title.trim().isNotEmpty) 'release:"${title.trim()}"',
    ];
    return parts.isEmpty ? null : parts.join(' AND ');
  }

  /// 토큰을 고쳐야 풀리는 실패인지(Discogs 토큰 없음·거절)
  static bool isSearchTokenError(Object error) =>
      error is DiscogsServiceException && error.isTokenProblem;

  /// 출처 검색 실패를 사용자 문구로 바꾼다(서비스가 만든 안내가 있으면 그대로 쓴다)
  static String describeSearchError(Object error) => switch (error) {
    DiscogsServiceException(:final message) => message,
    VocadbServiceException(:final message) => message,
    MusicBrainzServiceException(:final message) => message,
    _ => '네트워크 상태를 확인한 뒤 다시 시도해 주세요.',
  };
  // endregion

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearVocadbImageWarning() {
    _vocadbImageWarningMessage = null;
    notifyListeners();
  }

  List<String> getArtistSuggestions(String query) {
    return _repository.getSmartArtistSuggestions(query);
  }

  Map<String, List<String>> getAllOptions() {
    return {
      'formats': _repository.getAllFormats(),
      'genres': _repository.getAllGenres(),
      'styles': _repository.getAllStyles(),
      'labels': _repository.getAllLabels(),
    };
  }

  //endregion
}
