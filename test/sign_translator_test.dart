import 'package:flutter_test/flutter_test.dart';
import 'package:sanket/services/sign_translator.dart';

void main() {
  test('normalizes speech into known sign tokens and skips filler', () {
    expect(SignTranslator.translate('Hello, I need water please!'), const [
      'hello',
      'water',
      'please',
    ]);
  });
}
