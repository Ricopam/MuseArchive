import 'package:flutter/material.dart';

import '../../domain/edition.dart';
import '../../models/album.dart';
import '../../utils/design_system.dart';
import 'album_card.dart';
import 'album_menu_sheet.dart';
import 'cover_thumb.dart';

/// 묶음·폴더 상세의 2열 앨범 격자(보관함 카드와 같은 모양)
class AlbumGrid extends StatelessWidget {
  const AlbumGrid({
    super.key,
    required this.albums,
    this.menuActionsFor,
    this.emptyMessage = '이 묶음에 앨범이 없어요',
  });

  final List<Album> albums;

  /// 화면마다 길게 누르기 메뉴에 더할 항목(예: 폴더에서 빼기)
  final List<AlbumMenuAction> Function(Album album)? menuActionsFor;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (albums.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Text(
            emptyMessage,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.tokens.text2),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = (width / 170).floor().clamp(2, 6);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          // 칸 높이 = 정사각 커버 + 아래 제목·부제(보관함 카드와 같은 규칙)
          gridDelegate: AlbumCard.gridDelegate(
            context,
            width: width,
            columns: columns,
            spacing: 12,
          ),
          itemCount: albums.length,
          itemBuilder: (context, i) => AlbumCard(
            album: albums[i],
            menuActions: menuActionsFor?.call(albums[i]) ?? const [],
          ),
        );
      },
    );
  }
}

/// 앨범 한 줄(작은 커버 + 이름 + 아티스트·포맷·판 종류). 고르기 목록·시트에서 쓴다.
class AlbumRow extends StatelessWidget {
  const AlbumRow({
    super.key,
    required this.album,
    this.trailing,
    this.onTap,
    this.onLongPress,
  });

  final Album album;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final sub = [
      album.artist,
      if (album.format.isNotEmpty) album.format,
      if (album.editions.isNotEmpty)
        Edition.describe(album.editions)
      else if (album.releaseDateString.isNotEmpty)
        album.releaseDateString.substring(0, 4),
    ].join(' · ');
    return ListTile(
      onTap: onTap,
      onLongPress: onLongPress,
      leading: CoverThumb(album: album),
      title: Text(album.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing,
    );
  }
}
