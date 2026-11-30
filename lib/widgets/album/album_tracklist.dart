import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../domain/disc_layout.dart';
import '../../models/album.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';

/// 수록곡: 디스크·LP 면 머리 행과 디스크마다 다시 매긴 번호.
/// 같은 앨범으로 묶인 판이 여럿이면 판마다 수록곡을 바꿔 볼 수 있다(PRD 4.7).
class AlbumTracklist extends StatefulWidget {
  const AlbumTracklist({
    super.key,
    required this.editions,
    required this.initial,
  });

  /// 바꿔 볼 판(한 장이면 전환 없음)
  final List<Album> editions;
  final Album initial;

  @override
  State<AlbumTracklist> createState() => _AlbumTracklistState();
}

class _AlbumTracklistState extends State<AlbumTracklist> {
  late String _selectedId = widget.initial.id;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final editions = widget.editions.where((a) => a.tracks.isNotEmpty).toList();
    final album = editions.firstWhere(
      (a) => a.id == _selectedId,
      orElse: () => widget.initial,
    );
    final layout = layoutDiscs(album.tracks, album.formats);
    // 디스크가 한 장이고 LP 면 구분도 없으면 머리 행 없이 곡만 보인다
    final showHeaders =
        layout.hasMultipleDiscs || layout.sections.any((s) => s.side != null);
    final discCount = layout.sections.map((s) => s.discNumber).toSet().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          headingLevel: 2,
          container: true,
          child: Text(
            discCount > 1 ? '수록곡 · $discCount장' : '수록곡',
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        if (editions.length > 1) ...[
          SizedBox(
            width: double.infinity,
            child: CupertinoSlidingSegmentedControl<String>(
              key: const ValueKey('tracklist-editions'),
              groupValue: album.id,
              thumbColor: t.surface,
              backgroundColor: t.fill,
              onValueChanged: (id) {
                if (id == null) return;
                HapticService.selection();
                setState(() => _selectedId = id);
              },
              children: {
                for (final e in editions)
                  e.id: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      layoutDiscs(e.tracks, e.formats).composition.isEmpty
                          ? e.format
                          : layoutDiscs(e.tracks, e.formats).composition,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
        Material(
          color: t.surface,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final section in layout.sections) ...[
                  if (showHeaders)
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Text(
                        section.title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: t.text2,
                        ),
                      ),
                    ),
                  for (final item in section.tracks)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: SizedBox(
                        width: 32,
                        child: Text(
                          item.number,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: t.text2,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      title: Text(item.track.title),
                      subtitle:
                          (item.track.titleKr != null &&
                              item.track.titleKr!.isNotEmpty)
                          ? Text(item.track.titleKr!)
                          : null,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
