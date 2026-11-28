import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/category.dart';
import '../../models/album.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/folders_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/album/album_grid.dart';
import '../../widgets/album/album_menu_sheet.dart';
import '../../widgets/common_widgets.dart';
import 'folder_sheets.dart';

/// 묶음 하나(자동 묶음 또는 사용자 폴더)의 앨범 격자.
/// 앨범 목록은 매번 홈 데이터에서 다시 계산해 삭제·이동이 바로 반영된다.
class CategoryDetailScreen extends StatefulWidget {
  const CategoryDetailScreen.group({
    super.key,
    required CategoryAxis this.axis,
    required String this.name,
  }) : folderId = null;

  const CategoryDetailScreen.folder({super.key, required String this.folderId})
    : axis = null,
      name = null;

  final CategoryAxis? axis;
  final String? name;
  final String? folderId;

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final collection = context
        .watch<HomeViewModel>()
        .allAlbums
        .where((a) => !a.isWishlist)
        .toList();
    final folders = context.watch<FoldersViewModel>();
    final folder = widget.folderId == null
        ? null
        : folders.byId(widget.folderId!);

    // 보는 중에 폴더가 지워지면 빈 화면 대신 돌아간다
    if (widget.folderId != null && folder == null) {
      return const Scaffold(body: Center(child: Text('폴더가 없어요')));
    }

    final albums = folder != null
        ? FoldersViewModel.albumsOf(folder, collection)
        : albumsInGroup(collection, widget.axis!, widget.name!);
    final query = _query.toLowerCase();
    final visible = albums
        .where(
          (a) =>
              query.isEmpty ||
              a.title.toLowerCase().contains(query) ||
              a.artist.toLowerCase().contains(query),
        )
        .toList();
    final title = folder?.name ?? widget.name!;

    return Scaffold(
      appBar: AppBar(
        title: Text('$title · ${albums.length}장'),
        actions: [
          if (folder != null) ...[
            IconButton(
              key: const ValueKey('folder-add-albums'),
              tooltip: '앨범 넣기',
              icon: const Icon(CupertinoIcons.plus),
              onPressed: () => _addAlbums(context, folders, folder.id, title),
            ),
            PopupMenuButton<String>(
              tooltip: '폴더 메뉴',
              onSelected: (v) => v == 'rename'
                  ? _rename(context, folders, folder.id, folder.name)
                  : _delete(context, folders, folder.id, folder.name),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'rename', child: Text('이름 바꾸기')),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    '폴더 삭제',
                    style: TextStyle(color: context.tokens.danger),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageX,
          0,
          AppSpacing.pageX,
          AppSpacing.tabBarClearance,
        ),
        children: [
          CupertinoSearchTextField(
            placeholder: '앨범·아티스트로 찾기',
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 12),
          AlbumGrid(
            albums: visible,
            emptyMessage: folder != null && albums.isEmpty
                ? '오른쪽 위 + 로 앨범을 넣어 보세요'
                : '찾는 앨범이 없어요',
            menuActionsFor: folder == null
                ? null
                : (album) => [_removeFromFolder(folders, folder.id, album)],
          ),
        ],
      ),
    );
  }

  AlbumMenuAction _removeFromFolder(
    FoldersViewModel folders,
    String folderId,
    Album album,
  ) => AlbumMenuAction(
    label: '폴더에서 빼기',
    icon: CupertinoIcons.folder_badge_minus,
    onSelected: (_) => folders.removeAlbum(folderId, album.id),
  );

  Future<void> _addAlbums(
    BuildContext context,
    FoldersViewModel folders,
    String folderId,
    String name,
  ) async {
    final current = folders.byId(folderId)?.albumIds ?? const [];
    final picked = await Navigator.push<List<String>>(
      context,
      CupertinoPageRoute(
        builder: (_) =>
            FolderPickScreen(title: '$name에 넣을 앨범', initialSelected: current),
      ),
    );
    if (picked == null) return;
    // 고르기 화면에서 해제한 앨범은 폴더에서도 뺀다
    for (final id in current.where((id) => !picked.contains(id))) {
      await folders.removeAlbum(folderId, id);
    }
    await folders.addAlbums(folderId, picked);
  }

  Future<void> _rename(
    BuildContext context,
    FoldersViewModel folders,
    String folderId,
    String current,
  ) async {
    final controller = TextEditingController(text: current);
    String? error;
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('폴더 이름 바꾸기'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(errorText: error),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () {
                error = folders.validateName(
                  controller.text,
                  exceptId: folderId,
                );
                if (error != null) {
                  setState(() {});
                  return;
                }
                Navigator.pop(dialogContext, controller.text);
              },
              child: const Text('바꾸기'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (name != null) await folders.rename(folderId, name);
  }

  Future<void> _delete(
    BuildContext context,
    FoldersViewModel folders,
    String folderId,
    String name,
  ) async {
    HapticService.warning();
    final ok = await ConfirmDialog.show(
      context,
      title: '$name 폴더 삭제',
      content: '폴더만 지우고 앨범은 그대로 남아요.',
      confirmText: '삭제',
      isDestructive: true,
    );
    if (!ok) return;
    await folders.delete(folderId);
    if (context.mounted) Navigator.pop(context);
  }
}

/// 한 기준(장르·레이블 등)의 묶음 목록
class CategoryGroupsScreen extends StatelessWidget {
  const CategoryGroupsScreen({super.key, required this.axis});

  final CategoryAxis axis;

  @override
  Widget build(BuildContext context) {
    final albums = context
        .watch<HomeViewModel>()
        .allAlbums
        .where((a) => !a.isWishlist)
        .toList();
    final groups = groupAlbums(albums, axis);
    final t = context.tokens;

    return Scaffold(
      appBar: AppBar(title: Text(axis.label)),
      body: groups.isEmpty
          ? Center(
              child: Text(
                '${axis.label} 정보가 있는 앨범이 없어요',
                style: TextStyle(color: t.text2),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageX,
                8,
                AppSpacing.pageX,
                AppSpacing.tabBarClearance,
              ),
              itemCount: groups.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 0.5, indent: 16),
              itemBuilder: (context, i) => ListTile(
                tileColor: t.surface,
                title: Text(groups[i].name),
                trailing: Text(
                  '${groups[i].count}장',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: t.text2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                onTap: () => Navigator.push(
                  context,
                  CupertinoPageRoute(
                    builder: (_) => CategoryDetailScreen.group(
                      axis: axis,
                      name: groups[i].name,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
