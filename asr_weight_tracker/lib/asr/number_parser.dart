class NumberParser {
  // Single digit words
  static const Map<String, String> digitWords = {
    'zero': '0',
    'hero': '0',
    'oh': '0',
    'nought': '0',
    'one': '1',
    'two': '2',
    'to': '2',
    'do': '2',
    'too': '2',
    'three': '3',
    'tree': '3',
    'four': '4',
    'for': '4',
    'five': '5',
    'six': '6',
    'see': '6',
    'seven': '7',
    'eight': '8',
    'ate': '8',
    'nine': '9',
  };

  // Letter words (add more if needed)
  static const Map<String, String> letterWords = {
    'a': 'A',
    'b': 'B',
    'bee': 'B',
    'c': 'C',
    'see': 'C',
    'd': 'D',
    'e': 'E',
    'f': 'F',
    'g': 'G',
    'h': 'H',
    'i': 'I',
    'j': 'J',
    'k': 'K',
    'l': 'L',
    'm': 'M',
    'n': 'N',
    'o': 'O',
    'p': 'P',
    'q': 'Q',
    'r': 'R',
    's': 'S',
    't': 'T',
    'u': 'U',
    'v': 'V',
    'w': 'W',
    'x': 'X',
    'y': 'Y',
    'z': 'Z',
  };

  // Number words for 0-999 parsing
  static const Map<String, int> ones = {
    'zero': 0,
    'oh': 0,
    'nought': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
  };

  static const Map<String, int> tens = {
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fifty': 50,
    'sixty': 60,
    'seventy': 70,
    'eighty': 80,
    'ninety': 90,
  };

  List<String> _tokens(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s\.]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
  }

  // ----------------------------
  // ID PARSER (alphanumeric)
  // ----------------------------
  /// Parses ID section tokens into an alphanumeric ID string.
  /// Supports:
  /// - digits: "220039"
  /// - digit words: "two two zero zero three nine"
  /// - double/triple: "double zero" "triple nine"
  /// - number phrases (0-999): "twenty two" "three hundred nine"
  /// - letters: "A B C" / "bee" / "see"
  String? parseId(String s) {
    final tokens = _tokens(s);

    // If there is already an ID-like alphanumeric chunk, keep it
    // (example: "AB220039")
    final joined = tokens.join('');
    final direct = RegExp(r'[a-z0-9]{4,}', caseSensitive: false).firstMatch(joined)?.group(0);
    // NOTE: We do NOT return direct immediately because "two two..." won't match.
    // But if user said an already-typed ID like "220039" it will appear in tokens too.

    final out = StringBuffer();

    for (int i = 0; i < tokens.length; i++) {
      final t = tokens[i];

      // handle double/triple repeat
      if ((t == 'double' || t == 'triple') && i + 1 < tokens.length) {
        final repeat = (t == 'double') ? 2 : 3;
        final next = tokens[i + 1];

        final rep = _singleDigitOrLetter(next);
        if (rep != null) {
          for (int k = 0; k < repeat; k++) {
            out.write(rep);
          }
          i++; // consume next
          continue;
        }
        // if next isn't single digit/letter, ignore "double/triple"
      }

      // 1) Direct digits chunk (like 220039)
      if (RegExp(r'^\d+$').hasMatch(t)) {
        out.write(t);
        continue;
      }

      // 2) Letter
      final letter = _letterToken(t);
      if (letter != null) {
        out.write(letter);
        continue;
      }

      // 3) Single digit word
      final digit = digitWords[t];
      if (digit != null) {
        out.write(digit);
        continue;
      }

      // 4) Number phrase 0-999 (greedy from current i)
      final parsed = _parse0to999From(tokens, i);
      if (parsed != null) {
        out.write(parsed.value.toString()); // append digits
        i = parsed.endIndex; // jump
        continue;
      }

      // unknown token -> ignore
    }

    final result = out.toString().toUpperCase();
    if (result.length < 2) {
      // if direct exists and is longer, fallback
      if (direct != null && direct.length >= 2) return direct.toUpperCase();
      return null;
    }
    return result;
  }

  String? _letterToken(String t) {
    if (t.length == 1 && RegExp(r'^[a-z]$').hasMatch(t)) return t.toUpperCase();
    return letterWords[t];
  }

  String? _singleDigitOrLetter(String t) {
    // single digit char
    if (RegExp(r'^\d$').hasMatch(t)) return t;

    // digit word
    final d = digitWords[t];
    if (d != null) return d;

    // single letter
    final l = _letterToken(t);
    if (l != null) return l;

    return null;
  }

  _ParsedInt? _parse0to999From(List<String> tokens, int start) {
    // Try parse patterns for 0..999:
    // (a) ones/tens only: twenty two, ninety, nineteen
    // (b) hundreds: three hundred nine, five hundred fifty one
    //
    // We'll parse up to 4 tokens greedily:
    // "five hundred fifty one" (4 tokens)
    // "three hundred nine" (3 tokens)
    // "twenty two" (2 tokens)
    // "ninety" (1 token)

    int i = start;
    if (i >= tokens.length) return null;

    // NEW: support "hundred" / "a hundred" (common ASR output)
    // "hundred" -> 100
    // "a hundred" -> 100
    // "hundred five" -> 105
    if (tokens[i] == 'hundred') {
      var total = 100;
      var end = i;

      if (end + 1 < tokens.length) {
        final rem = _parse0to99From(tokens, end + 1);
        if (rem != null) {
          total += rem.value;
          end = rem.endIndex;
        }
      }
      return _ParsedInt(total, end);
    }
    if (tokens[i] == 'a' && i + 1 < tokens.length && tokens[i + 1] == 'hundred') {
      var total = 100;
      var end = i + 1;

      if (end + 1 < tokens.length) {
        final rem = _parse0to99From(tokens, end + 1);
        if (rem != null) {
          total += rem.value;
          end = rem.endIndex;
        }
      }
      return _ParsedInt(total, end);
    }

    int? first = _wordToNumber(tokens[i]);
    if (first == null) return null;

    // if first is 0-19
    if (first < 20) {
      // check if next is "hundred" (like "three hundred ...")
      if (first >= 1 && i + 1 < tokens.length && tokens[i + 1] == 'hundred') {
        int total = first * 100;
        int end = i + 1;

        // optional remainder after hundred
        if (end + 1 < tokens.length) {
          final rem = _parse0to99From(tokens, end + 1);
          if (rem != null) {
            total += rem.value;
            end = rem.endIndex;
          }
        }
        return _ParsedInt(total, end);
      }

      // else just return first (0..19)
      return _ParsedInt(first, i);
    }

    // if first is tens (20..90)
    if (first >= 20 && first % 10 == 0 && first <= 90) {
      int total = first;
      int end = i;

      // maybe next token is ones (e.g., twenty two)
      if (i + 1 < tokens.length) {
        final second = _wordToNumber(tokens[i + 1]);
        if (second != null && second >= 0 && second < 10) {
          total += second;
          end = i + 1;
        }
      }
      return _ParsedInt(total, end);
    }

    return null;
  }

  _ParsedInt? _parse0to99From(List<String> tokens, int start) {
    if (start >= tokens.length) return null;
    final a = _wordToNumber(tokens[start]);
    if (a == null) return null;

    // 0-19
    if (a < 20) return _ParsedInt(a, start);

    // tens: 20..90
    if (a >= 20 && a % 10 == 0 && a <= 90) {
      int total = a;
      int end = start;
      if (start + 1 < tokens.length) {
        final b = _wordToNumber(tokens[start + 1]);
        if (b != null && b >= 0 && b < 10) {
          total += b;
          end = start + 1;
        }
      }
      return _ParsedInt(total, end);
    }

    return null;
  }

  int? _wordToNumber(String t) {
    if (ones.containsKey(t)) return ones[t];
    if (tens.containsKey(t)) return tens[t];
    return null;
  }

  // ----------------------------
  // VALUE PARSER (0..200)
  // ----------------------------
  /// Parses weight value section (after "value")
  /// Supports:
  /// - numeric: "81.5"
  /// - digit style: "seven two point five" -> 72.5
  /// - word style: "seventy two point three" -> 72.3
  /// - 0-999 integer style: "one hundred twenty five point six" -> 125.6
  /// - mixed group concat: "ten one point seven" -> 101.7
  ///
  /// Enforces range: 0..200 inclusive.
  double? parseWeightValue(String s) {
    final tokens = _tokens(s);

    // quick numeric detection
    final m = RegExp(r'(\d+(\.\d+)?)').firstMatch(tokens.join(' '));
    if (m != null) {
      final v = double.tryParse(m.group(1)!);
      return _validWeight(v);
    }

    // split by "point" if exists
    final pointIndex = tokens.indexOf('point');
    if (pointIndex == -1) {
      final intStr = _parseConcatNumber(tokens);
      if (intStr == null) return null;
      final v = double.tryParse(intStr);
      return _validWeight(v);
    }

    final left = tokens.sublist(0, pointIndex);
    final right = tokens.sublist(pointIndex + 1);

    final leftStr = _parseConcatNumber(left);
    if (leftStr == null) return null;

    final fracStr = _parseFractionDigits(right);
    final combined = fracStr == null || fracStr.isEmpty ? leftStr : '$leftStr.$fracStr';

    final v = double.tryParse(combined);
    return _validWeight(v);
  }

  double? _validWeight(double? v) {
    if (v == null) return null;
    if (v < 0 || v > 200) return null;
    return v;
  }

  /// Parse integer part as concatenation of components:
  /// - number phrases 0-999: "three hundred nine" -> "309"
  /// - tens/ones: "seventy two" -> "72"
  /// - digit words: "seven two" -> "72"
  /// - mixed groups: "ten one" -> "101"
  String? _parseConcatNumber(List<String> tokens) {
    if (tokens.isEmpty) return null;

    // Try whole phrase as a single 0-999 number first
    final whole = _parse0to999From(tokens, 0);
    if (whole != null && whole.endIndex == tokens.length - 1) {
      return whole.value.toString();
    }

    // Otherwise: parse into components and concatenate
    final out = StringBuffer();
    for (int i = 0; i < tokens.length; i++) {
      final t = tokens[i];

      // direct digits
      if (RegExp(r'^\d+$').hasMatch(t)) {
        out.write(t);
        continue;
      }

      // digit word
      final d = digitWords[t];
      if (d != null) {
        out.write(d);
        continue;
      }

      // number phrase component 0-999
      final parsed = _parse0to999From(tokens, i);
      if (parsed != null) {
        out.write(parsed.value.toString());
        i = parsed.endIndex;
        continue;
      }

      // ignore "and"
      if (t == 'and') continue;

      // unknown token -> fail
      return null;
    }

    final r = out.toString();
    return r.isEmpty ? null : r;
  }

  /// Fraction part: treat tokens as digit words/characters only
  /// "five" -> "5"
  /// "two five" -> "25"
  String? _parseFractionDigits(List<String> tokens) {
    if (tokens.isEmpty) return '';

    final out = StringBuffer();
    for (final t in tokens) {
      if (RegExp(r'^\d$').hasMatch(t)) {
        out.write(t);
        continue;
      }
      final d = digitWords[t];
      if (d != null) {
        out.write(d);
        continue;
      }
      // If someone says "twenty" for fraction, reject
      if (t == 'and') continue;
      return null;
    }
    return out.toString();
  }
}

class _ParsedInt {
  final int value;
  final int endIndex; // inclusive
  _ParsedInt(this.value, this.endIndex);
}
