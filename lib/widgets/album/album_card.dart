import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/edition.dart';
import '../../models/album.dart';
import '../../screens/detail_screen.dart';
import '../../services/haptic_service.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../animation_widgets.dart';
import '../common_widgets.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/selection_viewmodel.dart';
import 'album_menu_sheet.dart';
import 'edition_widgets.dart';

// region 앨범 카드 위젯
class AlbumCard extends StatelessWidget {
  const AlbumCard({
    super.key,
    required this.album,
    this.isCompact = false,
    this.menuActions = const [],
    this.stackSummary,
  });

  final Album album;
  final bool isCompact;

  /// 화면마다 길게 누르기 메뉴에 더할 항목
  final List<AlbumMenuAction> menuActions;

  /// 같은 앨범 여러 판을 카드 한 장으로 보일 때의 요약(예: 'CD·LP 2장')
  final String? stackSummary;

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<HomeViewModel>();
    final selection = context.watch<SelectionViewModel?>();
    final isSelecting = selection?.isSelecting ?? false;
    final isSelected = selection?.isSelected(album.id) ?? false;
    // 재정렬 모드인 경우 ReorderableGridView가 사용할 수 있도록 사용자 지정 onLongPress를 비활성화합니다.
    // 선택 중에는 누르면 고르기만 하고 메뉴는 열지 않는다.
    final canShowMenu = !viewModel.isReorderMode && !isSelecting;

    void toggleSelection() {
      HapticService.selection();
      selection?.toggle(album.id);
    }

    void openDetail() async {
      HapticService.lightTap();
      final result = await Navigator.push(
        context,
        AnimatedPageRoute(page: DetailScreen(album: album)),
      );
      if (result == true) {
        viewModel.loadAlbums();
      }
    }

    void openMenu() => showAlbumMenu(context, album, extraActions: menuActions);

    final artistLabel = album.artists.join(', ');
    return Semantics(
      label: [
        artistLabel.isEmpty
            ? '${album.title} 앨범'
            : '${album.title}, $artistLabel 앨범',
        if (stackSummary != null) '같은 앨범 $stackSummary',
      ].join(', '),
      button: true,
      selected: isSelecting ? isSelected : null,
      // 스크린리더 활성화 액션이 실제 카드 제스처와 동일하게 동작하도록 연결한다
      onTap: isSelecting ? toggleSelection : openDetail,
      onLongPress: canShowMenu ? openMenu : null,
      child: ExcludeSemantics(
        child: _buildCard(
          context,
          viewModel,
          canShowMenu,
          isSelecting ? toggleSelection : openDetail,
          openMenu,
          selectionMark: isSelecting
              ? _SelectionMark(selected: isSelected)
              : null,
        ),
      ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    HomeViewModel viewModel,
    bool canShowMenu,
    VoidCallback onOpenDetail,
    VoidCallback onOpenMenu, {
    Widget? selectionMark,
  }) {
    return TapScaleWrapper(
      enabled: canShowMenu || selectionMark != null,
      onTap: onOpenDetail,
      onLongPress: canShowMenu ? onOpenMenu : null,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppRadius.medium),
          ),
          side: editionBorder(context, album.editions),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildAlbumImage(),
            _buildGradientOverlay(),
            _buildAlbumInfo(context),
            _buildFormatBadge(isCompact),
            ?selectionMark,
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumImage() {
    return Hero(
      tag: 'album-cover-${album.id}',
      child: (album.imagePath != null && fileExistsSync(album.imagePath!))
          ? Image.file(
              File(album.imagePath!),
              fit: BoxFit.cover,
              cacheWidth: 600,
            )
          : Builder(
              builder: (context) => ColoredBox(
                color: context.tokens.line,
                child: Center(
                  child: Icon(
                    CupertinoIcons.music_albums,
                    size: 50,
                    color: context.tokens.text2,
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildGradientOverlay() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black87],
          stops: [0.6, 1.0],
        ),
      ),
    );
  }

  Widget _buildAlbumInfo(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Positioned(
      bottom: isCompact ? 4 : 8,
      left: isCompact ? 4 : 8,
      right: isCompact ? 4 : 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            album.title,
            style: (isCompact ? textTheme.labelSmall : textTheme.titleMedium)
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
            maxLines: isCompact ? 1 : 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            // 판 종류는 색만으로 구분하지 않고 글자로도 보인다
            [
              album.artists.join(', '),
              if (!isCompact && album.editions.isNotEmpty)
                Edition.describe(album.editions),
            ].join(' · '),
            style: (isCompact ? textTheme.labelSmall : textTheme.bodyMedium)
                ?.copyWith(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: isCompact ? 9 : null,
                ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildFormatBadge(bool isCompact) {
    final summary = stackSummary;
    if (summary != null) {
      // 묶인 판은 포맷 배지 대신 판 구성 요약을 보인다
      return Positioned(
        top: isCompact ? 4 : 8,
        left: isCompact ? 4 : 8,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(
              summary,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }
    if (album.formats.isEmpty) return const SizedBox.shrink();
    return Positioned(
      top: isCompact ? 4 : 8,
      left: isCompact ? 4 : 8,
      child: AlbumFormatBadges(formats: album.formats, isCompact: isCompact),
    );
  }
}
// endregion

/// 선택 모드에서 카드 오른쪽 위에 보이는 고름 표시(색 + 체크 모양으로 구분)
class _SelectionMark extends StatelessWidget {
  const _SelectionMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Positioned(
      top: 8,
      right: 8,
      child: AnimatedContainer(
        duration: AppMotion.of(context),
        curve: AppMotion.curve,
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? t.brand : Colors.black.withValues(alpha: 0.25),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: selected
            ? const Icon(
                CupertinoIcons.checkmark,
                size: 18,
                color: Colors.white,
              )
            : null,
      ),
    );
  }
}
