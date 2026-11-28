import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/album.dart';
import '../../screens/detail_screen.dart';
import '../../services/haptic_service.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../animation_widgets.dart';
import 'album_menu_sheet.dart';

class AlbumPreviewCard extends StatelessWidget {
  const AlbumPreviewCard({super.key, required this.album});

  final Album album;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewModel = context.read<HomeViewModel>();

    void openDetail() async {
      HapticService.lightTap();
      final result = await Navigator.push(
        context,
        AnimatedPageRoute(page: DetailScreen(album: album)),
      );
      if (result == true) viewModel.loadAlbums();
    }

    void openMenu() => showAlbumMenu(context, album);

    return Semantics(
      label: '${album.title}, ${album.artist} 앨범 미리보기',
      button: true,
      onTap: openDetail,
      onLongPress: openMenu,
      child: TapScaleWrapper(
        onTap: openDetail,
        onLongPress: openMenu,
        child: Card(
          margin: EdgeInsets.zero,
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: theme.colorScheme.outline),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AlbumPreviewCover(album: album, size: 105, hero: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        album.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        album.releaseDateString.isEmpty
                            ? album.artist
                            : '${album.artist} · ${album.releaseDateString}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: openDetail,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        child: const Text('상세 보기'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AlbumPreviewRow extends StatelessWidget {
  const AlbumPreviewRow({
    super.key,
    required this.album,
    required this.onSelect,
    this.stackSummary,
  });

  final Album album;
  final VoidCallback onSelect;

  /// 같은 앨범으로 묶인 판 요약(예: 'CD·LP 2장')
  final String? stackSummary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    void select() {
      HapticService.selection();
      onSelect();
    }

    void openMenu() => showAlbumMenu(context, album);

    return Semantics(
      label: '${album.title}, ${album.artist} 앨범 미리보기 선택',
      button: true,
      onTap: select,
      onLongPress: openMenu,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: theme.colorScheme.outline)),
        ),
        child: TapScaleWrapper(
          onTap: select,
          onLongPress: openMenu,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                AlbumPreviewCover(album: album, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        album.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        stackSummary == null
                            ? album.artist
                            : '${album.artist} · $stackSummary',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right,
                  color: theme.colorScheme.onSurfaceVariant,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AlbumPreviewCover extends StatelessWidget {
  const AlbumPreviewCover({
    super.key,
    required this.album,
    required this.size,
    this.hero = false,
  });

  final Album album;
  final double size;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget cover = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox.square(
        dimension: size,
        child: album.imagePath != null && fileExistsSync(album.imagePath!)
            ? Image.file(
                File(album.imagePath!),
                fit: BoxFit.cover,
                cacheWidth: 400,
              )
            : ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: Icon(
                  Icons.album_outlined,
                  color: scheme.primary,
                  size: size * 0.42,
                ),
              ),
      ),
    );
    if (hero) cover = Hero(tag: 'album-cover-${album.id}', child: cover);
    return cover;
  }
}
