import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:k_youtube/features/search/application/recommended_recipe_search_service.dart';
import 'package:k_youtube/features/search/presentation/recommended_recipe_search_page.dart';
import 'package:youtube_recipe_search/youtube_recipe_search.dart';

class _EmptyYoutubeRepository implements YoutubeSearchRepository {
  @override
  Future<YoutubeSearchPage> search(YoutubeSearchRequest request) async {
    return const YoutubeSearchPage(items: [], nextPageToken: null);
  }
}

Future<void> _pumpSearch(
  WidgetTester tester,
  PublicRecipeSearch publicRecipeSearch,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        recommendedRecipeSearchServiceProvider.overrideWithValue(
          RecommendedRecipeSearchService(
            youtubeRepository: _EmptyYoutubeRepository(),
            publicRecipeSearch: publicRecipeSearch,
          ),
        ),
      ],
      child: const MaterialApp(
        home: RecommendedRecipeSearchPage(initialQuery: '국수'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty results let users replace the query without retrying',
      (tester) async {
    final queries = <String>[];
    await _pumpSearch(tester, (query) async {
      queries.add(query);
      return [];
    });

    await tester.tap(find.text('검색어 수정'));
    await tester.pumpAndSettle();

    final input = find.byKey(const Key('recommended-search-input'));
    final field = tester.widget<TextField>(input);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(
        field.controller!.selection.textInside(field.controller!.text), '국수');
    expect(queries, ['국수']);

    await tester.enterText(input, '비빔밥');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(queries, ['국수', '비빔밥']);
  });

  testWidgets('a search service failure can retry the same query',
      (tester) async {
    final queries = <String>[];
    await _pumpSearch(tester, (query) async {
      queries.add(query);
      if (queries.length == 1) throw StateError('Unavailable');
      return [];
    });

    await tester.tap(find.text('다시 검색'));
    await tester.pumpAndSettle();

    expect(queries, ['국수', '국수']);
    expect(find.text('검색어 수정'), findsOneWidget);
  });
}
