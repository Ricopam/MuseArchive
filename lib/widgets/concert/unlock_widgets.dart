import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../domain/edition.dart';
import '../../domain/unlock.dart';
import '../../utils/design_system.dart';
import '../../utils/file_utils.dart';
import '../album/edition_widgets.dart';

/// 해금 진행 막대: 켜짐(녹색) · 반쯤(옅은 녹색) · 꺼짐(회색) 비율.
/// 모션 없이도 숫자로 같은 정보를 준다(PRD 4.8 접근성).
class UnlockProgress extends StatelessWidget {
  const UnlockProgress({
    super.key,
    required this.summary,
    this.showNote = true,
  });

  final UnlockSummary summary;
  final bool showNote;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final total = summary.total == 0 ? 1 : summary.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: '해금 진행도 ${summary.on}/${summary.total}곡',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  if (summary.on > 0)
                    Expanded(
                      flex: summary.on,
                      child: ColoredBox(color: t.brand),
                    ),
                  if (summary.half > 0)
                    Expanded(
                      flex: summary.half,
                      child: ColoredBox(color: t.brand.withValues(alpha: 0.35)),
                    ),
                  Expanded(
                    flex: summary.off > 0
                        ? summary.off
                        : (summary.total == 0 ? total : 0),
                    child: ColoredBox(color: t.line),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showNote) ...[
          const SizedBox(height: 6),
          Text(
            '켜짐 ${summary.on} · 반쯤 ${summary.half} · 꺼짐 ${summary.off}',
            style: theme.textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}

/// 곡 한 줄 앞의 상태 표시: 켜짐(컬러) · 반쯤(반투명) · 꺼짐(검게 꺼짐).
/// 색만으로 구분하지 않도록 모양(채움·반·빈 원)과 이름을 함께 쓴다.
class SongStateBadge extends StatelessWidget {
  const SongStateBadge({
    super.key,
    required this.state,
    this.coverPath,
    this.editions = const [],
  });

  final UnlockState state;
  final String? coverPath;

  /// 커버가 보일 때 판 종류 테두리(다른 화면의 앨범 커버와 같은 표시)
  final List<Edition> editions;

  static String labelOf(UnlockState s) => switch (s) {
    UnlockState.on => '켜짐',
    UnlockState.half => '반쯤 켜짐',
    UnlockState.off => '꺼짐',
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasCover = coverPath != null && fileExistsSync(coverPath!);
    final opacity = switch (state) {
      UnlockState.on => 1.0,
      UnlockState.half => 0.45,
      UnlockState.off => 1.0,
    };
    final showsCover = state != UnlockState.off && hasCover;
    return Semantics(
      label: labelOf(state),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.fromBorderSide(
            showsCover
                ? editionBorder(context, editions, width: 2)
                : BorderSide.none,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.small),
          child: state == UnlockState.off || !hasCover
              ? ColoredBox(
                  color: state == UnlockState.off ? t.text1 : t.brandTint,
                  child: Icon(
                    switch (state) {
                      UnlockState.on => CupertinoIcons.circle_fill,
                      UnlockState.half => CupertinoIcons.circle_lefthalf_fill,
                      UnlockState.off => CupertinoIcons.circle,
                    },
                    size: 18,
                    color: state == UnlockState.off ? t.text2 : t.brand,
                  ),
                )
              : Opacity(
                  opacity: opacity,
                  child: Image.file(
                    File(coverPath!),
                    fit: BoxFit.cover,
                    cacheWidth: 132,
                  ),
                ),
        ),
      ),
    );
  }
}
