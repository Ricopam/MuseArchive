import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../widgets/floating_tab_bar.dart';
import 'categories/categories_screen.dart';
import 'concerts/concerts_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

/// 하단 탭 하나: 탭바 항목과 그 탭의 첫 화면
class RootTab {
  const RootTab({required this.item, required this.builder});

  final TabBarItem item;
  final WidgetBuilder builder;
}

/// 앱 최상위 화면: 떠 있는 탭바와 탭별 첫 화면.
/// 탭 화면은 한 번 만든 뒤 상태(스크롤 위치·검색어)를 유지한다.
class RootShell extends StatefulWidget {
  const RootShell({super.key, this.tabs = defaultTabs});

  final List<RootTab> tabs;

  static const defaultTabs = <RootTab>[
    RootTab(
      item: TabBarItem(
        label: '보관함',
        icon: CupertinoIcons.square_stack,
        selectedIcon: CupertinoIcons.square_stack_fill,
      ),
      builder: _home,
    ),
    RootTab(
      item: TabBarItem(
        label: '카테고리',
        icon: CupertinoIcons.square_grid_2x2,
        selectedIcon: CupertinoIcons.square_grid_2x2_fill,
      ),
      builder: _categories,
    ),
    RootTab(
      item: TabBarItem(
        label: '공연',
        icon: CupertinoIcons.music_mic,
        selectedIcon: CupertinoIcons.music_mic,
      ),
      builder: _concerts,
    ),
    RootTab(
      item: TabBarItem(
        label: '설정',
        icon: CupertinoIcons.gear,
        selectedIcon: CupertinoIcons.gear_solid,
      ),
      builder: _settings,
    ),
  ];

  static Widget _home(BuildContext context) => const HomeScreen();
  static Widget _categories(BuildContext context) => const CategoriesScreen();
  static Widget _concerts(BuildContext context) => const ConcertsScreen();
  static Widget _settings(BuildContext context) => const SettingsScreen();

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;
  final _tabBarHidden = ValueNotifier<bool>(false);

  // 탭마다 기본 스크롤 컨트롤러를 따로 둔다. 숨겨 둔 탭의 목록까지 하나를 함께 쓰면
  // 스크롤 막대가 '여러 위치에 붙은 컨트롤러' 오류를 낸다.
  late final List<ScrollController> _scrollControllers = [
    for (final _ in widget.tabs) ScrollController(),
  ];

  @override
  void dispose() {
    for (final c in _scrollControllers) {
      c.dispose();
    }
    _tabBarMinimized.dispose();
    _tabBarHidden.dispose();
    super.dispose();
  }

  // 탭바 축소 상태는 탭바만 다시 그리도록 따로 알린다(탭 화면 전체 재빌드 방지)
  final _tabBarMinimized = ValueNotifier<bool>(false);

  // 처음 연 탭만 만든다(안 연 탭의 데이터 로드를 미룬다)
  final Set<int> _builtTabs = {0};

  void _select(int index) {
    setState(() {
      _index = index;
      _builtTabs.add(index);
      _tabBarMinimized.value = false;
    });
  }

  /// 세로 스크롤 방향으로 탭바 크기를 바꾼다(아래로 → 작게, 위로 → 원래대로)
  bool _onScroll(UserScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final minimize = switch (notification.direction) {
      ScrollDirection.reverse => true,
      ScrollDirection.forward => false,
      ScrollDirection.idle => _tabBarMinimized.value,
    };
    _tabBarMinimized.value = minimize;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 첫 탭이 아니면 뒤로 가기는 첫 탭으로 돌아간다
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        extendBody: true,
        body: NotificationListener<UserScrollNotification>(
          onNotification: _onScroll,
          child: RootShellScope(
            tabBarHidden: _tabBarHidden,
            child: IndexedStack(
              index: _index,
              children: [
                for (var i = 0; i < widget.tabs.length; i++)
                  _builtTabs.contains(i)
                      ? PrimaryScrollController(
                          controller: _scrollControllers[i],
                          child: Builder(builder: widget.tabs[i].builder),
                        )
                      : const SizedBox.shrink(),
              ],
            ),
          ),
        ),
        // 선택 모드처럼 화면이 아래 버튼을 쓰는 동안에는 탭바를 숨긴다
        bottomNavigationBar: ValueListenableBuilder<bool>(
          valueListenable: _tabBarHidden,
          builder: (context, hidden, _) => hidden
              ? const SizedBox.shrink()
              : ValueListenableBuilder<bool>(
                  valueListenable: _tabBarMinimized,
                  builder: (context, minimized, _) => FloatingTabBar(
                    items: [for (final tab in widget.tabs) tab.item],
                    selectedIndex: _index,
                    minimized: minimized,
                    onSelected: _select,
                  ),
                ),
        ),
      ),
    );
  }
}
