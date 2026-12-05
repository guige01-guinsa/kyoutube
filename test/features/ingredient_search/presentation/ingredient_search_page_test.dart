import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:k_youtube/features/auth/application/auth_providers.dart';
import 'package:k_youtube/features/ingredient_search/presentation/ingredient_search_page.dart';
import 'package:k_youtube/features/kitchen/application/kitchen_providers.dart';
import 'package:k_youtube/features/kitchen/domain/kitchen_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _user = User(
  id: 'ingredient-search-test',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-01-01',
);

Future<void> _pumpPage(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authUserProvider.overrideWith((_) => Stream.value(_user)),
        kitchenIngredientsProvider.overrideWith(
          (_) async => <KitchenIngredient>[],
        ),
      ],
      child: const MaterialApp(home: IngredientSearchPage()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _addIngredient(WidgetTester tester, String name) async {
  await tester.enterText(find.byType(TextField), name);
  await tester.tap(find.widgetWithText(FilledButton, '추가'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('adding a duplicate preserves the chip and input', (tester) async {
    await _pumpPage(tester);
    await _addIngredient(tester, 'Onion');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);

    await tester.enterText(find.byType(TextField), ' onion ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(InputChip, 'Onion'), findsOneWidget);
    expect(find.text('이미 선택한 재료입니다.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        ' onion ');
  });

  testWidgets('a sixth ingredient stays in the field and can be retried',
      (tester) async {
    await _pumpPage(tester);
    for (final name in ['Onion', 'Rice', 'Egg', 'Carrot', 'Peas']) {
      await _addIngredient(tester, name);
    }

    await _addIngredient(tester, 'Ginger');

    expect(find.byType(InputChip), findsNWidgets(5));
    expect(find.text('한 번에 최대 5개의 재료를 선택할 수 있습니다.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Ginger');

    tester
        .widget<InputChip>(find.widgetWithText(InputChip, 'Onion'))
        .onDeleted!();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '추가'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(InputChip, 'Onion'), findsNothing);
    expect(find.widgetWithText(InputChip, 'Ginger'), findsOneWidget);
    expect(find.byType(InputChip), findsNWidgets(5));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
  });
}
