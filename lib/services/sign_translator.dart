class SignTranslator {
  SignTranslator._();

  static const _dictionary = {
    'hello': 'hello',
    'hi': 'hello',
    'namaste': 'hello',
    'नमस्ते': 'hello',
    'water': 'water',
    'पानी': 'water',
    'food': 'food',
    'eat': 'food',
    'खाना': 'food',
    'help': 'help',
    'सहयोग': 'help',
    'please': 'please',
    'कृपया': 'please',
    'thanks': 'thanks',
    'thank': 'thanks',
    'धन्यवाद': 'thanks',
    'yes': 'yes',
    'हो': 'yes',
    'no': 'no',
    'होइन': 'no',
    'home': 'home',
    'घर': 'home',
    'school': 'school',
    'doctor': 'doctor',
    'दुख्यो': 'pain',
    'pain': 'pain',
    'sick': 'sick',
    'good': 'good',
    'bad': 'bad',
    'friend': 'friend',
    'family': 'family',
    'love': 'love',
    'sorry': 'sorry',
  };

  static const _filler = {
    'i',
    'am',
    'a',
    'an',
    'the',
    'to',
    'for',
    'my',
    'your',
    'you',
    'me',
    'we',
    'need',
    'want',
  };

  static List<String> translate(String text) {
    final normalized = text.toLowerCase().replaceAll(
      RegExp(r"[^\p{L}\p{N}\s]+", unicode: true),
      ' ',
    );

    final signs = <String>[];
    for (final word in normalized.split(RegExp(r'\s+'))) {
      if (word.isEmpty || _filler.contains(word)) {
        continue;
      }
      final sign = _dictionary[word];
      if (sign != null && (signs.isEmpty || signs.last != sign)) {
        signs.add(sign);
      }
    }
    return signs;
  }
}
