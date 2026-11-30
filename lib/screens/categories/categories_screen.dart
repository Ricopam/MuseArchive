import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/category.dart';
import '../../models/album.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/artists_viewmodel.dart';
import '../../viewmodels/folders_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/large_title_scaffold.dart';
import '../artists/artist_detail_screen.dart';
import '../artists/artists_screen.dart';
import 'category_detail_screen.dart';
import 'folder_sheets.dart';

/// 카테고리 탭: 포맷 묶음 · 내 폴더 · 다른 기준으로 묶기(PRD 4.2)
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  /// 포맷 외에 목록으로 들어가는 기준
  static const otherAxes = [
    CategoryAxis.genre,
    CategoryAxis.style,
    CategoryAxis.recordLabel,
    CategoryAxis.year,
    CategoryAxis.edition,
  ];

  @override
  Widget build(BuildContext context) {
    final albums = context
        .watch<HomeViewModel>()
        .allAlbums
        .where((a) => !a.isWishlist)
        .toList();
    final folders = context.watch<FoldersViewModel>().folders;
    final artists = context.watch<ArtistsViewModel>().all;
    final formatGroups = groupAlbums(albums, CategoryAxis.format);

    return LargeTitleScaffold(
      title: '카테고리',
      lead:
          '${albums.length}장 · 포맷 ${formatGroups.where((g) => g.name != unknownGroupName).length}가지 · 내 폴더 ${folders.length}개 · 아티스트 ${artists.length}명',
      children: [
        SectionBlock(
          title: '포맷',
          child: formatGroups.isEmpty
              ? const _EmptyHint('앨범을 추가하면 포맷별로 자동으로 묶여요')
              : _FormatGrid(groups: formatGroups),
        ),
        SectionBlock(
          title: '내 폴더',
          // 가로 목록은 높이를 정해야 해서, 글자 확대만큼 줄 높이도 늘린다(원 64 + 글자 두 줄)
          child: SizedBox(
            height: 64 + MediaQuery.textScalerOf(context).scale(48),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final folder in folders)
                  _FolderCircle(
                    key: ValueKey('folder-${folder.name}'),
                    label: folder.name,
                    count: FoldersViewModel.albumsOf(folder, albums).length,
                    cover: FoldersViewModel.albumsOf(
                      folder,
                      albums,
                    ).firstOrNull,
                    onTap: () => _open(
                      context,
                      CategoryDetailScreen.folder(folderId: folder.id),
                    ),
                  ),
                _FolderCircle(
                  key: const ValueKey('folder-new'),
                  label: '새 폴더',
                  isAdd: true,
                  onTap: () => showNewFolderSheet(context),
                ),
              ],
            ),
          ),
        ),
        if (artists.isNotEmpty)
          SectionBlock(
            title: '아티스트',
            trailing: TextButton(
              key: const ValueKey('artists-all'),
              onPressed: () => _open(context, const ArtistsScreen()),
              child: const Text('모두 보기', semanticsLabel: '아티스트 모두 보기'),
            ),
            child: SizedBox(
              height: 64 + MediaQuery.textScalerOf(context).scale(48),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  // 앨범 많은 순 앞 8명(나머지는 모두 보기)
                  for (final a in artists.take(8))
                    _FolderCircle(
                      key: ValueKey('artist-${a.name}'),
                      label: a.name,
                      count: a.albums.length,
                      art: ArtistAvatar(summary: a, size: 64),
                      semanticLabel: '${a.name} 아티스트, ${a.albums.length}장',
                      onTap: () => _open(
                        context,
                        ArtistDetailScreen(artistName: a.name),
                      ),
                    ),
                ],
              ),
            ),
          ),
        SectionBlock(
          title: '다른 기준으로 묶기',
          inCard: true,
          child: Column(
            children: [
              for (var i = 0; i < otherAxes.length; i++) ...[
                if (i > 0) const Divider(height: 0.5, indent: 16),
                _AxisRow(axis: otherAxes[i], albums: albums),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static void _open(BuildContext context, Widget page) {
    HapticService.lightTap();
    Navigator.push(context, CupertinoPageRoute(builder: (_) => page));
  }
}

/// '다른 기준으로 묶기' 한 줄. 그 기준 정보가 있는 앨범이 없으면(묶음 0개) 들어가도 '정보 없음'뿐이라
/// 누를 수 없게 두고 이유를 적는다.
class _AxisRow extends StatelessWidget {
  const _AxisRow({required this.axis, required this.albums});

  final CategoryAxis axis;
  final List<Album> albums;

  @override
  Widget build(BuildContext context) {
    // '정보 없음'은 묶음 수에 넣지 않는다
    final count = groupAlbums(
      albums,
      axis,
    ).where((g) => g.name != unknownGroupName).length;
    final hasGroups = count > 0;
    return ListTile(
      key: ValueKey('axis-${axis.name}'),
      enabled: hasGroups,
      title: Text(axis.label),
      subtitle: Text(
        hasGroups ? '묶음 $count개' : '${axis.label} 정보가 있는 앨범이 아직 없어요',
      ),
      trailing: hasGroups
          ? const Icon(CupertinoIcons.chevron_right, size: 18)
          : null,
      onTap: hasGroups
          ? () => CategoriesScreen._open(
              context,
              CategoryGroupsScreen(axis: axis),
            )
          : null,
    );
  }
}

class _FormatGrid extends StatelessWidget {
  const _FormatGrid({required this.groups});
  final List<CategoryGroup> groups;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 칸 높이를 비율로 고정하면 글자 확대에서 넘치므로, 너비만 정하고 높이는 내용에 맞춘다
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = (constraints.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final group in groups)
              SizedBox(
                width: width,
                child: InkWell(
                  key: ValueKey('format-${group.name}'),
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  onTap: () => CategoriesScreen._open(
                    context,
                    CategoryDetailScreen.group(
                      axis: CategoryAxis.format,
                      name: group.name,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AspectRatio(
                        aspectRatio: 1,
                        child: _Cover(
                          album: group.albums.first,
                          radius: AppRadius.medium,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(group.name, style: theme.textTheme.titleSmall),
                      Text(
                        '${group.count}장',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _FolderCircle extends StatelessWidget {
  const _FolderCircle({
    super.key,
    required this.label,
    required this.onTap,
    this.count,
    this.cover,
    this.isAdd = false,
    this.art,
    this.semanticLabel,
  });

  final String label;
  final int? count;
  final Album? cover;
  final bool isAdd;
  final VoidCallback onTap;

  /// 원 안에 넣을 그림(아티스트 사진). 없으면 폴더 대표 커버
  final Widget? art;

  /// 화면 읽기 문구(기본: '이름 폴더, N장')
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: isAdd ? '새 폴더 만들기' : semanticLabel ?? '$label 폴더, $count장',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: SizedBox(
          width: 84,
          child: Column(
            children: [
              SizedBox.square(
                dimension: 64,
                child: ClipOval(
                  child:
                      art ??
                      (isAdd
                          ? ColoredBox(
                              color: t.surface,
                              child: Icon(
                                CupertinoIcons.plus,
                                color: t.brandText,
                              ),
                            )
                          : cover == null
                          ? ColoredBox(
                              color: t.brandTint,
                              child: Icon(
                                CupertinoIcons.folder,
                                color: t.brandText,
                              ),
                            )
                          : _Cover(album: cover!, radius: 0)),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isAdd ? '새 폴더' : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: t.text1),
              ),
              if (!isAdd) Text('$count장', style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.album, required this.radius});
  final Album album;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: album.imagePath != null && fileExistsSync(album.imagePath!)
          ? Image.file(
              File(album.imagePath!),
              fit: BoxFit.cover,
              cacheWidth: 300,
            )
          : ColoredBox(
              color: t.line,
              child: Icon(
                CupertinoIcons.music_albums,
                color: t.text2,
                size: 32,
              ),
            ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: context.tokens.text2),
    ),
  );
}
