import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/song_identity.dart';
import '../../models/song_decision.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../models/favorite_song.dart';
import '../../viewmodels/favorite_songs_viewmodel.dart';
import '../../viewmodels/song_decisions_viewmodel.dart';
import '../../widgets/album/cover_thumb.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/common_widgets.dart' show showUndoSnackBar;
import 'all_songs_screen.dart' show songCountLine;

/// 결정을 저장하고 '되돌리기'가 있는 알림을 띄운다(묶은 직후·나눈 직후 되돌리기, PRD 4.10)
Future<void> _decideWithUndo(
  BuildContext context, {
  required SongDecisionKind kind,
  required SongRef a,
  required SongRef b,
  required String message,
}) async {
  final decisions = context.read<SongDecisionsViewModel>();
  final favorites = context.read<FavoriteSongsViewModel?>();
  final messenger = ScaffoldMessenger.of(context);
  final decision = await decisions.decide(kind, a, b);
  // 따로 본 곡은 원래 묶음의 즐겨찾기를 따라가지 않는다(되돌리면 함께 되돌린다)
  final dropped = kind == SongDecisionKind.split
      ? await favorites?.forget(b) ?? const <FavoriteSong>[]
      : const <FavoriteSong>[];
  messenger.hideCurrentSnackBar();
  showUndoSnackBar(
    messenger,
    message: message,
    onUndo: () {
      decisions.undo(decision);
      if (dropped.isNotEmpty) favorites?.restore(dropped);
    },
  );
}

// region 같은 곡 제안(시안 song-suggest)

/// 표기가 달라 따로 보이는 두 곡을 차례로 비교하고, 같은 곡이면 묶는다
Future<void> showSameSongSheet(
  BuildContext context,
  List<(SongGroup, SongGroup)> pairs,
) {
  return showAppSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => _SameSongSheet(pairs: pairs, host: context),
  );
}

class _SameSongSheet extends StatefulWidget {
  const _SameSongSheet({required this.pairs, required this.host});

  final List<(SongGroup, SongGroup)> pairs;

  /// 알림을 띄울 바깥 화면(시트가 닫혀도 남는다)
  final BuildContext host;

  @override
  State<_SameSongSheet> createState() => _SameSongSheetState();
}

class _SameSongSheetState extends State<_SameSongSheet> {
  int _index = 0;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (a, b) = widget.pairs[_index];
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageX,
            0,
            AppSpacing.pageX,
            AppSpacing.pageX,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('같은 곡일까요?', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                '${widget.pairs.length}쌍 중 ${_index + 1}번째 · 묶으면 한 줄로 모여요',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.tokens.text2,
                ),
              ),
              const SizedBox(height: 12),
              _CompareRow(group: a),
              _CompareRow(group: b),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : () => _merge(a, b),
                child: const Text('같은 곡으로 묶기'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: _busy ? null : () => _different(a, b),
                child: const Text('다른 곡이에요'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _merge(SongGroup a, SongGroup b) async {
    setState(() => _busy = true);
    HapticService.success();
    Navigator.pop(context);
    await _decideWithUndo(
      widget.host,
      kind: SongDecisionKind.merge,
      a: a.lead.ref,
      b: b.lead.ref,
      message: '같은 곡으로 묶었어요 · ${a.title} 앨범 ${a.albumCount + b.albumCount}장',
    );
  }

  /// 다시 제안하지 않게 저장하고 다음 쌍으로 넘어간다
  Future<void> _different(SongGroup a, SongGroup b) async {
    setState(() => _busy = true);
    await widget.host.read<SongDecisionsViewModel>().decide(
      SongDecisionKind.different,
      a.lead.ref,
      b.lead.ref,
    );
    if (!mounted) return;
    if (_index + 1 >= widget.pairs.length) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _index++;
      _busy = false;
    });
  }
}

/// 비교 한 줄: 대표 커버 + 제목 + 아티스트·앨범 수
class _CompareRow extends StatelessWidget {
  const _CompareRow({required this.group});

  final SongGroup group;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CoverThumb(album: group.lead.album),
      title: Text(group.title),
      subtitle: Text('${group.lead.album.artist} · ${songCountLine(group)}'),
    );
  }
}

// endregion

// region 따로 보기(시안 song-split)

/// 잘못 묶인 곡 [entry]를 따로 본다. 나눈 결과를 미리 보여 주고 확인을 받는다.
Future<void> showSplitSheet(
  BuildContext context,
  SongGroup group,
  SongEntry entry,
) {
  final theme = Theme.of(context);
  final rest = group.entries.where((e) => e != entry).toList();
  final restAlbums = {for (final e in rest) e.album.id}.length;
  return showAppSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageX,
            0,
            AppSpacing.pageX,
            AppSpacing.pageX,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('이 곡 따로 볼까요?', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                '‘${entry.album.title}’의 곡을 다른 곡으로 나눠요. 다시 같은 곡으로 묶지 않아요',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: sheet.tokens.text2,
                ),
              ),
              const SizedBox(height: 12),
              Text('나눈 뒤', style: theme.textTheme.bodySmall),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CoverThumb(album: group.lead.album),
                title: Text(group.title),
                subtitle: Text('앨범 $restAlbums장'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CoverThumb(album: entry.album),
                title: Text(entry.track.title),
                subtitle: Text(
                  '앨범 1장(${entry.album.title})${entry.album.isWishlist ? ' · 위시리스트' : ''}',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(sheet);
                  await _decideWithUndo(
                    context,
                    kind: SongDecisionKind.split,
                    a: group.lead.ref,
                    b: entry.ref,
                    message: '따로 나눴어요',
                  );
                },
                child: const Text('따로 보기'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () => Navigator.pop(sheet),
                child: const Text('취소'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// endregion
