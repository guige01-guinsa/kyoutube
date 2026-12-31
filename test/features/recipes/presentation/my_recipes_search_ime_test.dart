import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:k_youtube/core/localization/app_localizations.dart';
import 'package:k_youtube/features/auth/application/auth_providers.dart';
import 'package:k_youtube/features/recipes/application/unified_recipe_providers.dart';
import 'package:k_youtube/features/recipes/domain/recipe_identity.dart';
import 'package:k_youtube/features/recipes/domain/unified_recipe.dart';
import 'package:k_youtube/features/recipes/domain/unified_recipe_repository.dart';
import 'package:k_youtube/features/recipes/presentation/my_recipes_page.dart';

const _user = User(
  id: 'saved-recipe-search-user',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-12-27',
);

const _recipe = UnifiedRecipe(
  identity: RecipeIdentity(sourceType: 'creator', sourceId: 'bibimbap'),
  title: '비빔밥 테스트',
  ingredients: ['밥'],
  steps: ['비빈다'],
  origin: RecipeOrigin(label: '내 레시피'),
  access: RecipeAccess.owned(),
  provenance: RecipeProvenance(type: RecipeProvenanceType.manual),
);

class _DelayedRecipeRepository implements UnifiedRecipeRepository {
  final calls = <String>[];
  final pending = <String, Completer<List<UnifiedRecipe>>>{};

  @override
  Future<UnifiedRecipe?> getRecipe(RecipeIdentity identity) async => null;

  @override
  Future<List<UnifiedRecipe>> listMyRecipes({String? search}) {
    final query = search ?? '';
    calls.add(query);
    if (query.isEmpty) return Future.value(const <UnifiedRecipe>[]);
    return pending.putIfAbsent(query, Completer<List<UnifiedRecipe>>.new).future;
  }
}

Widget _app(_DelayedRecipeRepository repository) => ProviderScope(
      overrides: [
        authUserProvider.overrideWith((_) => Stream.value(_user)),
        unifiedRecipeRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(
        locale: Locale('ko'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: MyRecipesPage(),
      ),
    );

const _search = Key('saved-recipe-search');

EditableText _editable(WidgetTester tester) => tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(_search),
        matching: find.byType(EditableText),
      ),
    );

void _ime(WidgetTester tester, String text, TextRange composing) {
  tester.testTextInput.updateEditingValue(TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
    composing: composing,
  ));
}

void main() {
  testWidgets('Korean IME keeps focus and commits complete queries during load',
      (tester) async {
    final repository = _DelayedRecipeRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    final search = find.byKey(_search);
    await tester.showKeyboard(search);
    final focus = _editable(tester).focusNode;

    _ime(tester, 'ㅂ', const TextRange(start: 0, end: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.calls, ['']);
    expect(_editable(tester).controller.value.composing,
        const TextRange(start: 0, end: 1));

    _ime(tester, '비', const TextRange(start: 0, end: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.calls, ['']);

    // Committing can change only the composing range, not the text.
    _ime(tester, '비', TextRange.empty);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(repository.calls, ['', '비']);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(_editable(tester).focusNode, same(focus));
    expect(focus.hasFocus, isTrue);

    _ime(tester, '비ㅂ', const TextRange(start: 1, end: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.calls, ['', '비']);
    _ime(tester, '비빔밥', const TextRange(start: 2, end: 3));
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.calls, ['', '비']);

    _ime(tester, '비빔밥', TextRange.empty);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(repository.calls, ['', '비', '비빔밥']);
    expect(_editable(tester).controller.text, '비빔밥');
    expect(focus.hasFocus, isTrue);

    // A previous query resolving late must not replace the active results.
    repository.pending['비']!.complete(const <UnifiedRecipe>[]);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repository.pending['비빔밥']!.complete(const [_recipe]);
    await tester.pumpAndSettle();
    expect(find.text('비빔밥 테스트'), findsOneWidget);
    expect(_editable(tester).controller.text, '비빔밥');
    expect(_editable(tester).focusNode, same(focus));
    expect(focus.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search remains editable when the result request fails',
      (tester) async {
    final repository = _DelayedRecipeRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    final search = find.byKey(_search);
    await tester.enterText(search, '오류');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    repository.pending['오류']!.completeError(StateError('offline'));
    await tester.pumpAndSettle();

    expect(search, findsOneWidget);
    expect(_editable(tester).controller.text, '오류');
    expect(find.text('레시피를 불러오지 못했습니다'), findsOneWidget);
    await tester.tap(find.byTooltip('검색 지우기'));
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, isEmpty);
    expect(find.text('아직 저장된 레시피가 없습니다'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
