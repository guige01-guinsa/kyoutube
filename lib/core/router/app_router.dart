import '../../features/home/presentation/simple_home_page.dart';
import '../../features/home/presentation/simple_youtube_import_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/workspace/presentation/workspace_frame.dart';
import '../../features/workspace/application/workspace_navigation.dart';
import '../../features/auth/presentation/mfa_page.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/centered_state_view.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/account_page.dart';
import '../../features/auth/presentation/reset_password_page.dart';
import '../../features/ingredient_search/presentation/ingredient_search_page.dart';
import '../../features/ingredient_search/presentation/ingredient_search_results_page.dart';
import '../../features/kitchen/presentation/kitchen_page.dart';
import '../../features/kitchen/presentation/shopping_review_page.dart';
import '../../features/membership/presentation/membership_page.dart';
import '../../features/recipes/presentation/create_creator_recipe_page.dart';
import '../../features/recipes/presentation/creator_recipe_detail_page.dart';
import '../../features/recipes/presentation/my_recipes_page.dart';
import '../../features/recipes/presentation/recipe_detail_page.dart';
import '../../features/recipes/presentation/subscriber_recipe_detail_page.dart';
import '../../features/search/presentation/recommended_recipe_search_page.dart';
import '../../features/youtube/presentation/youtube_search_page.dart';

class AppRoutes {
  const AppRoutes._();

  static const String home = '/';
  static const String workspace = '/workspace';
  static const String login = '/login';
  static const String resetPassword = '/reset-password';
  static const String account = '/account';
  static const String membership = '/membership';
  static const String youtube = '/youtube';
  static const String recommendedSearch = '/search';
  static const String ingredientSearch = '/ingredient-search';
  static const String ingredientSearchResults = '/ingredient-search/results';
  static const String creator = '/creator';
  static const String creatorNew = '/creator/new';
  static const String myRecipes = '/my-recipes';
  static const String kitchen = '/kitchen';
  static const String shoppingReview = '/shopping-review';

  static String recipeDetail(String id) =>
      '/recipes/${Uri.encodeComponent(id)}';

  static String recommendedSearchFor(String query) =>
      '$recommendedSearch?q=${Uri.encodeQueryComponent(query)}';

  static String creatorDetail(String id) =>
      '/creator/${Uri.encodeComponent(id)}';

  static String myRecipeDetail(String id) =>
      '/my-recipes/${Uri.encodeComponent(id)}';

  static String kitchenWithTab(String tab) =>
      '$kitchen?tab=${Uri.encodeQueryComponent(tab)}';

  static String myRecipesWithTab(String tab) =>
      '$myRecipes?tab=${Uri.encodeQueryComponent(tab)}';

  static String shoppingReviewWithSource(String source) =>
      '$shoppingReview?source=${Uri.encodeQueryComponent(source)}';
}

class AppRouter {
  const AppRouter._();

  static final _rootNavigator = GlobalKey<NavigatorState>();
  static final GoRouter router = GoRouter(
    navigatorKey: _rootNavigator,
    initialLocation: AppRoutes.home,
    errorBuilder: (BuildContext context, GoRouterState state) {
      return const _RouteErrorPage(
        message: '요청한 페이지를 찾을 수 없습니다.',
      );
    },
    routes: <RouteBase>[
      GoRoute(path: AppRoutes.workspace, redirect: (_, __) => AppRoutes.home),
      GoRoute(
          path: '/account/mfa',
          builder: (_, state) => WorkspaceFrame(
              location: state.uri.toString(),
              child: MfaPage(returnTo: state.uri.queryParameters['returnTo']))),
      GoRoute(
          path: AppRoutes.login,
          builder: (BuildContext context, GoRouterState state) =>
              WorkspaceFrame(
                  location: state.uri.toString(),
                  child: LoginPage(
                      returnTo: state.uri.queryParameters['returnTo']))),
      ShellRoute(
          builder: (context, state, child) =>
              WorkspaceFrame(location: state.uri.toString(), child: child),
          routes: [
            GoRoute(
              path: AppRoutes.ingredientSearch,
              builder: (BuildContext context, GoRouterState state) =>
                  const IngredientSearchPage(),
            ),
            GoRoute(
              path: AppRoutes.ingredientSearchResults,
              builder: (BuildContext context, GoRouterState state) {
                final rawIngredients =
                    state.uri.queryParameters['ingredients'] ?? '';

                final ingredients = rawIngredients
                    .split(',')
                    .map((item) => item.trim())
                    .where((item) => item.isNotEmpty)
                    .take(5)
                    .toList(growable: false);

                if (ingredients.isEmpty) {
                  return const _RouteErrorPage(
                    message: '선택한 재료가 없습니다.',
                  );
                }

                return IngredientSearchResultsPage(
                  ingredients: ingredients,
                );
              },
            ),
            GoRoute(
              path: AppRoutes.home,
              builder: (BuildContext context, GoRouterState state) =>
                  const SimpleHomePage(),
            ),

            GoRoute(
              path: AppRoutes.recommendedSearch,
              builder: (BuildContext context, GoRouterState state) =>
                  RecommendedRecipeSearchPage(
                initialQuery: state.uri.queryParameters['q'] ?? '',
              ),
            ),

            GoRoute(
              path: '/simple/import',
              builder: (_, state) => SimpleYoutubeImportPage(
                rawUrl: state.uri.queryParameters['url'] ?? '',
              ),
            ),

            // YouTube recipe search.
            GoRoute(
              onExit: (context, state) => ProviderScope.containerOf(context)
                  .read(workspaceNavigationProvider)
                  .confirmLeave(),
              path: AppRoutes.youtube,
              builder: (BuildContext context, GoRouterState state) =>
                  YoutubeSearchPage(
                initialQuery: state.uri.queryParameters['q'],
              ),
            ),

            // Auth.

            GoRoute(
              path: AppRoutes.account,
              builder: (BuildContext context, GoRouterState state) =>
                  const AccountPage(),
            ),
            GoRoute(
              path: AppRoutes.membership,
              builder: (BuildContext context, GoRouterState state) =>
                  const MembershipPage(),
            ),
            GoRoute(
              path: AppRoutes.resetPassword,
              builder: (BuildContext context, GoRouterState state) =>
                  const ResetPasswordPage(),
            ),

            // Public recipes.
            GoRoute(
              path: '/recipes/:id',
              builder: (BuildContext context, GoRouterState state) {
                final String id = state.pathParameters['id'] ?? '';
                if (id.isEmpty) {
                  return const _RouteErrorPage(message: '레시피를 찾을 수 없습니다.');
                }

                return RecipeDetailPage(recipeId: id);
              },
            ),

            // Legacy creator list URL.
            GoRoute(
              path: AppRoutes.creator,
              redirect: (BuildContext context, GoRouterState state) =>
                  AppRoutes.myRecipes,
            ),
            GoRoute(
              onExit: (context, state) => ProviderScope.containerOf(context)
                  .read(workspaceNavigationProvider)
                  .confirmLeave(),
              path: AppRoutes.creatorNew,
              builder: (BuildContext context, GoRouterState state) =>
                  const CreateCreatorRecipePage(),
            ),
            GoRoute(
              onExit: (context, state) => ProviderScope.containerOf(context)
                  .read(workspaceNavigationProvider)
                  .confirmLeave(),
              path: '/creator/:id',
              builder: (BuildContext context, GoRouterState state) {
                final String id = state.pathParameters['id'] ?? '';
                if (id.isEmpty) {
                  return const _RouteErrorPage(message: '레시피를 찾을 수 없습니다.');
                }

                return CreatorRecipeDetailPage(recipeId: id);
              },
            ),

            // My recipes.
            GoRoute(
              path: AppRoutes.myRecipes,
              builder: (BuildContext context, GoRouterState state) =>
                  const MyRecipesPage(),
            ),
            GoRoute(
              onExit: (context, state) => ProviderScope.containerOf(context)
                  .read(workspaceNavigationProvider)
                  .confirmLeave(),
              path: '/my-recipes/:id',
              builder: (BuildContext context, GoRouterState state) {
                final String id = state.pathParameters['id'] ?? '';
                if (id.isEmpty) {
                  return const _RouteErrorPage(message: '레시피를 찾을 수 없습니다.');
                }

                return SubscriberRecipeDetailPage(recipeId: id);
              },
            ),

            GoRoute(
              path: '/shopping',
              builder: (_, state) => KitchenPage(
                key: ValueKey(state.uri.toString()),
                listId: state.uri.queryParameters['list'],
                initialTab: state.uri.queryParameters['tab'] ?? 'shopping',
              ),
            ),
            GoRoute(
              path: AppRoutes.kitchen,
              redirect: (_, state) =>
                  state.uri.replace(path: '/shopping').toString(),
            ),
            GoRoute(
              path: AppRoutes.shoppingReview,
              builder: (BuildContext context, GoRouterState state) {
                final String source = state.uri.queryParameters['source'] ?? '';

                return ShoppingReviewPage(sourceRecipeReference: source);
              },
            ),
          ]),
    ],
  );
}

class _RouteErrorPage extends StatelessWidget {
  const _RouteErrorPage({
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('페이지 안내'),
      ),
      body: CenteredStateView(
        icon: Icons.explore_off_outlined,
        title: '다른 레시피를 찾아볼까요?',
        message: message,
        actionLabel: '홈으로 이동',
        onAction: () => context.go(AppRoutes.home),
      ),
    );
  }
}
