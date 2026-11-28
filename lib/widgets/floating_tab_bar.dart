import 'dart:ui';

import 'package:flutter/material.dart';

import '../services/haptic_service.dart';
import '../utils/design_system.dart';

/// 탭바 항목 하나(이름·아이콘)
class TabBarItem {
  const TabBarItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// 콘텐츠 위에 떠 있는 캡슐 모양 탭바.
/// 아래로 스크롤하면 이름을 숨겨 작아지고(minimized), 위로 올리면 돌아온다.
class FloatingTabBar extends StatelessWidget {
  const FloatingTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.minimized = false,
  });

  final List<TabBarItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool minimized;

  static const double _height = 60;
  static const double _minimizedHeight = 48;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final duration = AppMotion.of(context);
    final height = minimized ? _minimizedHeight : _height;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageX),
        child: AnimatedContainer(
          key: const ValueKey('floating-tab-bar'),
          duration: duration,
          curve: AppMotion.curve,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: [
              BoxShadow(
                color: t.barShadow,
                blurRadius: 36,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            // 탐색 막대만 반투명 재질(뒤 콘텐츠가 비치는 유리)로 둔다
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: ColoredBox(
                color: t.surface.withValues(alpha: 0.86),
                child: Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: _TabButton(
                          item: items[i],
                          selected: i == selectedIndex,
                          showLabel: !minimized,
                          onTap: () {
                            if (i != selectedIndex) HapticService.selection();
                            onSelected(i);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.item,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  final TabBarItem item;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = selected ? t.brand : t.text2;
    return Semantics(
      label: '${item.label} 탭',
      selected: selected,
      button: true,
      excludeSemantics: true,
      child: InkResponse(
        key: ValueKey('tab-${item.label}'),
        onTap: onTap,
        highlightShape: BoxShape.rectangle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? item.selectedIcon : item.icon,
              size: 24,
              color: color,
            ),
            if (showLabel) ...[
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // 탭 이름은 높이가 고정된 막대 안에 있어 확대 상한을 둔다
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.3),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 탭 화면이 탭바를 잠시 숨길 때 쓰는 신호(예: 여러 장 선택의 아래 버튼)
class RootShellScope extends InheritedWidget {
  const RootShellScope({
    super.key,
    required this.tabBarHidden,
    required super.child,
  });

  final ValueNotifier<bool> tabBarHidden;

  /// 탭 구조 밖(단독 화면·테스트)에서는 null
  static ValueNotifier<bool>? tabBarHiddenOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RootShellScope>()?.tabBarHidden;

  @override
  bool updateShouldNotify(RootShellScope oldWidget) =>
      tabBarHidden != oldWidget.tabBarHidden;
}
