import '../utils/text_norm.dart';
import 'number_parser.dart';

class IdValuePair {
  final String id;
  final double value;
  IdValuePair(this.id, this.value);
}

class ParseFailure {
  final String? id;
  final String reason; // "invalid_id", "invalid_value"
  ParseFailure({this.id, required this.reason});
}

class CommandParser {
  final NumberParser _num = NumberParser();

  String _normalizeCommandText(String raw) {
    var text = normalizeText(raw);

    // Multi-word aliases -> MUST be first
    text = text
        .replaceAll(RegExp(r'\bwhere\s+you\b'), 'value')
        .replaceAll(RegExp(r'\bwell\s+you\b'), 'value');

    // Single-word aliases
    text = text
        .replaceAll(RegExp(r'\bkilo\b'), 'value')
        .replaceAll(RegExp(r'\bvalued\b'), 'value')
        .replaceAll(RegExp(r'\bkilos\b'), 'value')
        .replaceAll(RegExp(r'\bkiller\b'), 'value')
        .replaceAll(RegExp(r'\bidentity\b'), 'id')
        .replaceAll(RegExp(r'\bindex\b'), 'id');

    return text;
  }

  List<IdValuePair> parsePairs(String raw) {
    final text = _normalizeCommandText(raw);

    final parts = text.split(RegExp(r'\bid\b')).map((e) => e.trim()).toList();
    final out = <IdValuePair>[];

    for (final part in parts) {
      if (part.isEmpty) continue;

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

  List<ParseFailure> parseFailures(String raw) {
    final text = _normalizeCommandText(raw);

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

      if (id == null && idPart.isNotEmpty) {
        failures.add(ParseFailure(id: null, reason: 'invalid_id'));
      } else if (id != null && value == null && valuePart.isNotEmpty) {
        failures.add(ParseFailure(id: id, reason: 'invalid_value'));
      }
    }

    return failures;
  }
}
