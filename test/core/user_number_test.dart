import 'package:flutter_test/flutter_test.dart';
import 'package:k_youtube/core/format/user_number.dart';

void main() {
  test('shopping quantities support decimal and grouping rules', () {
    for (final item in {
      '1,5': 1.5,
      '1,500': 1500.0,
      '1.234,5': 1234.5,
      '1,234.5': 1234.5,
      ' 0.75 ': 0.75,
      '-2,5': -2.5,
      '0': 0.0
    }.entries) {
      expect(parseUserNumber(item.key), item.value, reason: item.key);
    }
    for (final value in ['', 'NaN', 'Infinity', '1e999', '1,2,3', '1 kg']) {
      expect(parseUserNumber(value), isNull, reason: value);
    }
  });
}
