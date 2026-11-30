import 'package:flutter/material.dart';

import '../utils/design_system.dart';

/// 탭 첫 화면 틀: 큰 제목(짧은 명사) + 15 요약 줄, 스크롤하면 앱바 작은 제목으로 접힌다.
class LargeTitleScaffold extends StatefulWidget {
  const LargeTitleScaffold({
    super.key,
    required this.title,
    this.lead,
    this.actions = const [],
    this.leading,
    required this.children,
    this.itemCount = 0,
    this.itemBuilder,
  });

  final String title;
  final String? lead;
  final List<Widget> actions;
  final Widget? leading;
  final List<Widget> children;

  /// [children] 뒤에 이어지는 긴 목록(곡 1,000개 이상): 보이는 행만 만든다
  final int itemCount;
  final IndexedWidgetBuilder? itemBuilder;

  @override
  State<LargeTitleScaffold> createState() => _LargeTitleScaffoldState();
}

class _LargeTitleScaffoldState extends State<LargeTitleScaffold> {
  static const double _collapseOffset = 44;
  bool _collapsed = false;

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    final collapsed = n.metrics.pixels > _collapseOffset;
    if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final head = <Widget>[
      Semantics(
        header: true,
        headingLevel: 1,
        child: Text(widget.title, style: theme.textTheme.displayLarge),
      ),
      if (widget.lead != null) ...[
        const SizedBox(height: 2),
        Text(
          widget.lead!,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
      const SizedBox(height: AppSpacing.blockGap),
      ...widget.children,
    ];
    final lazy = widget.itemBuilder == null ? 0 : widget.itemCount;
    return Scaffold(
      appBar: AppBar(
        leading: widget.leading,
        title: AnimatedOpacity(
          opacity: _collapsed ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Text(widget.title),
        ),
        actions: widget.actions,
      ),
      body: NotificationListener<ScrollUpdateNotification>(
        onNotification: _onScroll,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageX,
            0,
            AppSpacing.pageX,
            AppSpacing.tabBarClearance,
          ),
          itemCount: head.length + lazy,
          itemBuilder: (context, i) => i < head.length
              ? head[i]
              : widget.itemBuilder!(context, i - head.length),
        ),
      ),
    );
  }
}

/// 묶음 블록: 카드 바깥 위쪽의 13 회색 머리말 + 내용(설정 앱 방식)
class SectionBlock extends StatelessWidget {
  const SectionBlock({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.inCard = false,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  /// true면 흰 카드 안에 내용을 넣는다(목록 행 묶음)
  final bool inCard;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.blockGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 6),
                    child: Semantics(
                      header: true,
                      headingLevel: 2,
                      container: true,
                      child: Text(title, style: theme.textTheme.bodySmall),
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          if (inCard)
            Material(
              color: t.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            )
          else
            child,
        ],
      ),
    );
  }
}
