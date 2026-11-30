import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// '애플 감성' 시안(docs/UI/kstyle/tokens.css)의 색·글자·모양·움직임 토큰.
///
/// 위젯은 원시 색 대신 `context.tokens.<이름>`이나 ThemeData를 쓴다.
/// 이름은 시안 토큰 이름(--c-bg → bg, --c-text-2 → text2)을 그대로 따른다.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.bg,
    required this.surface,
    required this.line,
    required this.lineStrong,
    required this.text1,
    required this.text2,
    required this.textDisabled,
    required this.brand,
    required this.brandText,
    required this.brandTint,
    required this.onBrand,
    required this.danger,
    required this.dangerTint,
    required this.success,
    required this.successTint,
    required this.warning,
    required this.warningTint,
    required this.info,
    required this.infoTint,
    required this.editionGold,
    required this.fill,
    required this.overlay,
    required this.barShadow,
  });

  final Color bg;
  final Color surface;
  final Color line;
  final Color lineStrong;
  final Color text1;
  final Color text2;
  final Color textDisabled;
  final Color brand;
  final Color brandText;
  final Color brandTint;
  final Color onBrand;
  final Color danger;
  final Color dangerTint;
  final Color success;
  final Color successTint;
  final Color warning;
  final Color warningTint;
  final Color info;
  final Color infoTint;

  /// 한정판 테두리 금색. 경고색(황토)과 분리한 장식 전용 색이며,
  /// 라이트는 흰 바탕 대비 3:1 이상, 다크는 눈에 띄는 밝은 금색을 쓴다.
  final Color editionGold;

  /// 검색창·세그먼트 바탕(시스템 채움색)
  final Color fill;
  final Color overlay;
  final Color barShadow;

  static const light = AppTokens(
    bg: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    line: Color(0xFFE5E5EA),
    lineStrong: Color(0xFFC6C6C8),
    text1: Color(0xFF1C1C1E),
    text2: Color(0xFF636366),
    textDisabled: Color(0xFF8E8E93),
    brand: Color(0xFF12833A),
    brandText: Color(0xFF0F7333),
    brandTint: Color(0xFFE8F3EC),
    onBrand: Color(0xFFFFFFFF),
    danger: Color(0xFFD70015),
    dangerTint: Color(0xFFFDECEE),
    success: Color(0xFF0C7A4A),
    successTint: Color(0xFFE7F4EE),
    warning: Color(0xFF946200),
    warningTint: Color(0xFFFBF4E3),
    info: Color(0xFF0A63D1),
    infoTint: Color(0xFFE8F0FB),
    editionGold: Color(0xFFC08A00),
    fill: Color(0x1F767680),
    overlay: Color(0x661C1C1E),
    barShadow: Color(0x24000000),
  );

  /// 어두운 테마: iOS 다크 grouped 배경 위계(검정 → #1C1C1E 카드)
  static const dark = AppTokens(
    bg: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    line: Color(0xFF38383A),
    lineStrong: Color(0xFF545458),
    text1: Color(0xFFFFFFFF),
    text2: Color(0xFFAEAEB2),
    textDisabled: Color(0xFF8E8E93),
    brand: Color(0xFF30C35F),
    brandText: Color(0xFF4CD674),
    brandTint: Color(0xFF16301F),
    onBrand: Color(0xFF00210B),
    danger: Color(0xFFFF6961),
    dangerTint: Color(0xFF3A1416),
    success: Color(0xFF4CD674),
    successTint: Color(0xFF16301F),
    warning: Color(0xFFFFD426),
    warningTint: Color(0xFF332A0B),
    info: Color(0xFF5EA8FF),
    infoTint: Color(0xFF13243A),
    editionGold: Color(0xFFF2B600),
    fill: Color(0x3D767680),
    overlay: Color(0x99000000),
    barShadow: Color(0x66000000),
  );

  @override
  AppTokens copyWith({Color? bg, Color? surface, Color? brand}) => AppTokens(
    bg: bg ?? this.bg,
    surface: surface ?? this.surface,
    line: line,
    lineStrong: lineStrong,
    text1: text1,
    text2: text2,
    textDisabled: textDisabled,
    brand: brand ?? this.brand,
    brandText: brandText,
    brandTint: brandTint,
    onBrand: onBrand,
    danger: danger,
    dangerTint: dangerTint,
    success: success,
    successTint: successTint,
    warning: warning,
    warningTint: warningTint,
    info: info,
    infoTint: infoTint,
    editionGold: editionGold,
    fill: fill,
    overlay: overlay,
    barShadow: barShadow,
  );

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    // 밝기 전환은 즉시 바꾼다(색 보간이 필요한 화면이 없다)
    if (other is! AppTokens) return this;
    return t < 0.5 ? this : other;
  }
}

extension AppTokensContext on BuildContext {
  AppTokens get tokens =>
      Theme.of(this).extension<AppTokens>() ?? AppTokens.light;
}

/// 외부 서비스 표시 색(테마와 무관한 브랜드 고정색)
abstract final class AppBrandColors {
  static const Color spotify = Color(0xFF1DB954);
}

/// 모서리 반지름: 바깥 26 → 안쪽 16 → 가장 안쪽 10(동심원), 버튼·검색은 캡슐
abstract final class AppRadius {
  static const double large = 26;
  static const double medium = 16;
  static const double small = 10;
  static const double pill = 999;
}

/// 화면 가장자리·묶음 안쪽 여백
abstract final class AppSpacing {
  static const double pageX = 16;
  static const double blockPad = 16;
  static const double blockGap = 20;
  static const double minTouch = 44;

  /// 떠 있는 탭바가 가리지 않도록 스크롤 목록 아래에 두는 여백
  static const double tabBarClearance = 96;
}

/// SwiftUI 기본 스프링(지속 0.5초, 바운스 0)과 같은 움직임
abstract final class AppMotion {
  static const Duration duration = Duration(milliseconds: 500);
  static final SpringDescription spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: math.pow(2 * math.pi / 0.5, 2).toDouble(),
    ratio: 1,
  );
  static const Curve curve = SpringCurve();

  /// 동작 줄이기 설정이면 움직임 없이 바로 끝 상태로 간다
  static Duration of(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// 0→1 구간을 스프링 시뮬레이션으로 채우는 곡선(AnimatedContainer 등에 사용)
class SpringCurve extends Curve {
  const SpringCurve();

  @override
  double transformInternal(double t) {
    final simulation = SpringSimulation(AppMotion.spring, 0, 1, 0);
    return simulation.x(t * AppMotion.duration.inMilliseconds / 1000);
  }
}

/// 기기 글자 배율을 따르면서 HIG 크기 체계(34·22·17·15·13)를 맞춘 앱 테마
abstract final class AppDesign {
  static const String fontFamily = 'PretendardJP';

  static ThemeData get light => _build(Brightness.light, AppTokens.light);
  static ThemeData get dark => _build(Brightness.dark, AppTokens.dark);

  static TextTheme _textTheme(AppTokens t) {
    TextStyle style(double size, FontWeight weight, double height, double em) =>
        TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: weight,
          height: height,
          letterSpacing: size * em,
          color: t.text1,
        );
    return TextTheme(
      displayLarge: style(34, FontWeight.w700, 1.21, -0.02),
      displayMedium: style(28, FontWeight.w700, 1.21, -0.02),
      displaySmall: style(22, FontWeight.w700, 1.27, -0.01),
      headlineLarge: style(28, FontWeight.w700, 1.21, -0.02),
      headlineMedium: style(22, FontWeight.w700, 1.27, -0.01),
      headlineSmall: style(20, FontWeight.w600, 1.3, -0.01),
      titleLarge: style(22, FontWeight.w700, 1.27, -0.01),
      titleMedium: style(17, FontWeight.w600, 1.35, -0.01),
      titleSmall: style(15, FontWeight.w600, 1.33, 0),
      bodyLarge: style(17, FontWeight.w400, 1.41, -0.01),
      bodyMedium: style(15, FontWeight.w400, 1.33, 0),
      bodySmall: style(13, FontWeight.w400, 1.38, 0).copyWith(color: t.text2),
      labelLarge: style(17, FontWeight.w600, 1.29, -0.01),
      labelMedium: style(13, FontWeight.w600, 1.38, 0),
      labelSmall: style(11, FontWeight.w600, 1.3, 0),
    );
  }

  static ThemeData _build(Brightness brightness, AppTokens t) {
    final textTheme = _textTheme(t);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: t.brand,
      onPrimary: t.onBrand,
      primaryContainer: t.brandTint,
      onPrimaryContainer: t.brandText,
      secondary: t.brandText,
      onSecondary: t.onBrand,
      secondaryContainer: t.brandTint,
      onSecondaryContainer: t.brandText,
      error: t.danger,
      onError: t.onBrand,
      errorContainer: t.dangerTint,
      onErrorContainer: t.danger,
      surface: t.surface,
      onSurface: t.text1,
      onSurfaceVariant: t.text2,
      surfaceContainerLowest: t.surface,
      surfaceContainerLow: t.surface,
      surfaceContainer: t.surface,
      surfaceContainerHigh: t.line,
      surfaceContainerHighest: t.line,
      outline: t.line,
      outlineVariant: t.line,
      shadow: Colors.black,
      scrim: t.overlay,
      inverseSurface: t.text1,
      onInverseSurface: t.surface,
      inversePrimary: t.brandTint,
    );
    final pill = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.pill),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: scheme,
      primaryColor: t.brand,
      scaffoldBackgroundColor: t.bg,
      canvasColor: t.bg,
      cardColor: t.surface,
      dividerColor: t.line,
      textTheme: textTheme,
      extensions: [t],
      splashFactory: NoSplash.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: t.text1,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleMedium,
        iconTheme: IconThemeData(color: t.brandText),
        actionsIconTheme: IconThemeData(color: t.brandText),
        systemOverlayStyle: brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        color: t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: t.brand,
          foregroundColor: t.onBrand,
          minimumSize: const Size(0, 50),
          shape: pill,
          textStyle: textTheme.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: t.brand,
          foregroundColor: t.onBrand,
          elevation: 0,
          minimumSize: const Size(0, 50),
          shape: pill,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: t.brandText,
          minimumSize: const Size(0, 44),
          side: BorderSide(color: t.lineStrong),
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.brandText,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.bodyLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: t.brandText,
          minimumSize: const Size(44, 44),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.surface,
        selectedColor: t.text1,
        labelStyle: textTheme.bodyMedium,
        secondaryLabelStyle: textTheme.bodyMedium?.copyWith(color: t.surface),
        side: BorderSide(color: t.line),
        shape: pill,
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.fill,
        hintStyle: textTheme.bodyLarge?.copyWith(color: t.text2),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          borderSide: BorderSide(color: t.brand, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          borderSide: BorderSide(color: t.danger, width: 1.5),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: t.text2,
        textColor: t.text1,
        titleTextStyle: textTheme.bodyLarge,
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(color: t.text2),
        minVerticalPadding: 12,
      ),
      dividerTheme: DividerThemeData(color: t.line, thickness: 0.5),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: t.overlay,
        showDragHandle: true,
        dragHandleColor: t.lineStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.large),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.large),
        ),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.text1,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: t.surface),
        actionTextColor: t.brandTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? t.brand : t.line,
        ),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: t.brand),
      cupertinoOverrideTheme: CupertinoThemeData(
        primaryColor: t.brand,
        brightness: brightness,
      ),
    );
  }
}

/// 세로 목록에 iOS식 얇은 스크롤 막대(CupertinoScrollbar 기본값)를 붙인다.
/// 움직이는 동안만 보이고, 멈추면 1.2초 뒤 사라진다.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final isVertical = axisDirectionToAxis(details.direction) == Axis.vertical;
    if (!isVertical || details.controller == null) return child;
    return CupertinoScrollbar(controller: details.controller, child: child);
  }
}
