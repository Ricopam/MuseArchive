import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/artist_catalog.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/artists_viewmodel.dart';
import '../../widgets/animation_widgets.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import '../add_screen.dart';
import 'artist_detail_screen.dart';
import '../../widgets/app_sheet.dart';

/// 아티스트 목록(시안 artists): 내 컬렉션의 아티스트를 앨범 장수·내 곡 수와 함께 보고 고른다
class ArtistsScreen extends StatefulWidget {
  const ArtistsScreen({super.key});

  @override
  State<ArtistsScreen> createState() => _ArtistsScreenState();
}

class _ArtistsScreenState extends State<ArtistsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ArtistsViewModel>();
    if (vm.all.isEmpty) {
      return LargeTitleScaffold(
        title: '아티스트',
        lead: '0명',
        children: [
          SizedBox(
            height: 320,
            child: EmptyState(
              icon: CupertinoIcons.person_2,
              message: '아직 아티스트가 없어요\n앨범을 추가하면 아티스트별로 앨범과 곡이 모여요',
              actionLabel: '앨범 추가',
              onAction: () => Navigator.push(
                context,
                AnimatedPageRoute(page: const AddScreen()),
              ),
            ),
          ),
        ],
      );
    }
    final rows = vm.visible;
    return LargeTitleScaffold(
      title: '아티스트',
      lead: '${vm.all.length}명 · 앨범 ${vm.albumCount}장 · ${vm.sort.label}',
      actions: [
        IconButton(
          tooltip: '정렬',
          icon: const Icon(CupertinoIcons.arrow_up_arrow_down),
          onPressed: () => _pickSort(vm),
        ),
      ],
      itemCount: rows.length,
      itemBuilder: (context, i) => ArtistRow(summary: rows[i]),
      children: [
        CupertinoSearchTextField(
          controller: _search,
          placeholder: '이름·별명으로 찾기',
          onChanged: vm.setQuery,
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              children: [
                Text(
                  '‘${vm.query.trim()}’ 아티스트가 없어요',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                TextButton(
                  onPressed: () {
                    _search.clear();
                    vm.setQuery('');
                  },
                  child: const Text('검색어 지우기'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _pickSort(ArtistsViewModel vm) async {
    final picked = await showAppSheet<ArtistSort>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in ArtistSort.values)
              ListTile(
                title: Text(s.label),
                trailing: s == vm.sort
                    ? const Icon(CupertinoIcons.check_mark)
                    : null,
                onTap: () => Navigator.pop(context, s),
              ),
          ],
        ),
      ),
    );
    if (picked != null) vm.setSort(picked);
  }
}

/// 원형 아티스트 사진(직접 고른 사진 → 대표 앨범 커버 → 회색 원)
class ArtistAvatar extends StatelessWidget {
  const ArtistAvatar({super.key, required this.summary, this.size = 56});

  final ArtistSummary summary;
  final double size;

  @override
  Widget build(BuildContext context) {
    final path = summary.coverPath;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: path != null && fileExistsSync(path)
            ? Image.file(
                File(path),
                fit: BoxFit.cover,
                cacheWidth: (size * dpr).round(),
              )
            : ColoredBox(
                color: context.tokens.line,
                child: Icon(
                  CupertinoIcons.person_fill,
                  color: context.tokens.text2,
                ),
              ),
      ),
    );
  }
}

/// 아티스트 한 줄: 사진 + 이름 + '앨범 3장 · 보관함 1 · 위시 2' / '내 곡 18곡'
class ArtistRow extends StatelessWidget {
  const ArtistRow({super.key, required this.summary});

  final ArtistSummary summary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final s = summary;
    final line1 = [
      '앨범 ${s.albums.length}장',
      if (s.collectionCount > 0) '보관함 ${s.collectionCount}',
      if (s.wishlistCount > 0) '위시 ${s.wishlistCount}',
    ].join(' · ');
    final line2 = s.isWishlistOnly
        ? '위시리스트에만 있어요'
        : '내 곡 ${s.songGroups.length}곡';
    return Semantics(
      button: true,
      label: '${s.name}, $line1, $line2',
      excludeSemantics: true,
      child: InkWell(
        onTap: () {
          HapticService.lightTap();
          Navigator.push(
            context,
            AnimatedPageRoute(page: ArtistDetailScreen(artistName: s.name)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Opacity(
                // 위시리스트에만 있는 아티스트는 흐리게
                opacity: s.isWishlistOnly ? 0.55 : 1,
                child: ArtistAvatar(summary: s),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: s.isWishlistOnly ? t.text2 : null,
                      ),
                    ),
                    Text(
                      line1,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: t.text2,
                      ),
                    ),
                    Text(
                      line2,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: t.text2,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(CupertinoIcons.chevron_right, size: 18, color: t.text2),
            ],
          ),
        ),
      ),
    );
  }
}
