import 'dart:ui';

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
    this.collapsedTitle,
    this.selection,
    super.key,
    required this.viewModel,
    required this.repository,
  });

  final HomeViewModel viewModel;

  /// 큰 제목이 가려졌을 때 앱바 가운데 보일 작은 제목(없으면 비움)
  final String? collapsedTitle;
  final IAlbumRepository repository;

  /// 여러 장 선택 상태(없으면 선택 버튼을 숨긴다)
  final SelectionViewModel? selection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selection = this.selection;
    final isSelecting = selection?.isSelecting ?? false;

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: AppBar(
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
                    opacity: collapsedTitle == null ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Text(collapsedTitle ?? ''),
                  ),
          ),
          backgroundColor: theme.scaffoldBackgroundColor.withValues(
            alpha: 0.85,
          ),
          elevation: 0,
          actions: [
            // 선택 중에는 다른 작업을 숨겨 실수로 화면을 떠나지 않게 한다
            if (!isSelecting) ...[
              IconButton(
                icon: Icon(viewModel.isSearching ? Icons.close : Icons.search),
                onPressed: () {
                  HapticService.lightTap();
                  viewModel.toggleSearch();
                },
                tooltip: '검색',
              ),
              if (viewModel.viewMode != ViewMode.listPreview)
                IconButton(
                  icon: Icon(
                    viewModel.viewMode == ViewMode.grid2
                        ? Icons.grid_3x3_rounded
                        : viewModel.viewMode == ViewMode.grid3
                        ? Icons.people_alt_outlined
                        : Icons.view_list_rounded,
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
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () {
                  HapticService.lightTap();
                  navigateToAddScreen(context, viewModel.currentView);
                },
                tooltip: '앨범 추가',
              ),
              _buildMoreMenu(context, viewModel),
            ],
          ],
        ),
      ),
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
              leading: Icon(Icons.grid_view_outlined),
              title: Text('2열 그리드로 보기'),
            ),
          ),
        const PopupMenuItem(
          value: 'sort',
          child: ListTile(leading: Icon(Icons.sort), title: Text('정렬')),
        ),
        PopupMenuItem(
          value: 'reorder',
          child: ListTile(
            leading: const Icon(Icons.swap_horiz),
            title: Text(viewModel.isReorderMode ? '정렬 완료' : '순서 변경'),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'all_songs',
          child: ListTile(
            leading: Icon(Icons.queue_music),
            title: Text('모든 곡 목록'),
          ),
        ),
        const PopupMenuItem(
          value: 'settings',
          child: ListTile(
            leading: Icon(Icons.settings_outlined),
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
