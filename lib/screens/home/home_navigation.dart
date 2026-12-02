import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/haptic_service.dart';
import '../../services/i_album_repository.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../widgets/animation_widgets.dart';
import '../add_screen.dart';
import '../songs/all_songs_screen.dart';
import '../../widgets/app_sheet.dart';

// region 헬퍼 메서드
// 홈 화면과 홈 위젯이 함께 쓰는 이동·정렬 도우미

void navigateToAddScreen(BuildContext context, AlbumView currentView) {
  Navigator.push(
    context,
    AnimatedPageRoute(
      page: AddScreen(isWishlist: currentView == AlbumView.wishlist),
    ),
  );
}

void navigateToAllSongs(BuildContext context, IAlbumRepository repository) {
  Navigator.push(
    context,
    AnimatedPageRoute(page: AllSongsScreen(repository: repository)),
  );
}

void showSortOptions(BuildContext context, HomeViewModel viewModel) async {
  final selected = await showAppSheet<SortOption>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  '정렬 순서',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ...SortOption.values.map((option) {
                return ListTile(
                  leading: Icon(
                    sortOptionIcon(option),
                    color: viewModel.sortOption == option
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(
                    sortOptionText(option),
                    style: TextStyle(
                      fontWeight: viewModel.sortOption == option
                          ? FontWeight.bold
                          : null,
                      color: viewModel.sortOption == option
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                  ),
                  trailing: viewModel.sortOption == option
                      ? Icon(
                          CupertinoIcons.checkmark,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.pop(context, option),
                );
              }),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
    },
  );

  if (selected != null) {
    HapticService.selection();
    viewModel.setSortOption(selected);
  }
}

String sortOptionText(SortOption option) {
  switch (option) {
    case SortOption.custom:
      return '사용자 지정';
    case SortOption.artist:
      return '아티스트';
    case SortOption.title:
      return '앨범명';
    case SortOption.dateDescending:
      return '발매일 (최신순)';
    case SortOption.dateAscending:
      return '발매일 (오래된순)';
  }
}

IconData sortOptionIcon(SortOption option) {
  switch (option) {
    case SortOption.custom:
      return CupertinoIcons.textformat_abc;
    case SortOption.artist:
      return CupertinoIcons.person;
    case SortOption.title:
      return CupertinoIcons.music_albums;
    case SortOption.dateDescending:
      return CupertinoIcons.arrow_down;
    case SortOption.dateAscending:
      return CupertinoIcons.arrow_up;
  }
}
// endregion
