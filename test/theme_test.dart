import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_album_app/utils/design_system.dart';

void main() {
  test('앱 테마는 시안 토큰(grouped 바탕·카드색)을 화면 역할 색에 쓴다', () {
    for (final (theme, tokens) in [
      (AppDesign.light, AppTokens.light),
      (AppDesign.dark, AppTokens.dark),
    ]) {
      expect(theme.scaffoldBackgroundColor, tokens.bg);
      expect(theme.colorScheme.surface, tokens.surface);
      expect(theme.extension<AppTokens>(), isNotNull);
      expect(theme.textTheme.bodyMedium?.fontSize, 15);
    }
  });

  test('보조 글자와 강조 글자는 두 테마 모두 카드색 위에서 4.5:1 이상이다', () {
    double contrast(Color foreground, Color background) {
      final values = [
        foreground.computeLuminance(),
        background.computeLuminance(),
      ]..sort();
      return (values.last + 0.05) / (values.first + 0.05);
    }

    for (final t in [AppTokens.light, AppTokens.dark]) {
      expect(contrast(t.text2, t.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(t.brandText, t.surface), greaterThanOrEqualTo(4.5));
    }
  });
}
