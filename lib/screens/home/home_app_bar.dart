import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/haptic_service.dart';
import '../../services/i_album_repository.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../viewmodels/selection_viewmodel.dart';
import '../../widgets/animation_widgets.dart';
import '../settings_screen.dart';
import 'home_navigation.dart';

// region 앱바 위젯
class HomeAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HomeAppBar({
    this.title,
    this.selection,
    super.key,
    required this.viewModel,
    required this.repository,
  });

  final HomeViewModel viewModel;

  /// 앱바 가운데 제목(보관함·위시리스트)
  final String? title;
  final IAlbumRepository repository;

  /// 여러 장 선택 상태(없으면 선택 버튼을 숨긴다)
  final SelectionViewModel? selection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selection = this.selection;
    final isSelecting = selection?.isSelecting ?? false;

    // 앱바는 불투명 바탕(Android 앱바 관례, 흐림 효과의 스크롤 래스터 비용 제거)
    return AppBar(
      leadingWidth: 72,
      leading: selection == null || viewModel.isSearching
          ? null
          : isSelecting
          ? IconButton(
              key: const ValueKey('home-select-cancel'),
              icon: const Icon(CupertinoIcons.xmark),
              tooltip: '선택 취소',
              onPressed: selection.end,
            )
          : TextButton(
              key: const ValueKey('home-select'),
              onPressed: () {
                HapticService.lightTap();
                selection.begin();
              },
              child: const Text('선택'),
            ),
      title: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: isSelecting
            ? Text(
                '${selection!.count}장 선택',
                key: const ValueKey('select-title'),
              )
            : viewModel.isSearching
            ? CupertinoSearchTextField(
                key: const ValueKey('search-field'),
                controller: viewModel.searchController,
                autofocus: true,
                onChanged: viewModel.setSearchQuery,
                onSubmitted: viewModel.recordSearch,
                style: TextStyle(color: theme.colorScheme.onSurface),
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              )
            : AnimatedOpacity(
                key: const ValueKey('app-title'),
                opacity: title == null ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: Semantics(
                  header: true,
                  headingLevel: 1,
                  child: Text(title ?? ''),
                ),
              ),
      ),
      backgroundColor: theme.scaffoldBackgroundColor,
      elevation: 0,
      actions: [
        // 선택 중에는 다른 작업을 숨겨 실수로 화면을 떠나지 않게 한다
        if (!isSelecting) ...[
          IconButton(
            icon: Icon(
              viewModel.isSearching
                  ? CupertinoIcons.xmark
                  : CupertinoIcons.search,
            ),
            onPressed: () {
              HapticService.lightTap();
              viewModel.toggleSearch();
            },
            tooltip: viewModel.isSearching ? '검색 닫기' : '검색',
          ),
          if (viewModel.viewMode != ViewMode.listPreview)
            IconButton(
              icon: Icon(
                viewModel.viewMode == ViewMode.grid2
                    ? CupertinoIcons.square_grid_3x2
                    : viewModel.viewMode == ViewMode.grid3
                    ? CupertinoIcons.person_2
                    : CupertinoIcons.list_bullet,
              ),
              onPressed: () {
                HapticService.toggle();
                viewModel.toggleViewMode();
              },
              tooltip: viewModel.viewMode == ViewMode.grid2
                  ? '3열 그리드로 보기'
                  : viewModel.viewMode == ViewMode.grid3
                  ? '아티스트 목록으로 보기'
                  : '목록과 미리보기로 보기',
            ),
          IconButton(
            icon: const Icon(CupertinoIcons.plus_circle),
            onPressed: () {
              HapticService.lightTap();
              navigateToAddScreen(context, viewModel.currentView);
            },
            tooltip: '앨범 추가',
          ),
          _buildMoreMenu(context, viewModel),
        ],
      ],
    );
  }

  Widget _buildMoreMenu(BuildContext context, HomeViewModel viewModel) {
    return PopupMenuButton<String>(
      onSelected: (value) {
        HapticService.selection();
        switch (value) {
          case 'sort':
            showSortOptions(context, viewModel);
            break;
          case 'view':
            viewModel.toggleViewMode();
            break;
          case 'reorder':
            viewModel.toggleReorderMode();
            break;
          case 'all_songs':
            navigateToAllSongs(context, repository);
            break;
          case 'settings':
            Navigator.push(
              context,
              AnimatedPageRoute(page: const SettingsScreen()),
            );
            break;
        }
      },
      itemBuilder: (context) => [
        if (viewModel.viewMode == ViewMode.listPreview)
          const PopupMenuItem(
            value: 'view',
            child: ListTile(
              leading: Icon(CupertinoIcons.square_grid_2x2),
              title: Text('2열 그리드로 보기'),
            ),
          ),
        const PopupMenuItem(
          value: 'sort',
          child: ListTile(
            leading: Icon(CupertinoIcons.arrow_up_arrow_down),
            title: Text('정렬'),
          ),
        ),
        PopupMenuItem(
          value: 'reorder',
          child: ListTile(
            leading: const Icon(CupertinoIcons.arrow_right_arrow_left),
            title: Text(viewModel.isReorderMode ? '정렬 완료' : '순서 변경'),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'all_songs',
          child: ListTile(
            leading: Icon(CupertinoIcons.music_note_list),
            title: Text('모든 곡 목록'),
          ),
        ),
        const PopupMenuItem(
          value: 'settings',
          child: ListTile(
            leading: Icon(CupertinoIcons.gear),
            title: Text('설정'),
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
// endregion
