import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/theme/app_theme.dart';
import 'package:convertly_mobile/routing/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ConvertlyApp extends ConsumerStatefulWidget {
  const ConvertlyApp({super.key});

  @override
  ConsumerState<ConvertlyApp> createState() => _ConvertlyAppState();
}

class _ConvertlyAppState extends ConsumerState<ConvertlyApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onPause: () {
        if (AppConfig.serverToolsEnabled) {
          ref
              .read(serverStatusProvider.notifier)
              .setAppInForeground(inForeground: false);
        }
        ref
            .read(conversionControllerProvider.notifier)
            .setAppInForeground(inForeground: false);
      },
      onResume: () {
        if (AppConfig.serverToolsEnabled) {
          ref
              .read(serverStatusProvider.notifier)
              .setAppInForeground(inForeground: true);
        }
        ref
            .read(conversionControllerProvider.notifier)
            .setAppInForeground(inForeground: true);
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Convertly',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
