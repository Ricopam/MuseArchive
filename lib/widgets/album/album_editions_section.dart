import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/album_match.dart';
import '../../domain/disc_layout.dart';
import '../../domain/edition.dart';
import '../../domain/media.dart';
import '../../models/album.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/album_links_viewmodel.dart';
import '../common_widgets.dart';
import 'album_grid.dart';
import '../../widgets/app_sheet.dart';

/// 앨범 상세의 '내가 가진 판' 묶음(PRD 4.3).
/// - 묶여 있으면: 판 목록 + 묶음 풀기
/// - 묶이지 않았고 후보가 있으면: '같은 앨범으로 보이는 …가 N장 더 있어요 · 묶어 보기'
/// - 둘 다 아니면: 이 판 한 줄
class AlbumEditionsSection extends StatelessWidget {
  const AlbumEditionsSection({
    super.key,
    required this.album,
    required this.allAlbums,
    required this.onOpenEdition,
  });

  final Album album;
  final List<Album> allAlbums;
  final ValueChanged<Album> onOpenEdition;

  @override
  Widget build(BuildContext context) {
    final links = context.watch<AlbumLinksViewModel?>();
    if (links == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final t = context.tokens;
    final members = links.membersOf(album, allAlbums);
    final isLinked = members.length > 1;
    final candidates = isLinked
        ? const <Album>[]
        : findSameAlbumCandidates(album, allAlbums);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (candidates.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: t.brandTint,
              borderRadius: BorderRadius.circular(AppRadius.medium),
              child: ListTile(
                key: const ValueKey('same-album-suggest'),
                title: Text(
                  '같은 앨범으로 보이는 ${_mediaLabel(candidates)} ${candidates.length}장 더 있어요',
                  style: theme.textTheme.bodyMedium,
                ),
                trailing: Text(
                  '묶어 보기',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: t.brandText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () => _suggest(context, links, candidates),
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                headingLevel: 2,
                container: true,
                child: Text(
                  isLinked ? stackSummary(members) : '내가 가진 판 1장',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
            if (isLinked)
              TextButton(
                key: const ValueKey('same-album-unlink'),
                onPressed: () async {
                  // 묶음 풀기는 확인을 받는다(시안 album-detail--confirm)
                  final ok = await ConfirmDialog.show(
                    context,
                    title: '${album.title} 묶음을 풀까요?',
                    content:
                        '${stackSummary(members)}이 따로 보여요. 판과 수록곡 정보는 그대로 남아요.',
                    confirmText: '묶음 풀기',
                  );
                  if (!ok || !context.mounted) return;
                  await links.unlink(album.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('묶음을 풀었어요. 각 판은 그대로 남아요')),
                    );
                  }
                },
                child: const Text('묶음 풀기'),
              ),
          ],
        ),
        Material(
          color: t.surface,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final edition in members)
                AlbumRow(
                  album: edition,
                  onTap: edition.id == album.id
                      ? null
                      : () => onOpenEdition(edition),
                  trailing: edition.id == album.id
                      ? Text('보는 중', style: theme.textTheme.bodySmall)
                      : const Icon(CupertinoIcons.chevron_right, size: 18),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _mediaLabel(List<Album> albums) {
    final media = Medium.allOf(albums.expand((a) => a.formats));
    // 매체 이름(LP·CD·DVD·Blu-ray)은 모두 모음으로 끝나 '가', 매체를 모르면 '판이'
    return media.isEmpty ? '판이' : '${media.map((m) => m.label).join('·')}가';
  }

  Future<void> _suggest(
    BuildContext context,
    AlbumLinksViewModel links,
    List<Album> candidates,
  ) async {
    final chosen = await showAppSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SameAlbumSheet(album: album, candidates: candidates),
    );
    if (chosen == null || chosen.isEmpty) return;
    await links.link([album.id, ...chosen]);
    HapticService.success();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${chosen.length + 1}장을 같은 앨범으로 묶었어요')),
      );
    }
  }
}

/// '같은 앨범으로 묶을까요?' 시트: 후보마다 체크(처음엔 모두 체크), 승인한 것만 묶는다
class _SameAlbumSheet extends StatefulWidget {
  const _SameAlbumSheet({required this.album, required this.candidates});
  final Album album;
  final List<Album> candidates;

  @override
  State<_SameAlbumSheet> createState() => _SameAlbumSheetState();
}

class _SameAlbumSheetState extends State<_SameAlbumSheet> {
  late final Set<String> _checked = {for (final c in widget.candidates) c.id};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    String sub(Album a) {
      final composition = layoutDiscs(a.tracks, a.formats).composition;
      return [
        composition.isEmpty ? a.format : composition,
        Edition.describe(a.editions).isEmpty
            ? '통상판'
            : Edition.describe(a.editions),
      ].join(' · ');
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('같은 앨범으로 묶을까요?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '묶으면 보관함에 카드 한 장으로 보이고, 판마다 수록곡을 바꿔 볼 수 있어요. 언제든 풀 수 있어요.',
              style: theme.textTheme.bodyMedium?.copyWith(color: t.text2),
            ),
            const SizedBox(height: 12),
            for (final c in widget.candidates)
              CheckboxListTile(
                key: ValueKey('same-album-${c.id}'),
                value: _checked.contains(c.id),
                activeColor: t.brand,
                title: Text(c.title),
                subtitle: Text(sub(c)),
                onChanged: (on) => setState(() {
                  HapticService.selection();
                  on == true ? _checked.add(c.id) : _checked.remove(c.id);
                }),
              ),
            const SizedBox(height: 8),
            FilledButton(
              key: const ValueKey('same-album-link'),
              onPressed: _checked.isEmpty
                  ? null
                  : () => Navigator.pop(context, _checked.toList()),
              child: Text('${_checked.length + 1}장 묶기'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('나중에'),
            ),
          ],
        ),
      ),
    );
  }
}
