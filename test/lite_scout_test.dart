import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:k_youtube/core/router/app_router.dart';
import 'package:k_youtube/features/workspace/presentation/workspace_frame.dart';

void main() {
  test('lite includes personal routes and excludes professional routes', () {
    final routes = AppRouter.router.configuration;
    for (final path in [
      '/',
      '/shopping?list=abc',
      '/my-recipes',
      '/creator/new',
      '/search',
      '/simple/import',
      '/account',
      '/account/mfa',
      '/membership'
    ]) {
      expect(routes.findMatch(Uri.parse(path)).isError, isFalse, reason: path);
    }
    for (final path in [
      '/marketing',
      '/business',
      '/chef',
      '/operations',
      '/account/admin',
      '/membership/admin',
      '/membership/admin/discounts',
      '/membership/admin/policies',
      '/membership/admin/operations',
      '/membership/admin/operations/inbox',
      '/membership/admin/affiliate-workflow',
      '/membership/admin/affiliate-display',
      '/membership/admin/affiliate-shopping',
      '/membership/admin/public-suppliers',
      '/membership/admin/business-tests',
      '/guide',
      '/suppliers'
    ]) {
      expect(routes.findMatch(Uri.parse(path)).isError, isTrue, reason: path);
    }
  });

  test('personal client excludes administrative calls and role checks', () {
    final files = Directory('lib').listSync(recursive: true).whereType<File>();
    for (final file in files) {
      if (!file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final marker in [
        'admin_', 'is_admin', 'isAdmin', '/membership/admin',
      ]) {
        expect(source, isNot(contains(marker)), reason: file.path);
      }
    }
  });

  testWidgets('three destinations open personal pages', (tester) async {
    final router = GoRouter(routes: [
      ShellRoute(
        builder: (_, state, child) =>
            WorkspaceFrame(location: state.uri.toString(), child: child),
        routes: [
          for (final path in ['/', '/my-recipes', '/shopping'])
            GoRoute(path: path, builder: (_, __) => Text(path)),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    for (final entry in {
      Icons.menu_book_outlined: '/my-recipes',
      Icons.shopping_cart_outlined: '/shopping',
      Icons.home_outlined: '/'
    }.entries) {
      await tester.tap(find.byIcon(entry.key).first);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
    }
  });

  test('Android splash reuses the launcher artwork at each density', () {
    const res = 'android/app/src/main/res';
    expect(File('$res/drawable/launch_background.xml').readAsStringSync(),
        contains('@mipmap/ic_launcher_foreground'));
    for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      expect(File('$res/mipmap-$density/ic_launcher_foreground.png').lengthSync(),
          greaterThan(0));
      expect(File('$res/drawable-$density/launch_image.png').existsSync(),
          isFalse);
    }
  });

  test('lite excludes document plugins, professional modules and large assets',
      () {
    final manifest = File('pubspec.yaml').readAsStringSync();
    for (final item in [
      'printing:',
      'pdf:',
      'file_selector:',
      'share_plus:',
      'assets/fonts/',
      'assets/branding/',
      'assets/guide/',
      'assets/ingredients/'
    ]) {
      expect(manifest, isNot(contains(item)));
    }
    for (final name in [
      'business',
      'marketing',
      'chef',
      'operations',
      'suppliers',
      'guide'
    ]) {
      final dir = Directory('lib/features/$name');
      expect(
          dir.existsSync() &&
              dir.listSync(recursive: true).whereType<File>().isNotEmpty,
          isFalse,
          reason: name);
    }
  });
}
