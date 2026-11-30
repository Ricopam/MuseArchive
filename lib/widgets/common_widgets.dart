import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../domain/media.dart';
import 'package:flutter/services.dart';
import '../models/album.dart';
import '../models/artist.dart';
import '../services/haptic_service.dart';
import '../services/i_album_repository.dart';
import '../utils/design_system.dart';
import '../utils/file_utils.dart';

// region 텍스트 입력 위젯
class ModernTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final bool isBold;
  final Color primaryColor;
  final Color bgColor;
  final Color textColor;

  const ModernTextField({
    super.key,
    required this.controller,
    required this.label,
    this.icon,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.isBold = false,
    required this.primaryColor,
    required this.bgColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      style: TextStyle(
        fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
        color: textColor,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: textColor.withAlpha(179)),
        prefixIcon: icon != null
            ? Icon(icon, size: 20, color: textColor.withAlpha(179))
            : null,
        filled: true,
        fillColor: bgColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          borderSide: BorderSide(color: context.tokens.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          borderSide: BorderSide(color: primaryColor),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        isDense: true,
        floatingLabelBehavior: FloatingLabelBehavior.auto,
      ),
    );
  }
}

class DateTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (newValue.selection.baseOffset == 0) return newValue;

    final buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      buffer.write(text[i]);
      final nonZeroIndex = i + 1;
      if (nonZeroIndex <= 4) {
        if (nonZeroIndex == 4 && nonZeroIndex != text.length) {
          buffer.write('.');
        }
      } else {
        if (nonZeroIndex == 6 && nonZeroIndex != text.length) {
          buffer.write('.');
        }
      }
    }

    final string = buffer.toString();
    return newValue.copyWith(
      text: string,
      selection: TextSelection.collapsed(offset: string.length),
    );
  }
}
//endregion

// endregion

// region UI 상태 위젯
class LoadingOverlay extends StatelessWidget {
  final bool isLoading;
  final Widget child;

  const LoadingOverlay({
    super.key,
    required this.isLoading,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        AnimatedOpacity(
          opacity: isLoading ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 200),
          child: isLoading
              ? Container(
                  color: context.tokens.overlay,
                  child: const Center(child: CircularProgressIndicator()),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final VoidCallback? onAction;
  final String? actionLabel;

  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.onAction,
    this.actionLabel,
  });

  @override
  Widget build(BuildContext context) {
    final hintColor = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 80, color: hintColor),
          const SizedBox(height: 16),
          Text(
            message,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: hintColor),
            textAlign: TextAlign.center,
          ),
          if (onAction != null && actionLabel != null) ...[
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(CupertinoIcons.plus),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
//endregion

// endregion

// region 스낵바 헬퍼
class ErrorSnackBar {
  static void show(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    HapticService.error();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
          action: (actionLabel != null && onAction != null)
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: Theme.of(context).colorScheme.onError,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }
}

class SuccessSnackBar {
  static void show(BuildContext context, String message) {
    HapticService.success();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }
}

class InfoSnackBar {
  static void show(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }
}
//endregion

// endregion

// region 앨범 포맷 배지
/// 카드 좌상단 포맷 배지 열. 모든 배지는 같은 중립 캡슐이고 매체는 글자로 구분한다.
class AlbumFormatBadges extends StatelessWidget {
  final List<String> formats;
  final bool isCompact;

  const AlbumFormatBadges({
    super.key,
    required this.formats,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    // 매체 판정은 도메인 규칙(Medium)을 공유한다
    final badges = <Widget>[
      for (final medium in Medium.allOf(formats))
        _Badge(medium.label, isCompact),
      // 알려진 포맷과 매칭되지 않은 값도 원문 그대로 배지로 노출한다
      for (final f in formats)
        if (Medium.of(f) == null && f.trim().isNotEmpty)
          _Badge(f.trim(), isCompact),
    ];

    if (badges.isEmpty) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: badges,
      ),
    );
  }
}

/// 커버 위 포맷 배지: 묶음 요약 배지와 같은 중립 캡슐(검정 60%·흰 글자).
/// 매체별 색을 두지 않는다 — 금색은 한정판 테두리 의미로만 쓰고, 매체는 글자로 구분한다.
class _Badge extends StatelessWidget {
  final String label;
  final bool isCompact;

  const _Badge(this.label, this.isCompact);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 4 : 6,
        vertical: isCompact ? 1 : 2,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      // 미지 포맷 원문이 길어도 카드 밖으로 넘치지 않게 너비를 제한한다
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isCompact ? 80 : 110),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: isCompact ? 8 : 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
//endregion

// region 다이얼로그 헬퍼
class ConfirmDialog {
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String content,
    String confirmText = '확인',
    String cancelText = '취소',
    bool isDestructive = false,
  }) async {
    HapticService.warning();
    final theme = Theme.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(cancelText),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            // 삭제·복원 같은 파괴적 행동은 에러 색으로 구분한다
            style: isDestructive
                ? FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.error,
                    foregroundColor: theme.colorScheme.onError,
                  )
                : null,
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

// endregion

// region 앨범 삭제 실행취소
/// 되돌리기 알림 표시 시간. 읽고 버튼을 찾을 시간을 두되(Gmail 보내기 취소 10초 수준) 화면을 오래 가리지 않는다.
const Duration undoSnackBarDuration = Duration(seconds: 10);

/// 되돌리기 알림(앱 공통). 보통은 [undoSnackBarDuration] 뒤 닫히고,
/// 화면 읽기·스위치 접근(accessibleNavigation)을 쓰면 저절로 닫지 않고 닫기 버튼을 둔다.
/// 버튼 이름은 '되돌리기'로 통일한다. 긴 문구면 버튼은 Flutter 규칙대로 아랫줄로 내려간다.
/// ponytail: Android '조치를 취할 시간' 설정값은 Flutter가 노출하지 않아 반영하지 못한다(플랫폼 채널로 읽으면 확장 가능).
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showUndoSnackBar(
  ScaffoldMessengerState messenger, {
  required String message,
  required VoidCallback onUndo,
}) {
  final keepOpen = MediaQuery.accessibleNavigationOf(messenger.context);
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      duration: undoSnackBarDuration,
      persist: keepOpen,
      showCloseIcon: keepOpen,
      action: SnackBarAction(label: '되돌리기', onPressed: onUndo),
    ),
  );
}

/// 앨범을 삭제하고 되돌리기 알림([showUndoSnackBar])을 띄운다.
/// 삭제 레코드는 즉시 지우되 커버 파일은 스낵바가 닫힐 때까지 보존해,
/// 되돌리면 add()로 완전 복원한다.
/// [messenger]는 호출 화면이 pop되어도 유효한 루트 메신저여야 하므로
/// 반드시 삭제 전에 `ScaffoldMessenger.of(context)`로 미리 얻는다.
Future<void> deleteAlbumWithUndo(
  IAlbumRepository repository,
  Album album,
  ScaffoldMessengerState messenger,
) => deleteAlbumsWithUndo(
  repository,
  [album],
  messenger,
  message: '앨범이 삭제되었습니다.',
);

/// 여러 앨범을 한 번에 지우고 스낵바 하나로 모두 되돌릴 수 있게 한다(일괄 삭제).
Future<void> deleteAlbumsWithUndo(
  IAlbumRepository repository,
  List<Album> albums,
  ScaffoldMessengerState messenger, {
  String? message,
}) async {
  if (albums.isEmpty) return;
  // 삭제로 아티스트 레코드가 사라질 수 있어 복원용 스냅샷을 먼저 둔다
  final artistNames = albums.expand((a) => a.artists).toSet();
  final artists = artistNames
      .map(repository.getArtistByName)
      .whereType<Artist>()
      .toList();

  // 수동 정렬 순서를 되돌릴 수 있게 삭제 전 위치를 기억한다
  final before = await repository.getAll();
  final originalIndex = {
    for (final a in albums) a.id: before.indexWhere((b) => b.id == a.id),
  };

  for (final album in albums) {
    await repository.delete(album.id, preserveFiles: true);
  }

  showUndoSnackBar(
    messenger,
    message: message ?? '${albums.length}장을 삭제했어요',
    // 복원은 닫힌 이유(action)로 처리한다
    onUndo: () {},
  ).closed.then((reason) async {
    try {
      if (reason == SnackBarClosedReason.action) {
        // 앞 위치부터 복원해야 뒤 앨범의 원래 위치가 어긋나지 않는다
        final ordered = [
          ...albums,
        ]..sort((a, b) => originalIndex[a.id]!.compareTo(originalIndex[b.id]!));
        for (final album in ordered) {
          await _restoreDeletedAlbum(
            repository,
            album,
            artists.where((x) => album.artists.contains(x.name)).toList(),
            originalIndex[album.id]!,
          );
        }
      } else {
        for (final album in albums) {
          await _purgePreservedFiles(album);
        }
      }
    } catch (e) {
      // 복원/정리 실패를 조용히 삼키지 않고 로그와 사용자 안내를 남긴다
      debugPrint('삭제 후처리 실패 (reason=$reason): $e');
      if (reason == SnackBarClosedReason.action) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('앨범 복원에 실패했습니다. 앨범 목록을 확인해주세요.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  });
}

Future<void> _restoreDeletedAlbum(
  IAlbumRepository repository,
  Album album,
  List<Artist> artists,
  int originalIndex,
) async {
  // 보존된 커버 파일을 add()가 새 경로로 복사한다
  final preservedCoverPath = album.imagePath;
  await repository.add(album);

  final all = await repository.getAll();
  final currentIndex = all.indexWhere((a) => a.id == album.id);
  if (currentIndex < 0) {
    // add()가 조용히 실패한 경우를 복원 실패로 명시한다
    throw StateError('복원된 앨범 레코드를 찾을 수 없습니다: ${album.id}');
  }

  if (preservedCoverPath != null && preservedCoverPath.isNotEmpty) {
    // add()가 커버를 새 경로로 복사했을 때만 보존 원본을 지운다.
    // 복사가 실패해 원본 경로가 그대로 저장됐다면 그 파일이 라이브 커버다.
    if (all[currentIndex].imagePath != preservedCoverPath) {
      try {
        final preserved = File(preservedCoverPath);
        if (await preserved.exists()) await preserved.delete();
        invalidateFileExists(preservedCoverPath);
      } catch (e) {
        // 정리 실패는 고아 파일로만 남고 복원 결과 자체에는 영향이 없다
        debugPrint('보존 커버 정리 실패: $e');
      }
    }
  }

  // add()는 맨 끝에 붙으므로 원래 위치로 다시 이동한다
  if (originalIndex >= 0 && currentIndex != originalIndex) {
    await repository.reorder(
      currentIndex,
      originalIndex.clamp(0, all.length - 1),
    );
  }

  // 앨범의 마지막 연결이었다면 아티스트 레코드·이미지·별명이 함께 사라졌으므로 재적용
  for (final artist in artists) {
    final current = repository.getArtistByName(artist.name);
    if (current == null) continue;
    if (current.aliases.length != artist.aliases.length ||
        current.groups.length != artist.groups.length) {
      await repository.updateArtistMetadata(
        artist.name,
        artist.aliases,
        artist.groups,
      );
    }
    final savedImagePath = artist.imagePath;
    if (current.imagePath == null &&
        savedImagePath != null &&
        savedImagePath.isNotEmpty) {
      // 삭제 시 아티스트 파일은 고아로 남는다 — 있으면 새 경로로 복사 후 정리
      if (fileExistsSync(savedImagePath)) {
        await repository.updateArtistImage(artist.name, savedImagePath);
        try {
          final orphan = File(savedImagePath);
          if (await orphan.exists()) await orphan.delete();
          invalidateFileExists(savedImagePath);
        } catch (e) {
          // 고아 파일 정리 실패는 저장소 정합성에 영향이 없다
          debugPrint('아티스트 고아 이미지 정리 실패: $e');
        }
      }
    }
  }
}

/// 실행 취소 없이 스낵바가 닫히면 보존한 커버 파일을 확정 삭제한다.
Future<void> _purgePreservedFiles(Album album) async {
  final path = album.imagePath;
  if (path == null || path.isEmpty) return;
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
  } catch (e) {
    // 확정 삭제의 파일 정리 실패는 고아 파일로만 남는다
    debugPrint('커버 파일 확정 삭제 실패: $e');
  } finally {
    invalidateFileExists(path);
  }
}

// endregion
