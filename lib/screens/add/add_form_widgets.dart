part of '../add_screen.dart';

// region 내부 위젯
class _ImagePicker extends StatelessWidget {
  final AlbumFormViewModel viewModel;
  final VoidCallback onTap;

  const _ImagePicker({required this.viewModel, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final album = viewModel.currentAlbum!;
    final theme = Theme.of(context);
    final heroTag = 'add-album-cover-${album.id}';
    final hasCover =
        album.imagePath != null && fileExistsSync(album.imagePath!);

    return Center(
      child: Hero(
        tag: heroTag,
        // 아이콘만 있는 칸이라 화면 읽기에 할 일을 이름으로 알린다
        child: Semantics(
          button: true,
          label: hasCover ? '표지 사진 바꾸기' : '표지 사진 넣기',
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(AppRadius.medium),
                border: Border.all(color: theme.dividerColor, width: 2),
                image: hasCover
                    ? DecorationImage(
                        image: ResizeImage(
                          FileImage(File(album.imagePath!)),
                          width: 450,
                        ),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: !hasCover
                  ? Center(
                      child: Icon(
                        CupertinoIcons.camera,
                        size: 40,
                        color: theme.colorScheme.primary,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

// 각 트랙 항목의 컨트롤러를 관리하기 위한 전용 Stateful 위젯
class _TrackListItemWidget extends StatefulWidget {
  final Track track;
  final AlbumFormViewModel viewModel;
  final int index;
  final VoidCallback onChanged;

  const _TrackListItemWidget({
    required Key key,
    required this.track,
    required this.viewModel,
    required this.index,
    required this.onChanged,
  }) : super(key: key);

  @override
  State<_TrackListItemWidget> createState() => _TrackListItemWidgetState();
}

class _TrackListItemWidgetState extends State<_TrackListItemWidget> {
  late final TextEditingController _titleController;
  late final TextEditingController _titleKrController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.track.title);
    _titleKrController = TextEditingController(text: widget.track.titleKr);

    _titleController.addListener(_onTitleChanged);
    _titleKrController.addListener(_onTitleKrChanged);
  }

  @override
  void dispose() {
    _titleController.removeListener(_onTitleChanged);
    _titleKrController.removeListener(_onTitleKrChanged);
    _titleController.dispose();
    _titleKrController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_TrackListItemWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.track != oldWidget.track) {
      if (widget.track.title != _titleController.text) {
        _titleController.text = widget.track.title;
      }
      if (widget.track.titleKr != _titleKrController.text) {
        _titleKrController.text = widget.track.titleKr ?? '';
      }
    }
  }

  void _onTitleChanged() {
    if (widget.track.title != _titleController.text) {
      widget.viewModel.updateTrack(
        widget.index,
        widget.track.copyWith(title: _titleController.text),
      );
      widget.onChanged();
    }
  }

  void _onTitleKrChanged() {
    if (widget.track.titleKr != _titleKrController.text) {
      widget.viewModel.updateTrack(
        widget.index,
        widget.track.copyWith(titleKr: _titleKrController.text),
      );
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHeader = widget.track.isHeader;

    if (isHeader) {
      return ReorderableDragStartListener(
        index: widget.index,
        child: Card(
          key: widget.key,
          margin: const EdgeInsets.symmetric(vertical: 6),
          color: theme.colorScheme.secondary.withValues(alpha: 0.1),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                const Icon(CupertinoIcons.line_horizontal_3),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _titleController,
                    decoration: const InputDecoration(
                      labelText: '디스크 제목',
                      border: InputBorder.none,
                    ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    CupertinoIcons.minus_circle_fill,
                    color: context.tokens.danger,
                  ),
                  onPressed: () {
                    widget.viewModel.removeTrack(widget.index);
                    widget.onChanged();
                  },
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      // 디스크 내 트랙 번호 계산
      int trackNumberInDisc = 0;
      final tracks = widget.viewModel.currentAlbum!.tracks;
      for (int i = 0; i <= widget.index; i++) {
        if (tracks[i].isHeader) {
          trackNumberInDisc = 0;
        } else {
          trackNumberInDisc++;
        }
      }

      return ReorderableDragStartListener(
        index: widget.index,
        child: Card(
          key: widget.key,
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                const Icon(CupertinoIcons.line_horizontal_3),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _titleController,
                        decoration: InputDecoration(
                          labelText: '트랙 $trackNumberInDisc',
                          border: InputBorder.none,
                        ),
                      ),
                      TextFormField(
                        controller: _titleKrController,
                        decoration: InputDecoration(
                          labelText: '트랙 $trackNumberInDisc (한국어)',
                          border: InputBorder.none,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    CupertinoIcons.minus_circle,
                    color: context.tokens.danger,
                  ),
                  onPressed: () {
                    widget.viewModel.removeTrack(widget.index);
                    widget.onChanged();
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }
  }
}
// endregion

// region 헬퍼 클래스
class _FormControllers {
  final title = TextEditingController();
  final titleKr = TextEditingController();
  final artist = TextEditingController();
  final date = TextEditingController();
  final desc = TextEditingController();
  final link = TextEditingController();
  final label = TextEditingController();
  final format = TextEditingController();
  final genre = TextEditingController();
  final style = TextEditingController();
  final catalogNumber = TextEditingController();

  List<String> get parsedArtists => _splitCommaSeparated(artist.text);

  void setupInitial(AlbumFormViewModel viewModel) {
    update(viewModel);
  }

  void addListener(VoidCallback listener) {
    title.addListener(listener);
    titleKr.addListener(listener);
    artist.addListener(listener);
    date.addListener(listener);
    desc.addListener(listener);
    link.addListener(listener);
    label.addListener(listener);
    format.addListener(listener);
    genre.addListener(listener);
    style.addListener(listener);
    catalogNumber.addListener(listener);
  }

  void removeListener(VoidCallback listener) {
    title.removeListener(listener);
    titleKr.removeListener(listener);
    artist.removeListener(listener);
    date.removeListener(listener);
    desc.removeListener(listener);
    link.removeListener(listener);
    label.removeListener(listener);
    format.removeListener(listener);
    genre.removeListener(listener);
    style.removeListener(listener);
    catalogNumber.removeListener(listener);
  }

  void update(AlbumFormViewModel viewModel) {
    final album = viewModel.currentAlbum;
    if (album == null) {
      return;
    }

    _updateText(title, album.title);
    _updateText(titleKr, album.titleKr ?? '');
    _updateText(artist, album.artists.join(', '));
    _updateText(date, album.releaseDate.format());
    _updateText(desc, album.description);
    _updateText(link, album.linkUrl ?? '');
    _updateText(label, album.labels.join(', '));
    _updateText(format, album.formats.join(', '));
    _updateText(genre, album.genres.join(', '));
    _updateText(style, album.styles.join(', '));
    _updateText(catalogNumber, album.catalogNumber ?? '');
  }

  void commitChanges(AlbumFormViewModel viewModel) {
    final album = viewModel.currentAlbum;
    if (album == null) {
      return;
    }

    // 뷰모델의 트랙 정보는 이미 최신 상태이므로, 다른 필드만 커밋
    viewModel.updateCurrentAlbum(
      album.copyWith(
        title: title.text,
        titleKr: titleKr.text,
        artists: parsedArtists,
        catalogNumber: catalogNumber.text.trim().isNotEmpty
            ? catalogNumber.text.trim()
            : null,
        releaseDate: ReleaseDate.parse(date.text),
        description: desc.text,
        linkUrl: link.text,
        labels: label.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        formats: format.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        genres: genre.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        styles: style.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
      ),
    );
  }

  void _updateText(TextEditingController controller, String text) {
    if (controller.text != text) {
      controller.text = text;
    }
  }

  List<String> _splitCommaSeparated(String text) =>
      text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  void dispose() {
    title.dispose();
    titleKr.dispose();
    artist.dispose();
    date.dispose();
    desc.dispose();
    link.dispose();
    label.dispose();
    format.dispose();
    genre.dispose();
    style.dispose();
    catalogNumber.dispose();
  }
}

// endregion

/// 찾은 정보로 채운 뒤 알림: 바뀐 항목 + 되돌리기(시안 add-album-search--done).
/// 버튼은 오른쪽 가운데에 두고, 글자가 커지거나 폭이 좁으면 아랫줄 오른쪽으로 내린다.
class _FillUndoBanner extends StatelessWidget {
  const _FillUndoBanner({required this.message, required this.onUndo});

  final String message;
  final VoidCallback onUndo;

  /// 이 폭보다 좁으면(글자 확대 포함) 버튼을 아랫줄로 내린다
  static const double _stackBelowWidth = 300;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Text(
      message,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: t.brandText,
        fontWeight: FontWeight.w600,
      ),
    );
    final button = TextButton(
      key: const ValueKey('fill-undo'),
      onPressed: onUndo,
      child: const Text('되돌리기'),
    );
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(
          color: t.brandTint,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scaledWidth =
                constraints.maxWidth /
                MediaQuery.textScalerOf(context).scale(1);
            if (scaledWidth < _stackBelowWidth) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(padding: const EdgeInsets.only(top: 6), child: text),
                  Align(alignment: Alignment.centerRight, child: button),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: 8),
                button,
              ],
            );
          },
        ),
      ),
    );
  }
}
