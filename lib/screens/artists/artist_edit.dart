import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/artist.dart';
import '../../services/haptic_service.dart';
import '../../viewmodels/artist_viewmodel.dart';

/// 사진 바꾸기: 갤러리에서 고르기 · (사진이 있으면) 사진 지우기
Future<void> showArtistPhotoSheet(
  BuildContext context,
  ArtistViewModel viewModel, {
  required VoidCallback onChanged,
}) {
  final hasImage = viewModel.currentArtist?.imagePath != null;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('갤러리에서 선택'),
            onTap: () async {
              HapticService.selection();
              Navigator.pop(sheet);
              final picked = await ImagePicker().pickImage(
                source: ImageSource.gallery,
              );
              if (picked == null) return;
              await viewModel.updateArtistImage(picked.path);
              // 저장을 기다리는 동안 화면이 닫혔으면 요약을 새로 만들지 않는다
              if (context.mounted) onChanged();
            },
          ),
          if (hasImage)
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('사진 지우기', style: TextStyle(color: Colors.red)),
              onTap: () async {
                HapticService.warning();
                Navigator.pop(sheet);
                await viewModel.updateArtistImage(null);
                if (context.mounted) onChanged();
              },
            ),
        ],
      ),
    ),
  );
}

/// 정보 편집: 별명(쉼표로 구분)과 소속 그룹(아티스트 이름·별명으로 찾아 추가)
Future<void> showArtistInfoDialog(
  BuildContext context,
  ArtistViewModel viewModel, {
  required VoidCallback onChanged,
}) {
  final artist = viewModel.currentArtist;
  if (artist == null) return Future.value();
  final aliases = TextEditingController(text: artist.aliases.join(', '));
  final groups = List<String>.from(artist.groups);

  return showDialog<void>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setState) => AlertDialog(
        title: const Text('아티스트 정보 편집'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: aliases,
                decoration: const InputDecoration(
                  labelText: '별명',
                  hintText: '쉼표(,)로 구분하여 입력',
                  helperText: '검색할 때 별명으로도 찾아요',
                ),
              ),
              const SizedBox(height: 24),
              Text('소속 그룹', style: Theme.of(dialog).textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final g in groups)
                    InputChip(
                      label: Text(g),
                      onDeleted: () => setState(() => groups.remove(g)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Autocomplete<Artist>(
                optionsBuilder: (value) => value.text.isEmpty
                    ? const Iterable<Artist>.empty()
                    : viewModel.searchArtists(value.text),
                displayStringForOption: (option) => option.name,
                onSelected: (selection) {
                  if (!groups.contains(selection.name)) {
                    setState(() => groups.add(selection.name));
                  }
                },
                fieldViewBuilder: (context, controller, focusNode, _) =>
                    TextField(
                      controller: controller,
                      focusNode: focusNode,
                      decoration: const InputDecoration(
                        labelText: '그룹 추가',
                        hintText: '아티스트 이름 또는 별명 검색',
                        suffixIcon: Icon(Icons.search),
                      ),
                      onSubmitted: (value) {
                        if (value.isNotEmpty && !groups.contains(value)) {
                          setState(() => groups.add(value));
                          controller.clear();
                        }
                      },
                    ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () async {
              // 입력값은 대화상자를 닫기(컨트롤러 정리) 전에 읽는다
              final aliasList = aliases.text
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              Navigator.pop(dialog);
              await viewModel.updateArtistMetadata(aliasList, groups);
              if (context.mounted) onChanged();
            },
            child: const Text('저장'),
          ),
        ],
      ),
    ),
  ).whenComplete(aliases.dispose);
}
