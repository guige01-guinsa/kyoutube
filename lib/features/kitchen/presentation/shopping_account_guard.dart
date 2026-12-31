import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/application/auth_providers.dart';

/// Remove private dialogs when their account changes, including during a save.
class ShoppingAccountGuard extends ConsumerStatefulWidget {
  const ShoppingAccountGuard({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<ShoppingAccountGuard> createState() =>
      _ShoppingAccountGuardState();
}

class _ShoppingAccountGuardState extends ConsumerState<ShoppingAccountGuard> {
  String? _owner;
  bool _closing = false;
  @override
  void initState() {
    super.initState();
    _owner = ref.read(activeAccountIdProvider);
  }

  @override
  Widget build(BuildContext context) {
    if (_owner == null || ref.watch(activeAccountIdProvider) != _owner) {
      if (!_closing) {
        _closing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final route = ModalRoute.of(context);
          if (route != null && route.isActive) {
            Navigator.of(context).removeRoute(route);
          }
        });
      }
      return const SizedBox.shrink();
    }
    return widget.child;
  }
}
