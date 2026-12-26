import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../localization/app_localizations.dart';
import '../../features/workspace/presentation/workspace_frame.dart';

int liteTabIndex(String path) {
  final root = Uri.parse(path).pathSegments.firstOrNull;
  if (root == 'creator' || root == 'my-recipes') return 1;
  if (root == 'shopping' || root == 'shopping-review' || root == 'kitchen') {
    return 2;
  }
  return 0;
}

class ScoutNavigationBar extends StatelessWidget {
  const ScoutNavigationBar(
      {super.key, required this.selectedIndex, this.enabled = true});
  final int selectedIndex;
  final bool enabled;
  static const _paths = ['/', '/my-recipes', '/shopping'];

  @override
  Widget build(BuildContext context) {
    if (WorkspaceScope.active(context)) return const SizedBox.shrink();
    final labels = AppLocalizations.of(context);
    return NavigationBar(
      selectedIndex: selectedIndex.clamp(0, 2).toInt(),
      height:
          80 + (MediaQuery.textScalerOf(context).scale(1) - 1).clamp(0, 2) * 48,
      onDestinationSelected: enabled
          ? (index) {
              final target = _paths[index];
              if (GoRouterState.of(context).uri.toString() != target) {
                context.go(target);
              }
            }
          : null,
      destinations: [
        NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            label: labels.bilingual('홈', 'Home')),
        NavigationDestination(
            icon: const Icon(Icons.menu_book_outlined),
            label: labels.bilingual('내 레시피', 'My recipes')),
        NavigationDestination(
            icon: const Icon(Icons.shopping_cart_outlined),
            label: labels.bilingual('장보기', 'Shopping')),
      ],
    );
  }
}
