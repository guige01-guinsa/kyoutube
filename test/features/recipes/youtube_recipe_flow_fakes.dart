import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:youtube_recipe_search/youtube_recipe_search.dart';

import 'package:k_youtube/core/auth/auth_return.dart';
import 'package:k_youtube/core/localization/app_localizations.dart';
import 'package:k_youtube/features/auth/application/auth_providers.dart';
import 'package:k_youtube/features/home/presentation/simple_home_page.dart';
import 'package:k_youtube/features/home/presentation/simple_youtube_import_page.dart';
import 'package:k_youtube/features/membership/application/membership_providers.dart';
import 'package:k_youtube/features/membership/domain/membership.dart';
import 'package:k_youtube/features/membership/domain/membership_features.dart';
import 'package:k_youtube/features/recipes/application/recipe_enrichment_service.dart';
import 'package:k_youtube/features/recipes/application/recipe_providers.dart';
import 'package:k_youtube/features/recipes/data/supabase_recipe_repository.dart';
import 'package:k_youtube/features/recipes/domain/recipe.dart';
import 'package:k_youtube/features/recipes/presentation/creator_recipe_detail_page.dart';
import 'package:k_youtube/features/recipes/presentation/my_recipes_page.dart';
import 'package:k_youtube/features/search/application/recommended_recipe_search_service.dart';
import 'package:k_youtube/features/search/presentation/recommended_recipe_search_page.dart';
import 'package:k_youtube/features/youtube/data/youtube_recipe_context_service.dart';

const videoId = 'abc123XYZ00';
const videoUrl = 'https://www.youtube.com/watch?v=$videoId';
const shortLink = 'https://youtu.be/$videoId?si=test';
const dish = '두부조림';

// Keep creator serialization, response mapping and library queries in the test.
// Subscriber data is unrelated to this flow and would otherwise use PostgREST.
class _Notebook extends SupabaseRecipeRepository {
  _Notebook({required super.client, required super.httpClient});

  @override
  Future<List<Recipe>> listSubscriberRecipes() async => [];
}

class RecipeFlow implements YoutubeSearchRepository {
  late final http.Client _http = MockClient(_respond);
  late final SupabaseClient _client = SupabaseClient(
      'https://unit.invalid', 'unit-anon', httpClient: _http);
  final _users = StreamController<User?>();
  final queries = <String>[];
  final listQueries = <String>[];
  final aiRequests = <Map<String, dynamic>>[];
  final writes = <Map<String, dynamic>>[];
  final contextUrls = <String>[];
  Map<String, dynamic>? saved;
  bool signedIn = true;
  bool offline = false;
  bool limited = false;
  bool saveFails = false;
  int reads = 0;
  Completer<void>? generation;
  Completer<void>? saving;

  Future<void> initialize() async {
    await _client.auth.setInitialSession(jsonEncode({
      'access_token': 'fixture-access',
      'refresh_token': 'fixture-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': '11111111-1111-4111-8111-111111111111',
        'app_metadata': {},
        'user_metadata': {},
        'aud': 'authenticated',
        'created_at': '2026-12-27T00:00:00Z'
      },
    }));
  }

  Future<void> close() async {
    router.dispose();
    unawaited(_users.close());
    await _client.dispose();
    _http.close();
  }

  @override
  Future<YoutubeSearchPage> search(YoutubeSearchRequest request) async {
    queries.add(request.query);
    if (!signedIn) {
      throw const YoutubeSearchException('youtube_auth_required', httpStatus: 401);
    }
    return const YoutubeSearchPage(items: [
      YoutubeSearchResult(
        videoId: videoId,
        title: '간단한 두부조림',
        channelTitle: '테스트 주방',
        publishedAt: null,
        thumbnailUrl: 'https://unit.invalid/thumbnail',
        youtubeUrl: videoUrl,
        durationSec: 180,
      )
    ], nextPageToken: null);
  }

  RecipeEnrichmentService _service() => RecipeEnrichmentService(
        supabaseClient: _client,
        supabaseUrl: 'https://unit.invalid',
        supabaseAnonKey: 'unit-anon',
        httpClient: _http,
        youtubeContextLoader: (url) async {
          contextUrls.add(url);
          return const YoutubeRecipeContext(
            videoId: videoId,
            title: dish,
            channelTitle: '테스트 주방',
            description: '두부에 간장을 넣고 졸입니다.',
            youtubeUrl: videoUrl,
            durationSec: 180,
          );
        },
      );

  http.Response _json(Object? data, [int status = 200]) => http.Response.bytes(
        utf8.encode(jsonEncode(data)), status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  Future<http.Response> _respond(http.Request request) async {
    final path = request.url.path;
    if (!signedIn) throw StateError('Unexpected anonymous request');
    if (request.method == 'POST' && path.endsWith('/ai_youtube_recipe_assistant')) {
      aiRequests.add(jsonDecode(request.body) as Map<String, dynamic>);
      if (generation != null) await generation!.future;
      if (offline) throw http.ClientException('offline');
      if (limited) {
        return _json({'status': 'error', 'code': 'ai_usage_limit_reached',
          'message': '사용 한도 초과'}, 429);
      }
      return _json({
        'status': 'ok',
        'data': {
          'title': dish,
          'summary': '영상 설명으로 만든 초안',
          'ingredients': ['두부 300g', '간장 2큰술'],
          'steps': ['두부를 썬다.', '간장을 넣고 졸인다.'],
        },
      });
    }
    if (request.url.queryParameters['type'] == 'creator') {
      if (request.method == 'POST' && path.endsWith('/recipe_api')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        writes.add(body);
        if (saving != null) await saving!.future;
        if (saveFails) return _json({'status': 'error'}, 503);
        // The fixture has no image storage. Keep the original video link.
        saved = {...body, 'id': 'saved-1', 'image_path': null};
        return _json({'status': 'ok', 'data': saved});
      }
      if (request.method == 'GET' && path.endsWith('/recipe_api/saved-1')) {
        reads++;
        return _json({'status': 'ok', 'data': saved});
      }
      if (request.method == 'GET' && path.endsWith('/recipe_api')) {
        final term = request.url.queryParameters['search'] ?? '';
        listQueries.add(term);
        return _json({
          'status': 'ok',
          'data': [
            if (saved != null && (saved!['title'] as String).contains(term)) saved
          ],
        });
      }
    }
    throw StateError('Unexpected request to $path');
  }

  late final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const SimpleHomePage()),
    GoRoute(path: '/search', builder: (_, state) => RecommendedRecipeSearchPage(
        initialQuery: state.uri.queryParameters['q'] ?? '')),
    GoRoute(path: '/simple/import', builder: (_, state) => SimpleYoutubeImportPage(
        rawUrl: state.uri.queryParameters['url'] ?? '')),
    GoRoute(path: '/login', builder: (context, state) => Scaffold(
      body: Center(child: FilledButton(
        onPressed: () {
          signedIn = true;
          _users.add(_client.auth.currentUser);
          context.go(safeAuthReturn(state.uri.queryParameters['returnTo']) ?? '/');
        },
        child: const Text('모의 로그인'),
      )),
    )),
    GoRoute(path: '/creator/:id', builder: (_, state) =>
        CreatorRecipeDetailPage(recipeId: state.pathParameters['id']!)),
    GoRoute(path: '/my-recipes', builder: (_, __) => const MyRecipesPage()),
  ]);

  Widget app() {
    _users.add(signedIn ? _client.auth.currentUser : null);
    return ProviderScope(
      overrides: [
        authUserProvider.overrideWith((_) => _users.stream),
        recipeRepositoryProvider.overrideWithValue(
            _Notebook(client: _client, httpClient: _http)),
        recommendedRecipeSearchServiceProvider.overrideWithValue(
          RecommendedRecipeSearchService(
            youtubeRepository: this,
            publicRecipeSearch: (_) async => [],
          ),
        ),
        recipeEnrichmentFactoryProvider.overrideWithValue(_service),
        membershipInfoProvider.overrideWith((_) async =>
            MembershipInfo.fromJson({'plan_code': 'free'})),
        membershipFeaturesProvider.overrideWith((_) async =>
            const MembershipFeatures(
              canManageCosts: false,
              canManageSales: false,
              canShareRequestPdf: false,
              videoMonthlyLimit: 0,
              supplierLimit: 3,
            )),
      ],
      child: MaterialApp.router(
        locale: const Locale('ko'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        routerConfig: router,
      ),
    );
  }
}
