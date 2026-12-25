import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:k_youtube/features/home/presentation/simple_home_page.dart';
import 'package:k_youtube/core/localization/app_localizations.dart';

void main() {
  testWidgets('one submission opens the existing search with the same query',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const SimpleHomePage()),
      GoRoute(
        path: '/search',
        builder: (_, state) => Scaffold(
          body: Text(state.uri.queryParameters['q'] ?? ''),
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        locale: const Locale('en'),
        localizationsDelegates: const [AppLocalizations.delegate],
      ));
    await tester.enterText(
        find.byKey(const Key('simple-recipe-input')), '계란, 두부');
    await tester.tap(find.byKey(const Key('simple-recipe-submit')));
    await tester.pumpAndSettle();
    expect(find.text('계란 두부'), findsOneWidget);
  });

  test('simple preview copy is resolved in English and Spanish', () {
    const english = AppLocalizations(Locale('en'));
    const spanish = AppLocalizations(Locale('es'));
    expect(english.translate('김치찌개'), 'Kimchi stew');
    expect(spanish.translate('계란, 두부'), 'Huevos, tofu');
    expect(spanish.translate('올바른 YouTube 영상 링크가 필요합니다.'),
        'Ingresa un enlace válido de YouTube.');
  });

  testWidgets('unsupported URL stays on the input screen',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const SimpleHomePage()),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        locale: const Locale('en'),
        localizationsDelegates: const [AppLocalizations.delegate],
      ));
    await tester.enterText(find.byKey(const Key('simple-recipe-input')),
        'https://example.com/foo');
    await tester.tap(find.byKey(const Key('simple-recipe-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simple-recipe-input')), findsOneWidget);
    expect(find.text('Enter a dish, ingredients or a valid YouTube video link.'),
        findsOneWidget);
  });
}
