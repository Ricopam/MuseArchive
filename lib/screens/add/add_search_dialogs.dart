part of '../add_screen.dart';

/// 앨범 추가 화면의 바코드·Discogs·VocaDB 검색 대화상자.
/// 화면 상태(_controllers·_viewModel)를 그대로 쓰므로 같은 라이브러리의 확장으로 둔다.
extension _AddScreenSearchDialogs on _AddScreenState {
  // region 기능 메서드
  // --- Actions ---

  Future<void> _scanBarcode(
    BuildContext context,
    AlbumFormViewModel viewModel,
  ) async {
    final navigator = Navigator.of(context);
    final result = widget.barcodeScan != null
        ? await widget.barcodeScan!()
        : await navigator.push<String>(
            MaterialPageRoute(
              builder: (routeContext) => const BarcodeScannerScreen(),
            ),
          );
    if (result != null && mounted) {
      await viewModel.searchByBarcode(result);
      if (!mounted) {
        return;
      }
      final errorMessage = viewModel.errorMessage;
      if (errorMessage != null) {
        _showApiErrorSnackBar(this.context, errorMessage);
        viewModel.clearError();
        return;
      }
      _onFieldChanged();
    }
  }

  Future<void> _showSearchDialog(
    BuildContext context,
    AlbumFormViewModel viewModel,
  ) async {
    final searchTitleController = TextEditingController(
      text: _controllers.title.text,
    );
    final searchArtistController = TextEditingController(
      text: _controllers.artist.text,
    );

    try {
      final result = await showDialog<Map<String, String>>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Discogs 앨범 검색'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: searchArtistController,
                  decoration: const InputDecoration(labelText: '아티스트 (선택 사항)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: searchTitleController,
                  decoration: const InputDecoration(labelText: '앨범 제목'),
                  autofocus: true,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('취소'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, {
                  'artist': searchArtistController.text,
                  'title': searchTitleController.text,
                }),
                child: const Text('검색'),
              ),
            ],
          );
        },
      );

      if (result != null && mounted) {
        final artist = result['artist']?.trim();
        final title = result['title']?.trim();

        if ((title != null && title.isNotEmpty) ||
            (artist != null && artist.isNotEmpty)) {
          final searchResults = await viewModel.searchByTitleArtist(
            artist: artist,
            title: title,
          );
          if (context.mounted) {
            final errorMessage = viewModel.errorMessage;
            if (errorMessage != null) {
              _showApiErrorSnackBar(context, errorMessage);
              viewModel.clearError();
            } else {
              _showSearchResultsDialog(viewModel, searchResults);
            }
          }
        }
      }
    } finally {
      _disposeDialogController(searchTitleController);
      _disposeDialogController(searchArtistController);
    }
  }

  Future<void> _showSearchResultsDialog(
    AlbumFormViewModel viewModel,
    List<dynamic> results,
  ) async {
    if (!mounted) {
      return;
    }

    if (results.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('검색 결과가 없습니다.')));
      return;
    }

    final theme = Theme.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('앨범 검색 결과', style: theme.textTheme.headlineSmall),
          contentPadding: const EdgeInsets.symmetric(
            vertical: 20.0,
            horizontal: 8,
          ),
          content: SizedBox(
            width: MediaQuery.of(context).size.width * 0.9,
            height: MediaQuery.of(context).size.height * 0.7,
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (_, index) {
                final result = results[index];
                final imageUrl = result['thumb'] as String?;
                final title = result['title'] ?? '제목 없음';
                final artist = result['artist'] ?? '아티스트 없음';
                final year = result['year']?.toString() ?? '';
                final format = result['format'] as String? ?? '';

                return InkWell(
                  onTap: () async {
                    HapticService.selection();
                    final releaseId = result['id'];
                    if (releaseId != null) {
                      Navigator.pop(dialogContext);
                      await viewModel.loadAlbumById(releaseId);
                      if (!mounted) {
                        return;
                      }
                      final errorMessage = viewModel.errorMessage;
                      if (errorMessage != null) {
                        _showApiErrorSnackBar(context, errorMessage);
                        viewModel.clearError();
                        return;
                      }
                      _onFieldChanged();
                    }
                  },
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Album Art
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.small),
                          child: Container(
                            width: 80,
                            height: 80,
                            color: theme.colorScheme.surface,
                            child: imageUrl != null && imageUrl.isNotEmpty
                                ? Image.network(
                                    imageUrl,
                                    fit: BoxFit.cover,
                                    loadingBuilder:
                                        (context, child, loadingProgress) {
                                          if (loadingProgress == null) {
                                            return child;
                                          }
                                          return Center(
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.0,
                                              value:
                                                  loadingProgress
                                                          .expectedTotalBytes !=
                                                      null
                                                  ? loadingProgress
                                                            .cumulativeBytesLoaded /
                                                        loadingProgress
                                                            .expectedTotalBytes!
                                                  : null,
                                            ),
                                          );
                                        },
                                    errorBuilder:
                                        (context, error, stackTrace) => Icon(
                                          CupertinoIcons.music_note,
                                          size: 40,
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.5),
                                        ),
                                  )
                                : Icon(
                                    CupertinoIcons.music_note,
                                    size: 40,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Album Info
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                artist,
                                style: theme.textTheme.bodyMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '$year · $format',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('닫기'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showVocadbSearchDialog(
    BuildContext context,
    AlbumFormViewModel viewModel,
  ) async {
    final searchTitleController = TextEditingController(
      text: _controllers.title.text,
    );
    final searchArtistController = TextEditingController(
      text: _controllers.artist.text,
    );

    try {
      final result = await showDialog<Map<String, String>>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('VocaDB 앨범 검색'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: searchArtistController,
                  decoration: const InputDecoration(labelText: '아티스트 (선택 사항)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: searchTitleController,
                  decoration: const InputDecoration(labelText: '앨범 제목'),
                  autofocus: true,
                  onSubmitted: (_) => Navigator.pop(dialogContext, {
                    'artist': searchArtistController.text,
                    'title': searchTitleController.text,
                  }),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('취소'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, {
                  'artist': searchArtistController.text,
                  'title': searchTitleController.text,
                }),
                child: const Text('검색'),
              ),
            ],
          );
        },
      );

      if (result != null && mounted) {
        final artist = result['artist']?.trim() ?? '';
        final title = result['title']?.trim() ?? '';
        final query = [artist, title].where((s) => s.isNotEmpty).join(' ');

        if (query.isNotEmpty) {
          final searchResults = await viewModel.searchVocadb(query);
          if (context.mounted) {
            final errorMessage = viewModel.errorMessage;
            if (errorMessage != null) {
              _showApiErrorSnackBar(context, errorMessage);
              viewModel.clearError();
            } else {
              _showVocadbSearchResultsDialog(viewModel, searchResults);
            }
          }
        }
      }
    } finally {
      _disposeDialogController(searchTitleController);
      _disposeDialogController(searchArtistController);
    }
  }

  Future<void> _showVocadbSearchResultsDialog(
    AlbumFormViewModel viewModel,
    List<dynamic> results,
  ) async {
    if (!mounted) {
      return;
    }

    if (results.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('VocaDB 검색 결과가 없습니다.')));
      return;
    }

    final theme = Theme.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('VocaDB 검색 결과', style: theme.textTheme.headlineSmall),
          contentPadding: const EdgeInsets.symmetric(
            vertical: 20.0,
            horizontal: 8,
          ),
          content: SizedBox(
            width: MediaQuery.of(context).size.width * 0.9,
            height: MediaQuery.of(context).size.height * 0.7,
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (_, index) {
                final result = results[index];
                final imageUrl = result['thumb'] as String?;
                final title = result['title'] ?? '제목 없음';
                final artist = result['artist'] ?? '아티스트 없음';
                final year = result['year']?.toString() ?? '';
                final format = result['format'] as String? ?? '';

                return InkWell(
                  onTap: () async {
                    final releaseId = result['id'];
                    if (releaseId != null) {
                      Navigator.pop(dialogContext);
                      await viewModel.loadVocadbAlbumById(releaseId);
                      if (!mounted) {
                        return;
                      }
                      final errorMessage = viewModel.errorMessage;
                      if (errorMessage != null) {
                        _showApiErrorSnackBar(context, errorMessage);
                        viewModel.clearError();
                        return;
                      }
                      final imageWarning = viewModel.vocadbImageWarningMessage;
                      if (imageWarning != null) {
                        InfoSnackBar.show(context, imageWarning);
                        viewModel.clearVocadbImageWarning();
                      }
                      _onFieldChanged();
                    }
                  },
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Album Art
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.small),
                          child: Container(
                            width: 80,
                            height: 80,
                            color: theme.colorScheme.surface,
                            child: imageUrl != null && imageUrl.isNotEmpty
                                ? Image.network(
                                    imageUrl,
                                    fit: BoxFit.cover,
                                    loadingBuilder:
                                        (context, child, loadingProgress) {
                                          if (loadingProgress == null) {
                                            return child;
                                          }
                                          return Center(
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.0,
                                              value:
                                                  loadingProgress
                                                          .expectedTotalBytes !=
                                                      null
                                                  ? loadingProgress
                                                            .cumulativeBytesLoaded /
                                                        loadingProgress
                                                            .expectedTotalBytes!
                                                  : null,
                                            ),
                                          );
                                        },
                                    errorBuilder:
                                        (errorContext, error, stackTrace) =>
                                            Icon(
                                              CupertinoIcons.music_note,
                                              size: 40,
                                              color: theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.5),
                                            ),
                                  )
                                : Icon(
                                    CupertinoIcons.music_note,
                                    size: 40,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Album Info
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                artist,
                                style: theme.textTheme.bodyMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '$year${format.isNotEmpty ? ' · $format' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('닫기'),
            ),
          ],
        );
      },
    );
  }
}
