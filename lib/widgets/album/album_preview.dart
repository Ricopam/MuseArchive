import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/album.dart';
import '../../screens/detail_screen.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../animation_widgets.dart';
import 'album_menu_sheet.dart';
import 'edition_widgets.dart';

/// 앨범 상세를 연다. 상세에서 고치거나 지웠으면 목록을 다시 불러온다.
/// (상세가 열리면 그 앨범이 '최근에 본 앨범'이 된다 — DetailScreen)
Future<void> openAlbumDetail(BuildContext context, Album album) async {
  HapticService.lightTap();
  final viewModel = context.read<HomeViewModel>();
  final result = await Navigator.push(
    context,
    AnimatedPageRoute(page: DetailScreen(album: album)),
  );
  if (result == true) await viewModel.loadAlbums();
}

/// 보관함 맨 위 '최근에 본 앨범' 카드(마지막으로 연 앨범, 없으면 정렬상 첫 앨범)
class AlbumPreviewCard extends StatelessWidget {
  const AlbumPreviewCard({super.key, required this.album});

  final Album album;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    void openDetail() => openAlbumDetail(context, album);
    void openMenu() => showAlbumMenu(context, album);

    final subtitle = album.releaseDateString.isEmpty
        ? album.artist
        : '${album.artist} · ${album.releaseDateString}';
    // 한 덩어리로 한 번만 읽고(안쪽 글자·제스처는 제외), 옆의 '최근에 본 앨범'·장수 글자를 흡수하지 않는다
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '${album.title}, $subtitle 앨범 열기',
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
            borderRadius: BorderRadius.circular(AppRadius.medium),
            side: BorderSide(color: theme.colorScheme.outline),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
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
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_forward,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 보관함 목록 한 줄: 누르면 바로 앨범 상세, 길게 누르면 메뉴
class AlbumPreviewRow extends StatelessWidget {
  const AlbumPreviewRow({super.key, required this.album, this.stackSummary});

  final Album album;

  /// 같은 앨범으로 묶인 판 요약(예: 'CD·LP 2장')
  final String? stackSummary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    void open() => openAlbumDetail(context, album);
    void openMenu() => showAlbumMenu(context, album);

    final subtitle = stackSummary == null
        ? album.artist
        : '${album.artist} · $stackSummary';
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '${album.title}, $subtitle 앨범 열기',
      button: true,
      onTap: open,
      onLongPress: openMenu,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: theme.colorScheme.outline)),
        ),
        child: TapScaleWrapper(
          onTap: open,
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
                        subtitle,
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
                  CupertinoIcons.chevron_forward,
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

/// 보관함 목록·최근 카드 커버. 판 종류 테두리는 커버 안쪽에 겹쳐 그려 크기를 바꾸지 않는다(시안 edition-*::after).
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
    final t = context.tokens;
    const radius = BorderRadius.all(Radius.circular(AppRadius.small));
    Widget cover = ClipRRect(
      borderRadius: radius,
      child: SizedBox.square(
        dimension: size,
        child: album.imagePath != null && fileExistsSync(album.imagePath!)
            ? Image.file(
                File(album.imagePath!),
                fit: BoxFit.cover,
                cacheWidth: 400,
              )
            : ColoredBox(
                color: t.line,
                child: Icon(
                  CupertinoIcons.music_albums,
                  color: t.text2,
                  size: size * 0.42,
                ),
              ),
      ),
    );
    // 상세 화면 Hero에는 테두리가 없으므로, 테두리는 Hero 밖에 두어 전환 중 깜빡이지 않게 한다
    if (hero) cover = Hero(tag: 'album-cover-${album.id}', child: cover);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.fromBorderSide(
          editionBorder(context, album.editions, width: size >= 48 ? 2 : 1.5),
        ),
      ),
      child: cover,
    );
  }
}
