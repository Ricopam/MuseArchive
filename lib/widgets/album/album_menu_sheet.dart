import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/edition.dart';
import '../../models/album.dart';
import '../../screens/add_screen.dart';
import '../../services/haptic_service.dart';
import '../../services/i_album_repository.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../../screens/categories/folder_sheets.dart';
import '../../viewmodels/folders_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../viewmodels/selection_viewmodel.dart';
import '../animation_widgets.dart';
import '../common_widgets.dart';
import '../../widgets/app_sheet.dart';

/// 길게 누르기 메뉴의 항목 하나
class AlbumMenuAction {
  const AlbumMenuAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.isDestructive = false,
  });

  final String label;
  final IconData icon;
  final Future<void> Function(BuildContext context) onSelected;
  final bool isDestructive;
}

/// 앨범 길게 누르기: 미리보기 + 메뉴(PRD 4.8).
/// 쓸 수 없는 항목은 숨기고, 삭제는 맨 끝 빨간 글자로 둔다.
Future<void> showAlbumMenu(
  BuildContext context,
  Album album, {
  List<AlbumMenuAction> extraActions = const [],
}) async {
  HapticService.dragStart();
  final viewModel = context.read<HomeViewModel>();
  final selection = context.read<SelectionViewModel?>();
  final folders = context.read<FoldersViewModel?>();
  final repository = context.read<IAlbumRepository>();
  final messenger = ScaffoldMessenger.of(context);

  final moveLabel = album.isWishlist ? '보관함으로 옮기기' : '위시리스트로 옮기기';
  final actions = <AlbumMenuAction>[
    AlbumMenuAction(
      label: moveLabel,
      icon: album.isWishlist
          ? CupertinoIcons.tray_arrow_down
          : CupertinoIcons.heart,
      onSelected: (_) async {
        await viewModel.toggleWishlistStatus(album.id);
        messenger.showSnackBar(
          SnackBar(
            content: Text(album.isWishlist ? '보관함으로 옮겼어요' : '위시리스트로 옮겼어요'),
          ),
        );
      },
    ),
    if (folders != null)
      AlbumMenuAction(
        label: '폴더에 넣기',
        icon: CupertinoIcons.folder_badge_plus,
        onSelected: (menuContext) => showChooseFolderSheet(menuContext, album),
      ),
    ...extraActions,
    AlbumMenuAction(
      label: '편집',
      icon: CupertinoIcons.pencil,
      onSelected: (menuContext) async {
        await Navigator.push(
          menuContext,
          AnimatedPageRoute(page: AddScreen(albumToEdit: album)),
        );
        await viewModel.loadAlbums();
      },
    ),
    if (selection != null)
      AlbumMenuAction(
        label: '여러 장 선택',
        icon: CupertinoIcons.checkmark_circle,
        onSelected: (_) async => selection.begin(initialId: album.id),
      ),
    AlbumMenuAction(
      label: '삭제',
      icon: CupertinoIcons.trash,
      isDestructive: true,
      onSelected: (menuContext) async {
        HapticService.warning();
        final confirm = await ConfirmDialog.show(
          menuContext,
          title: '앨범 삭제',
          content: '이 앨범을 삭제할까요? 바로 아래 알림에서 되돌릴 수 있어요.',
          confirmText: '삭제',
          isDestructive: true,
        );
        if (!confirm) return;
        await deleteAlbumWithUndo(repository, album, messenger);
      },
    ),
  ];

  final chosen = await showAppSheet<AlbumMenuAction>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _AlbumMenuSheet(album: album, actions: actions),
  );
  if (chosen != null && context.mounted) {
    HapticService.selection();
    await chosen.onSelected(context);
  }
}

class _AlbumMenuSheet extends StatelessWidget {
  const _AlbumMenuSheet({required this.album, required this.actions});

  final Album album;
  final List<AlbumMenuAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final meta = [
      album.artist,
      if (album.format.isNotEmpty) album.format,
      if (album.editions.isNotEmpty) Edition.describe(album.editions),
    ].join(' · ');

    return SafeArea(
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
            // 미리보기: 무엇에 대한 메뉴인지 바로 보이게 커버와 이름을 둔다
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  child: SizedBox.square(
                    dimension: 64,
                    child:
                        album.imagePath != null &&
                            fileExistsSync(album.imagePath!)
                        ? Image.file(
                            File(album.imagePath!),
                            fit: BoxFit.cover,
                            cacheWidth: 192,
                          )
                        : ColoredBox(
                            color: t.line,
                            child: Icon(
                              CupertinoIcons.music_albums,
                              color: t.text2,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        album.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: t.text2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Material(
              color: t.bg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) Divider(height: 0.5, indent: 52, color: t.line),
                    ListTile(
                      key: ValueKey('album-menu-${actions[i].label}'),
                      leading: Icon(
                        actions[i].icon,
                        color: actions[i].isDestructive ? t.danger : t.text1,
                      ),
                      title: Text(
                        actions[i].label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: actions[i].isDestructive ? t.danger : t.text1,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, actions[i]),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
