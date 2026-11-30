part of '../add_screen.dart';

/// 앨범 추가 화면의 MusicBrainz·Spotify 검색과 커버 이미지 선택 대화상자.
extension _AddScreenLinkDialogs on _AddScreenState {
  // region MusicBrainz 검색
  Future<void> _showMusicBrainzSearchDialog(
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
            title: const Text('MusicBrainz 앨범 검색'),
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
        // MusicBrainz Lucene 쿼리: artist와 title을 분리하여 정확도 향상
        final queryParts = <String>[];
        if (artist.isNotEmpty) {
          queryParts.add('artist:"$artist"');
        }
        if (title.isNotEmpty) {
          queryParts.add('release:"$title"');
        }
        final query = queryParts.isNotEmpty ? queryParts.join(' AND ') : '';

        if (query.isNotEmpty) {
          final searchResults = await viewModel.searchMusicBrainz(query);
          if (!mounted) {
            return;
          }

          final errorMessage = viewModel.errorMessage;
          if (errorMessage != null) {
            _showApiErrorSnackBar(context, errorMessage);
            viewModel.clearError();
          } else {
            _showMusicBrainzSearchResultsDialog(viewModel, searchResults);
          }
        }
      }
    } finally {
      _disposeDialogController(searchTitleController);
      _disposeDialogController(searchArtistController);
    }
  }

  Future<void> _showMusicBrainzSearchResultsDialog(
    AlbumFormViewModel viewModel,
    List<dynamic> results,
  ) async {
    if (!mounted) {
      return;
    }

    if (results.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('MusicBrainz 검색 결과가 없습니다.')));
      return;
    }

    final theme = Theme.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            'MusicBrainz 검색 결과',
            style: theme.textTheme.headlineSmall,
          ),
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
                final title = result['title'] ?? '제목 없음';
                final artist = result['artist'] ?? '아티스트 없음';
                final year = result['year']?.toString() ?? '';
                final format = result['format'] as String? ?? '';
                return InkWell(
                  onTap: () async {
                    final releaseId = result['id'];
                    if (releaseId != null) {
                      Navigator.pop(dialogContext);
                      await viewModel.loadMusicBrainzAlbumById(releaseId);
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
                        // MusicBrainz 검색 API는 이미지를 제공하지 않음
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.small),
                          child: Container(
                            width: 80,
                            height: 80,
                            color: theme.colorScheme.surface,
                            child: Icon(
                              CupertinoIcons.music_albums,
                              size: 40,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.3,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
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
  // endregion

  Future<void> _showSpotifySearchDialog(AlbumFormViewModel viewModel) async {
    final searchController = TextEditingController(
      text: _controllers.title.text,
    );

    try {
      final query = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Spotify 이미지 검색'),
            content: TextField(
              controller: searchController,
              decoration: const InputDecoration(
                labelText: '검색어 (앨범명/아티스트)',
                hintText: '예: Pink Floyd Dark Side',
              ),
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (value) {
                Navigator.pop(dialogContext, value);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('취소'),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, searchController.text),
                child: const Text('검색'),
              ),
            ],
          );
        },
      );

      if (query != null && query.isNotEmpty && mounted) {
        final results = await viewModel.searchSpotifyForConnect(query);
        if (mounted) {
          final errorMessage = viewModel.errorMessage;
          if (errorMessage != null) {
            _showApiErrorSnackBar(context, errorMessage);
            viewModel.clearError();
          } else {
            _showSpotifyResultsDialog(viewModel, results);
          }
        }
      }
    } finally {
      _disposeDialogController(searchController);
    }
  }

  Future<void> _showSpotifyResultsDialog(
    AlbumFormViewModel viewModel,
    List<Map<String, String>> results,
  ) async {
    if (results.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('검색 결과가 없습니다.')));
      }
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Spotify 검색 결과'),
          content: SizedBox(
            width: double.maxFinite,
            height: 400,
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (context, index) {
                final album = results[index];
                final hasImage =
                    album['image_url'] != null &&
                    album['image_url']!.isNotEmpty;
                return ListTile(
                  leading: hasImage
                      ? Image.network(
                          album['image_url']!,
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                          errorBuilder: (errorContext, error, stackTrace) =>
                              const Icon(CupertinoIcons.music_albums),
                        )
                      : const Icon(CupertinoIcons.music_albums),
                  title: Text(album['title'] ?? ''),
                  subtitle: Text(
                    '${album['artist']} (${album['release_date']})',
                  ),
                  onTap: () {
                    // 1. 다이얼로그 즉시 닫기
                    Navigator.pop(dialogContext);

                    if (hasImage) {
                      // 2. 비동기 업데이트 예약 (부모 컨텍스트 사용 불필요)
                      Future.microtask(() async {
                        if (mounted) {
                          await viewModel.updateFromSpotify(
                            imageUrl: album['image_url']!,
                            linkUrl: album['external_url'],
                          );
                          if (mounted) {
                            _onFieldChanged();
                          }
                        }
                      });
                    } else {
                      // 다이얼로그가 아닌 부모 컨텍스트를 사용하여 스낵바 표시
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('이미지가 없는 앨범입니다.')),
                        );
                      }
                    }
                  },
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

  Future<void> _showDiscogsSearchForImage(AlbumFormViewModel viewModel) async {
    // 기존 검색 로직 재사용 (이미지만 검색 의도)
    final searchController = TextEditingController(
      text: _controllers.title.text,
    );

    try {
      final query = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Discogs 이미지 검색'),
            content: TextField(
              controller: searchController,
              decoration: const InputDecoration(labelText: '검색어'),
              autofocus: true,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('취소'),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, searchController.text),
                child: const Text('검색'),
              ),
            ],
          );
        },
      );

      if (query != null && query.isNotEmpty && mounted) {
        final results = await viewModel.searchByTitleArtist(title: query);
        if (mounted) {
          final errorMessage = viewModel.errorMessage;
          if (errorMessage != null) {
            _showApiErrorSnackBar(context, errorMessage);
            viewModel.clearError();
          } else {
            _showDiscogsImageResults(viewModel, results);
          }
        }
      }
    } finally {
      _disposeDialogController(searchController);
    }
  }

  void _showDiscogsImageResults(
    AlbumFormViewModel viewModel,
    List<dynamic> results,
  ) {
    if (results.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('검색 결과가 없습니다.')));
      }
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('이미지 선택'),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: results.length,
            itemBuilder: (_, index) {
              final item = results[index];
              final thumb = item['thumb'] as String?;
              return InkWell(
                onTap: () async {
                  Navigator.pop(dialogContext);
                  // 썸네일 사용 (고해상도 이미지는 상세 조회 필요)
                  // ID로 상세 정보를 로드하면 다른 입력 정보가 덮어씌워질 수 있으므로 현재는 썸네일 사용
                  if (item['id'] != null) {
                    if (thumb != null) {
                      await viewModel.updateCoverFromUrl(thumb);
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
                  }
                },
                child: thumb != null
                    ? Image.network(
                        thumb,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(CupertinoIcons.photo),
                      )
                    : const Icon(CupertinoIcons.photo),
              );
            },
          ),
        ),
      ),
    );
  }

  void _showImageSourceSelection(BuildContext context) {
    HapticService.lightTap();
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(CupertinoIcons.photo_on_rectangle),
              title: const Text('사진 보관함에서 선택'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final imagePath = await _viewModel.pickImage();
                if (imagePath != null && mounted) {
                  _viewModel.updateCurrentAlbum(
                    _viewModel.currentAlbum!.copyWith(imagePath: imagePath),
                  );
                  _onFieldChanged();
                }
              },
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.music_albums),
              title: const Text('Discogs에서 검색'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showDiscogsSearchForImage(_viewModel);
              },
            ),
            ListTile(
              leading: const Icon(
                CupertinoIcons.music_note,
                color: AppBrandColors.spotify,
              ),
              title: const Text('Spotify에서 검색'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final messenger = ScaffoldMessenger.of(context);
                final configured = await _viewModel.isSpotifyConfigured();
                if (configured && mounted) {
                  _showSpotifySearchDialog(_viewModel);
                } else if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('설정에서 Spotify 키를 입력해주세요.')),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSpotifyLinkSearchDialog(
    AlbumFormViewModel viewModel,
  ) async {
    final searchController = TextEditingController(
      text: _controllers.title.text,
    );

    try {
      final query = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Spotify 링크 검색'),
            content: TextField(
              controller: searchController,
              decoration: const InputDecoration(
                labelText: '검색어 (앨범명/아티스트)',
                hintText: '예: Unhappy Refrain',
              ),
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (value) {
                Navigator.pop(dialogContext, value);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('취소'),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, searchController.text),
                child: const Text('검색'),
              ),
            ],
          );
        },
      );

      if (query != null && query.isNotEmpty && mounted) {
        final results = await viewModel.searchSpotifyForConnect(query);
        if (mounted) {
          final errorMessage = viewModel.errorMessage;
          if (errorMessage != null) {
            _showApiErrorSnackBar(context, errorMessage);
            viewModel.clearError();
          } else {
            _showSpotifyLinkResultsDialog(viewModel, results);
          }
        }
      }
    } finally {
      _disposeDialogController(searchController);
    }
  }

  Future<void> _showSpotifyLinkResultsDialog(
    AlbumFormViewModel viewModel,
    List<Map<String, String>> results,
  ) async {
    if (results.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('검색 결과가 없습니다.')));
      }
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Spotify 링크 검색 결과'),
          content: SizedBox(
            width: double.maxFinite,
            height: 400,
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (context, index) {
                final album = results[index];
                final hasImage =
                    album['image_url'] != null &&
                    album['image_url']!.isNotEmpty;
                return ListTile(
                  leading: hasImage
                      ? Image.network(
                          album['image_url']!,
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                          errorBuilder: (errorContext, error, stackTrace) =>
                              const Icon(CupertinoIcons.music_albums),
                        )
                      : const Icon(CupertinoIcons.music_albums),
                  title: Text(album['title'] ?? ''),
                  subtitle: Text(
                    '${album['artist']} (${album['release_date']})',
                  ),
                  onTap: () {
                    final link = album['external_url'];
                    Navigator.pop(dialogContext);

                    if (link != null && link.isNotEmpty) {
                      if (mounted) {
                        _controllers.link.text = link;
                        _onFieldChanged(); // Trigger save
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Spotify 링크가 적용되었습니다.')),
                        );
                      }
                    } else {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('링크 정보가 없는 앨범입니다.')),
                        );
                      }
                    }
                  },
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

  // endregion
}
