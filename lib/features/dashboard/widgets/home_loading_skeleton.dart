import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../shared/widgets/skeleton_tile.dart';
import '../presentation/home_scroll_view.dart';

class HomeLoadingSkeleton extends StatelessWidget {
  const HomeLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const primary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: HomeScrollView.gap,
      children: [
        SkeletonTile(key: Key('home-skeleton-hero'), height: 300, radius: 32),
        SkeletonTile(key: Key('home-skeleton-intro'), height: 84, radius: 22),
      ],
    );
    const cards = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: HomeScrollView.gap,
      children: [
        SkeletonTile(key: Key('home-skeleton-card'), height: 156, radius: 28),
        SkeletonTile(height: 124, radius: 28),
      ],
    );

    return Semantics(
      label: 'Caricamento della Home',
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (_, constraints) => SingleChildScrollView(
            primary: false,
            physics: const NeverScrollableScrollPhysics(),
            child: SkeletonPulse(
              child: constraints.maxWidth >= AppConstants.desktopBreakpoint
                  ? const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: HomeScrollView.leftPadding,
                            child: primary,
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: HomeScrollView.rightPadding,
                            child: cards,
                          ),
                        ),
                      ],
                    )
                  : const Padding(
                      padding: HomeScrollView.mobilePadding,
                      child: Column(
                        spacing: HomeScrollView.gap,
                        children: [primary, cards],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
