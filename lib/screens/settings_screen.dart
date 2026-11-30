import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/discogs_service.dart';
import '../services/haptic_service.dart';
import '../services/i_album_repository.dart';
import '../services/setlist_fm_service.dart';
import '../services/spotify_service.dart';
import '../services/theme_manager.dart';
import '../services/update_service.dart';
import '../utils/design_system.dart';
import '../widgets/common_widgets.dart';
import '../widgets/large_title_scaffold.dart';
import 'settings/setlist_fm_key_fields.dart';

// region 설정 화면 메인
/// 시안 settings: API 연결(서비스별 줄 → 시트에서 키 입력) · 데이터(백업·복원) · 앱(다크 모드·업데이트)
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

  /// 저장·연결 확인·백업처럼 오래 걸리는 작업 중인지(화면과 시트가 함께 본다)
  final ValueNotifier<bool> _busy = ValueNotifier(false);
  bool _isDarkMode = false;
  String _currentVersion = '1.0.0';

  // 서비스별 키가 저장돼 있는지(연결 성공 여부가 아니라 키 입력 여부)
  bool _hasDiscogsKey = false;
  bool _hasSpotifyKey = false;
  bool _hasSetlistKey = false;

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
    _busy.dispose();
    themeNotifier.removeListener(_onThemeChanged);
    super.dispose();
  }
  // endregion

  // region 기능 메서드
  IAlbumRepository get _repository => context.read<IAlbumRepository>();

  SpotifyService get _spotifyService => context.read<SpotifyService>();

  DiscogsService get _discogsService => context.read<DiscogsService>();

  UpdateService get _updateService => context.read<UpdateService>();

  bool get _spotifyFieldsFilled =>
      _spotifyClientIdController.text.trim().isNotEmpty &&
      _spotifyClientSecretController.text.trim().isNotEmpty;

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
    final setlistKey = await SetlistFmService.readApiKey() ?? '';
    final version = await _updateService.getEffectiveCurrentVersion();

    if (!mounted) return;

    setState(() {
      _apiTokenController.text = discogsToken;
      _spotifyClientIdController.text = spotifyId;
      _spotifyClientSecretController.text = spotifySecret;
      _hasDiscogsKey = discogsToken.trim().isNotEmpty;
      _hasSpotifyKey = _spotifyFieldsFilled;
      _hasSetlistKey = setlistKey.trim().isNotEmpty;
      _currentVersion = version;
    });
  }

  /// 오래 걸리는 작업을 하나씩만 돌리고, 도는 동안 버튼을 막는다
  Future<void> _runBusy(Future<void> Function() task) async {
    if (_busy.value) return;
    _busy.value = true;
    try {
      await task();
    } finally {
      if (mounted) _busy.value = false;
    }
  }

  Future<void> _checkForUpdates() async {
    HapticService.lightTap();
    await _runBusy(() async {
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
      }
    });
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

  // 저장 성공은 시트를 닫고 설정 화면에 알리고, 연결 확인·저장 실패는 시트 안 [result] 줄에 보인다
  /// 저장 성공: 시트가 아직 맨 위에 있으면 닫고(두 번 눌러도 설정 화면은 닫지 않음) 설정 화면에 알린다.
  /// 저장 중 시트가 이미 닫혔으면 [sheet]는 null이다.
  void _closeSheetAndNotify(BuildContext? sheet, String message) {
    final isSheetOnTop =
        sheet != null && (ModalRoute.of(sheet)?.isCurrent ?? false);
    if (isSheetOnTop) Navigator.pop(sheet);
    SuccessSnackBar.show(context, message);
  }

  /// 연결 확인도 입력값을 저장하므로 '설정됨' 표시를 저장된 값에 맞춘다
  void _syncKeyBadges() {
    if (!mounted) return;
    setState(() {
      _hasDiscogsKey = _apiTokenController.text.trim().isNotEmpty;
      _hasSpotifyKey = _spotifyFieldsFilled;
    });
  }

  Future<void> _saveApiToken(
    BuildContext sheet,
    ValueNotifier<_SheetResult?> result,
  ) async {
    HapticService.lightTap();
    await _runBusy(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('discogs_api_token', _apiTokenController.text);
        if (!mounted) return;
        _syncKeyBadges();
        _closeSheetAndNotify(
          sheet.mounted ? sheet : null,
          'Discogs 토큰이 저장되었습니다.',
        );
      } catch (e) {
        result.value = (ok: false, message: '저장 실패: $e');
      }
    });
  }

  Future<void> _saveSpotifyCredentials(
    BuildContext sheet,
    ValueNotifier<_SheetResult?> result,
  ) async {
    HapticService.lightTap();
    await _runBusy(() async {
      try {
        await _writeSpotifyCredentials();
        if (!mounted) return;
        _syncKeyBadges();
        _closeSheetAndNotify(
          sheet.mounted ? sheet : null,
          'Spotify 키가 저장되었습니다.',
        );
      } catch (e) {
        result.value = (ok: false, message: '저장 실패: $e');
      }
    });
  }

  Future<void> _writeSpotifyCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      SpotifyService.clientIdPrefsKey,
      _spotifyClientIdController.text,
    );
    await prefs.setString(
      SpotifyService.clientSecretPrefsKey,
      _spotifyClientSecretController.text,
    );
  }

  Future<void> _testDiscogsConnection(
    ValueNotifier<_SheetResult?> result,
  ) async {
    HapticService.lightTap();
    await _runBusy(() async {
      try {
        // 테스트 전 현재 입력값으로 설정 업데이트
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('discogs_api_token', _apiTokenController.text);

        final success = await _discogsService.testConnection();
        _syncKeyBadges();
        result.value = success
            ? (ok: true, message: 'Discogs 연결 성공!')
            : (ok: false, message: 'Discogs 연결 실패. 토큰을 확인하세요.');
      } catch (e) {
        result.value = (ok: false, message: '테스트 오류: $e');
      }
    });
  }

  Future<void> _testSpotifyConnection(
    ValueNotifier<_SheetResult?> result,
  ) async {
    HapticService.lightTap();
    await _runBusy(() async {
      try {
        await _writeSpotifyCredentials();

        final success = await _spotifyService.testConnection();
        _syncKeyBadges();
        result.value = success
            ? (ok: true, message: 'Spotify 연결 성공!')
            : (ok: false, message: 'Spotify 연결 실패. 키를 확인하세요.');
      } catch (e) {
        result.value = (ok: false, message: '테스트 오류: $e');
      }
    });
  }

  Future<void> _createBackup() async {
    HapticService.lightTap();
    await _runBusy(() async {
      try {
        final success = await _repository.saveBackupToDevice();
        if (!mounted) return;
        if (success) {
          SuccessSnackBar.show(context, '백업이 생성되었습니다.');
        } else {
          ErrorSnackBar.show(context, '백업 생성에 실패했습니다.');
        }
      } catch (e) {
        if (mounted) ErrorSnackBar.show(context, '백업 생성 중 오류: $e');
      }
    });
  }

  Future<void> _shareBackup() async {
    HapticService.lightTap();
    await _runBusy(() async {
      try {
        final success = await _repository.shareBackup();
        if (!mounted) return;
        if (success) {
          SuccessSnackBar.show(context, '백업 공유가 시작되었습니다.');
        } else {
          ErrorSnackBar.show(context, '백업 공유에 실패했습니다.');
        }
      } catch (e) {
        if (mounted) ErrorSnackBar.show(context, '백업 공유 중 오류: $e');
      }
    });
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

    await _runBusy(() async {
      try {
        final success = await _repository.importBackup();
        if (!mounted) return;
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
      } catch (e) {
        if (mounted) ErrorSnackBar.show(context, '백업 복원 중 오류: $e');
      }
    });
  }

  void _showDiscogsTokenHelp(BuildContext context) {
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
  }
  // endregion

  // region 시트
  void _openDiscogsSheet() {
    HapticService.lightTap();
    _showSettingsSheet(
      title: 'Discogs',
      description: 'Discogs API 토큰을 입력하여 앨범 정보를 검색할 수 있습니다.',
      builder: (sheet, result) => [
        TextField(
          controller: _apiTokenController,
          decoration: InputDecoration(
            labelText: 'Discogs API Token',
            hintText: '토큰을 입력하세요',
            suffixIcon: IconButton(
              tooltip: '토큰 발급 방법',
              icon: const Icon(CupertinoIcons.question_circle),
              onPressed: () => _showDiscogsTokenHelp(sheet),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _TestAndSaveButtons(
          busy: _busy,
          onTest: () => _testDiscogsConnection(result),
          onSave: () => _saveApiToken(sheet, result),
        ),
      ],
    );
  }

  void _openSpotifySheet() {
    HapticService.lightTap();
    _showSettingsSheet(
      title: 'Spotify',
      description: 'Spotify Client ID와 Secret을 입력하여 고화질 앨범 아트를 검색할 수 있습니다.',
      builder: (sheet, result) => [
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
          busy: _busy,
          onTest: () => _testSpotifyConnection(result),
          onSave: () => _saveSpotifyCredentials(sheet, result),
        ),
      ],
    );
  }

  void _openSetlistFmSheet() {
    HapticService.lightTap();
    _showSettingsSheet(
      title: 'setlist.fm',
      description: '공연 셋리스트를 불러와요. 비상업 용도로 무료이며 키는 이 기기에만 저장돼요.',
      builder: (sheet, result) => [
        SetlistFmKeyFields(
          onSaved: (key) {
            if (!mounted) return;
            setState(() => _hasSetlistKey = key.isNotEmpty);
            _closeSheetAndNotify(
              sheet.mounted ? sheet : null,
              'setlist.fm 키를 저장했어요',
            );
          },
          onError: (message) => result.value = (ok: false, message: message),
        ),
      ],
    );
  }

  void _openBackupSheet() {
    HapticService.lightTap();
    // 시트를 닫은 뒤 작업을 시작해 결과 알림이 설정 화면에 보이게 한다
    void after(BuildContext sheet, Future<void> Function() action) {
      Navigator.pop(sheet);
      action();
    }

    _showSettingsSheet(
      title: '백업·복원',
      description: '앨범 데이터를 백업하거나 복원할 수 있습니다.',
      padContent: false,
      builder: (sheet, _) => [
        _NavRow(
          icon: CupertinoIcons.archivebox,
          title: '백업 생성',
          subtitle: '현재 데이터를 백업 파일로 저장합니다.',
          onTap: () => after(sheet, _createBackup),
        ),
        const Divider(height: 1, indent: 56),
        _NavRow(
          icon: CupertinoIcons.square_arrow_up,
          title: '백업 공유',
          subtitle: '백업 파일을 다른 앱으로 공유합니다.',
          onTap: () => after(sheet, _shareBackup),
        ),
        const Divider(height: 1, indent: 56),
        _NavRow(
          icon: CupertinoIcons.arrow_counterclockwise,
          title: '백업 복원',
          subtitle: '백업 파일에서 데이터를 복원합니다.',
          onTap: () => after(sheet, _restoreBackup),
        ),
      ],
    );
  }

  /// 설정 하위 시트: 제목·설명·내용·결과 줄. 내용 높이만큼만 올라와 바깥을 누르면 닫힌다.
  void _showSettingsSheet({
    required String title,
    required String description,
    required List<Widget> Function(
      BuildContext sheet,
      ValueNotifier<_SheetResult?> result,
    )
    builder,
    bool padContent = true,
  }) {
    final result = ValueNotifier<_SheetResult?>(null);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) {
        final theme = Theme.of(sheet);
        final t = sheet.tokens;
        final inset = EdgeInsets.symmetric(
          horizontal: padContent ? AppSpacing.pageX : 0,
        );
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            0,
            AppSpacing.blockPad,
            0,
            AppSpacing.blockPad + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageX,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: t.text2,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
              Padding(
                padding: inset,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: builder(sheet, result),
                ),
              ),
              ValueListenableBuilder<_SheetResult?>(
                valueListenable: result,
                builder: (context, value, _) => value == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.pageX,
                          12,
                          AppSpacing.pageX,
                          0,
                        ),
                        child: Row(
                          key: const ValueKey('sheet-result'),
                          children: [
                            Icon(
                              value.ok
                                  ? CupertinoIcons.checkmark_circle_fill
                                  : CupertinoIcons.exclamationmark_circle_fill,
                              size: 18,
                              color: value.ok ? t.success : t.danger,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                value.message,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: value.ok ? t.success : t.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
  // endregion

  // region 메인 UI
  String get _connectionLead {
    final count = [
      _hasDiscogsKey,
      _hasSpotifyKey,
      _hasSetlistKey,
    ].where((has) => has).length;
    if (count == 3) return 'API 3곳 모두 설정됨';
    if (count == 0) return '설정된 API 없음';
    return 'API 3곳 중 $count곳 설정됨';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, child) =>
          LoadingOverlay(isLoading: busy, child: child!),
      child: LargeTitleScaffold(
        title: '설정',
        lead: _connectionLead,
        children: [
          SectionBlock(
            title: 'API 연결',
            inCard: true,
            child: Column(
              children: [
                _ApiRow(
                  key: const ValueKey('api-discogs'),
                  asset: 'assets/brand/discogs.png',
                  title: 'Discogs',
                  subtitle: '바코드·이름으로 앨범 정보를 찾아요',
                  hasKey: _hasDiscogsKey,
                  onTap: _openDiscogsSheet,
                ),
                const Divider(height: 1, indent: 60),
                _ApiRow(
                  key: const ValueKey('api-spotify'),
                  asset: 'assets/brand/spotify.png',
                  title: 'Spotify',
                  subtitle: '고화질 앨범 아트를 찾아요',
                  hasKey: _hasSpotifyKey,
                  onTap: _openSpotifySheet,
                ),
                const Divider(height: 1, indent: 60),
                _ApiRow(
                  key: const ValueKey('api-setlistfm'),
                  asset: 'assets/brand/setlistfm.png',
                  title: 'setlist.fm',
                  subtitle: '공연 셋리스트를 불러와요',
                  hasKey: _hasSetlistKey,
                  onTap: _openSetlistFmSheet,
                ),
              ],
            ),
          ),
          SectionBlock(
            title: '데이터',
            inCard: true,
            child: _NavRow(
              icon: CupertinoIcons.archivebox,
              title: '백업·복원',
              subtitle: '앨범 데이터를 파일로 보관하고 되살려요',
              onTap: _openBackupSheet,
            ),
          ),
          SectionBlock(
            title: '앱',
            inCard: true,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(CupertinoIcons.moon, color: t.brand),
                  title: const Text('다크 모드'),
                  subtitle: const Text('어두운 화면으로 바꿔요'),
                  trailing: Switch(
                    value: _isDarkMode,
                    onChanged: _toggleDarkMode,
                  ),
                ),
                const Divider(height: 1, indent: 56),
                _NavRow(
                  icon: CupertinoIcons.arrow_2_circlepath,
                  title: '업데이트 확인',
                  subtitle: '현재 버전 $_currentVersion',
                  onTap: _checkForUpdates,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 시트 안 한 줄 결과(연결 확인 성공·실패, 저장 실패)
typedef _SheetResult = ({bool ok, String message});

/// API 서비스 한 줄: 로고 · 설정 상태 배지 · 이름 · 설명 · 펼침 표시
class _ApiRow extends StatelessWidget {
  const _ApiRow({
    super.key,
    required this.asset,
    required this.title,
    required this.subtitle,
    required this.hasKey,
    required this.onTap,
  });

  final String asset;
  final String title;
  final String subtitle;
  final bool hasKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    return MergeSemantics(
      child: ListTile(
        // 단색 로고가 다크 모드 바탕에 묻히지 않도록 흰 칸 위에 둔다(설정 앱 아이콘 칸 방식)
        leading: Container(
          width: 32,
          height: 32,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.small),
            border: Border.all(color: t.line),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.small - 3),
            child: Image.asset(asset, fit: BoxFit.contain),
          ),
        ),
        title: Row(
          children: [
            Flexible(child: Text(title)),
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: hasKey ? t.successTint : t.fill,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  hasKey ? '설정됨' : '설정 안 됨',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hasKey ? t.success : t.text2,
                  ),
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(subtitle),
        trailing: Icon(
          CupertinoIcons.chevron_forward,
          size: 18,
          color: t.text2,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// 연결 확인(보조) + 저장(주 행동) 버튼 한 줄. 작업 중에는 둘 다 막는다.
class _TestAndSaveButtons extends StatelessWidget {
  const _TestAndSaveButtons({
    required this.busy,
    required this.onTest,
    required this.onSave,
  });

  final ValueNotifier<bool> busy;
  final VoidCallback onTest;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: busy,
      builder: (context, isBusy, _) => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: isBusy ? null : onTest,
              child: isBusy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('연결 확인'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: isBusy ? null : onSave,
              child: const Text('저장'),
            ),
          ),
        ],
      ),
    );
  }
}

/// 아이콘·제목·설명·펼침 표시가 있는 한 줄(백업, 업데이트 확인)
class _NavRow extends StatelessWidget {
  const _NavRow({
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
