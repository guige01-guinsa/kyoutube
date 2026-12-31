import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_return.dart';
import '../../../core/localization/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/presentation/youtube_recipe_enrichment_page.dart';
import '../../youtube/domain/youtube_thumbnail_url.dart';
import '../domain/simple_recipe_input.dart';

/// Preserve the existing account and generation approval boundaries.
/// Pasting a link alone never starts generation or changes stored data.
class SimpleYoutubeImportPage extends ConsumerWidget {
  const SimpleYoutubeImportPage({super.key, required this.rawUrl});
  final String rawUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String t(String korean, String english) =>
        AppLocalizations.of(context).bilingual(korean, english);
    final url = SimpleRecipeInput.youtubeUrl(rawUrl);
    final auth = ref.watch(authUserProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('영상 레시피', 'Video recipe'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: auth.isLoading
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(url == null
                          ? t('올바른 YouTube 영상 링크가 필요합니다.',
                              'Enter a valid YouTube video link.')
                          : t('영상에서 재료와 조리법을 정리합니다.',
                              'Turn video details into ingredients and steps.')),
                      const SizedBox(height: 16),
                      if (url != null)
                        FilledButton(
                          onPressed: () async {
                            if (auth.valueOrNull == null) {
                              context.push(loginFor(
                                  GoRouterState.of(context).uri.toString(),
                                  resume: true));
                              return;
                            }
                            final recipe = Recipe(
                              id: '',
                              title: t('YouTube 영상 레시피', 'YouTube recipe'),
                              summary: t('선택한 YouTube 영상 기반 레시피',
                                  'Recipe from the selected YouTube video'),
                              ingredients: const <String>[],
                              steps: const <String>[],
                              imageUrl: youtubeThumbnailUrlFromUrl(url),
                              youtubeUrl: url,
                              sourceType: 'youtube_import',
                            );
                            final result =
                                await Navigator.of(context).push<Object?>(
                              MaterialPageRoute<Object?>(
                                builder: (_) =>
                                    YoutubeRecipeEnrichmentPage(recipe: recipe),
                              ),
                            );
                            if (result is String &&
                                result.trim().isNotEmpty &&
                                context.mounted) {
                              context.go('/creator/${Uri.encodeComponent(result)}');
                            }
                          },
                          child: Text(auth.valueOrNull == null
                              ? t('로그인 후 정리', 'Sign in to continue')
                              : t('레시피 정리 시작', 'Prepare recipe')),
                        ),
                      if (url == null)
                        FilledButton(
                          onPressed: () => context.go('/'),
                          child: Text(t('홈으로', 'Home')),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
