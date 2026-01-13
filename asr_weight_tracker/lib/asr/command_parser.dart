import '../utils/text_norm.dart';
import 'number_parser.dart';

class IdValuePair {
  final String id;
  final double value;
  IdValuePair(this.id, this.value);
}

class ParseFailure {
  final String? id;
  final String reason; // "invalid_id", "invalid_value", or "out_of_range"
  ParseFailure({this.id, required this.reason});
}

class CommandParser {
  final NumberParser _num = NumberParser();

  /// Supports multiple pairs in one speech:
  /// "Index two two zero zero three nine value seventy five point five
  ///  ID A B 220 value 81.5"
  /// Also normalizes:
  /// - "where you" → "value"
  /// - "kilo" → "value"
  /// - "identity" → "id"
  List<IdValuePair> parsePairs(String raw) {
    var text = normalizeText(raw);

    // Multi-word normalization (MUST happen before single-word replacements)
    text = text.replaceAll(RegExp(r'\bwhere\s+you\b'), 'value');

    // Single-word normalizations
    text = text
        .replaceAll(RegExp(r'\bkilo\b'), 'value')
        .replaceAll(RegExp(r'\bidentity\b'), 'id')
        .replaceAll(RegExp(r'\bindex\b'), 'id');

    // Split by each "id"
    final parts = text.split(RegExp(r'\bid\b')).map((e) => e.trim()).toList();
    final out = <IdValuePair>[];

    for (final part in parts) {
      if (part.isEmpty) continue;

      // require "value"
      final m = RegExp(r'^(.*?)\bvalue\b(.*)$').firstMatch(part);
      if (m == null) continue;

      final idPart = m.group(1)!.trim();
      final valuePart = m.group(2)!.trim();

      final id = _num.parseId(idPart);
      final value = _num.parseWeightValue(valuePart);

      if (id != null && value != null) {
        out.add(IdValuePair(id, value));
      }
    }

    return out;
  }

  /// Returns failures when ID is valid but value parsing fails.
  /// Used to show red "Invalid value" feedback.
  List<ParseFailure> parseFailures(String raw) {
    var text = normalizeText(raw);

    text = text.replaceAll(RegExp(r'\bwhere\s+you\b'), 'value');
    text = text.replaceAll(RegExp(r'\bwell\s+you\b'), 'value');
    text = text
        .replaceAll(RegExp(r'\bkilo\b'), 'value')
        .replaceAll(RegExp(r'\bkilos\b'), 'value')
        .replaceAll(RegExp(r'\bkiller\b'), 'value')
        .replaceAll(RegExp(r'\bidentity\b'), 'id')
        .replaceAll(RegExp(r'\bindex\b'), 'id');

    final parts = text.split(RegExp(r'\bid\b')).map((e) => e.trim()).toList();
    final failures = <ParseFailure>[];

    for (final part in parts) {
      if (part.isEmpty) continue;

      final m = RegExp(r'^(.*?)\bvalue\b(.*)$').firstMatch(part);
      if (m == null) continue;

      final idPart = m.group(1)!.trim();
      final valuePart = m.group(2)!.trim();

      final id = _num.parseId(idPart);
      final value = _num.parseWeightValue(valuePart);

      // Report failure when ID cannot be parsed
      if (id == null && idPart.isNotEmpty) {
        failures.add(ParseFailure(id: null, reason: 'invalid_id'));
      }
      // Report failure when ID is valid but value is not
      else if (id != null && value == null && valuePart.isNotEmpty) {
        failures.add(ParseFailure(id: id, reason: 'invalid_value'));
      }
    }

    return failures;
  }
}
