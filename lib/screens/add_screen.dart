import 'dart:async';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'package:reorderables/reorderables.dart';
import '../models/album.dart';
import '../models/track.dart';
import '../domain/album_fill_summary.dart';
import '../models/value_objects/release_date.dart';
import '../viewmodels/album_form_viewmodel.dart';
import '../viewmodels/album_name_search_viewmodel.dart';
import '../widgets/app_sheet.dart';
import '../widgets/common_widgets.dart';
import '../widgets/album/edition_widgets.dart';
import '../services/haptic_service.dart';
import '../utils/design_system.dart';
import '../utils/file_utils.dart';
import 'add/album_name_search_sheet.dart';
import 'barcode_scanner_screen.dart';
import 'settings_screen.dart';

part 'add/add_search_dialogs.dart';
part 'add/add_link_dialogs.dart';
part 'add/add_form_widgets.dart';

typedef BarcodeScanCallback = Future<String?> Function();

/// 찾은 정보로 채운 직후의 되돌리기 기준: 채우기 전·후 앨범, 바뀐 항목 문구,
/// 채우기 전에 이미 저장된 기록이 있었는지, 채우기 전에 사용자가 손댄 필수 칸
typedef _FillUndo = ({
  Album before,
  Album after,
  String summary,
  bool wasSaved,
  Set<TextEditingController> touchedBefore,
});

class AddScreen extends StatefulWidget {
  final Album? albumToEdit;
  final bool isWishlist;
  final BarcodeScanCallback? barcodeScan;

  /// 새 앨범의 아티스트 칸을 미리 채운다(아티스트 페이지의 '앨범 추가')
  final String? prefillArtist;

  /// 열자마자 이 앨범 정보로 채운다(공연 곡 시트의 '다른 앨범'). 이름으로 찾기에서 고른 것과 같은 경로
  final AlbumSearchPicked? pickOnOpen;

  const AddScreen({
    super.key,
    this.albumToEdit,
    this.isWishlist = false,
    this.barcodeScan,
    this.prefillArtist,
    this.pickOnOpen,
  });

  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  late final AlbumFormViewModel _viewModel;
  final _formKey = GlobalKey<FormState>();

  final _controllers = _FormControllers();
  Timer? _debounce;

  String? _albumId;

  /// 바코드·이름으로 찾은 정보로 채운 직후의 되돌리기
  _FillUndo? _lastFill;

  /// 사용자가 손대거나 찾은 정보로 채운 필수 칸. 비었다는 알림은 이 칸에만 보인다
  /// (되돌리기처럼 코드가 값을 바꿨다고 처음 연 빈 칸에 오류를 띄우지 않게).
  final Set<TextEditingController> _touchedRequired = {};

  /// 되돌린 뒤 TalkBack·키보드 포커스를 둘 곳(사라지는 되돌리기 버튼 대신)
  final _findByNameFocus = FocusNode(debugLabel: '이름으로 검색');

  /// 진행 중인 자동 저장(끝나야 새로 만든 기록의 ID를 안다)
  Future<bool>? _inFlightSave;

  // 자동 저장 상태 인디케이터용
  bool _isSaving = false;
  bool _hasPendingChanges = false;

  // region 라이프사이클
  @override
  void initState() {
    super.initState();
    _albumId = widget.albumToEdit?.id;

    // Initialize synchronously to avoid late-init/dispose races.
    _viewModel = context.read<AlbumFormViewModel>();
    _viewModel.addListener(_updateControllers);
    _viewModel.initialize(
      widget.albumToEdit,
      widget.isWishlist,
      prefillArtists: [?widget.prefillArtist],
    );
    _controllers.setupInitial(_viewModel);
    _controllers.addListener(_onFieldChanged);
    final pick = widget.pickOnOpen;
    if (pick != null) {
      // 첫 화면을 그린 뒤 채워야 불러오는 표시·되돌리기 알림이 화면에 붙는다
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fillFrom(() => _loadPicked(pick));
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _viewModel.removeListener(_updateControllers);
    _controllers.removeListener(_onFieldChanged);
    _controllers.dispose();
    _findByNameFocus.dispose();
    super.dispose();
  }
  // endregion

  // region 로직 및 이벤트 핸들러
  /// 채운 뒤 되돌리기 알림을 보이거나(값) 거둔다(null)
  void _showFillUndo(_FillUndo? fill) {
    if (mounted) setState(() => _lastFill = fill);
  }

  /// 채우기로 생긴 기록을 버린 뒤: 처음 연 새 앨범처럼 저장 기록을 지운다.
  /// 기다리는 동안 새로 입력해 저장이 예약됐으면 대기 표시는 남긴다.
  void _forgetSavedRecord() {
    if (!mounted) return;
    setState(() {
      _albumId = null;
      if (!(_debounce?.isActive ?? false)) _hasPendingChanges = false;
    });
  }

  void _updateControllers() {
    if (_viewModel.isLoading) {
      return;
    }
    _controllers.update(_viewModel);

    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  void _onFieldChanged() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
    }
    if (!_hasPendingChanges && mounted) {
      setState(() => _hasPendingChanges = true);
    }
    _debounce = Timer(const Duration(milliseconds: 1000), () {
      _saveIfNeeded();
    });
  }

  Future<bool> _saveIfNeeded() async {
    if (!mounted) {
      return false;
    }

    final title = _controllers.title.text.trim();
    final artist = _controllers.artist.text.trim();

    // 제목과 아티스트 필수
    if (title.isEmpty || artist.isEmpty) {
      return true;
    }

    if (_controllers.parsedArtists.isEmpty) {
      // 구분자만 입력된 경우 저장도 종료도 하지 않고 폼에 머물러 수정을 유도한다
      ErrorSnackBar.show(context, '아티스트 이름을 입력해주세요.');
      return false;
    }

    final saving = _persist();
    _inFlightSave = saving;
    try {
      return await saving;
    } finally {
      if (identical(_inFlightSave, saving)) _inFlightSave = null;
    }
  }

  /// 양식 값을 저장하고, 새 앨범이면 만든 기록의 ID를 기억한다
  Future<bool> _persist() async {
    _controllers.commitChanges(_viewModel);

    if (mounted) {
      setState(() {
        _isSaving = true;
        _hasPendingChanges = false;
      });
    }
    try {
      await _viewModel.saveAlbum(_albumId);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }

    if (_viewModel.errorMessage != null) {
      // 저장 실패 — 변경분이 여전히 미저장이므로 '자동 저장됨'이 아니라 대기 표시를 복원한다
      if (mounted) setState(() => _hasPendingChanges = true);
      return false;
    }

    // 첫 저장 후 ID 업데이트
    if (_albumId == null && _viewModel.currentAlbum != null) {
      if (mounted) {
        setState(() {
          _albumId = _viewModel.currentAlbum!.id;
        });
      }
      // print("DEBUG: Album created...");
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          return;
        }

        // 종료 전 최종 저장 확인
        // 중복 저장을 방지하기 위해 디바운스를 취소하고 즉시 저장합니다.
        if (_debounce?.isActive ?? false) {
          _debounce!.cancel();
        }

        // 제목이 있고 실제 변경사항이 있는 경우에만 저장 시도 (오류 방지)
        final navigator = Navigator.of(context);
        final shouldPop = await _saveIfNeeded();

        if (!mounted) {
          return;
        }

        if (shouldPop) {
          navigator.pop();
        }
      },
      child: Consumer<AlbumFormViewModel>(
        builder: (context, viewModel, child) {
          if (viewModel.errorMessage != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _showApiErrorSnackBar(context, viewModel.errorMessage!);
              }
              viewModel.clearError();
            });
          }

          return Scaffold(
            appBar: _buildAppBar(context, viewModel),
            body: SafeArea(
              child: Stack(
                children: [
                  if (viewModel.currentAlbum != null)
                    Form(
                      key: _formKey,
                      // 필수 칸을 건드린 뒤 비우면 그 칸 바로 아래에 알린다(시안 add-album--error)
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: _buildForm(context, viewModel),
                    ),
                  if (viewModel.isLoading)
                    Positioned.fill(
                      child: Container(
                        color: theme.scaffoldBackgroundColor.withValues(
                          alpha: 0.5,
                        ),
                        child: const Center(child: CircularProgressIndicator()),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
  // endregion

  // region UI 구성요소
  AppBar _buildAppBar(BuildContext context, AlbumFormViewModel viewModel) {
    // 자동 저장 진행 상태를 앱바에 얕게 표시한다
    final String? saveStatus;
    if (_isSaving) {
      saveStatus = '저장 중…';
    } else if (_hasPendingChanges) {
      saveStatus = '변경 사항 저장 대기';
    } else if (_albumId != null) {
      saveStatus = '자동 저장됨';
    } else {
      saveStatus = null;
    }

    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.albumToEdit == null ? '앨범 추가' : '앨범 수정'),
          if (saveStatus != null)
            Text(
              saveStatus,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.tokens.text2,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context, AlbumFormViewModel viewModel) {
    final theme = Theme.of(context);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // 알림이 생기고 사라져도 아래 칸의 위치(순번)가 그대로여야
              // 화면 읽기 포커스가 머물던 버튼이 새로 만들어지며 튀지 않는다
              if (_lastFill case final fill?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _FillUndoBanner(
                    message: fill.summary,
                    onUndo: _undoFill,
                  ),
                )
              else
                const SizedBox.shrink(),
              _buildSection('앨범 찾기', [
                // 시안처럼 두 입구를 가로로 꽉 채운다
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSpacing.minTouch),
                  ),
                  key: const ValueKey('find-barcode'),
                  onPressed: () {
                    HapticService.lightTap();
                    _scanBarcode(context, viewModel);
                  },
                  icon: const Icon(CupertinoIcons.qrcode_viewfinder),
                  label: const Text('바코드 스캔'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSpacing.minTouch),
                  ),
                  key: const ValueKey('find-by-name'),
                  focusNode: _findByNameFocus,
                  onPressed: _findByName,
                  icon: const Icon(CupertinoIcons.search),
                  label: const Text('이름으로 검색'),
                ),
              ]),
              _buildSection('기본 정보', [
                _ImagePicker(
                  viewModel: viewModel,
                  onTap: () => _showImageSourceSelection(context),
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  _controllers.title,
                  '앨범 제목',
                  requiredMessage: '앨범 제목을 적어 주세요',
                ),
                _buildTextField(_controllers.titleKr, '앨범 제목 (한국어)'),
                _buildTextField(
                  _controllers.artist,
                  '아티스트 (쉼표로 구분)',
                  requiredMessage: '아티스트를 적어 주세요',
                ),
                _buildTextField(_controllers.catalogNumber, '카탈로그 번호'),
              ]),
              _buildSection('세부 정보', [
                _buildTextField(_controllers.desc, '설명', maxLines: 4),
                _buildDateField(context), // 날짜 선택 필드 (Date Picker Field)
                _buildTextField(
                  _controllers.link,
                  '음악 듣기 링크',
                  suffixIcon: IconButton(
                    icon: const Icon(
                      CupertinoIcons.search,
                      color: AppBrandColors.spotify,
                    ),
                    tooltip: 'Spotify에서 링크 검색',
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final configured = await viewModel.isSpotifyConfigured();
                      if (configured && mounted) {
                        _showSpotifyLinkSearchDialog(viewModel);
                      } else if (mounted) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('설정에서 Spotify 키를 입력해주세요.'),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ]),
              _buildSection('분류', [
                _buildTextField(_controllers.label, '레이블 (쉼표로 구분)'),
                _buildTextField(_controllers.format, '포맷 (쉼표로 구분)'),
                _buildTextField(_controllers.genre, '장르 (쉼표로 구분)'),
                _buildTextField(_controllers.style, '스타일 (쉼표로 구분)'),
              ]),
              _buildSection('옵션', [
                EditionChips(
                  selected: viewModel.currentAlbum!.editions,
                  onChanged: (editions) {
                    viewModel.updateCurrentAlbum(
                      viewModel.currentAlbum!.copyWith(editions: editions),
                    );
                    _onFieldChanged(); // 자동 저장 트리거
                  },
                ),
                const SizedBox(height: 8),
                _buildSwitchTile('위시리스트', viewModel.currentAlbum!.isWishlist, (
                  v,
                ) {
                  viewModel.updateCurrentAlbum(
                    viewModel.currentAlbum!.copyWith(isWishlist: v),
                  );
                  _onFieldChanged();
                }),
              ]),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: Card(
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('트랙 리스트', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        TextButton.icon(
                          icon: const Icon(CupertinoIcons.music_albums),
                          label: const Text('디스크 추가'),
                          onPressed: () {
                            HapticService.lightTap();
                            viewModel.addNewDisc();
                            _onFieldChanged();
                          },
                        ),
                        TextButton.icon(
                          icon: const Icon(CupertinoIcons.plus_circle),
                          label: const Text('트랙 추가'),
                          onPressed: () {
                            HapticService.lightTap();
                            viewModel.addTrack(Track(title: ''));
                            _onFieldChanged();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: ReorderableSliverList(
            delegate: ReorderableSliverChildBuilderDelegate((context, index) {
              final track = viewModel.currentAlbum!.tracks[index];
              return _TrackListItemWidget(
                key: ValueKey(track.id),
                track: track,
                viewModel: viewModel,
                index: index,
                onChanged: _onFieldChanged, // 콜백 전달
              );
            }, childCount: viewModel.currentAlbum!.tracks.length),
            onReorder: (oldIndex, newIndex) {
              HapticService.dragStart();
              setState(() {
                if (oldIndex < newIndex) {
                  newIndex -= 1;
                }
                viewModel.reorderTracks(oldIndex, newIndex);
                _onFieldChanged();
              });
            },
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }
  // endregion

  // region UI 헬퍼
  Widget _buildSection(String title, List<Widget> children) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label, {

    /// 필수 칸이면 비었을 때 보일 문구
    String? requiredMessage,
    int maxLines = 1,
    Widget? suffixIcon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label, suffixIcon: suffixIcon),
        maxLines: maxLines,
        onChanged: requiredMessage == null
            ? null
            : (_) => _touchedRequired.add(controller),
        // 유효성 검사는 시각적 힌트만 제공하며 엄격하게 차단하지 않음 (느슨한 저장 허용)
        // 단, 제목은 의미 있는 레코드를 위해 필수
        validator: requiredMessage == null
            ? null
            : (value) {
                final isEmpty = value == null || value.trim().isEmpty;
                return isEmpty && _touchedRequired.contains(controller)
                    ? requiredMessage
                    : null;
              },
      ),
    );
  }

  Widget _buildDateField(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: InkWell(
        onTap: () async {
          final initialDate =
              DateTime.tryParse(_controllers.date.text.replaceAll('.', '-')) ??
              DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: initialDate,
            firstDate: DateTime(1900),
            lastDate: DateTime(2100),
            locale: const Locale('ko', 'KR'),
          );
          if (picked != null) {
            final formatted =
                '${picked.year}.${picked.month.toString().padLeft(2, '0')}.${picked.day.toString().padLeft(2, '0')}';
            if (_controllers.date.text != formatted) {
              _controllers.date.text = formatted;
              // 날짜 변경 시 즉시 저장하여 탐색 경합 조건 방지
              _saveIfNeeded();
            }
          }
        },
        child: IgnorePointer(
          child: TextFormField(
            controller: _controllers.date,
            decoration: const InputDecoration(
              labelText: '발매일',
              suffixIcon: Icon(CupertinoIcons.calendar),
            ),
            readOnly: true,
          ),
        ),
      ),
    );
  }

  Widget _buildSwitchTile(
    String title,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile(
      title: Text(title),
      value: value,
      onChanged: (v) {
        HapticService.toggle();
        onChanged(v);
      },
      contentPadding: EdgeInsets.zero,
      activeThumbColor: Theme.of(context).colorScheme.primary,
    );
  }

  /// API 오류 스낵바. 토큰/인증 누락이 원인이면 '설정' 이동 액션을 함께 단다.
  void _showApiErrorSnackBar(BuildContext context, String message) {
    final needsSettings =
        message.contains('토큰') ||
        message.contains('인증') ||
        message.contains('Client ID');
    ErrorSnackBar.show(
      context,
      message,
      actionLabel: needsSettings ? '설정' : null,
      onAction: needsSettings
          ? () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            )
          : null,
    );
  }

  void _disposeDialogController(TextEditingController controller) {
    // showDialog completes before the exit animation fully unmounts the field.
    // Dispose one tick later so the route can finish detaching safely.
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      controller.dispose();
    });
  }
  // endregion
}
