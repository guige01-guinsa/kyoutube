import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:k_youtube/core/localization/app_localizations.dart';
import 'package:k_youtube/core/theme/app_theme.dart';
import 'package:k_youtube/features/home/presentation/simple_home_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('HERB photo is a bundled JPEG, not a network request', () async {
    final photo = await rootBundle.load('assets/herb/bibimbap.jpg');
    expect(photo.lengthInBytes, lessThan(150000));
    expect(photo.getUint8(0), 0xff);
    expect(photo.getUint8(1), 0xd8);
    expect(AppTheme.light.colorScheme.primary, ScoutStyle.herb);
  });

  for (final (locale, title) in [
    (const Locale('ko'), '산채비빔밥'),
    (const Locale('en'), 'Vegetable bibimbap'),
    (const Locale('es', '419'), 'Bibimbap de verduras'),
  ]) {
    testWidgets('HERB home presents photo and opens search in $locale', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 752));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, __) => const SimpleHomePage()),
          GoRoute(
            path: '/search',
            builder: (_, state) =>
                Scaffold(body: Text(state.uri.queryParameters['q'] ?? '')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.byKey(const Key('herb-meal-photo')), findsOneWidget);
      expect(find.byKey(const Key('simple-recipe-input')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('herb-meal-idea')));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.byKey(const Key('simple-recipe-input')), findsNothing);
    });
  }

  testWidgets('home scrolls at narrow width and large type', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: SimpleHomePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('simple-recipe-submit')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('simple-recipe-submit')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
