import 'package:material_ui/material_ui.dart';

/// Lista mobile o colonna destra della Home su desktop.
class HomeScrollView extends StatelessWidget {
  static const mobilePadding = EdgeInsets.fromLTRB(16, 12, 16, 0);
  static const leftPadding = EdgeInsets.fromLTRB(16, 64, 8, 8);
  static const rightPadding = EdgeInsets.fromLTRB(8, 64, 16, 0);
  static const gap = 11.0;

  final bool desktop;
  final List<Widget> leadingChildren;
  final int widgetCount;
  final IndexedWidgetBuilder widgetBuilder;
  final Widget? footer;

  const HomeScrollView({
    super.key,
    this.desktop = false,
    required this.leadingChildren,
    required this.widgetCount,
    required this.widgetBuilder,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final padding = desktop ? rightPadding : mobilePadding;
    return CustomScrollView(
      key: PageStorageKey(
        desktop ? 'dashboard-stats-scroll' : 'dashboard-home-scroll',
      ),
      primary: desktop ? false : null,
      slivers: [
        SliverPadding(
          padding: padding,
          sliver: SliverList.builder(
            itemCount: leadingChildren.length + widgetCount,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(bottom: gap),
              child: index < leadingChildren.length
                  ? leadingChildren[index]
                  : widgetBuilder(context, index - leadingChildren.length),
            ),
          ),
        ),
        if (footer != null)
          SliverPadding(
            padding: padding.copyWith(top: 0, bottom: 8),
            sliver: SliverToBoxAdapter(child: footer),
          ),
        if (!desktop) const SliverToBoxAdapter(child: SizedBox(height: 88)),
      ],
    );
  }
}
