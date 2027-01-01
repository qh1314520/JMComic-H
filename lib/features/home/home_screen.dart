import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/widgets/app_top_bar.dart';
import '../browse/browse_feed_view.dart';
import '../search/global_search_overlay.dart';
import 'home_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              ref
                  .read(homeChromeVisibleProvider.notifier)
                  .handleScroll(notification);
              return false;
            },
            child: const BrowseFeedView(headerHeight: AppHeader.extent),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ScrollChrome(
              child: AppHeader(
                child: AppLargeTitle(
                  title: 'JMComic-H',
                  actions: [
                    IconButton(
                      tooltip: '搜索',
                      onPressed: () => openGlobalSearch(ref),
                      icon: const Icon(Icons.search_rounded),
                    ),
                    IconButton(
                      tooltip: '每周必看',
                      onPressed: () => context.push('/weekly'),
                      icon: const Icon(Icons.calendar_month_outlined, size: 22),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
