import 'package:flutter/material.dart';
import '../../../core/widgets/scout_navigation_bar.dart';

class WorkspaceScope extends InheritedWidget {
  const WorkspaceScope(
      {super.key, required super.child, this.handlesNavigation = true});
  final bool handlesNavigation;
  static bool hasFrame(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceScope>() != null;
  static bool active(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<WorkspaceScope>()
          ?.handlesNavigation ??
      false;
  @override
  bool updateShouldNotify(WorkspaceScope oldWidget) =>
      handlesNavigation != oldWidget.handlesNavigation;
}

class WorkspaceFrame extends StatelessWidget {
  const WorkspaceFrame(
      {super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) => WorkspaceScope(
        child: Scaffold(
          body: child,
          bottomNavigationBar: WorkspaceScope(
            handlesNavigation: false,
            child: ScoutNavigationBar(
                selectedIndex: liteTabIndex(Uri.parse(location).path)),
          ),
        ),
      );
}
