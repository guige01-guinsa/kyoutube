import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/simple_recipe_input.dart';

/// Low-friction home: all search entry points start with one input.
class SimpleHomePage extends StatefulWidget {
  const SimpleHomePage({super.key});

  @override
  State<SimpleHomePage> createState() => _SimpleHomePageState();
}

class _SimpleHomePageState extends State<SimpleHomePage> {
  final _controller = TextEditingController();
  String? _error;

  String _t(String ko, String en) =>
      AppLocalizations.of(context).bilingual(ko, en);

  void _submit(String value) {
    final destination = SimpleRecipeInput.destination(value);
    if (destination == null) {
      setState(
        () => _error = _t(
          '요리 이름, 재료 또는 올바른 YouTube 영상 링크를 입력해 주세요.',
          'Enter a dish, ingredients or a valid YouTube video link.',
        ),
      );
      return;
    }
    setState(() => _error = null);
    FocusScope.of(context).unfocus();
    context.push(destination.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final examples = [
      _t('김치찌개', 'Kimchi stew'),
      _t('계란, 두부', 'Eggs, tofu'),
      _t('간단한 저녁 요리', 'Easy dinner'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('레시피 스카우트', 'Recipe Scout')),
        actions: [
          IconButton(
            key: const Key('simple-account'),
            tooltip: _t('내 계정', 'My account'),
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push('/account'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
              children: [
                Text(
                  _t('나만의 한 끼를 시작해요', 'Make every meal your own'),
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: ScoutStyle.muted),
                ),
                const SizedBox(height: 6),
                Text(
                  _t('오늘 뭐 먹지?', 'What should I cook today?'),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: ScoutStyle.forest,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _t(
                    '요리 이름, 냉장고 재료, 영상 링크 중 하나만 입력하세요.',
                    'Enter a dish, ingredients you have, or a video link.',
                  ),
                ),
                const SizedBox(height: 14),
                _HerbMealIdea(
                  label: _t('오늘의 요리 아이디어', 'Meal idea'),
                  title: _t('산채비빔밥', 'Vegetable bibimbap'),
                  action: _t('요리 영상 찾아보기', 'Find cooking videos'),
                  onTap: () {
                    final query = _t('산채비빔밥', 'Vegetable bibimbap');
                    _controller.text = query;
                    _submit(query);
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('simple-recipe-input'),
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _submit,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  decoration: InputDecoration(
                    labelText: _t('무엇을 요리할까요?', 'What would you like to cook?'),
                    hintText: _t(
                      '예: 계란, 두부 또는 YouTube 링크',
                      'e.g. eggs, tofu or a YouTube link',
                    ),
                    errorText: _error,
                    errorMaxLines: 3,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('simple-recipe-submit'),
                  onPressed: () => _submit(_controller.text),
                  icon: const Icon(Icons.search),
                  label: Text(_t('레시피 찾기', 'Find recipes')),
                ),
                const SizedBox(height: 18),
                Text(_t('바로 찾아보기', 'Try an example')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final example in examples)
                      ActionChip(
                        label: Text(example),
                        backgroundColor: ScoutStyle.mint,
                        side: BorderSide.none,
                        onPressed: () {
                          _controller.text = example;
                          _submit(example);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A locally bundled real food photo. Opens the existing search route.
class _HerbMealIdea extends StatelessWidget {
  const _HerbMealIdea({
    required this.label,
    required this.title,
    required this.action,
    required this.onTap,
  });
  final String label;
  final String title;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.asset(
        'assets/herb/bibimbap.jpg',
        key: const Key('herb-meal-photo'),
        height: 116,
        width: double.infinity,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stack) => const SizedBox(
          height: 116,
          child: Center(
            child: Icon(Icons.rice_bowl_outlined, color: ScoutStyle.forest),
          ),
        ),
      ),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: ScoutStyle.forest,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            color: ScoutStyle.ink,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          action,
          style: theme.textTheme.labelLarge?.copyWith(color: ScoutStyle.forest),
        ),
      ],
    );
    return Material(
      color: ScoutStyle.peach,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('herb-meal-idea'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 275 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.35;
              return compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [photo, const SizedBox(height: 10), content],
                    )
                  : Row(
                      children: [
                        Expanded(flex: 5, child: content),
                        const SizedBox(width: 10),
                        Expanded(flex: 4, child: photo),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}
