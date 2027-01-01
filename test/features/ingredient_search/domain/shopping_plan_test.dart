import 'package:flutter_test/flutter_test.dart';
import 'package:k_youtube/features/ingredient_search/domain/shopping_plan.dart';

void main() {
  test('video evidence survives the trip from recipe lines to shopping', () {
    for (final (marker, name) in [
      ('[Check video]', 'milk'),
      ('[Revisar video]', 'leche'),
      ('[Inferred]', 'milk'),
      ('[Inferido]', 'leche'),
      ('[추정]', '우유'),
      ('[확인 필요]', '우유'),
    ]) {
      final raw = '$marker $name 250 ml';
      final item = ShoppingPlanBuilder.build(
        recipeIngredients: [raw],
        availableIngredients: [name],
      ).items.single;
      expect(item.rawIngredientText, raw);
      expect(item.normalizedName, name);
      expect(item.needsReview, isTrue);
      expect(item.selected, isTrue);
      expect(item.cookingQuantityFor(recipeServings: 2, targetServings: 4),
          isNull);
    }
  });

  test('serving changes always use the original merged recipe quantities', () {
    final plan = ShoppingPlanBuilder.build(
      recipeIngredients: [
        '쌀 200g',
        '달걀 2개',
        '물 500mL',
        '우유 0.5L',
        '우유 250mL',
        '당근 ½ 개',
        '간장 1/2 작은술',
        '대파 1줄기',
      ],
      availableIngredients: [],
    );
    List<double?> scaled(double target) => [
          for (final item in plan.items)
            item.cookingQuantityFor(recipeServings: 2, targetServings: target),
        ];
    expect(scaled(4), [400, 4, 1000, 1500, 1, 1, 2]);
    expect(scaled(3), [300, 3, 750, 1125, 0.75, 0.75, 1.5]);
    expect(scaled(4), [400, 4, 1000, 1500, 1, 1, 2]);
    expect(plan.items.first.quantity, 200);
    expect(plan.items.first.rawIngredientText, '쌀 200g');
    expect(plan.items[3].unit, 'ml');
  });

  test('uncertain amounts do not generate numeric cooking suggestions', () {
    for (final raw in [
      '소금 약간',
      '후추 적당량 (1g)',
      '설탕 1~2큰술',
      '당근 1/0 개',
      '[추정] 버터 30g',
      '두부 1팩 (300g)',
      '우유 200ml × 2팩',
      '우유 200ml x 2',
      '소금 1,5g',
      '밀가루 1 / 2컵',
      '쌀 -20g',
      '달걀 10개입',
    ]) {
      final item = ShoppingPlanBuilder.build(
        recipeIngredients: [raw],
        availableIngredients: [],
      ).items.single;
      expect(item.cookingQuantityFor(recipeServings: 2, targetServings: 4),
          isNull, reason: raw);
      expect(item.rawIngredientText, raw);
    }
  });

  test('invalid servings cannot produce a misleading amount', () {
    final item = ShoppingPlanBuilder.build(
      recipeIngredients: ['쌀 200g'],
      availableIngredients: [],
    ).items.single;
    for (final invalid in [0.0, -1.0, double.nan, double.infinity]) {
      expect(item.cookingQuantityFor(recipeServings: invalid, targetServings: 4),
          isNull);
      expect(item.cookingQuantityFor(recipeServings: 2, targetServings: invalid),
          isNull);
    }
  });

  test('reads bibimbap quantities including unicode and mixed fractions', () {
    final plan = ShoppingPlanBuilder.build(recipeIngredients: [
      '밥 120g',
      '달걀 1개',
      '당근 ½ 개 (채 썸)',
      '애호박 ½ 개 (채 썸)',
      '진간장 1/2 작은술',
      '참기름 1 큰술',
      '우유 1½ 컵',
      '설탕 1 1/4 컵',
    ], availableIngredients: []);
    expect(plan.items.map((item) => item.quantity),
        [120, 1, 0.5, 0.5, 0.5, 1, 1.5, 1.25]);
    expect(plan.items.map((item) => item.unit),
        ['g', 'ea', 'ea', 'ea', 'tsp', 'tbsp', 'cup', 'cup']);
    expect(plan.items.every((item) => !item.needsReview), isTrue);
    expect(plan.items[2].rawIngredientText, '당근 ½ 개 (채 썸)');
  });

  test('invalid fractions and missing evidence stay reviewable', () {
    final plan = ShoppingPlanBuilder.build(recipeIngredients: [
      '당근 1/0 개',
      '[확인 필요] 밥 120g',
      '[확인 필요] 달걀',
    ], availableIngredients: []);
    expect(plan.items.first.quantity, isNull);
    expect(plan.items.every((item) => item.needsReview), isTrue);
  });
  test('keeps uncertain recipe measures reviewable while preserving names', () {
    final plan = ShoppingPlanBuilder.build(recipeIngredients: [
      '다진마늘 2 스푼',
      '두부 1모',
      '감자 2~3개',
      '우유 200ml × 2팩',
      '육수 1,000ml',
      '간장 1T',
    ], availableIngredients: []);
    expect(plan.items.map((item) => item.normalizedName),
        ['다진마늘', '두부', '감자', '우유', '육수', '간장']);
    expect(plan.items.take(4).every((item) => item.needsReview), isTrue);
    expect(plan.items[4].quantity, 1000);
    expect(plan.items[4].unit, 'ml');
    expect(plan.items.last.quantity, 1);
    expect(plan.items.last.unit, 'tbsp');
  });
  test('defaults available ingredients to unselected', () {
    final plan = ShoppingPlanBuilder.build(
      recipeIngredients: <String>[
        '감자 2개',
        '양파 1개',
        '돼지고기 300g',
        '고추장 1큰술',
      ],
      availableIngredients: <String>[
        '감자',
        '양파',
      ],
    );

    expect(plan.availableItems.length, 2);
    expect(plan.neededItems.length, 2);

    expect(
      plan.availableItems.every((item) => item.selected == false),
      isTrue,
    );

    expect(
      plan.neededItems.every((item) => item.selected),
      isTrue,
    );

    expect(plan.selectedCount, 2);
  });

  test('allows user to include an available ingredient', () {
    final plan = ShoppingPlanBuilder.build(
      recipeIngredients: <String>['감자 2개', '양파 1개'],
      availableIngredients: <String>['감자'],
    );

    final updated = plan.toggle('감자');

    expect(updated.selectedCount, 2);
    expect(
      updated.selectedItems.map((item) => item.normalizedName),
      containsAll(<String>['감자', '양파']),
    );
  });

  test('allows user to deselect a needed ingredient', () {
    final plan = ShoppingPlanBuilder.build(
      recipeIngredients: <String>['감자 2개', '양파 1개'],
      availableIngredients: <String>[],
    );

    final updated = plan.toggle('감자');

    expect(updated.selectedCount, 1);
    expect(updated.selectedItems.single.normalizedName, '양파');
  });

  test('combines repeated compatible quantities into one shopping item', () {
    final plan = ShoppingPlanBuilder.build(
      recipeIngredients: <String>['우유 50ml', '우유 250ml'],
      availableIngredients: <String>[],
    );

    expect(plan.items, hasLength(1));
    expect(plan.items.single.normalizedName, '우유');
    expect(plan.items.single.quantity, 300);
    expect(plan.items.single.unit, 'ml');
    expect(plan.items.single.needsReview, isFalse);
  });

  test('keeps incompatible duplicate units as one reviewable item', () {
    final plan = ShoppingPlanBuilder.build(
      recipeIngredients: <String>['간장 2큰술', '간장 1병'],
      availableIngredients: <String>[],
    );

    expect(plan.items, hasLength(1));
    expect(plan.items.single.quantity, isNull);
    expect(plan.items.single.unit, isNull);
    expect(plan.items.single.needsReview, isTrue);
    expect(plan.items.single.selected, isTrue);
  });

  test('keeps unverified ingredients selected for explicit review', () {
    final plan = ShoppingPlanBuilder.build(
      recipeIngredients: <String>['[확인 필요] 우유 250ml'],
      availableIngredients: <String>['우유'],
    );

    expect(plan.items.single.isNeeded, isTrue);
    expect(plan.items.single.selected, isTrue);
    expect(plan.items.single.needsReview, isTrue);
  });
}
