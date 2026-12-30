import 'package:cosmo_strike_flutter_app/router/app_router.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Names extends NavigatorObserver {
  final seen = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      seen.add(route.settings.name);
}

/// Without a name on the page, AnalyticsRouteObserver sends no screen_view.
/// 4.0.0 went out like that: only the loading screen was ever counted.
void main() {
  testWidgets('every screen transition carries the route name', (tester) async {
    for (final page in screenPages) {
      final names = _Names();
      final router = GoRouter(
        observers: [names],
        routes: [
          GoRoute(
            path: '/',
            name: 'hangar',
            pageBuilder: (context, state) => page(state, const SizedBox()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        WidgetsApp.router(
          key: UniqueKey(),
          color: const Color(0xFF000000),
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();
      expect(names.seen, ['hangar']);
    }
  });
}
