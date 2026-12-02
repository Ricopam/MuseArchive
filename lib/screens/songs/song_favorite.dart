import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/song_identity.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/favorite_songs_viewmodel.dart';
import '../../widgets/album/cover_thumb.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/common_widgets.dart';

export '../../widgets/favorite_mark.dart';

/// 곡 즐겨찾기를 켜고 끈다(곡 화면 별·길게 누르기 메뉴가 함께 쓴다).
/// [showUndo]: 끄면 목록에서 줄이 사라지는 화면(즐겨찾기 거르기)에서만 되돌리기 알림을 띄운다.
Future<void> toggleFavoriteSong(
  BuildContext context,
  SongGroup group, {
  bool showUndo = false,
}) async {
  final favorites = context.read<FavoriteSongsViewModel>();
  HapticService.toggle();
  if (!favorites.isFavorite(group)) return favorites.add(group);
  final messenger = ScaffoldMessenger.of(context);
  final removed = await favorites.remove(group);
  if (!showUndo) return;
  showUndoSnackBar(
    messenger,
    // 곡 제목은 일본어·영어가 많아 조사 대신 '곡을'을 붙인다
    message: '${group.title} 곡을 즐겨찾기에서 뺐어요',
    onUndo: () => favorites.restore(removed),
  );
}

/// 곡 줄을 길게 누르면 뜨는 메뉴(시안 songs--menu): 무엇에 대한 메뉴인지 보이는 미리보기 + 즐겨찾기
Future<void> showSongMenu(
  BuildContext context,
  SongGroup group, {
  required String subtitle,
  bool showUndo = false,
}) {
  final isFavorite = context.read<FavoriteSongsViewModel>().isFavorite(group);
  return showAppSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) {
      final theme = Theme.of(sheet);
      return Padding(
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
            Row(
              children: [
                CoverStack(
                  albums: {
                    for (final e in group.entries) e.album.id: e.album,
                  }.values.toList(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: sheet.tokens.text2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ListTile(
              key: const ValueKey('song-menu-favorite'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                isFavorite ? CupertinoIcons.star_slash : CupertinoIcons.star,
              ),
              title: Text(isFavorite ? '즐겨찾기에서 빼기' : '즐겨찾기에 넣기'),
              onTap: () {
                Navigator.pop(sheet);
                toggleFavoriteSong(context, group, showUndo: showUndo);
              },
            ),
          ],
        ),
      );
    },
  );
}
