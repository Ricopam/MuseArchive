import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/discogs_service.dart';
import '../services/haptic_service.dart';
import '../services/i_album_repository.dart';
import '../services/spotify_service.dart';
import '../services/theme_manager.dart';
import '../services/update_service.dart';
import '../utils/design_system.dart';
import '../widgets/common_widgets.dart';
import 'settings/setlist_fm_settings_card.dart';

// region 설정 화면 메인
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _apiTokenController = TextEditingController();
  final TextEditingController _spotifyClientIdController =
      TextEditingController();
  final TextEditingController _spotifyClientSecretController =
      TextEditingController();

  bool _isLoading = false;
  bool _isDarkMode = false;
  String _currentVersion = '1.0.0';

  // region 라이프사이클
  @override
  void initState() {
    super.initState();
    _loadCredentials();
    _isDarkMode = themeNotifier.value == ThemeMode.dark;
    themeNotifier.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    _apiTokenController.dispose();
    _spotifyClientIdController.dispose();
    _spotifyClientSecretController.dispose();
    themeNotifier.removeListener(_onThemeChanged);
    super.dispose();
  }
  // endregion

  // region 기능 메서드
  IAlbumRepository get _repository => context.read<IAlbumRepository>();

  SpotifyService get _spotifyService => context.read<SpotifyService>();

  DiscogsService get _discogsService => context.read<DiscogsService>();

  UpdateService get _updateService => context.read<UpdateService>();

  void _onThemeChanged() {
    if (mounted) {
      setState(() {
        _isDarkMode = themeNotifier.value == ThemeMode.dark;
      });
    }
  }

  void _toggleDarkMode(bool value) {
    HapticService.toggle();
    saveTheme(value);
  }

  Future<void> _loadCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    final discogsToken = prefs.getString('discogs_api_token') ?? '';
    final spotifyId = prefs.getString(SpotifyService.clientIdPrefsKey) ?? '';
    final spotifySecret =
        prefs.getString(SpotifyService.clientSecretPrefsKey) ?? '';
    final version = await _updateService.getEffectiveCurrentVersion();

    if (!mounted) return;

    setState(() {
      _apiTokenController.text = discogsToken;
      _spotifyClientIdController.text = spotifyId;
      _spotifyClientSecretController.text = spotifySecret;
      _currentVersion = version;
    });
  }

  Future<void> _checkForUpdates() async {
    HapticService.lightTap();
    setState(() => _isLoading = true);
    try {
      final updateInfo = await _updateService.checkForUpdate();
      if (!mounted) return;

      if (updateInfo != null) {
        _showUpdateDialog(updateInfo);
      } else {
        SuccessSnackBar.show(context, '현재 최신 버전을 사용 중입니다.');
      }
    } catch (e) {
      if (mounted) ErrorSnackBar.show(context, '업데이트 확인 실패: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showUpdateDialog(UpdateInfo info) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return _UpdateDialog(
          info: info,
          updateService: _updateService,
          onInstallComplete: (version) {
            if (mounted) setState(() => _currentVersion = version);
          },
        );
      },
    );
  }

  Future<void> _saveApiToken() async {
    HapticService.lightTap();
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('discogs_api_token', _apiTokenController.text);
      if (mounted) {
        SuccessSnackBar.show(context, 'Discogs 토큰이 저장되었습니다.');
      }
    } catch (e) {
      if (mounted) {
        ErrorSnackBar.show(context, '저장 실패: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveSpotifyCredentials() async {
    HapticService.lightTap();
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        SpotifyService.clientIdPrefsKey,
        _spotifyClientIdController.text,
      );
      await prefs.setString(
        SpotifyService.clientSecretPrefsKey,
        _spotifyClientSecretController.text,
      );
      if (mounted) {
        SuccessSnackBar.show(context, 'Spotify 키가 저장되었습니다.');
      }
    } catch (e) {
      if (mounted) {
        ErrorSnackBar.show(context, '저장 실패: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _testDiscogsConnection() async {
    HapticService.lightTap();
    setState(() => _isLoading = true);
    try {
      // 테스트 전 현재 입력값으로 설정 업데이트

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('discogs_api_token', _apiTokenController.text);

      final success = await _discogsService.testConnection();
      if (mounted) {
        if (success) {
          SuccessSnackBar.show(context, 'Discogs 연결 성공!');
        } else {
          ErrorSnackBar.show(context, 'Discogs 연결 실패. 토큰을 확인하세요.');
        }
      }
    } catch (e) {
      if (mounted) ErrorSnackBar.show(context, '테스트 오류: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _testSpotifyConnection() async {
    HapticService.lightTap();
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        SpotifyService.clientIdPrefsKey,
        _spotifyClientIdController.text,
      );
      await prefs.setString(
        SpotifyService.clientSecretPrefsKey,
        _spotifyClientSecretController.text,
      );

      final success = await _spotifyService.testConnection();
      if (mounted) {
        if (success) {
          SuccessSnackBar.show(context, 'Spotify 연결 성공!');
        } else {
          ErrorSnackBar.show(context, 'Spotify 연결 실패. 키를 확인하세요.');
        }
      }
    } catch (e) {
      if (mounted) ErrorSnackBar.show(context, '테스트 오류: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _createBackup() async {
    HapticService.lightTap();
    setState(() => _isLoading = true);
    try {
      final success = await _repository.saveBackupToDevice();
      if (mounted) {
        if (success) {
          SuccessSnackBar.show(context, '백업이 생성되었습니다.');
        } else {
          ErrorSnackBar.show(context, '백업 생성에 실패했습니다.');
        }
      }
    } catch (e) {
      if (mounted) {
        ErrorSnackBar.show(context, '백업 생성 중 오류: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _shareBackup() async {
    HapticService.lightTap();
    setState(() => _isLoading = true);
    try {
      final success = await _repository.shareBackup();
      if (mounted) {
        if (success) {
          SuccessSnackBar.show(context, '백업 공유가 시작되었습니다.');
        } else {
          ErrorSnackBar.show(context, '백업 공유에 실패했습니다.');
        }
      }
    } catch (e) {
      if (mounted) {
        ErrorSnackBar.show(context, '백업 공유 중 오류: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _restoreBackup() async {
    HapticService.lightTap();
    final confirm = await ConfirmDialog.show(
      context,
      title: '백업 복원',
      content: '현재 데이터가 모두 삭제되고 백업 데이터로 복원됩니다. 계속하시겠습니까?',
      confirmText: '복원',
      isDestructive: true,
    );

    if (!confirm) return;

    setState(() => _isLoading = true);
    try {
      final success = await _repository.importBackup();
      if (mounted) {
        if (success) {
          final skipped = _repository.lastBackupSkippedCount;
          SuccessSnackBar.show(
            context,
            skipped > 0
                ? '백업이 복원되었습니다. (호환되지 않는 $skipped개 항목 제외)'
                : '백업이 복원되었습니다.',
          );
        } else {
          final reason = _repository.lastBackupRestoreError;
          ErrorSnackBar.show(
            context,
            reason == null || reason.isEmpty
                ? '백업 복원에 실패했습니다.'
                : '백업 복원에 실패했습니다. ($reason)',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ErrorSnackBar.show(context, '백업 복원 중 오류: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
  // endregion

  // region 메인 UI
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final description = theme.textTheme.bodyMedium?.copyWith(color: t.text2);

    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: LoadingOverlay(
        isLoading: _isLoading,
        child: ListView(
          // 떠 있는 탭바에 마지막 항목이 가리지 않게 아래 여백을 둔다
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageX,
            16,
            AppSpacing.pageX,
            AppSpacing.tabBarClearance,
          ),
          children: [
            const _SectionTitle('앱 설정', isFirst: true),
            _Group(
              child: ListTile(
                // 시안 settings: 다크 모드 = 달, 백업 = 보관 상자, 업데이트 확인 = 둥근 화살표
                leading: Icon(CupertinoIcons.moon, color: t.brand),
                title: const Text('다크 모드'),
                trailing: Switch(
                  value: _isDarkMode,
                  onChanged: _toggleDarkMode,
                ),
              ),
            ),
            const _SectionTitle('Discogs API'),
            Text('Discogs API 토큰을 입력하여 앨범 정보를 검색할 수 있습니다.', style: description),
            const SizedBox(height: 16),
            _Group(
              padding: const EdgeInsets.all(AppSpacing.blockPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _apiTokenController,
                    decoration: InputDecoration(
                      labelText: 'Discogs API Token',
                      hintText: '토큰을 입력하세요',
                      suffixIcon: IconButton(
                        tooltip: '토큰 발급 방법',
                        icon: const Icon(CupertinoIcons.question_circle),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('API 토큰 발급'),
                              content: const Text(
                                '1. discogs.com에 로그인\n'
                                '2. Settings > Developers\n'
                                '3. Generate new token\n'
                                '4. 생성된 토큰 복사',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('확인'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _TestAndSaveButtons(
                    onTest: _testDiscogsConnection,
                    onSave: _saveApiToken,
                  ),
                ],
              ),
            ),
            const _SectionTitle('Spotify API'),
            Text(
              'Spotify Client ID와 Secret을 입력하여 고화질 앨범 아트를 검색할 수 있습니다.',
              style: description,
            ),
            const SizedBox(height: 16),
            _Group(
              padding: const EdgeInsets.all(AppSpacing.blockPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _spotifyClientIdController,
                    decoration: const InputDecoration(
                      labelText: 'Client ID',
                      hintText: 'Client ID 입력',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _spotifyClientSecretController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Client Secret',
                      hintText: 'Client Secret 입력',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _TestAndSaveButtons(
                    onTest: _testSpotifyConnection,
                    onSave: _saveSpotifyCredentials,
                  ),
                ],
              ),
            ),
            // setlist.fm 키 입력(별도 위젯 — 설정 화면 크기 증가 방지)
            const SetlistFmSettingsCard(),
            const _SectionTitle('백업 및 복원'),
            Text('앨범 데이터를 백업하거나 복원할 수 있습니다.', style: description),
            const SizedBox(height: 16),
            _Group(
              child: Column(
                children: [
                  _ActionRow(
                    icon: CupertinoIcons.archivebox,
                    title: '백업 생성',
                    subtitle: '현재 데이터를 백업 파일로 저장합니다.',
                    onTap: _createBackup,
                  ),
                  const Divider(height: 1, indent: 56),
                  _ActionRow(
                    icon: CupertinoIcons.square_arrow_up,
                    title: '백업 공유',
                    subtitle: '백업 파일을 다른 앱으로 공유합니다.',
                    onTap: _shareBackup,
                  ),
                  const Divider(height: 1, indent: 56),
                  _ActionRow(
                    icon: CupertinoIcons.arrow_counterclockwise,
                    title: '백업 복원',
                    subtitle: '백업 파일에서 데이터를 복원합니다.',
                    onTap: _restoreBackup,
                  ),
                ],
              ),
            ),
            const _SectionTitle('앱 정보'),
            _Group(
              padding: const EdgeInsets.all(AppSpacing.blockPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('MuseArchive', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('Version $_currentVersion', style: description),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _checkForUpdates,
                    icon: const Icon(
                      CupertinoIcons.arrow_2_circlepath,
                      size: 18,
                    ),
                    label: const Text('업데이트 확인'),
                  ),
                  const SizedBox(height: 8),
                  Text('나만의 앨범 컬렉션을 관리하세요.', style: description),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 설정 묶음 제목. 묶음 사이 간격(32)을 제목 위에 둔다(첫 묶음은 제외).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.isFirst = false});

  final String title;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 0 : 32, bottom: 8),
      child: Text(title, style: Theme.of(context).textTheme.titleLarge),
    );
  }
}

/// grouped 칸: 바탕 위 카드색 칸. 그림자 없이 배경 단계로만 위계를 만든다(HIG grouped 목록).
class _Group extends StatelessWidget {
  const _Group({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.tokens.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 연결 확인(보조) + 저장(주 행동) 버튼 한 줄
class _TestAndSaveButtons extends StatelessWidget {
  const _TestAndSaveButtons({required this.onTest, required this.onSave});

  final VoidCallback onTest;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(onPressed: onTest, child: const Text('연결 확인')),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton(onPressed: onSave, child: const Text('저장')),
        ),
      ],
    );
  }
}

/// 백업 묶음의 한 줄: 아이콘·제목·설명·펼침 표시
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListTile(
      leading: Icon(icon, color: t.brand),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Icon(CupertinoIcons.chevron_forward, size: 18, color: t.text2),
      onTap: onTap,
    );
  }
}
// endregion

// region 업데이트 다이얼로그
/// 인앱 다운로드 진행률 및 설치를 처리하는 다이얼로그
class _UpdateDialog extends StatefulWidget {
  final UpdateInfo info;
  final UpdateService updateService;
  final void Function(String version)? onInstallComplete;

  const _UpdateDialog({
    required this.info,
    required this.updateService,
    this.onInstallComplete,
  });

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _isDownloading = false;
  bool _installComplete = false;
  double _progress = 0.0;
  String? _error;

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _progress = 0.0;
      _error = null;
    });

    try {
      await widget.updateService.downloadAndInstallApk(
        widget.info.downloadUrl,
        (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      // 설치 트리거 성공 시 버전 기록
      await widget.updateService.saveInstalledVersion(
        widget.info.latestVersion,
      );
      widget.onInstallComplete?.call(widget.info.latestVersion);
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _installComplete = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _error = '다운로드 실패: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final t = context.tokens;

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            _installComplete
                ? CupertinoIcons.checkmark_circle_fill
                : _isDownloading
                ? CupertinoIcons.arrow_down_circle
                : CupertinoIcons.arrow_down_to_line,
            color: _installComplete ? t.success : t.brand,
          ),
          const SizedBox(width: 12),
          Text(
            _installComplete
                ? '설치 완료'
                : _isDownloading
                ? '다운로드 중...'
                : '새로운 버전 업데이트',
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '새로운 버전 v${widget.info.latestVersion}이 준비되었습니다.',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          if (_installComplete) ...[
            const SizedBox(height: 16),
            const Text('업데이트가 설치되었습니다.\n앱을 재시작하면 새 버전이 적용됩니다.'),
          ],
          if (!_isDownloading && !_installComplete) ...[
            const SizedBox(height: 12),
            Text('업데이트 내용:', style: textTheme.bodySmall),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 200),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.fill,
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: SingleChildScrollView(
                child: Text(
                  widget.info.releaseNotes,
                  style: textTheme.bodyMedium?.copyWith(color: t.text2),
                ),
              ),
            ),
          ],
          if (_isDownloading) ...[
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 8,
                backgroundColor: t.line,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${(_progress * 100).toStringAsFixed(0)}%',
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: t.text2,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: textTheme.bodySmall?.copyWith(color: t.danger),
            ),
          ],
        ],
      ),
      actions: [
        if (!_isDownloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('나중에'),
          ),
        if (!_isDownloading)
          FilledButton(onPressed: _startDownload, child: const Text('지금 업데이트')),
      ],
    );
  }
}

// endregion
