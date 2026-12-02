import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/artist_catalog.dart';
import '../../domain/song_identity.dart';
import '../../services/i_album_repository.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/artist_viewmodel.dart';
import '../../viewmodels/artists_viewmodel.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../viewmodels/global_artist_settings.dart';
import '../../widgets/animation_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import '../add_screen.dart';
import 'artist_detail_sections.dart';
import 'artist_edit.dart';
import 'artist_photo_sheet.dart';
import '../../widgets/app_sheet.dart';

/// 아티스트 상세(시안 artist-detail, PRD 4.11).
/// 폭을 채운 사진 위에 이름을 겹치고, 스크롤하면 이름이 앱바 제목으로 넘어간다.
class ArtistDetailScreen extends StatelessWidget {
  const ArtistDetailScreen({
    super.key,
    required this.artistName,
    this.sourceAlbumId,
  });

  final String artistName;

  /// 이 페이지를 연 앨범(디스코그래피에서 표시만 하고 다시 열지 않는다)
  final String? sourceAlbumId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ArtistViewModel(
        context.read<IAlbumRepository>(),
        context.read<GlobalArtistSettings>(),
      )..loadArtistData(artistName),
      child: _ArtistDetailView(
        artistName: artistName,
        sourceAlbumId: sourceAlbumId,
      ),
    );
  }
}

class _ArtistDetailView extends StatefulWidget {
  const _ArtistDetailView({required this.artistName, this.sourceAlbumId});

  final String artistName;
  final String? sourceAlbumId;

  @override
  State<_ArtistDetailView> createState() => _ArtistDetailViewState();
}

class _ArtistDetailViewState extends State<_ArtistDetailView> {
  final _scroll = ScrollController();
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  double _coverHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).width.clamp(240, 420).toDouble();

  void _onScroll() {
    // 사진이 앱바 뒤로 다 올라가면 이름을 앱바 제목으로 보인다
    final collapsed =
        _scroll.offset > _coverHeight(context) - kToolbarHeight - 24;
    if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
  }

  /// 사진·별명·그룹을 고친 뒤 목록·카테고리의 아티스트 요약을 새로 만든다
  void _refreshSummaries() => context.read<ArtistsViewModel>().invalidate();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final vm = context.watch<ArtistViewModel>();
    final summary = context.watch<ArtistsViewModel>().find(widget.artistName);
    final name = summary?.name ?? widget.artistName;
    final record = vm.currentArtist;
    final photo = record?.imagePath ?? summary?.coverPath;
    final key = artistKey(name);
    final concerts = context
        .watch<ConcertsViewModel>()
        .concerts
        .where((c) => artistKey(c.artist) == key)
        .toList();
    final fg = _collapsed ? t.text1 : Colors.white;

    return Scaffold(
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: _coverHeight(context),
            backgroundColor: t.surface,
            foregroundColor: fg,
            iconTheme: IconThemeData(color: fg),
            title: AnimatedOpacity(
              opacity: _collapsed ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Text(name),
            ),
            actions: [
              IconButton(
                tooltip: '아티스트 메뉴',
                icon: const Icon(CupertinoIcons.ellipsis_vertical),
                onPressed: () => _openMenu(vm, name),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: _CoverHeader(
                name: name,
                lead: summary == null
                    ? '앨범 0장'
                    : '앨범 ${summary.albums.length}장 · 내 곡 ${summary.songGroups.length}곡',
                photoPath: photo,
                // 아티스트 사진이 없어 앨범 커버로 대신할 때는 흐리게 깐다(커버 인쇄 글자와 이름 겹침 방지)
                isAlbumCover: record?.imagePath == null,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageX,
              AppSpacing.blockGap,
              AppSpacing.pageX,
              AppSpacing.tabBarClearance,
            ),
            sliver: SliverList.list(
              children: [
                if (vm.imageSaveFailed) _PhotoSaveError(onRetry: _retryPhoto),
                if (summary == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: Text('이 아티스트의 앨범이 아직 없어요')),
                  )
                else ...[
                  // 비어 있는 묶음은 숨긴다
                  if (summary.songGroups.isNotEmpty)
                    TopSongsBlock(summary: summary),
                  DiscographyBlock(
                    summary: summary,
                    sourceAlbumId: widget.sourceAlbumId,
                  ),
                  if (concerts.isNotEmpty)
                    ArtistConcertsBlock(concerts: concerts),
                  ArtistInfoBlock(
                    aliases: record?.aliases ?? const [],
                    groups: record?.groups ?? const [],
                    members: membersOf(name, vm.artists),
                    onEdit: () => showArtistInfoDialog(
                      context,
                      vm,
                      onChanged: _refreshSummaries,
                    ),
                    onOpenArtist: (n) => Navigator.push(
                      context,
                      AnimatedPageRoute(
                        page: ArtistDetailScreen(artistName: n),
                      ),
                    ),
                  ),
                  if (summary.appearsOn.isNotEmpty)
                    SectionBlock(
                      title: '참여한 앨범',
                      child: AlbumScroller(
                        albums: vm.sortedByRelease(summary.appearsOn),
                        sourceAlbumId: widget.sourceAlbumId,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _retryPhoto() async {
    await context.read<ArtistViewModel>().retryImage();
    if (mounted) _refreshSummaries();
  }

  /// 앱바 메뉴: 사진 바꾸기 · 정보 편집 · 이 아티스트 앨범 추가
  void _openMenu(ArtistViewModel vm, String name) {
    showAppSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(CupertinoIcons.photo),
              title: const Text('사진 바꾸기'),
              onTap: () {
                Navigator.pop(sheet);
                showArtistPhotoSheet(context, vm, onChanged: _refreshSummaries);
              },
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.pencil),
              title: const Text('정보 편집'),
              subtitle: const Text('별명·소속 그룹'),
              onTap: () {
                Navigator.pop(sheet);
                showArtistInfoDialog(context, vm, onChanged: _refreshSummaries);
              },
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.plus),
              title: const Text('이 아티스트 앨범 추가'),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.push(
                  context,
                  AnimatedPageRoute(page: AddScreen(prefillArtist: name)),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 머리: 폭을 채운 사진 + 아래쪽 어두운 막 위에 이름·요약 줄(흰 글자)
class _CoverHeader extends StatelessWidget {
  const _CoverHeader({
    required this.name,
    required this.lead,
    required this.photoPath,
    this.isAlbumCover = false,
  });

  final String name;
  final String lead;
  final String? photoPath;

  /// 사진 대신 앨범 커버를 쓰는지: 커버는 글자가 인쇄돼 있어 흐리게 색감만 남긴다
  final bool isAlbumCover;

  /// 커버를 흐리게 하는 정도(인쇄 글자를 알아볼 수 없을 만큼)
  static const double _coverBlurSigma = 28;

  /// 사진이 없거나 불러오는 동안의 바탕: 흰 글자가 읽히는 어두운 색(테마와 상관없이 고정)
  static const _base = Color(0xFF1C1C1E);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final path = photoPath;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final width = MediaQuery.sizeOf(context).width;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: _base),
        if (path != null && fileExistsSync(path))
          isAlbumCover
              // 접히는 동안 위치·투명도만 바뀌므로 흐린 결과를 한 번 그려 두고 다시 계산하지 않는다
              ? RepaintBoundary(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: _coverBlurSigma,
                      sigmaY: _coverBlurSigma,
                      tileMode: TileMode.clamp,
                    ),
                    child: Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      // 흐리게 깔 바탕이라 작게 읽어도 충분하다
                      cacheWidth: (width * dpr / 4).round(),
                      excludeFromSemantics: true,
                    ),
                  ),
                )
              : Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  cacheWidth: (width * dpr).round(),
                  semanticLabel: '$name 아티스트 사진',
                ),
        // 위쪽(앱바 아이콘)과 아래쪽(이름) 글자가 밝은 사진에서도 읽히게 막을 깐다
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x66000000),
                Color(0x00000000),
                Color(0x00000000),
                Color(0xB3000000),
              ],
              stops: [0, 0.3, 0.45, 1],
            ),
          ),
        ),
        Positioned(
          left: AppSpacing.pageX,
          right: AppSpacing.pageX,
          bottom: AppSpacing.blockGap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                headingLevel: 1,
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                lead,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 사진 저장 실패(시안 artist-detail--error): 이유 + 다시 시도
class _PhotoSaveError extends StatelessWidget {
  const _PhotoSaveError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.blockGap),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(
          color: t.dangerTint,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Row(
          children: [
            Icon(CupertinoIcons.exclamationmark_triangle, color: t.danger),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '새 사진을 저장하지 못했어요. 이전 사진이 그대로 보여요',
                style: TextStyle(color: t.danger),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('다시 시도')),
          ],
        ),
      ),
    );
  }
}
