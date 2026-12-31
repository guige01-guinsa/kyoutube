import 'package:flutter_test/flutter_test.dart';
import 'package:k_youtube/features/home/domain/simple_recipe_input.dart';

void main() {
  test('dish or multiple ingredients need only one field', () {
    final dish = SimpleRecipeInput.destination('  김치찌개  ');
    expect(dish?.path, '/search');
    expect(dish?.queryParameters['q'], '김치찌개');
    final ingredients = SimpleRecipeInput.destination('계란, 두부，대파');
    expect(ingredients?.queryParameters['q'], '계란 두부 대파');
  });

  test('video URLs are canonicalized without unnecessary parameters', () {
    for (final input in [
      'https://youtu.be/abcdefghijk?si=tracking',
      'https://www.youtube.com/watch?v=abcdefghijk&t=20',
      'youtube.com/shorts/abcdefghijk',
    ]) {
      final destination = SimpleRecipeInput.destination(input);
      expect(destination?.path, '/simple/import');
      expect(destination?.queryParameters['url'],
          'https://www.youtube.com/watch?v=abcdefghijk');
    }
  });

  test('invalid links are rejected rather than fetched', () {
    for (final input in [
      '',
      '  ',
      'https://example.com/watch?v=abcdefghijk',
      'https://youtube.com.example.com/watch?v=abcdefghijk',
      'https://youtube.com@evil.example/watch?v=abcdefghijk',
      'https://www.youtube.com/playlist?list=abc',
      'https://youtu.be/short',
    ]) {
      expect(SimpleRecipeInput.destination(input), isNull, reason: input);
    }
  });
}
