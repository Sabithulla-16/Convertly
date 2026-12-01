import 'dart:async';

import 'package:convertly_mobile/core/providers/app_providers.dart';
import 'package:convertly_mobile/core/utils/haptics_helper.dart';
import 'package:convertly_mobile/core/widgets/tool_availability_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Shared bottom-navigation shell for Home (01), Tools (05), and Settings (06).
class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({
    required this.navigationShell,
    super.key,
  });

  final StatefulNavigationShell navigationShell;

  void _onSelectTab(WidgetRef ref, int index) {
    final hapticsEnabled = ref.read(hapticsEnabledProvider);
    unawaited(HapticsHelper.selection(enabled: hapticsEnabled));
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ServerUnlockAnnouncer(
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) => _onSelectTab(ref, index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Symbols.home),
              selectedIcon: Icon(Symbols.home, fill: 1),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Symbols.grid_view),
              selectedIcon: Icon(Symbols.grid_view, fill: 1),
              label: 'Tools',
            ),
            NavigationDestination(
              icon: Icon(Symbols.document_scanner),
              selectedIcon: Icon(Symbols.document_scanner, fill: 1),
              label: 'Scan',
            ),
            NavigationDestination(
              icon: Icon(Symbols.settings),
              selectedIcon: Icon(Symbols.settings, fill: 1),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
