import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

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
      Localizations.localeOf(context).languageCode == 'ko' ? ko : en;

  void _submit(String value) {
    final destination = SimpleRecipeInput.destination(value);
    if (destination == null) {
      setState(() => _error = _t(
          '요리 이름, 재료 또는 올바른 YouTube 영상 링크를 입력해 주세요.',
          'Enter a dish, ingredients or a valid YouTube video link.'));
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
    final examples = Localizations.localeOf(context).languageCode == 'ko'
        ? const ['김치찌개', '계란, 두부', '간단한 저녁 요리']
        : const ['Kimchi stew', 'Eggs, tofu', 'Easy dinner'];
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
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
              children: [
                Text(
                  _t('오늘 뭐 먹지?', 'What should I cook today?'),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(_t('요리 이름, 냉장고 재료, 영상 링크 중 하나만 입력하세요.',
                    'Enter a dish, ingredients you have, or a video link.')),
                const SizedBox(height: 24),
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
                    hintText: _t('예: 계란, 두부 또는 YouTube 링크',
                        'e.g. eggs, tofu or a YouTube link'),
                    errorText: _error,
                    errorMaxLines: 3,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('simple-recipe-submit'),
                  onPressed: () => _submit(_controller.text),
                  icon: const Icon(Icons.search),
                  label: Text(_t('레시피 찾기', 'Find recipes')),
                ),
                const SizedBox(height: 24),
                Text(_t('바로 찾아보기', 'Try an example')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final example in examples)
                      ActionChip(
                        label: Text(example),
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
