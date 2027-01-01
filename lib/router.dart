import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/models/album.dart';
import 'core/models/home_section.dart';
import 'core/models/reader_document.dart';
import 'features/browse/all_categories_screen.dart';
import 'features/browse/browse_screen.dart';
import 'features/detail/detail_screen.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_screen.dart';
import 'features/reader/reader_screen.dart';
import 'features/search/global_search_overlay.dart';
import 'features/section/section_screen.dart';
import 'features/settings/about_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/tab_transition.dart';
import 'features/weekly/weekly_screen.dart';
import 'ui/theme/app_palette.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            TabTransition(index: shell.currentIndex, children: children),
        builder: (context, state, navigationShell) =>
            _PageCanvas(child: AppShell(navigationShell: navigationShell)),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: HomeScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/browse',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrowseScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: LibraryScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: SettingsScreen()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/categories/all',
        pageBuilder: (context, state) =>
            _adaptivePage(state, const AllCategoriesScreen()),
      ),
      GoRoute(
        path: '/license',
        pageBuilder: (context, state) =>
            _adaptivePage(state, const AboutScreen()),
      ),
      GoRoute(path: '/preferences', redirect: (_, _) => '/settings'),
      GoRoute(
        path: '/weekly',
        pageBuilder: (context, state) =>
            _adaptivePage(state, const WeeklyScreen()),
      ),
      GoRoute(
        path: '/search',
        pageBuilder: (context, state) => _adaptivePage(
          state,
          Scaffold(
            body: GlobalSearchOverlay.route(
              initialQuery: state.extra is String ? state.extra! as String : '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/comic/:id',
        pageBuilder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          final preview = state.extra;
          return _adaptivePage(
            state,
            DetailScreen(
              albumId: id,
              preview: preview is AlbumSummary && preview.id == id
                  ? preview
                  : null,
            ),
          );
        },
      ),
      GoRoute(
        path: '/section',
        pageBuilder: (context, state) {
          final extra = state.extra;
          return _adaptivePage(
            state,
            SectionScreen(section: extra is HomeSection ? extra : null),
          );
        },
      ),
      GoRoute(
        path: '/read/:albumId/:chapterId',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final albumId = state.pathParameters['albumId'] ?? '';
          final chapterId = state.pathParameters['chapterId'] ?? '';
          final args = extra is ReaderArgs
              ? extra
              : ReaderArgs(albumId: albumId, chapterId: chapterId);
          return _adaptivePage(state, ReaderScreen(args: args));
        },
      ),
    ],
    errorBuilder: (context, state) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('页面不存在'),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => context.go('/home'),
                child: const Text('返回首页'),
              ),
            ],
          ),
        ),
      );
    },
  );
});

/// Keep existing safe-area coordinates. Only clip paint, without a status-bar
/// overlay or another layout inset. Modal routes and the reader remain full bleed.
class _PageCanvas extends StatelessWidget {
  const _PageCanvas({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.palette.canvas,
    child: ClipRect(
      clipper: _SystemIconClip(MediaQuery.paddingOf(context)),
      child: child,
    ),
  );
}

class _SystemIconClip extends CustomClipper<Rect> {
  const _SystemIconClip(this.insets);
  final EdgeInsets insets;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, insets.top, size.width, size.height - insets.bottom);
  @override
  bool shouldReclip(_SystemIconClip old) => old.insets != insets;
}

Page<void> _adaptivePage(GoRouterState state, Widget child) =>
    MaterialPage<void>(
      key: state.pageKey,
      child: child is ReaderScreen || child is AboutScreen
          ? child
          : _PageCanvas(child: child),
    );
