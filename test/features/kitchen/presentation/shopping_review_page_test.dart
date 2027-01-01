import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:k_youtube/features/kitchen/application/kitchen_providers.dart';
import 'package:k_youtube/features/kitchen/application/shopping_persistence_controllers.dart';
import 'package:k_youtube/features/kitchen/data/kitchen_api.dart';
import 'package:k_youtube/features/kitchen/data/shopping_persistence.dart';
import 'package:k_youtube/features/kitchen/domain/shopping_review_drafts.dart';
import 'package:k_youtube/features/kitchen/presentation/shopping_review_page.dart';
import 'package:k_youtube/features/kitchen/presentation/shopping_purchase_quantity_dialog.dart';
import 'package:k_youtube/features/recipes/application/recipe_providers.dart';
import 'package:k_youtube/features/recipes/domain/recipe.dart';

class _MemoryStore implements KitchenKeyValueStore {
  final values = <String, String>{};
  bool failWrites = false;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw const KitchenStorageException('Write failed');
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

Future<void> _openReview(WidgetTester tester, List<String> ingredients,
    {_MemoryStore? storage}) async {
  tester.view.physicalSize = const Size(430, 1550);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final store = ShoppingReviewDraftStore(storage: storage ?? _MemoryStore());
  final router = GoRouter(routes: [
    GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
            body: TextButton(
                onPressed: () => context.push('/review'),
                child: const Text('Open')))),
    GoRoute(
        path: '/review',
        builder: (_, __) =>
            const ShoppingReviewPage(sourceRecipeReference: 'creator:soup')),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(overrides: [
    creatorRecipeByIdProvider.overrideWith((_, __) async =>
        Recipe(id: 'soup', title: '국', ingredients: ingredients, steps: [])),
    shoppingReviewDraftControllerProvider.overrideWith((_) async =>
        ShoppingReviewDraftController(
            store: store, currentUserId: () async => 'chef')),
  ], child: MaterialApp.router(routerConfig: router)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Future<void> _applyServings(WidgetTester tester, String target) async {
  await tester.enterText(find.byKey(const ValueKey('recipe-base-servings')), '2');
  await tester.enterText(
      find.byKey(const ValueKey('recipe-target-servings')), target);
  await tester.tap(find.byKey(const ValueKey('apply-recipe-servings')));
  await tester.pumpAndSettle();
}

Future<void> _reopen(WidgetTester tester) async {
  await tester.tap(find.text('나중에 계속'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ten resumes keep exact servings, confirmed name and exclusions',
      (tester) async {
    await _openReview(tester, ['대파 1줄기', '물 1,000 mL']);
    await _applyServings(tester, '3.1255');
    await tester.tap(find.text('물 1,000 mL'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('구매 수량·단위').first);
    await tester.pumpAndSettle();
    final name = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == '구매 재료명');
    await tester.enterText(name, '손질 대파 한 단');
    await tester.tap(find.text('수량 없이 저장'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      await _reopen(tester);
      String field(String key) =>
          tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
      expect(field('recipe-base-servings'), '2');
      expect(field('recipe-target-servings'), '3.1255');
      expect(find.text('대파 1줄기'), findsOneWidget);
      expect(
          tester
              .widget<CheckboxListTile>(
                  find.widgetWithText(CheckboxListTile, '물 1,000 mL'))
              .value,
          isFalse);
      expect(find.text('이번 장보기에서 제외'), findsOneWidget);
      await tester.tap(find.byTooltip('구매 수량·단위').first);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(name).controller!.text, '손질 대파 한 단');
      expect(field('purchase-quantity'), isEmpty);
      await tester.tap(find.widgetWithText(TextButton, '취소'));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'uncertain video measures stay reviewable after reopening shopping',
      (tester) async {
    const source = '[Check video] milk 250 ml';
    await _openReview(tester, [source, '물 1,000 mL']);
    await _applyServings(tester, '4');
    await _reopen(tester);
    expect(find.text(source), findsOneWidget);
    expect(find.text('4인분 필요량 · 확인 필요'), findsOneWidget);
    expect(find.text('4인분 필요량 · 2000 ml'), findsOneWidget);
    expect(find.text('구매 수량·단위 미입력 · 나중에 입력 가능'), findsNWidgets(2));
  });

  testWidgets('cooking amounts update independently of a confirmed purchase',
      (tester) async {
    await _openReview(tester, ['쌀 200g', '달걀 2개', '물 500mL', '소금 약간']);
    await tester.tap(find.byTooltip('구매 수량·단위').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '무게'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kg').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('purchase-quantity')), '1');
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
    await _applyServings(tester, '4');
    expect(find.text('4인분 필요량 · 400 g'), findsOneWidget);
    expect(find.text('4인분 필요량 · 4 개'), findsOneWidget);
    expect(find.text('4인분 필요량 · 1000 ml'), findsOneWidget);
    expect(find.text('4인분 필요량 · 확인 필요'), findsOneWidget);
    expect(find.text('구매 1 kg'), findsOneWidget);
    expect(find.text('구매 수량·단위 미입력 · 나중에 입력 가능'), findsNWidgets(3));
    await _applyServings(tester, '3');
    expect(find.text('3인분 필요량 · 300 g'), findsOneWidget);
    await _applyServings(tester, '4');
    await _reopen(tester);
    expect(find.text('쌀 200g'), findsOneWidget);
    expect(find.text('4인분 필요량 · 400 g'), findsOneWidget);
    expect(find.text('구매 1 kg'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a rejected serving change leaves the last valid draft intact',
      (tester) async {
    await _openReview(tester, ['우유 100ml']);
    await _applyServings(tester, '4');
    await _applyServings(tester, '0');
    expect(find.textContaining('0.1~1,000'), findsOneWidget);
    await _reopen(tester);
    expect(find.text('4인분 필요량 · 200 ml'), findsOneWidget);
    expect(find.textContaining('0.1~1,000'), findsNothing);
  });

  testWidgets('failed draft save stays on the page and retry keeps edits',
      (tester) async {
    final storage = _MemoryStore();
    await _openReview(tester, ['우유 100ml', '소금 약간'], storage: storage);
    storage.failWrites = true;
    await _applyServings(tester, '4');
    await tester.tap(find.text('소금 약간'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('나중에 계속'));
    await tester.pumpAndSettle();
    expect(find.text('저장하지 못했습니다. 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text('4인분 필요량 · 200 ml'), findsOneWidget);
    storage.failWrites = false;
    await _reopen(tester);
    expect(find.text('4인분 필요량 · 200 ml'), findsOneWidget);
    expect(find.text('이번 장보기에서 제외'), findsOneWidget);
    expect(find.text('저장하지 못했습니다. 다시 시도해 주세요.'), findsNothing);
  });

  testWidgets('purchase package conversion leaves cooking source untouched',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    ShoppingReviewDraftItem? saved;
    const source = ShoppingReviewDraftItem(
        localId: 'tofu',
        ingredientText: '두부 100g',
        name: '두부',
        quantityInput: '2',
        quantity: 2,
        unit: 'pack',
        purchaseConfirmed: true);
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      saved = await showShoppingPurchaseQuantityDialog(
                          context, source);
                    },
                    child: const Text('Open purchase editor'))))));
    await tester.tap(find.text('Open purchase editor'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '무게'));
    await tester.pumpAndSettle();
    final quantity = find.byKey(const ValueKey('purchase-quantity'));
    expect(tester.widget<TextField>(quantity).controller!.text, isEmpty);
    await tester.enterText(
        find.byKey(const ValueKey('purchase-conversion-factor')), '300');
    await tester.pump();
    expect(
        double.parse(tester.widget<TextField>(quantity).controller!.text), 600);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kg').last);
    await tester.pumpAndSettle();
    expect(
        double.parse(tester.widget<TextField>(quantity).controller!.text), 0.6);
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
    expect(saved!.ingredientText, '두부 100g');
    expect(saved!.quantity, 0.6);
    expect(saved!.unit, 'kg');
    expect(saved!.purchaseConfirmed, isTrue);
  });
  for (final excludeRiceAndEgg in [false, true]) {
    testWidgets(
        'edited recipe to shopping, excluded=$excludeRiceAndEgg, retry keeps request key',
        (tester) async {
      tester.view.physicalSize = const Size(430, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final memory = _MemoryStore();
      final store = ShoppingReviewDraftStore(storage: memory);
      await store.getOrCreateDraft(
          userId: 'chef',
          sourceRecipeId: 'creator:bibimbap',
          initialItems: [
            for (final entry in ['[확인 필요] 밥', '[확인 필요] 달걀 (기호에 따라 올림)'].indexed)
              ShoppingReviewDraftItem(
                  localId: '${entry.$1}',
                  ingredientText: entry.$2,
                  name: entry.$2,
                  quantityInput: '',
                  quantity: null,
                  unit: null,
                  needsReview: true),
          ]);
      final requests = <http.Request>[];
      final api = KitchenApi(
          accessTokenProvider: () async => 'test-token',
          httpClient: MockClient((request) async {
            if (request.method == 'GET') {
              return http.Response(
                  jsonEncode({
                    'status': 'ok',
                    'data': [
                      {
                        'id': 'past-stock',
                        'name': '밥',
                        'quantity': 999,
                        'unit': 'g'
                      },
                    ]
                  }),
                  200);
            }
            requests.add(request);
            if (requests.length == 1) {
              return http.Response(
                  jsonEncode({
                    'status': 'error',
                    'message': 'Shopping request was rejected',
                    'details': {'code': 'shopping_request_rejected'},
                  }),
                  422);
            }
            return http.Response(
                jsonEncode({
                  'status': 'ok',
                  'data': {
                    'list_id': 'shopping-list',
                    'status': 'active',
                    'created': true,
                    'replayed': false,
                    'idempotency_key': request.headers['Idempotency-Key'],
                  }
                }),
                201);
          }));
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (_, __) => const ShoppingReviewPage(
                sourceRecipeReference: 'creator:bibimbap')),
        GoRoute(
            path: '/shopping',
            builder: (_, state) => Scaffold(
                body: Text(
                    'Created shopping list ${state.uri.queryParameters['list']}'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(overrides: [
        creatorRecipeByIdProvider.overrideWith((_, __) async => Recipe(
                id: 'bibimbap',
                title: '간단한 비빔밥',
                ingredients: [
                  '밥 120g',
                  '달걀 1개',
                  '당근 ½ 개 (채 썸)',
                  '진간장 1/2 작은술',
                  '참기름 1 큰술'
                ],
                steps: [])),
        kitchenApiProvider.overrideWithValue(api),
        shoppingReviewDraftControllerProvider.overrideWith((_) async =>
            ShoppingReviewDraftController(
                store: store, currentUserId: () async => 'chef')),
      ], child: MaterialApp.router(routerConfig: router)));
      await tester.pumpAndSettle();
      expect(find.text('[확인 필요] 밥'), findsNothing);
      expect(find.text('밥 120g'), findsOneWidget);
      expect(find.text('당근 ½ 개 (채 썸)'), findsOneWidget);
      expect(find.text('구매 수량·단위 미입력 · 나중에 입력 가능'), findsNWidgets(5));
      // Buying ten eggs must not rewrite the recipe's one-egg cooking amount.
      await tester.tap(find.byTooltip('구매 수량·단위').at(1));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('purchase-quantity')), '10');
      await tester.tap(find.widgetWithText(ChoiceChip, '개수'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('개').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '저장'));
      await tester.pumpAndSettle();
      expect(find.text('달걀 1개'), findsOneWidget);
      expect(find.text('구매 10 개'), findsOneWidget);
      await _applyServings(tester, '4');
      expect(find.text('4인분 필요량 · 240 g'), findsOneWidget);
      expect(find.text('4인분 필요량 · 2 개'), findsOneWidget);
      expect(find.text('구매 10 개'), findsOneWidget);
      if (excludeRiceAndEgg) {
        await tester.tap(find.text('밥 120g'));
        await tester.pump();
        await tester.tap(find.text('달걀 1개'));
        await tester.pump();
      }
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
      expect(find.textContaining('서버가 장보기 요청을 처리하지 못했습니다.'), findsOneWidget);
      expect(memory.values, isNotEmpty);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.text('Created shopping list shopping-list'), findsOneWidget);
      expect(memory.values, isEmpty);
      expect(requests[1].headers['Idempotency-Key'],
          requests[0].headers['Idempotency-Key']);
      expect(requests[1].body, requests[0].body);
      final items = jsonDecode(requests[1].body)['items'] as List<dynamic>;
      expect(
          items.map((dynamic item) => item['name']),
          excludeRiceAndEgg
              ? ['당근', '진간장', '참기름']
              : ['밥', '달걀', '당근', '진간장', '참기름']);
      expect(
          items.map((dynamic item) => item['unit']),
          excludeRiceAndEgg
              ? [null, null, null]
              : [null, 'ea', null, null, null]);
      expect(
          items.map((dynamic item) => item['quantity']),
          excludeRiceAndEgg
              ? [null, null, null]
              : [null, 10, null, null, null]);
      expect(tester.takeException(), isNull);
    });
  }
}
