import 'package:flutter/foundation.dart';

import '../models/album.dart';
import '../services/i_album_repository.dart';

/// 보관함·위시리스트의 여러 장 선택 상태와 일괄 이동.
///
/// 상태 전이: 보기 → (선택 시작) 선택 중 → (완료·이동·취소) 보기.
/// 이동 직전 앨범을 기억해 되돌리기 한 번을 지원한다.
class SelectionViewModel extends ChangeNotifier {
  SelectionViewModel(this._repository);

  final IAlbumRepository _repository;
  final Set<String> _selectedIds = {};
  bool _isSelecting = false;
  List<Album> _lastMoved = const [];

  bool get isSelecting => _isSelecting;
  int get count => _selectedIds.length;
  bool get hasSelection => _selectedIds.isNotEmpty;
  bool get canUndoMove => _lastMoved.isNotEmpty;
  bool isSelected(String albumId) => _selectedIds.contains(albumId);

  /// 선택 모드를 시작한다. 길게 누르기 메뉴에서 오면 그 앨범을 먼저 고른다.
  void begin({String? initialId}) {
    _isSelecting = true;
    _selectedIds
      ..clear()
      ..addAll([?initialId]);
    notifyListeners();
  }

  void end() {
    if (!_isSelecting && _selectedIds.isEmpty) return;
    _isSelecting = false;
    _selectedIds.clear();
    notifyListeners();
  }

  void toggle(String albumId) {
    if (!_selectedIds.remove(albumId)) _selectedIds.add(albumId);
    notifyListeners();
  }

  /// 보이는 앨범을 모두 고른다. 이미 모두 골랐으면 모두 푼다.
  void toggleAll(Iterable<String> visibleIds) {
    final ids = visibleIds.toSet();
    if (ids.isNotEmpty && _selectedIds.containsAll(ids)) {
      _selectedIds.removeAll(ids);
    } else {
      _selectedIds.addAll(ids);
    }
    notifyListeners();
  }

  bool isAllSelected(Iterable<String> visibleIds) {
    final ids = visibleIds.toSet();
    return ids.isNotEmpty && _selectedIds.containsAll(ids);
  }

  List<Album> selectedIn(List<Album> albums) =>
      albums.where((a) => _selectedIds.contains(a.id)).toList();

  /// 고른 앨범을 위시리스트 또는 보관함으로 옮기고 옮긴 장수를 돌려준다.
  /// 이미 목적지에 있는 앨범은 건너뛴다. 끝나면 선택 모드를 닫는다.
  Future<int> moveSelected(
    List<Album> albums, {
    required bool toWishlist,
  }) async {
    final targets = selectedIn(
      albums,
    ).where((a) => a.isWishlist != toWishlist).toList();
    for (final album in targets) {
      await _repository.update(
        album.id,
        album.copyWith(isWishlist: toWishlist),
      );
    }
    _lastMoved = targets;
    end();
    return targets.length;
  }

  /// 마지막 일괄 이동을 되돌린다(이동 전 목록으로). 그 사이의 다른 수정은 지킨다.
  Future<void> undoMove() async {
    final moved = {for (final a in _lastMoved) a.id: a.isWishlist};
    _lastMoved = const [];
    for (final current in await _repository.getAll()) {
      final wasWishlist = moved[current.id];
      if (wasWishlist == null || current.isWishlist == wasWishlist) continue;
      await _repository.update(
        current.id,
        current.copyWith(isWishlist: wasWishlist),
      );
    }
    if (!_disposed) notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
