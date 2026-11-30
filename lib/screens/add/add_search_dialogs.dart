part of '../add_screen.dart';

/// 앨범 추가 화면의 찾기: 바코드 스캔과 이름으로 찾기(Discogs·VocaDB·MusicBrainz 시트), 채운 뒤 되돌리기.
/// 화면 상태(_controllers·_viewModel)를 그대로 쓰므로 같은 라이브러리의 확장으로 둔다.
extension _AddScreenSearchDialogs on _AddScreenState {
  // region 기능 메서드
  // --- Actions ---

  Future<void> _scanBarcode(
    BuildContext context,
    AlbumFormViewModel viewModel,
  ) async {
    final navigator = Navigator.of(context);
    final result = widget.barcodeScan != null
        ? await widget.barcodeScan!()
        : await navigator.push<String>(
            MaterialPageRoute(
              builder: (routeContext) => const BarcodeScannerScreen(),
            ),
          );
    if (result != null && mounted) {
      await _fillFrom(() => viewModel.searchByBarcode(result));
    }
  }

  /// 이름으로 찾기: 양식의 아티스트·제목으로 시트를 열고, 고른 결과로 양식을 채운다.
  /// 토큰 넣기를 고르면 토큰 시트를 거쳐 같은 검색어로 다시 연다.
  Future<void> _findByName() async {
    HapticService.lightTap();
    final artist = _controllers.artist.text.trim();
    final title = _controllers.title.text.trim();
    final prefilled = [artist, title].where((v) => v.isNotEmpty).join(' ');
    var query = prefilled;
    while (true) {
      if (!mounted) return;
      final outcome = await showAlbumNameSearchSheet(
        context,
        initialQuery: query,
        form: _viewModel,
        // 양식 값 그대로일 때만 MusicBrainz에 아티스트·제목을 나눠 보낸다(고친 검색어로 다시 열면 쓰지 않음)
        initialArtist: query == prefilled ? artist : null,
        initialTitle: query == prefilled ? title : null,
      );
      if (!mounted) return;
      switch (outcome) {
        case null:
          return;
        case AlbumSearchNeedsToken(query: final retryQuery):
          if (!await showDiscogsTokenSheet(context)) return;
          query = retryQuery;
        case AlbumSearchPicked():
          await _fillFrom(() => _loadPicked(outcome));
          return;
      }
    }
  }

  Future<void> _loadPicked(AlbumSearchPicked pick) => switch (pick.source) {
    AlbumSearchSource.discogs => _viewModel.loadAlbumById(pick.id as int),
    AlbumSearchSource.vocadb => _viewModel.loadVocadbAlbumById(pick.id as int),
    AlbumSearchSource.musicBrainz => _viewModel.loadMusicBrainzAlbumById(
      pick.id as String,
    ),
  };

  /// 찾은 정보로 양식을 덮어쓰고, 무엇이 바뀌었는지와 되돌리기를 위쪽 알림으로 남긴다
  Future<void> _fillFrom(Future<void> Function() load) async {
    // 아직 뷰모델에 반영되지 않은 입력(자동 저장 대기 중)을 먼저 반영해 되돌릴 기준으로 삼는다
    _controllers.commitChanges(_viewModel);
    final before = _viewModel.currentAlbum;
    // 채우기 전 입력이 저장되는 중이면 끝까지 기다려야 '이미 있던 기록'인지 안다
    await _inFlightSave;
    final wasSaved = _albumId != null;
    final touchedBefore = Set.of(_touchedRequired);
    await load();
    if (!mounted) return;
    final errorMessage = _viewModel.errorMessage;
    if (errorMessage != null) {
      _showApiErrorSnackBar(context, errorMessage);
      _viewModel.clearError();
      return;
    }
    final imageWarning = _viewModel.vocadbImageWarningMessage;
    if (imageWarning != null) {
      InfoSnackBar.show(context, imageWarning);
      _viewModel.clearVocadbImageWarning();
    }
    final after = _viewModel.currentAlbum;
    if (before != null && after != null && !identical(before, after)) {
      HapticService.success();
      // 찾은 정보로 채운 필수 칸은 손댄 칸처럼 다뤄, 비어 오면 바로 알린다
      _touchedRequired.addAll([_controllers.title, _controllers.artist]);
      _showFillUndo((
        before: before,
        after: after,
        summary: albumFillSummary(before, after),
        wasSaved: wasSaved,
        touchedBefore: touchedBefore,
      ));
    }
    _onFieldChanged();
  }

  static const _undoneMessage = '채우기 전으로 되돌렸어요';

  /// 채우기 전 입력으로 되돌린다. 채운 뒤 직접 고친 칸은 남기고, 자동 저장도 되돌린 값으로 다시 맞춘다.
  /// 채우기 때문에 처음 저장된 기록은, 되돌린 양식이 필수 칸을 못 채우면 버린다(되돌렸는데 보관함에 남지 않게).
  Future<void> _undoFill() async {
    final fill = _lastFill;
    if (fill == null) return;
    HapticService.lightTap();
    // 사라질 되돌리기 버튼 대신 '이름으로 검색'에 포커스를 둔다(화면 읽기가 맨 위로 튀지 않게)
    _findByNameFocus.requestFocus();
    _touchedRequired
      ..clear()
      ..addAll(fill.touchedBefore);
    _controllers.commitChanges(_viewModel);
    final current = _viewModel.currentAlbum ?? fill.after;
    final reverted = revertFill(
      before: fill.before,
      after: fill.after,
      current: current,
    );
    _viewModel.updateCurrentAlbum(reverted);
    _showFillUndo(null);
    // 알림 줄이 사라지므로 되돌린 결과를 화면 읽기로 따로 알린다
    SemanticsService.sendAnnouncement(
      View.of(context),
      _undoneMessage,
      TextDirection.ltr,
    );

    final canSaveReverted =
        reverted.title.trim().isNotEmpty && reverted.artists.isNotEmpty;
    if (fill.wasSaved || canSaveReverted) {
      _onFieldChanged();
      return;
    }
    // 채운 값이 저장되는 중이면 끝나야 만든 기록의 ID를 안다
    await _inFlightSave;
    final createdId = _albumId;
    if (createdId == null) return;
    // ponytail: 저장된 표지 대신 양식의 표지로 판단한다. 어긋나면 안 쓰는 파일이 남을 뿐
    // 쓰는 파일을 지우지는 않는다. 남는 파일이 문제되면 저장소의 imagePath로 판단한다.
    final discarded = await _viewModel.discardSavedAlbum(
      createdId,
      keepCover: current.imagePath == reverted.imagePath,
    );
    if (discarded) _forgetSavedRecord();
  }
}
