import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../domain/disc_layout.dart';
import '../domain/edition.dart';
import '../domain/song_identity.dart';
import '../models/album.dart';
import '../models/song_decision.dart';
import '../viewmodels/album_links_viewmodel.dart';
import '../viewmodels/favorite_songs_viewmodel.dart';
import '../viewmodels/song_decisions_viewmodel.dart';
import '../viewmodels/home_viewmodel.dart';
import '../widgets/album/album_editions_section.dart';
import '../widgets/album/album_tracklist.dart';
import '../services/i_album_repository.dart';
import '../utils/design_system.dart';
import '../utils/file_utils.dart';
import '../services/haptic_service.dart';
import '../widgets/common_widgets.dart';
import '../widgets/animation_widgets.dart';
import 'add_screen.dart';
import 'artists/artist_detail_screen.dart';

class DetailAppBarStyle {
  static const Color _expandedActionBackground = Color(0x52000000);
  static const Color _collapsedLightActionBackground = Color(0x0D000000);
  static const Color _collapsedDarkActionBackground = Color(0x14FFFFFF);

  const DetailAppBarStyle({
    required this.foregroundColor,
    required this.actionBackgroundColor,
    required this.systemOverlayStyle,
  });

  final Color foregroundColor;
  final Color actionBackgroundColor;
  final SystemUiOverlayStyle systemOverlayStyle;

  static DetailAppBarStyle fromTheme(
    ThemeData theme, {
    required bool isCollapsed,
  }) {
    if (!isCollapsed) {
      return const DetailAppBarStyle(
        foregroundColor: Colors.white,
        actionBackgroundColor: _expandedActionBackground,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      );
    }

    final isDark = theme.brightness == Brightness.dark;
    return DetailAppBarStyle(
      foregroundColor: theme.colorScheme.onSurface,
      actionBackgroundColor: isDark
          ? _collapsedDarkActionBackground
          : _collapsedLightActionBackground,
      systemOverlayStyle: isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    );
  }
}

// region 상세 화면 메인
class DetailScreen extends StatefulWidget {
  final Album album;

  const DetailScreen({super.key, required this.album});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  static const double _expandedAppBarHeight = 320.0;

  /// 본문 위 여백(16) + 제목 한 줄 높이(약 28)
  static const double _headerTitleClearance = 44.0;

  late IAlbumRepository _repository;
  late final ScrollController _scrollController;
  late Album _currentAlbum;
  bool _albumWasModified = false;
  bool _isAppBarCollapsed = false;

  /// 본문 제목이 접힌 앱 바 아래로 지나갔는지(앱 바 제목 중복 표시 방지)
  bool _isHeaderTitleHidden = false;

  // region 라이프사이클
  @override
  void initState() {
    super.initState();
    _repository = context.read<IAlbumRepository>();
    _scrollController = ScrollController()..addListener(_handleScroll);
    _currentAlbum = widget.album;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _handleScroll();
        // 어디서 열었든(목록·격자·검색·아티스트) 보관함 맨 위 '최근에 본 앨범'이 된다
        context.read<HomeViewModel?>()?.markOpened(widget.album);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }
  // endregion

  // region 메인 UI
  @override
  Widget build(BuildContext context) {
    final appBarStyle = DetailAppBarStyle.fromTheme(
      Theme.of(context),
      isCollapsed: _isAppBarCollapsed,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pop(context, _albumWasModified);
      },
      child: Scaffold(
        body: CustomScrollView(
          controller: _scrollController,
          slivers: [
            _buildSliverAppBar(context, appBarStyle),
            _buildContent(context),
          ],
        ),
      ),
    );
  }
  // endregion

  // region 앱바 빌더
  SliverAppBar _buildSliverAppBar(
    BuildContext context,
    DetailAppBarStyle appBarStyle,
  ) {
    final theme = Theme.of(context);

    return SliverAppBar(
      expandedHeight: _expandedAppBarHeight,
      pinned: true,
      stretch: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      backgroundColor: _isAppBarCollapsed
          ? theme.scaffoldBackgroundColor
          : Colors.transparent,
      systemOverlayStyle: appBarStyle.systemOverlayStyle,
      leadingWidth: 64,
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(start: 12),
        child: _buildTopBarIconButton(
          // 뒤로가기는 Android 사용자 습관을 따라 Material 화살표를 유지한다(HIG 규칙 19 예외)
          icon: Icons.arrow_back,
          // 시스템 언어의 뒤로가기 문구(한국어 '뒤로')를 쓴다
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => Navigator.pop(context, _albumWasModified),
          appBarStyle: appBarStyle,
        ),
      ),
      titleSpacing: 0,
      title: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: _isHeaderTitleHidden ? 1 : 0,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: Text(
            _primaryTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              color: appBarStyle.foregroundColor,
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      actions: [
        _buildTopBarIconButton(
          icon: _currentAlbum.isWishlist
              ? CupertinoIcons.star_fill
              : CupertinoIcons.star,
          tooltip: _currentAlbum.isWishlist ? '위시리스트에서 제거' : '위시리스트에 추가',
          onPressed: () {
            HapticService.toggle();
            _toggleWishlistStatus();
          },
          appBarStyle: appBarStyle,
        ),
        _buildTopBarIconButton(
          icon: CupertinoIcons.pencil,
          onPressed: () {
            HapticService.lightTap();
            _editAlbum();
          },
          appBarStyle: appBarStyle,
          tooltip: '앨범 수정',
        ),
        _buildTopBarIconButton(
          icon: CupertinoIcons.trash,
          onPressed: () {
            HapticService.warning();
            _deleteAlbum();
          },
          appBarStyle: appBarStyle,
          tooltip: '앨범 삭제',
        ),
        const SizedBox(width: 12),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'album-cover-${_currentAlbum.id}',
              // 표지가 있을 때만 크게 보기가 되므로 그때만 버튼으로 알린다
              child: Semantics(
                button: _hasCover,
                label: _hasCover ? '표지 크게 보기' : null,
                excludeSemantics: !_hasCover,
                child: GestureDetector(
                  onTap: _openCoverViewer,
                  child:
                      _currentAlbum.imagePath != null &&
                          fileExistsSync(_currentAlbum.imagePath!)
                      ? Image.file(
                          File(_currentAlbum.imagePath!),
                          fit: BoxFit.cover,
                          cacheWidth: 1080,
                        )
                      : ColoredBox(
                          color: context.tokens.line,
                          child: Center(
                            child: Icon(
                              CupertinoIcons.music_albums,
                              size: 100,
                              color: context.tokens.text2,
                            ),
                          ),
                        ),
                ),
              ),
            ),
            // 위쪽 버튼 가독용 그래디언트(순수 시각 효과라 히트 테스트에서 제외해 커버 탭이 통하도록 한다)
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x73000000), Color(0x00000000)],
                    stops: [0.0, 0.3],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  // endregion

  // region 컨텐츠 빌더
  Widget _buildContent(BuildContext context) {
    return SliverList(
      delegate: SliverChildListDelegate([
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FadeSlideIn(child: _buildHeader(context)),
              const SizedBox(height: 24),
              FadeSlideIn(
                delay: const Duration(milliseconds: 50),
                child: AlbumEditionsSection(
                  album: _currentAlbum,
                  allAlbums: _allAlbums(context),
                  onOpenEdition: (edition) => Navigator.pushReplacement(
                    context,
                    AnimatedPageRoute(page: DetailScreen(album: edition)),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FadeSlideIn(
                delay: const Duration(milliseconds: 100),
                child: _buildInfoSection(context),
              ),
              if (_currentAlbum.description.isNotEmpty) ...[
                const SizedBox(height: 24),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 200),
                  child: _buildDescriptionSection(context),
                ),
              ],
              if (_currentAlbum.tracks.isNotEmpty) ...[
                const SizedBox(height: 24),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 300),
                  child: _buildTracklistSection(context),
                ),
              ],
              const SizedBox(height: 40),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // 본문 글자는 경계가 없으면 한 덩어리로 합쳐 읽히므로 제목·아티스트·정보 줄마다 묶음을 나눈다
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          headingLevel: 1,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _primaryTitle,
                style: textTheme.titleLarge,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (_secondaryTitle != null)
                Text(
                  _secondaryTitle!,
                  style: textTheme.bodyMedium?.copyWith(
                    color: context.tokens.text2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: _currentAlbum.artists.asMap().entries.map((entry) {
            final isLast = entry.key == _currentAlbum.artists.length - 1;
            return Semantics(
              container: true,
              button: true,
              child: InkWell(
                onTap: () {
                  HapticService.lightTap();
                  Navigator.push(
                    context,
                    AnimatedPageRoute(
                      page: ArtistDetailScreen(artistName: entry.value),
                    ),
                  );
                },
                child: Text(
                  entry.value + (isLast ? '' : ', '),
                  semanticsLabel: entry.value,
                  style: textTheme.titleMedium?.copyWith(
                    color: context.tokens.brandText,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        if (_currentAlbum.linkUrl != null && _currentAlbum.linkUrl!.isNotEmpty)
          ElevatedButton.icon(
            onPressed: () {
              HapticService.lightTap();
              _launchURL();
            },
            icon: const Icon(CupertinoIcons.play_circle_fill),
            label: const Text("음악 듣기"),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, 44),
            ),
          ),
      ],
    );
  }

  Widget _buildInfoSection(BuildContext context) {
    return _buildSectionContainer(
      context,
      child: Column(
        children: [
          if (_currentAlbum.catalogNumber != null &&
              _currentAlbum.catalogNumber!.isNotEmpty)
            _buildInfoRow('카탈로그', _currentAlbum.catalogNumber!),
          _buildInfoRow('레이블', _currentAlbum.label),
          _buildInfoRow('형식', _currentAlbum.format),
          // 판 종류·구성은 글자로 보인다(통상판·디스크 정보 없음이면 생략)
          if (_currentAlbum.editions.isNotEmpty)
            _buildInfoRow('판 종류', Edition.describe(_currentAlbum.editions)),
          if (_discLayout.composition.isNotEmpty)
            _buildInfoRow('구성', _discLayout.composition),
          _buildInfoRow('발매일', _currentAlbum.releaseDate.format()),
          _buildInfoRow('장르', _currentAlbum.genre),
          _buildInfoRow('스타일', _currentAlbum.style, isLast: true),
        ],
      ),
    );
  }

  Widget _buildDescriptionSection(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          headingLevel: 2,
          container: true,
          child: Text('앨범 설명', style: textTheme.titleLarge),
        ),
        const SizedBox(height: 8),
        // 경계가 없으면 본문이 상세 화면 전체 크기 노드로 합쳐져 빈 곳을 눌러도 이 글에 포커스가 간다
        _buildSectionContainer(
          context,
          child: Semantics(
            container: true,
            child: Text(_currentAlbum.description, style: textTheme.bodyMedium),
          ),
        ),
      ],
    );
  }

  /// 판 구성 요약('구성' 정보 행)
  DiscLayout get _discLayout =>
      layoutDiscs(_currentAlbum.tracks, _currentAlbum.formats);

  /// 전체 앨범(같은 앨범 후보 찾기용). 홈 데이터가 없는 단독 화면에서는 이 앨범만.
  List<Album> _allAlbums(BuildContext context) =>
      context.watch<HomeViewModel?>()?.allAlbums ?? [_currentAlbum];

  Widget _buildTracklistSection(BuildContext context) {
    final members =
        context.watch<AlbumLinksViewModel?>()?.membersOf(
          _currentAlbum,
          _allAlbums(context),
        ) ??
        [_currentAlbum];
    return AlbumTracklist(
      key: ValueKey('tracklist-${_currentAlbum.id}'),
      editions: members,
      initial: _currentAlbum,
      favorites: _favoriteSongs(context),
    );
  }

  /// 즐겨찾은 곡 위치: 같은 곡 묶음 기준이라 다른 앨범에서 즐겨찾은 같은 곡도 별로 보인다
  /// 앨범·같은 곡 결정·같은 앨범 묶음·즐겨찾기가 그대로면 다시 묶지 않는다(빌드마다 전체 곡을 묶지 않게)
  (List<Object?>, Set<SongRef>)? _favoriteSongsCache;

  Set<SongRef> _favoriteSongs(BuildContext context) {
    final favorites = context.watch<FavoriteSongsViewModel?>();
    if (favorites == null || favorites.isEmpty) return const {};
    final albums = _allAlbums(context);
    final decisions =
        context.watch<SongDecisionsViewModel?>()?.decisions ?? const [];
    final links = context.watch<AlbumLinksViewModel?>();
    final inputs = [albums, decisions, links?.version, favorites.version];
    final cached = _favoriteSongsCache;
    if (cached != null && _sameObjects(cached.$1, inputs)) return cached.$2;
    final groups = groupSongs(
      albums,
      decisions: decisions,
      albumGroupOf: links?.linkIdOf,
    );
    final result = {
      for (final g in groups)
        if (favorites.isFavorite(g))
          for (final e in g.entries) e.ref,
    };
    _favoriteSongsCache = (inputs, result);
    return result;
  }

  static bool _sameObjects(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  Widget _buildSectionContainer(BuildContext context, {required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: child,
    );
  }

  Widget _buildInfoRow(String label, String value, {bool isLast = false}) {
    if (value.isEmpty) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 80,
              child: Text(
                label,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(value, style: textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }

  String get _primaryTitle {
    if (_currentAlbum.titleKr != null && _currentAlbum.titleKr!.isNotEmpty) {
      return _currentAlbum.titleKr!;
    }
    return _currentAlbum.title;
  }

  String? get _secondaryTitle {
    if (_currentAlbum.titleKr != null && _currentAlbum.titleKr!.isNotEmpty) {
      return _currentAlbum.title;
    }
    return null;
  }

  void _handleScroll() {
    if (!mounted || !_scrollController.hasClients) return;

    final collapseThreshold =
        _expandedAppBarHeight -
        kToolbarHeight -
        MediaQuery.paddingOf(context).top;
    final shouldCollapse = _scrollController.offset > collapseThreshold;
    // 본문 제목까지 바 아래로 지나간 뒤에만 앱 바 제목을 보인다
    final shouldHideHeaderTitle =
        _scrollController.offset > collapseThreshold + _headerTitleClearance;
    if (shouldHideHeaderTitle != _isHeaderTitleHidden) {
      setState(() => _isHeaderTitleHidden = shouldHideHeaderTitle);
    }

    if (shouldCollapse != _isAppBarCollapsed) {
      setState(() {
        _isAppBarCollapsed = shouldCollapse;
      });
    }
  }

  Widget _buildTopBarIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    required DetailAppBarStyle appBarStyle,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: appBarStyle.foregroundColor,
        backgroundColor: appBarStyle.actionBackgroundColor,
      ),
      icon: Icon(icon),
    );
  }

  // endregion

  // region 기능 메서드
  /// 커버를 풀스크린 뷰어로 연다. 핀치줌과 수직 드래그 닫기를 지원한다.
  bool get _hasCover {
    final path = _currentAlbum.imagePath;
    return path != null && fileExistsSync(path);
  }

  void _openCoverViewer() {
    if (!_hasCover) return;
    final path = _currentAlbum.imagePath!;
    HapticService.lightTap();
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        barrierDismissible: true,
        barrierLabel: '닫기',
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: _CoverViewer(
              imagePath: path,
              heroTag: 'album-cover-${_currentAlbum.id}',
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleWishlistStatus() async {
    final newAlbum = _currentAlbum.copyWith(
      isWishlist: !_currentAlbum.isWishlist,
    );
    try {
      await _repository.update(_currentAlbum.id, newAlbum);
      setState(() {
        _currentAlbum = newAlbum;
        _albumWasModified = true;
      });

      if (!mounted) return;
      final message = _currentAlbum.isWishlist
          ? '앨범을 위시리스트로 옮겼습니다.'
          : '앨범을 컬렉션으로 옮겼습니다.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ErrorSnackBar.show(context, '상태 변경에 실패했습니다.');
    }
  }

  Future<void> _editAlbum() async {
    await Navigator.push(
      context,
      AnimatedPageRoute(page: AddScreen(albumToEdit: _currentAlbum)),
    );
    // AddScreen은 자동 저장을 사용하고 뒤로 가기 시 특정 결과를 반환하지 않을 수 있으므로 항상 새로 고침.
    if (mounted) {
      _albumWasModified = true;
      final updatedAlbums = await _repository.getAll();
      setState(() {
        _currentAlbum = updatedAlbums.firstWhere(
          (album) => album.id == _currentAlbum.id,
          orElse: () => _currentAlbum,
        );
      });
    }
  }

  Future<void> _deleteAlbum() async {
    if (!mounted) return;
    final confirm = await ConfirmDialog.show(
      context,
      title: '앨범 삭제',
      content: '정말로 이 앨범을 삭제하시겠습니까?',
      confirmText: '삭제',
      isDestructive: true,
    );
    if (confirm == true && mounted) {
      // 화면이 pop된 뒤에도 스낵바가 살아있도록 루트 메신저를 미리 잡아둔다
      final messenger = ScaffoldMessenger.of(context);
      await deleteAlbumWithUndo(_repository, _currentAlbum, messenger);
      if (mounted) {
        Navigator.pop(context, true);
      }
    }
  }

  Future<void> _launchURL() async {
    if (_currentAlbum.linkUrl != null && _currentAlbum.linkUrl!.isNotEmpty) {
      try {
        final Uri url = Uri.parse(_currentAlbum.linkUrl!);
        if (!mounted) return;
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
          if (mounted) ErrorSnackBar.show(context, '링크를 열 수 없습니다.');
        }
      } catch (e) {
        if (mounted) ErrorSnackBar.show(context, '링크를 열 수 없습니다.');
      }
    }
  }

  // endregion
}

// region 풀스크린 커버 뷰어
class _CoverViewer extends StatefulWidget {
  final String imagePath;
  final String heroTag;

  const _CoverViewer({required this.imagePath, required this.heroTag});

  @override
  State<_CoverViewer> createState() => _CoverViewerState();
}

class _CoverViewerState extends State<_CoverViewer> {
  final TransformationController _transformController =
      TransformationController();
  bool _dragDismissEnabled = true;

  @override
  void initState() {
    super.initState();
    _transformController.addListener(_syncDismissState);
  }

  /// 수직 드래그 인식기는 InteractiveViewer보다 먼저 제스처를 가져가므로,
  /// 확대 상태에서는 꺼서 이미지 패닝이 동작하도록 한다.
  void _syncDismissState() {
    final enabled = _transformController.value.getMaxScaleOnAxis() <= 1.01;
    if (enabled != _dragDismissEnabled) {
      setState(() => _dragDismissEnabled = enabled);
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      // 이미지가 contain 레터박스보다 작거나 디코딩 전이어도 뷰어 전체에서 닫기가 동작해야 하므로 opaque로 한다.
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(context),
        onVerticalDragEnd: _dragDismissEnabled
            ? (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (velocity.abs() > 300) Navigator.pop(context);
              }
            : null,
        child: Center(
          child: Hero(
            tag: widget.heroTag,
            child: InteractiveViewer(
              transformationController: _transformController,
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.file(
                File(widget.imagePath),
                fit: BoxFit.contain,
                cacheWidth: 2048,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
// endregion

// endregion
