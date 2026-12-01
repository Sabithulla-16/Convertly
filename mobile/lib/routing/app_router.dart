import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/services/conversion_controller.dart';
import 'package:convertly_mobile/domain/models/conversion_job.dart';
import 'package:convertly_mobile/features/debug/presentation/theme_gallery_screen.dart';
import 'package:convertly_mobile/features/home/domain/picked_file_info.dart';
import 'package:convertly_mobile/features/home/presentation/home_screen.dart';
import 'package:convertly_mobile/features/processing/presentation/processing_screen.dart';
import 'package:convertly_mobile/features/result/presentation/conversion_result_screen.dart';
import 'package:convertly_mobile/features/scanner/domain/scan_models.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_camera_screen.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_crop_screen.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_export_screen.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_home_screen.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_review_screen.dart';
import 'package:convertly_mobile/features/scanner/presentation/scanner_success_screen.dart';
import 'package:convertly_mobile/features/settings/presentation/settings_screen.dart';
import 'package:convertly_mobile/features/setup/presentation/conversion_setup_screen.dart';
import 'package:convertly_mobile/features/shell/presentation/main_shell_screen.dart';
import 'package:convertly_mobile/features/splash/presentation/splash_screen.dart';
import 'package:convertly_mobile/features/tools/domain/tool_operation.dart';
import 'package:convertly_mobile/features/tools/presentation/category_detail_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/tool_operation_screen.dart';
import 'package:convertly_mobile/features/tools/presentation/tools_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Typed route paths for Convertly.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String home = '/home';
  static const String tools = '/tools';
  static const String toolOperation = '/tools/op';
  static const String settings = '/settings';
  static const String setup = '/setup';
  static const String processing = '/processing';
  static const String result = '/result';
  static const String scannerHome = '/scan';
  static const String scannerCamera = '/scanner';
  static const String scannerReview = '/scanner/review';
  static const String scannerCrop = '/scanner/crop';
  static const String scannerExport = '/scanner/export';
  static const String scannerSuccess = '/scanner/success';
  static const String themeGallery = '/debug/theme';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) {
                  final isOffline = state.uri.queryParameters['offline'] == '1';
                  return HomeScreen(initialOffline: isOffline);
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.tools,
                builder: (context, state) => const ToolsScreen(),
                routes: [
                  GoRoute(
                    path: ':category',
                    builder: (context, state) {
                      final category = state.pathParameters['category'] ?? '';
                      return CategoryDetailScreen(categoryId: category);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.scannerHome,
                builder: (context, state) => const ScannerHomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.setup,
        builder: (context, state) {
          final file = state.extra as PickedFileInfo?;
          final source = state.uri.queryParameters['source'];
          final target = state.uri.queryParameters['target'];
          return ConversionSetupScreen(
            initialFile: file,
            preselectedSource: source,
            preselectedTarget: target,
          );
        },
      ),
      GoRoute(
        path: '${AppRoutes.toolOperation}/:id',
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          final op = ToolOperationsCatalog.byId(id);
          if (op == null ||
              (!AppConfig.serverToolsEnabled && op.id == 'compress_pdf')) {
            return const ToolsScreen();
          }
          return ToolOperationScreen(operationId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.processing,
        builder: (context, state) {
          final extra = state.extra;
          return ProcessingScreen(
            input: extra is ConversionInput ? extra : null,
            multiInput: extra is MultiFileConversionInput ? extra : null,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.result,
        builder: (context, state) {
          final job = state.extra as ConversionJob?;
          return ConversionResultScreen(job: job);
        },
      ),
      GoRoute(
        path: AppRoutes.scannerCamera,
        builder: (context, state) {
          final retakePageId = state.uri.queryParameters['retakePageId'];
          return ScannerCameraScreen(retakePageId: retakePageId);
        },
        routes: [
          GoRoute(
            path: 'review',
            builder: (context, state) => const ScannerReviewScreen(),
          ),
          GoRoute(
            path: 'crop/:pageId',
            builder: (context, state) {
              final pageId = state.pathParameters['pageId'] ?? '';
              final isNew = state.uri.queryParameters['isNew'] == '1';
              final queueIndex = int.tryParse(
                state.uri.queryParameters['queueIndex'] ?? '',
              );
              final queueTotal = int.tryParse(
                state.uri.queryParameters['queueTotal'] ?? '',
              );
              return ScannerCropScreen(
                pageId: pageId,
                isNew: isNew,
                queueIndex: queueIndex,
                queueTotal: queueTotal,
              );
            },
          ),
          GoRoute(
            path: 'export',
            builder: (context, state) => const ScannerExportScreen(),
          ),
          GoRoute(
            path: 'success',
            builder: (context, state) {
              final extra = state.extra;
              return ScannerSuccessScreen(
                result: extra is ScanExportSuccess ? extra : null,
              );
            },
          ),
        ],
      ),
      if (kDebugMode)
        GoRoute(
          path: AppRoutes.themeGallery,
          builder: (context, state) => const ThemeGalleryScreen(),
        ),
    ],
  );
});
