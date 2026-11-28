import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';
import '../utils/file_utils.dart';
import '../viewmodels/home_viewmodel.dart';
import '../widgets/common_widgets.dart';
import '../widgets/animation_widgets.dart';
import '../services/haptic_service.dart';
import '../widgets/album/album_card.dart';
import '../widgets/album/album_preview.dart';
import 'home/home_app_bar.dart';
import 'home/home_navigation.dart';
import 'artist_detail_screen.dart';
import '../services/i_album_repository.dart';

// region 홈 화면 메인
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late PageController _pageController;
  final Map<AlbumView, String> _selectedAlbumIds = {};

  // region 라이프사이클
  @override
  void initState() {
    super.initState();
    final viewModel = context.read<HomeViewModel>();
    // viewModel의 현재 인덱스로 페이지 컨트롤러 초기화
    int initialPage = viewModel.currentView == AlbumView.collection ? 0 : 1;
    _pageController = PageController(initialPage: initialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }
  // endregion

  // region 이벤트 핸들러
  void _onPageChanged(int index) {
    final viewModel = context.read<HomeViewModel>();
    if (index == 0) {
      if (viewModel.currentView != AlbumView.collection) {
        viewModel.setView(AlbumView.collection);
      }
    } else {
      if (viewModel.currentView != AlbumView.wishlist) {
        viewModel.setView(AlbumView.wishlist);
      }
    }
  }

  void _onSegmentChanged(AlbumView? value) {
    if (value != null) {
      HapticService.toggle();
      final viewModel = context.read<HomeViewModel>();
      viewModel.setView(value);
      _pageController.animateToPage(
        value == AlbumView.collection ? 0 : 1,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<HomeViewModel>();
    final repository = context.read<IAlbumRepository>();
    final theme = Theme.of(context);

    // 외부 변경이 발생하면 PageController 동기화 (하지만 엄밀히 말하면 VM이 이제 onSegmentChanged를 통해 이를 구동함)
    // 하지만 세그먼트가 아닌 VM 변경 뷰라면(이 설정에서는 거의 없지만 가능함), 애니메이션을 적용하고 싶을 수 있습니다.
    // 현재로서는 루프를 피하기 위해 _onSegmentChanged가 애니메이션을 주도하도록 하는 것이 더 안전합니다.

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: HomeAppBar(viewModel: viewModel, repository: repository),
      bottomNavigationBar:
          viewModel.viewMode == ViewMode.listPreview &&
              !viewModel.isSearching &&
              !viewModel.isReorderMode
          ? _buildBottomDock(context, viewModel, repository)
          : null,
      body: LoadingOverlay(
        // 재로드 시 블로킹 오버레이가 깜빡이지 않도록 최초 로드에만 표시한다
        isLoading: viewModel.isLoading && !viewModel.hasAlbums,
        child: Column(
          children: [
            SizedBox(
              height: MediaQuery.of(context).padding.top + kToolbarHeight + 8,
            ),
            if (viewModel.viewMode != ViewMode.listPreview ||
                viewModel.isReorderMode) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildSegment(theme, viewModel.currentView, 'global'),
              ),
              const SizedBox(height: 8),
            ],
            // 검색창이 비어 있을 때 최근 검색어를 칩으로 노출한다
            if (viewModel.isSearching &&
                viewModel.searchQuery.isEmpty &&
                viewModel.recentSearches.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '최근 검색',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      for (final term in viewModel.recentSearches)
                        InputChip(
                          label: Text(term),
                          onPressed: () => viewModel.applyRecentSearch(term),
                          onDeleted: () => viewModel.removeRecentSearch(term),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: _onPageChanged,
                children: [
                  _buildContent(
                    context,
                    viewModel,
                    repository,
                    AlbumView.collection,
                  ),
                  _buildContent(
                    context,
                    viewModel,
                    repository,
                    AlbumView.wishlist,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegment(ThemeData theme, AlbumView view, String key) {
    return SizedBox(
      width: double.infinity,
      child: CupertinoSlidingSegmentedControl<AlbumView>(
        key: ValueKey('home-segment-$key'),
        groupValue: view,
        onValueChanged: _onSegmentChanged,
        thumbColor: theme.colorScheme.surface,
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        children: const {
          AlbumView.collection: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text('컬렉션'),
          ),
          AlbumView.wishlist: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text('위시리스트'),
          ),
        },
      ),
    );
  }

  Widget _buildBottomDock(
    BuildContext context,
    HomeViewModel viewModel,
    IAlbumRepository repository,
  ) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
        child: Material(
          key: const ValueKey('home-bottom-dock'),
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: theme.colorScheme.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              _HomeDockAction(
                key: const ValueKey('home-dock-collection'),
                label: '보관함',
                icon: Icons.grid_view_outlined,
                selected: viewModel.currentView == AlbumView.collection,
                onTap: () => _onSegmentChanged(AlbumView.collection),
              ),
              _HomeDockAction(
                key: const ValueKey('home-dock-wishlist'),
                label: '위시리스트',
                icon: Icons.favorite_border,
                selected: viewModel.currentView == AlbumView.wishlist,
                onTap: () => _onSegmentChanged(AlbumView.wishlist),
              ),
              _HomeDockAction(
                key: const ValueKey('home-dock-all-songs'),
                label: '모든 곡',
                icon: Icons.music_note_outlined,
                selected: false,
                onTap: () => navigateToAllSongs(context, repository),
              ),
            ],
          ),
        ),
      ),
    );
  }
  // endregion

  // endregion

  // region UI 빌더
  Widget _buildContent(
    BuildContext context,
    HomeViewModel viewModel,
    IAlbumRepository repository,
    AlbumView view,
  ) {
    switch (viewModel.viewMode) {
      case ViewMode.listPreview:
        if (viewModel.isReorderMode) {
          return _buildAlbumGrid(context, viewModel, view, isCompact: false);
        }
        return _buildListPreview(context, viewModel, view);
      case ViewMode.artists:
        return _buildArtistList(context, viewModel, repository, view);
      case ViewMode.grid3:
        return _buildAlbumGrid(context, viewModel, view, isCompact: true);
      case ViewMode.grid2:
        return _buildAlbumGrid(context, viewModel, view, isCompact: false);
    }
  }

  Widget _buildListPreview(
    BuildContext context,
    HomeViewModel viewModel,
    AlbumView view,
  ) {
    final albums = viewModel.getAlbumsForView(view);
    final selectedId = _selectedAlbumIds[view];
    final selected = albums.isEmpty
        ? null
        : albums.firstWhere(
            (album) => album.id == selectedId,
            orElse: () => albums.first,
          );
    final others = albums.where((album) => album.id != selected?.id).toList();
    final theme = Theme.of(context);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('앨범 목록', style: theme.textTheme.displayLarge),
        const SizedBox(height: 10),
        _buildSegment(theme, view, view.name),
        Row(
          children: [
            Expanded(
              child: Text(
                '${albums.length}장 · ${sortOptionText(viewModel.sortOption)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            TextButton(
              onPressed: () => showSortOptions(context, viewModel),
              child: const Text('정렬'),
            ),
          ],
        ),
        if (selected != null) ...[
          AnimatedSwitcher(
            duration: reduceMotionEnabled
                ? Duration.zero
                : const Duration(milliseconds: 140),
            switchInCurve: Curves.easeOut,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.965, end: 1).animate(animation),
                child: child,
              ),
            ),
            child: AlbumPreviewCard(
              key: ValueKey('album-preview-${selected.id}'),
              album: selected,
            ),
          ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text('다른 앨범', style: theme.textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => navigateToAllSongs(
                    context,
                    context.read<IAlbumRepository>(),
                  ),
                  child: const Text('모든 곡'),
                ),
              ],
            ),
          ],
        ],
      ],
    );

    if (albums.isEmpty) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: header,
          ),
          Expanded(
            child: _buildAlbumGrid(context, viewModel, view, isCompact: false),
          ),
        ],
      );
    }

    return ListView.builder(
      key: PageStorageKey('home-preview-${view.name}'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      itemCount: others.length + 1,
      itemBuilder: (context, index) {
        if (index > 0) {
          final album = others[index - 1];
          return AlbumPreviewRow(
            key: ValueKey('album-row-${album.id}'),
            album: album,
            onSelect: () => setState(() => _selectedAlbumIds[view] = album.id),
          );
        }
        return header;
      },
    );
  }

  Widget _buildArtistList(
    BuildContext context,
    HomeViewModel viewModel,
    IAlbumRepository repository,
    AlbumView view,
  ) {
    // 현재 뷰에 맞는 아티스트 리스트 가져오기 (HomeViewModel에서 로직 처리됨)
    // 하지만 HomeViewModel.getArtistsForCurrentView()는 현재 *활성화된* 뷰 기준입니다.
    // PageView이므로 각 페이지별로 데이터를 따로 처리해야 합니다.
    // HomeViewModel에 'view' 파라미터를 받는 메서드가 있으면 좋겠지만,
    // 일단 현재 구조상 PageView 전환 시 setView가 호출되므로 currentView를 의존해도 됩니다.
    // 다만, 드래그 중에는 두 페이지가 동시에 보일 수 있어 비효율적일 수 있습니다.
    // 정확성을 위해 viewModel.getAlbumsForView(view)를 사용하여 직접 추출합니다.

    final albums = viewModel.getAlbumsForView(view);
    final uniqueNames = albums.map((a) => a.artist).toSet().toList();
    uniqueNames.sort(
      (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
    ); // 이름순 정렬

    if (uniqueNames.isEmpty && !viewModel.isLoading) {
      // 검색 중이면 "없음"과 "결과 없음"을 구분해 안내한다
      if (viewModel.searchQuery.isNotEmpty) {
        return EmptyState(
          icon: Icons.search_off,
          message: '\'${viewModel.searchQuery}\'에 대한 검색 결과가 없습니다.',
        );
      }
      return EmptyState(
        icon: Icons.person_off_outlined,
        message: '등록된 아티스트가 없습니다.\n앨범을 추가하면 아티스트가 여기에 표시됩니다.',
        onAction: () => navigateToAddScreen(context, view),
        actionLabel: '앨범 추가하기',
      );
    }

    return EntryAnimationLimiter(
      key: const ValueKey('artists'),
      child: ListView.separated(
        // 뷰 전환·화면 복귀 시 스크롤 위치를 복원한다
        key: PageStorageKey('home-artists-${view.name}'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: uniqueNames.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          indent: 60,
          color: Colors.grey.withValues(alpha: 0.2),
        ),
        itemBuilder: (context, index) {
          final artistName = uniqueNames[index];
          // 앨범 수 계산
          final albumCount = albums.where((a) => a.artist == artistName).length;

          // 아티스트 정보를 Repository에서 조회 (이미지 확인용)
          final artist = repository.getArtistByName(artistName);

          return FadeSlideIn.staggered(
            index: index,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              leading: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipOval(
                  child:
                      artist?.imagePath != null &&
                          fileExistsSync(artist!.imagePath!)
                      ? Image.file(
                          File(artist.imagePath!),
                          fit: BoxFit.cover,
                          cacheWidth: 150,
                        )
                      : Container(
                          color: Colors.grey[300],
                          child: const Icon(Icons.person, color: Colors.white),
                        ),
                ),
              ),
              title: Text(
                artistName,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              subtitle: Text(
                '앨범 $albumCount장',
                style: TextStyle(
                  color: Theme.of(
                    context,
                  ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
                  fontSize: 13,
                ),
              ),
              trailing: const Icon(
                Icons.chevron_right,
                color: Colors.grey,
                size: 20,
              ),
              onTap: () {
                HapticService.lightTap();
                Navigator.push(
                  context,
                  AnimatedPageRoute(
                    page: ArtistDetailScreen(artistName: artistName),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildAlbumGrid(
    BuildContext context,
    HomeViewModel viewModel,
    AlbumView view, {
    required bool isCompact,
  }) {
    final albums = viewModel.getAlbumsForView(view);

    // 토글은 "편하게/촘촘하게"를 고르고, 실제 열 수는 카드 최소 너비 기준으로
    // 화면 폭에 맞춘다. 폰(~400px)은 기존과 같이 2열/3열이 된다.
    final width = MediaQuery.sizeOf(context).width;
    final minTileWidth = isCompact ? 120.0 : 170.0;
    var crossAxisCount = (width / minTileWidth).floor();
    final minCount = isCompact ? 3 : 2;
    if (crossAxisCount < minCount) crossAxisCount = minCount;

    if (albums.isEmpty && !viewModel.isLoading) {
      if (viewModel.searchQuery.isNotEmpty) {
        return EmptyState(
          icon: Icons.search_off,
          message: '\'${viewModel.searchQuery}\'에 대한 검색 결과가 없습니다.',
        );
      }
      return EmptyState(
        icon: view == AlbumView.collection
            ? Icons.music_note_outlined
            : Icons.favorite_border,
        message: view == AlbumView.collection
            ? '아직 저장된 앨범이 없습니다.\n첫 앨범을 추가해 컬렉션을 시작해보세요.'
            : '위시리스트가 비었습니다.\n나중에 사고 싶은 앨범을 담아보세요.',
        onAction: () => navigateToAddScreen(context, view),
        actionLabel: '앨범 추가하기',
      );
    }

    if (viewModel.isReorderMode) {
      // ReorderableGridView에는 빌더 또는 개수가 필요합니다.
      // 효율성을 위해 빌더를 사용합니다.
      // 참고: reorderable_grid_view 패키지의 API:
      // ReorderableGridView.builder(itemCount: ..., onReorder: ..., itemBuilder: ...)
      return ReorderableGridView.builder(
        key: PageStorageKey('home-grid-${view.name}'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: isCompact ? 12 : 16,
          mainAxisSpacing: isCompact ? 12 : 16,
          childAspectRatio: 0.75,
        ),
        itemCount: albums.length,
        onReorder: (oldIndex, newIndex) {
          viewModel.reorderInView(oldIndex, newIndex, view);
        },
        itemBuilder: (context, index) {
          final album = albums[index];
          // 키는 재정렬에 중요합니다.
          return KeyedSubtree(
            key: ValueKey(album.id),
            child: AlbumCard(album: album, isCompact: isCompact),
          );
        },
      );
    }

    return EntryAnimationLimiter(
      key: ValueKey('grid$crossAxisCount'),
      child: GridView.builder(
        // 뷰 전환·화면 복귀 시 스크롤 위치를 복원한다
        key: PageStorageKey('home-grid-${view.name}'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: isCompact ? 12 : 16,
          mainAxisSpacing: isCompact ? 12 : 16,
          childAspectRatio: 0.75,
        ),
        itemCount: albums.length,
        itemBuilder: (context, index) {
          final album = albums[index];
          return FadeSlideIn.staggered(
            index: index,
            child: AlbumCard(album: album, isCompact: isCompact),
          );
        },
      ),
    );
  }
}
// endregion

class _HomeDockAction extends StatelessWidget {
  const _HomeDockAction({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        label: '$label 탭',
        selected: selected,
        button: true,
        onTap: onTap,
        child: ExcludeSemantics(
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 68),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 21, color: color),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
