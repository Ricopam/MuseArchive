import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/edition.dart';
import '../../models/album.dart';
import '../../screens/detail_screen.dart';
import '../../services/haptic_service.dart';
import '../../services/i_album_repository.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../animation_widgets.dart';
import '../common_widgets.dart';
import 'edition_widgets.dart';

// region 앨범 카드 위젯
class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album, this.isCompact = false});

  final Album album;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final viewModel = context.read<HomeViewModel>();
    // 재정렬 모드인 경우 ReorderableGridView가 사용할 수 있도록 사용자 지정 onLongPress를 비활성화합니다.
    final canShowMenu = !viewModel.isReorderMode;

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

    void openMenu() {
      HapticService.dragStart();
      showMoveAlbumSheet(context, album, viewModel);
    }

    final artistLabel = album.artists.join(', ');
    return Semantics(
      label: artistLabel.isEmpty
          ? '${album.title} 앨범'
          : '${album.title}, $artistLabel 앨범',
      button: true,
      // 스크린리더 활성화 액션이 실제 카드 제스처와 동일하게 동작하도록 연결한다
      onTap: openDetail,
      onLongPress: canShowMenu ? openMenu : null,
      child: ExcludeSemantics(
        child: _buildCard(
          context,
          viewModel,
          canShowMenu,
          openDetail,
          openMenu,
        ),
      ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    HomeViewModel viewModel,
    bool canShowMenu,
    VoidCallback onOpenDetail,
    VoidCallback onOpenMenu,
  ) {
    return TapScaleWrapper(
      enabled: canShowMenu,
      onTap: onOpenDetail,
      onLongPress: canShowMenu ? onOpenMenu : null,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)), // 기본 카드 반경
          side: editionBorder(context, album.editions),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildAlbumImage(),
            _buildGradientOverlay(),
            _buildAlbumInfo(context),
            _buildFormatBadge(isCompact),
          ],
        ),
      ),
    );
  }

  static void showMoveAlbumSheet(
    BuildContext context,
    Album album,
    HomeViewModel viewModel,
  ) {
    final isWishlist = album.isWishlist;
    final theme = Theme.of(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (builderContext) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: Container(
            decoration: BoxDecoration(
              color: theme.cardColor.withValues(alpha: 0.85),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: SafeArea(
              child: Wrap(
                children: <Widget>[
                  // 시트 배경이 투명해 기본 showDragHandle이 카드 밖에
                  // 뜨므로, 카드 안쪽에 핸들을 직접 그린다
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(top: 10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.4,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      album.title,
                      style: theme.textTheme.titleLarge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      isWishlist
                          ? Icons.collections_bookmark_outlined
                          : Icons.favorite_border,
                    ),
                    title: Text(isWishlist ? '컬렉션으로 이동' : '위시리스트로 이동'),
                    onTap: () async {
                      HapticService.selection();
                      Navigator.pop(builderContext);
                      await viewModel.toggleWishlistStatus(album.id);

                      if (context.mounted) {
                        final message = isWishlist
                            ? '앨범을 컬렉션으로 옮겼습니다.'
                            : '앨범을 위시리스트로 옮겼습니다.';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(message),
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24.0),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.delete_outline,
                      color: Colors.red,
                    ),
                    title: const Text(
                      '앨범 삭제',
                      style: TextStyle(color: Colors.red),
                    ),
                    onTap: () async {
                      HapticService.warning();
                      Navigator.pop(builderContext);
                      final confirm = await ConfirmDialog.show(
                        context,
                        title: '앨범 삭제',
                        content: '정말로 이 앨범을 삭제하시겠습니까?',
                        confirmText: '삭제',
                        isDestructive: true,
                      );
                      if (!confirm || !context.mounted) return;
                      await deleteAlbumWithUndo(
                        context.read<IAlbumRepository>(),
                        album,
                        ScaffoldMessenger.of(context),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.cancel_outlined),
                    title: const Text('취소'),
                    onTap: () => Navigator.pop(builderContext),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
          : Container(
              color: const Color(0xFF1E1E2C),
              child: const Center(
                child: Icon(
                  Icons.album,
                  size: 50,
                  color: Color(0xFFD4AF37),
                ), // 메탈릭 골드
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
    if (album.formats.isEmpty) return const SizedBox.shrink();
    return Positioned(
      top: isCompact ? 4 : 8,
      left: isCompact ? 4 : 8,
      child: AlbumFormatBadges(formats: album.formats, isCompact: isCompact),
    );
  }
}
// endregion
