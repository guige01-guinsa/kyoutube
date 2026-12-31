import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:k_youtube/features/recipes/application/unified_recipe_providers.dart';
import 'package:k_youtube/features/recipes/presentation/create_creator_recipe_page.dart';
import 'package:k_youtube/features/recipes/presentation/creator_recipe_detail_page.dart';
import 'package:k_youtube/features/recipes/presentation/youtube_recipe_enrichment_page.dart';

import 'youtube_recipe_flow_fakes.dart';

Finder _key(String value) => find.byKey(Key(value));
Finder get _generate => find.text('레시피 정리하기');
Finder get _save => find.text('레시피 저장');
Finder get _editor => find.byType(CreateCreatorRecipePage);
Finder get _title => find.descendant(
    of: _key('creator-recipe-title'), matching: find.byType(EditableText));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester, RecipeFlow flow,
    {String input = shortLink}) async {
  tester.view.physicalSize = const Size(800, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(flow.app());
  await tester.pumpAndSettle();
  await tester.enterText(_key('simple-recipe-input'), input);
  await _tap(tester, _key('simple-recipe-submit'));
}

Future<void> _prepare(WidgetTester tester, RecipeFlow flow) async {
  await _submit(tester, flow);
  await _tap(tester, find.text('레시피 정리 시작'));
  expect(find.byType(YoutubeRecipeEnrichmentPage), findsOneWidget);
}

Future<void> _draft(WidgetTester tester, RecipeFlow flow) async {
  await _prepare(tester, flow);
  await _tap(tester, _generate);
  expect(_editor, findsOneWidget);
}

// Invoke the same button twice before Flutter can rebuild it as disabled.
void _doublePress(WidgetTester tester, Finder label) {
  final button = tester.widget<ButtonStyleButton>(find.ancestor(
      of: label, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
  button.onPressed!();
  button.onPressed!();
}

void main() {
  late RecipeFlow flow;
  setUp(() async {
    flow = RecipeFlow();
    await flow.initialize();
  });
  tearDown(() => flow.close());

  testWidgets('home search to saved detail and notebook re-open', (tester) async {
    await _submit(tester, flow, input: dish);
    expect(flow.queries, [dish]);
    await _tap(tester, _key('youtube-create-recipe-$videoId'));
    expect(flow.aiRequests, isEmpty);
    await _tap(tester, _generate);
    expect(flow.aiRequests.single['selectedVideo']['videoId'], videoId);
    await _tap(tester, _save);
    expect(flow.reads, 1);
    expect(find.byType(CreatorRecipeDetailPage), findsOneWidget);
    expect(find.text(dish), findsWidgets);
    flow.router.go('/my-recipes');
    await tester.pumpAndSettle();
    await tester.enterText(_key('saved-recipe-search'), '두부');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(flow.listQueries.last, '두부');
    await _tap(tester, find.text(dish));
    expect(find.byType(CreatorRecipeDetailPage), findsOneWidget);
    expect(find.text(dish), findsWidgets);
    expect(flow.writes, hasLength(1));
  });

  testWidgets('pasted short link retains the canonical video through save', (tester) async {
    await _draft(tester, flow);
    expect(flow.contextUrls, [videoUrl]);
    expect(flow.aiRequests.single['recipe']['youtubeUrl'], videoUrl);
    await _tap(tester, _save);
    expect(flow.writes.single['youtube_url'], videoUrl);
    expect(flow.router.routeInformationProvider.value.uri.path, '/creator/saved-1');
  });

  testWidgets('login uses the most recent submitted search', (tester) async {
    flow.signedIn = false;
    await _submit(tester, flow, input: '감자볶음');
    await tester.enterText(_key('recommended-search-input'), dish);
    await _tap(tester, _key('recommended-search-submit'));
    await _tap(tester, find.text('로그인하기'));
    await _tap(tester, find.text('모의 로그인'));
    expect(flow.router.routeInformationProvider.value.uri.queryParameters['q'], dish);
    expect(flow.queries.last, dish);
    expect(_key('youtube-create-recipe-$videoId'), findsOneWidget);
  });

  testWidgets('login returns to the same import without generating', (tester) async {
    flow.signedIn = false;
    await _submit(tester, flow);
    await _tap(tester, find.text('로그인 후 정리'));
    await _tap(tester, find.text('모의 로그인'));
    expect(flow.router.routeInformationProvider.value.uri.queryParameters['url'], videoUrl);
    await _tap(tester, find.text('레시피 정리 시작'));
    expect(tester.widget<YoutubeRecipeEnrichmentPage>(
        find.byType(YoutubeRecipeEnrichmentPage)).recipe.youtubeUrl, videoUrl);
    expect(flow.aiRequests, isEmpty);
  });

  testWidgets('viewing a link makes no context, AI or write request', (tester) async {
    await _prepare(tester, flow);
    await tester.pump(const Duration(seconds: 5));
    expect(flow.contextUrls, isEmpty);
    expect(flow.aiRequests, isEmpty);
    expect(flow.writes, isEmpty);
  });

  testWidgets('rapid generation submits only one selected video', (tester) async {
    flow.generation = Completer<void>();
    await _prepare(tester, flow);
    _doublePress(tester, _generate);
    await tester.pump();
    expect(flow.aiRequests, hasLength(1));
    flow.generation!.complete();
    await tester.pumpAndSettle();
    expect(_editor, findsOneWidget);
    expect(flow.aiRequests, hasLength(1));
  });

  testWidgets('AI quota notice prevents automatic save', (tester) async {
    flow.limited = true;
    await _prepare(tester, flow);
    await _tap(tester, _generate);
    expect(find.textContaining('AI 사용량 한도에 도달'), findsOneWidget);
    expect(_editor, findsNothing);
    expect(flow.writes, isEmpty);
    expect(flow.aiRequests, hasLength(1));
  });

  testWidgets('offline generation retries only on request with the same video', (tester) async {
    flow.offline = true;
    await _prepare(tester, flow);
    await _tap(tester, _generate);
    expect(flow.writes, isEmpty);
    expect(flow.aiRequests, hasLength(1));
    flow.offline = false;
    await _tap(tester, _key('standard-youtube-draft'));
    expect(_editor, findsOneWidget);
    expect(flow.contextUrls, [videoUrl, videoUrl]);
    expect(flow.aiRequests, hasLength(2));
  });

  testWidgets('editor sends corrected draft fields to the saved detail', (tester) async {
    await _draft(tester, flow);
    await tester.enterText(_title, '우리집 두부조림');
    await _tap(tester, _save);
    expect(flow.writes.single['title'], '우리집 두부조림');
    expect(flow.writes.single['ingredients'], ['두부 300g', '간장 2큰술']);
    expect(flow.writes.single['steps'], ['두부를 썬다.', '간장을 넣고 졸인다.']);
    expect(find.text('우리집 두부조림'), findsWidgets);
  });

  testWidgets('double save cannot create two recipes', (tester) async {
    flow.saving = Completer<void>();
    await _draft(tester, flow);
    _doublePress(tester, _save);
    await tester.pump();
    expect(flow.writes, hasLength(1));
    flow.saving!.complete();
    await tester.pumpAndSettle();
    expect(flow.writes, hasLength(1));
    expect(flow.reads, 1);
  });

  testWidgets('failed save retains edits and retries without new AI usage', (tester) async {
    flow.saveFails = true;
    await _draft(tester, flow);
    await tester.enterText(_title, '두부조림 수정본');
    await _tap(tester, _save);
    expect(flow.saved, isNull);
    expect(flow.reads, 0);
    expect(tester.widget<EditableText>(_title).controller.text, '두부조림 수정본');
    flow.saveFails = false;
    await _tap(tester, _save);
    expect(flow.writes, hasLength(2));
    expect(flow.writes.last, flow.writes.first);
    expect(flow.aiRequests, hasLength(1));
    expect(find.byType(CreatorRecipeDetailPage), findsOneWidget);
  });

  testWidgets('private write refreshes a previously loaded notebook', (tester) async {
    await _draft(tester, flow);
    final container = ProviderScope.containerOf(tester.element(_editor), listen: false);
    final subscription = container.listen(myUnifiedRecipesProvider(''), (_, __) {});
    addTearDown(subscription.close);
    await tester.pumpAndSettle();
    expect(subscription.read().requireValue, isEmpty);
    await _tap(tester, _save);
    expect(flow.writes.single['is_published'], isFalse);
    expect(flow.listQueries, ['', '']);
    expect(subscription.read().requireValue.single.title, dish);
  });
}
