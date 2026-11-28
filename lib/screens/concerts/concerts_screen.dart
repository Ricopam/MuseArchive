import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/unlock.dart';
import '../../models/concert.dart';
import '../../services/haptic_service.dart';
import '../../services/setlist_fm_service.dart';
import '../../services/spotify_playlist_service.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../../viewmodels/concerts_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/concert/unlock_widgets.dart';
import '../../widgets/large_title_scaffold.dart';
import '../../viewmodels/concert_groups_viewmodel.dart';
import 'concert_detail_screen.dart';
import 'concert_group_screen.dart';
import 'concert_new_screen.dart';
import 'setlist_import_sheet.dart';
import 'spotify_import_sheet.dart';

/// 공연 탭: 다녀온 공연 카드와 해금 진행도(PRD 4.4)
class ConcertsScreen extends StatelessWidget {
  const ConcertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final concertsVm = context.watch<ConcertsViewModel>();
    final albums = context.watch<HomeViewModel>().allAlbums;
    final index = concertsVm.indexFor(albums);
    final concerts = concertsVm.concerts;
    final groups = context.watch<ConcertGroupsViewModel?>();
    final litSongs = concerts.fold<int>(
      0,
      (sum, c) => sum + concertsVm.summaryOf(c, index).on,
    );

    return LargeTitleScaffold(
      title: '공연',
      lead: concerts.isEmpty
          ? '다녀온 공연의 곡을 내 음반과 이어 보세요'
          : [
              '다녀온 공연 ${concerts.length}곳',
              '$litSongs곡 켜짐',
              if (groups != null && groups.groups.isNotEmpty)
                '그룹 ${groups.groups.length}개',
            ].join(' · '),
      actions: [
        IconButton(
          key: const ValueKey('concert-add'),
          tooltip: '새 공연',
          icon: const Icon(CupertinoIcons.add),
          onPressed: () => openNewConcert(context),
        ),
      ],
      children: [
        if (groups != null) const ConcertGroupsRow(),
        if (concerts.isEmpty)
          _EmptyConcerts(onCreate: () => openNewConcert(context))
        else
          for (final concert in concerts)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ConcertCard(
                concert: concert,
                summary: concertsVm.summaryOf(concert, index),
              ),
            ),
      ],
    );
  }

  static Future<void> openNewConcert(BuildContext context) {
    HapticService.lightTap();
    return Navigator.push(
      context,
      CupertinoPageRoute(
        fullscreenDialog: true,
        builder: (_) => ConcertNewScreen(
          // 설정한 외부 불러오기만 보인다(서비스가 없으면 직접 입력만)
          sources: [
            if (context.read<SetlistFmService?>() case final setlist?)
              setlistFmOption(setlist),
            if (context.read<SpotifyPlaylistService?>() case final spotify?)
              spotifyOption(spotify),
          ],
        ),
      ),
    );
  }
}

class _ConcertCard extends StatelessWidget {
  const _ConcertCard({required this.concert, required this.summary});

  final Concert concert;
  final UnlockSummary summary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final sub =
        concert.source == ConcertSource.manual &&
            concert.date.isEmpty &&
            concert.venue.isEmpty
        ? '직접 입력한 셋리스트'
        : [concert.date, concert.venue].where((s) => s.isNotEmpty).join(' · ');
    final hasPhoto =
        concert.photoPath != null && fileExistsSync(concert.photoPath!);

    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(AppRadius.large),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('concert-${concert.name}'),
        // 길게 누르면 여러 그룹에 넣고 뺀다(PRD 4.9)
        onLongPress: context.read<ConcertGroupsViewModel?>() == null
            ? null
            : () {
                HapticService.dragStart();
                showChooseGroupsSheet(context, concert);
              },
        onTap: () => Navigator.push(
          context,
          CupertinoPageRoute(
            builder: (_) => ConcertDetailScreen(concertId: concert.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.blockPad),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.small),
                child: SizedBox.square(
                  dimension: 64,
                  child: hasPhoto
                      ? Image.file(
                          File(concert.photoPath!),
                          fit: BoxFit.cover,
                          cacheWidth: 192,
                        )
                      : ColoredBox(
                          color: t.brandTint,
                          child: Icon(
                            CupertinoIcons.music_mic,
                            color: t.brandText,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            concert.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          '${summary.on}/${summary.total}곡',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: t.brandText,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: t.text2,
                        ),
                      ),
                    const SizedBox(height: 8),
                    UnlockProgress(summary: summary, showNote: false),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyConcerts extends StatelessWidget {
  const _EmptyConcerts({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(CupertinoIcons.music_mic, size: 44, color: t.text2),
          const SizedBox(height: 12),
          Text(
            '아직 기록한 공연이 없어요.\n공연 셋리스트를 남기면 가진 곡에 불이 켜져요.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: t.text2),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: onCreate, child: const Text('공연 만들기')),
        ],
      ),
    );
  }
}
