import 'package:flutter/material.dart';

import '../../domain/edition.dart';
import '../../services/haptic_service.dart';
import '../../utils/design_system.dart';

/// 한정판 테두리 금색(시안 --c-edition-gold). 경고색(황토)과 달리 커버 위에서 눈에 띄게, 밝기 테마와 무관하게 같은 색을 쓴다.
const Color limitedEditionGold = Color(0xFFF2B600);

/// 판 종류별 테두리 색(시안 edition-*): 사인반 빨강 · 한정판 금색 · 초회판 파랑 · 기타 회색
Color editionColor(Edition edition, AppTokens tokens) => switch (edition) {
  Edition.signed => tokens.danger,
  Edition.limited => limitedEditionGold,
  Edition.firstPress => tokens.info,
  Edition.other => tokens.lineStrong,
};

/// 여러 종류면 우선순위(사인반 > 한정판 > 초회판 > 기타)에 따라 한 색만 쓴다.
/// 통상판이면 테두리 없음.
BorderSide editionBorder(
  BuildContext context,
  List<Edition> editions, {
  double width = 3,
}) {
  final edition = Edition.borderOf(editions);
  if (edition == null) return BorderSide.none;
  return BorderSide(color: editionColor(edition, context.tokens), width: width);
}

/// 앨범 추가·수정 화면의 판 종류 칩(여러 개 선택). 아무것도 고르지 않으면 통상판.
class EditionChips extends StatelessWidget {
  const EditionChips({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final List<Edition> selected;
  final ValueChanged<List<Edition>> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('판 종류', style: theme.textTheme.bodySmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final edition in Edition.values)
              FilterChip(
                key: ValueKey('edition-${edition.code}'),
                label: Text(edition.label),
                selected: selected.contains(edition),
                labelStyle: TextStyle(
                  color: selected.contains(edition)
                      ? theme.colorScheme.surface
                      : theme.colorScheme.onSurface,
                ),
                onSelected: (on) {
                  HapticService.selection();
                  onChanged(
                    Edition.normalize(
                      on
                          ? [...selected, edition]
                          : selected.where((e) => e != edition),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          selected.isEmpty ? '고르지 않으면 통상판' : Edition.describe(selected),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
