import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/album.dart';
import '../../models/user_folder.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';
import '../../viewmodels/folders_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/album/album_grid.dart';
import '../../widgets/app_sheet.dart';

/// 새 폴더 시트: 이름 + 넣을 앨범. 만들면 폴더를, 닫으면 null을 돌려준다.
Future<UserFolder?> showNewFolderSheet(
  BuildContext context, {
  List<String> initialAlbumIds = const [],
}) async {
  final folder = await showAppSheet<UserFolder>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _NewFolderSheet(initialAlbumIds: initialAlbumIds),
  );
  if (folder != null && context.mounted) {
    HapticService.success();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${folder.name} 폴더를 만들었어요 · ${folder.albumIds.length}장'),
      ),
    );
  }
  return folder;
}

class _NewFolderSheet extends StatefulWidget {
  const _NewFolderSheet({required this.initialAlbumIds});
  final List<String> initialAlbumIds;

  @override
  State<_NewFolderSheet> createState() => _NewFolderSheetState();
}

class _NewFolderSheetState extends State<_NewFolderSheet> {
  final _name = TextEditingController();
  late List<String> _albumIds = [...widget.initialAlbumIds];
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickAlbums() async {
    final picked = await Navigator.push<List<String>>(
      context,
      CupertinoPageRoute(
        builder: (_) => FolderPickScreen(
          title: _name.text.trim().isEmpty
              ? '새 폴더에 넣을 앨범'
              : '${_name.text.trim()}에 넣을 앨범',
          initialSelected: _albumIds,
        ),
      ),
    );
    if (picked != null) setState(() => _albumIds = picked);
  }

  Future<void> _create() async {
    final folders = context.read<FoldersViewModel>();
    final error = folders.validateName(_name.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _saving = true);
    try {
      final folder = await folders.create(_name.text, _albumIds);
      if (mounted) Navigator.pop(context, folder);
    } catch (e) {
      // 저장 실패는 시트를 닫지 않고 같은 칸에서 알린다(재시도 가능)
      debugPrint('폴더 만들기 실패: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '폴더를 저장하지 못했어요. 다시 시도해 주세요';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = context.watch<HomeViewModel>().allAlbums;
    final chosen = all.where((a) => _albumIds.contains(a.id)).toList();

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.pageX,
        right: AppSpacing.pageX,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.pageX,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('새 폴더', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('folder-name'),
              controller: _name,
              autofocus: true,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(hintText: '폴더 이름', errorText: _error),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 16),
            Text('넣을 앨범 ${chosen.length}장', style: theme.textTheme.bodySmall),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.3,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [for (final a in chosen) AlbumRow(album: a)],
              ),
            ),
            TextButton.icon(
              key: const ValueKey('folder-pick-more'),
              onPressed: _pickAlbums,
              icon: const Icon(CupertinoIcons.plus),
              label: const Text('앨범 더 고르기'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const ValueKey('folder-create'),
              onPressed: _saving ? null : _create,
              child: Text(_saving ? '만드는 중' : '폴더 만들기'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 폴더에 넣을 앨범 고르기(보관함 전체, 이름·아티스트로 찾기). 고른 id 목록을 돌려준다.
class FolderPickScreen extends StatefulWidget {
  const FolderPickScreen({
    super.key,
    required this.title,
    this.initialSelected = const [],
  });

  final String title;
  final List<String> initialSelected;

  @override
  State<FolderPickScreen> createState() => _FolderPickScreenState();
}

class _FolderPickScreenState extends State<FolderPickScreen> {
  late final Set<String> _selected = {...widget.initialSelected};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final query = _query.toLowerCase();
    final albums = context
        .watch<HomeViewModel>()
        .allAlbums
        .where((a) => !a.isWishlist)
        .where(
          (a) =>
              query.isEmpty ||
              a.title.toLowerCase().contains(query) ||
              a.artist.toLowerCase().contains(query),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(CupertinoIcons.xmark),
          tooltip: '닫기',
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('앨범 고르기'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageX),
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          CupertinoSearchTextField(
            placeholder: '보관함에서 찾기',
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 12),
          Material(
            color: t.surface,
            borderRadius: BorderRadius.circular(AppRadius.medium),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final album in albums)
                  Semantics(
                    selected: _selected.contains(album.id),
                    child: AlbumRow(
                      album: album,
                      onTap: () {
                        HapticService.selection();
                        setState(() {
                          if (!_selected.remove(album.id)) {
                            _selected.add(album.id);
                          }
                        });
                      },
                      trailing: Icon(
                        _selected.contains(album.id)
                            ? CupertinoIcons.checkmark_circle_fill
                            : CupertinoIcons.circle,
                        color: _selected.contains(album.id)
                            ? t.brand
                            : t.lineStrong,
                        semanticLabel: '${album.title} 넣기',
                      ),
                    ),
                  ),
                if (albums.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('찾는 앨범이 없어요'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 96),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(AppSpacing.pageX),
        child: FilledButton(
          key: const ValueKey('folder-pick-done'),
          onPressed: () => Navigator.pop(context, _selected.toList()),
          child: Text('${_selected.length}장 넣기'),
        ),
      ),
    );
  }
}

/// 앨범 길게 누르기의 '폴더에 넣기': 폴더마다 넣고 빼기 + 새 폴더
Future<void> showChooseFolderSheet(BuildContext context, Album album) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => Consumer<FoldersViewModel>(
      builder: (context, folders, _) {
        final t = context.tokens;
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
                Text(
                  '${album.title} 넣을 폴더',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                for (final folder in folders.folders)
                  CheckboxListTile(
                    key: ValueKey('choose-folder-${folder.name}'),
                    value: folder.albumIds.contains(album.id),
                    title: Text(folder.name),
                    activeColor: t.brand,
                    onChanged: (on) {
                      HapticService.selection();
                      on == true
                          ? folders.addAlbums(folder.id, [album.id])
                          : folders.removeAlbum(folder.id, album.id);
                    },
                  ),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(sheetContext);
                    await showNewFolderSheet(
                      context,
                      initialAlbumIds: [album.id],
                    );
                  },
                  icon: const Icon(CupertinoIcons.plus),
                  label: const Text('새 폴더'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
