import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants.dart';
import '../ui/pages/about_page.dart';
import '../ui/pages/bag_edit_page.dart';
import '../ui/pages/bean_detail_page.dart';
import '../ui/pages/bean_edit_page.dart';
import '../ui/pages/calendar_page.dart';
import '../ui/pages/equipment_form_page.dart';
import '../ui/pages/equipment_page.dart';
import '../ui/pages/export_page.dart';
import '../ui/pages/import_preview_page.dart';
import '../ui/pages/import_result_page.dart';
import '../ui/pages/plan_form_page.dart';
import '../ui/pages/purchase_form_page.dart';
import '../ui/pages/settings_page.dart';
import '../ui/pages/stats_page.dart';
import '../ui/pages/warehouse_page.dart';
import '../ui/widgets/app_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/warehouse',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/warehouse',
                builder: (_, __) => const WarehousePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/calendar',
                builder: (_, __) => const CalendarPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/stats',
                builder: (_, __) => const StatsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, __) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/bean/:beanId',
        builder: (_, state) => BeanDetailPage(
          beanId: state.pathParameters['beanId']!,
          highlightBagId: state.uri.queryParameters['highlightBagId'],
        ),
      ),
      GoRoute(
        path: '/bean/:beanId/edit',
        builder: (_, state) => BeanEditPage(beanId: state.pathParameters['beanId']!),
      ),
      GoRoute(
        path: '/bean/:beanId/plans/new',
        builder: (_, state) => PlanFormPage(beanId: state.pathParameters['beanId']!),
      ),
      GoRoute(
        path: '/bean/:beanId/plans/:planId/edit',
        builder: (_, state) => PlanFormPage(
          beanId: state.pathParameters['beanId']!,
          planId: state.pathParameters['planId'],
        ),
      ),
      GoRoute(
        path: '/purchase/new',
        builder: (_, state) => PurchaseFormPage(
          initialBeanId: state.uri.queryParameters['beanId'],
        ),
      ),
      GoRoute(
        path: '/purchase/:bagId/edit',
        builder: (_, state) => BagEditPage(bagId: state.pathParameters['bagId']!),
      ),
      GoRoute(
        path: '/settings/equipment',
        builder: (_, __) => const EquipmentPage(),
      ),
      GoRoute(
        path: '/settings/equipment/new',
        builder: (_, state) => EquipmentFormPage(
          initialType: EquipmentType.tryFromCode(state.uri.queryParameters['type']),
          fromPlan: state.uri.queryParameters['from'] == 'p07',
        ),
      ),
      GoRoute(
        path: '/settings/equipment/:id/edit',
        builder: (_, state) => EquipmentFormPage(equipmentId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/settings/export',
        builder: (_, __) => const ExportPage(),
      ),
      GoRoute(
        path: '/settings/import/preview',
        builder: (_, __) => const ImportPreviewPage(),
      ),
      GoRoute(
        path: '/settings/import/result',
        builder: (_, __) => const ImportResultPage(),
      ),
      GoRoute(
        path: '/settings/about',
        builder: (_, __) => const AboutPage(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
