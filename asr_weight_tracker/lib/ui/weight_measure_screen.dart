import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vosk_flutter/vosk_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart'; // NOTE: ensure `shared_preferences` is in pubspec.yaml + run `flutter pub get`

import '../asr/command_parser.dart';
import '../asr/number_parser.dart';
import '../asr/vosk_model_loader.dart';
import '../data/person_repo.dart';
import '../data/weight_repo.dart';
import '../models/person.dart';
// Manual UI imports kept (disabled section uses them when enabled)AC
// import '../widgets/person_dropdown.dart';

class WeightMeasureScreen extends StatefulWidget {
  const WeightMeasureScreen({super.key});

  @override
  State<WeightMeasureScreen> createState() => _WeightMeasureScreenState();
}

/// One row in today's table (latest per Index)
class _TodaySaveRow {
  final String rawNumber; // <- show "raw" display
  final String index;
  final String name;
  final double number; // weight (for persistence/logic)
  final DateTime updatedAt;

  const _TodaySaveRow({
    required this.rawNumber,
    required this.index,
    required this.name,
    required this.number,
    required this.updatedAt,
  });
}

class _TodaySavesTable extends StatelessWidget {
  const _TodaySavesTable({required this.rows});

  final List<_TodaySaveRow> rows;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('#')),
          DataColumn(label: Text('Index')),
          DataColumn(label: Text('Name')),
          DataColumn(label: Text('Weight')),
        ],
        rows: rows.asMap().entries.map((entry) {
          final rowNum = entry.key + 1;
          final r = entry.value;
          return DataRow(
            cells: [
              DataCell(Text(rowNum.toString())),
              DataCell(Text(r.index)),
              DataCell(Text(r.name.isEmpty ? '-' : r.name)),
              DataCell(Text(r.rawNumber)),
            ],
          );
        }).toList(growable: false),
      ),
    );
  }
}

class _WeightMeasureScreenState extends State<WeightMeasureScreen> {
  // ✅ Manual entry kept for future reference, but NOT used in UI anymore.
  // static const bool _showManualEntry = false;

  final _personRepo = PersonRepo();
  final _weightRepo = WeightRepo();
  final _numParser = NumberParser();
  final _cmdParser = CommandParser();

  List<Person> _persons = [];

  // Replace single controller with two blocks:
  final _asrRawTextController = TextEditingController();
  final _asrParsedTextController = TextEditingController();

  bool _loading = true;

  String _feedback = '';
  bool _feedbackOk = false;

  // -----------------------------
  // VOSK
  // -----------------------------
  final _vosk = VoskFlutterPlugin.instance();
  Model? _model;
  Recognizer? _recognizer;
  SpeechService? _speechService;
  StreamSubscription? _resultsSub;

  bool _asrReady = false;
  bool _listening = false;
  bool _extractingModel = false;
  bool _initVoskInProgress = false;

  // We keep one speech buffer so user can speak in chunks
  String _spokenBuffer = '';

  // Debounce autosave (so it doesn't save too early)
  Timer? _autoSaveTimer;
  String _autoSaveCandidate = '';

  // Dedup pairs already saved (prevents saving same pair repeatedly)
  final Set<String> _processedPairs = <String>{};

  // Today table storage (one row per index)
  final Map<String, _TodaySaveRow> _todayByIndex = <String, _TodaySaveRow>{};
  final List<String> _todayOrder = <String>[];
  DateTime? _todayKey;

  bool _settingAsrControllerText = false;

  // What we show in the Live ASR text field (final+partial merged, trimmed)
  String _displayBuffer = '';

  @override
  void initState() {
    super.initState();
    _loadPersons();
    _initVosk();
    // ignore: unawaited_futures
    _loadTodayTableFromPrefs(); // was: unawaited(...)
  }

  Future<void> _loadPersons() async {
    setState(() => _loading = true);
    final persons = await _personRepo.getAll();
    setState(() {
      _persons = persons;
      _loading = false;
    });
    // refresh names in restored table after persons are available
    _refreshTodayNamesFromPersons();
  }

  // -----------------------------
  // TODAY TABLE PERSISTENCE (whole day)
  // -----------------------------
  String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String _todayPrefsKey(DateTime d) => 'weight_measure_today_table_${_dayKey(d)}';

  Future<void> _loadTodayTableFromPrefs() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_todayPrefsKey(today));
    if (jsonStr == null || jsonStr.trim().isEmpty) return;

    try {
      final decoded = json.decode(jsonStr);
      if (decoded is! List) return;

      final byIndex = <String, _TodaySaveRow>{};
      final order = <String>[];

      for (final e in decoded) {
        if (e is! Map) continue;
        final index = (e['index'] as String?)?.trim() ?? '';
        if (index.isEmpty) continue;

        final rawNumber = (e['rawNumber'] as String?) ?? '';
        final number = (e['number'] is num) ? (e['number'] as num).toDouble() : null;
        final updatedAt = DateTime.tryParse((e['updatedAt'] as String?) ?? '');

        if (number == null || updatedAt == null) continue;

        // name may be refreshed after persons load
        final name = (e['name'] as String?) ?? '';

        byIndex[index] = _TodaySaveRow(
          rawNumber: rawNumber.isNotEmpty ? rawNumber : _toRawNumberString(number),
          index: index,
          name: name,
          number: number,
          updatedAt: updatedAt,
        );

        order.add(index);
      }

      if (!mounted) return;
      setState(() {
        _todayKey = today;
        _todayByIndex
          ..clear()
          ..addAll(byIndex);
        _todayOrder
          ..clear()
          ..addAll(order.where((id) => byIndex.containsKey(id)));
      });

      _refreshTodayNamesFromPersons();
    } catch (_) {
      // ignore corrupt cache
    }
  }

  Future<void> _persistTodayTableToPrefs() async {
    final key = _todayKey;
    if (key == null) return;

    final prefs = await SharedPreferences.getInstance();
    final list = _todayOrder
        .where((id) => _todayByIndex.containsKey(id))
        .map((id) {
          final r = _todayByIndex[id]!;
          return {
            'index': r.index,
            'name': r.name,
            'rawNumber': r.rawNumber,
            'number': r.number,
            'updatedAt': r.updatedAt.toIso8601String(),
          };
        })
        .toList(growable: false);

    await prefs.setString(_todayPrefsKey(key), json.encode(list));
  }

  Future<void> _clearTodayTable() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    setState(() {
      _todayKey = today;
      _todayByIndex.clear();
      _todayOrder.clear();
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_todayPrefsKey(today));
  }

  void _refreshTodayNamesFromPersons() {
    if (_persons.isEmpty || _todayByIndex.isEmpty) return;

    bool changed = false;
    final updated = <String, _TodaySaveRow>{};

    _todayByIndex.forEach((index, row) {
      final name = _persons.firstWhere(
        (p) => p.id == index,
        orElse: () => Person(id: index, name: ''),
      ).name;

      if (name != row.name) changed = true;

      updated[index] = _TodaySaveRow(
        rawNumber: row.rawNumber,
        index: row.index,
        name: name,
        number: row.number,
        updatedAt: row.updatedAt,
      );
    });

    if (!changed || !mounted) return;
    setState(() {
      _todayByIndex
        ..clear()
        ..addAll(updated);
    });

    // ignore: unawaited_futures
    _persistTodayTableToPrefs(); // was: unawaited(...)
  }

  // -----------------------------
  // VOSK INIT / DISPOSE
  // -----------------------------
  Future<void> _initVosk() async {
    if (_initVoskInProgress) return;
    _initVoskInProgress = true;

    try {
      await _disposeVoskAsync();

      final mic = await Permission.microphone.request();
      if (!mic.isGranted) {
        setState(() {
          _feedback = 'Microphone permission is required for ASR';
          _feedbackOk = false;
        });
        return;
      }

      setState(() => _extractingModel = true);

      final modelPath = await VoskModelLoader.ensureExtracted(
        assetZipPath: 'assets/vosk/vosk-model-small-en-in-0.4.zip',
        modelFolderName: 'vosk-model-small-en-in-0.4',
      );

      _model = await _vosk.createModel(modelPath);

      _recognizer = await _vosk.createRecognizer(
        model: _model!,
        sampleRate: 16000,
      );

      _speechService = await _vosk.initSpeechService(_recognizer!);

      _resultsSub = _speechService!.onResult().listen((result) {
        if (!mounted) return;

        if (result.contains('"partial"')) {
          final text = _extractTextFromJson(result, 'partial');

          var combined = _mergeFinalAndPartial(_spokenBuffer, text);
          combined = _maybeTrimToLastStartIfUnparsed(combined);

          _displayBuffer = combined;
          _updateParsedPreview(_displayBuffer);
          _scheduleAutoSaveFrom(_displayBuffer);
        } else if (result.contains('"text"')) {
          final text = _extractTextFromJson(result, 'text');
          if (text.trim().isEmpty) return;

          _spokenBuffer = [
            _spokenBuffer.trim(),
            text.trim(),
          ].where((s) => s.isNotEmpty).join(' ');

          _spokenBuffer = _maybeTrimToLastStartIfUnparsed(_spokenBuffer);

          _displayBuffer = _spokenBuffer;
          _updateParsedPreview(_displayBuffer);

          _autoSaveTimer?.cancel();
          _autoSaveCandidate = '';
          _processPairsFromText(_spokenBuffer);
        }
      });

      if (!mounted) return;
      setState(() {
        _asrReady = true;
        _extractingModel = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedback = 'Vosk init failed: $e';
        _feedbackOk = false;
        _extractingModel = false;
        _asrReady = false;
      });
    } finally {
      _initVoskInProgress = false;
    }
  }

  String _extractTextFromJson(String jsonStr, String key) {
    try {
      final m = json.decode(jsonStr);
      if (m is Map && m[key] is String) {
        return m[key] as String;
      }
    } catch (_) {}
    return '';
  }

  Future<void> _toggleListening() async {
    if (!_asrReady || _speechService == null) {
      setState(() {
        _feedback = 'ASR is not ready yet';
        _feedbackOk = false;
      });
      return;
    }

    try {
      if (_listening) {
        await _speechService!.stop();
        if (!mounted) return;
        setState(() => _listening = false);
      } else {
        _autoSaveTimer?.cancel();
        _autoSaveCandidate = '';

        setState(() {
          _feedback = '';
          _feedbackOk = false;

          _spokenBuffer = '';
          _processedPairs.clear();

          // IMPORTANT: do NOT clear today table here anymore.
          // _todayByIndex.clear();
          // _todayOrder.clear();
          // _todayKey = null;

          _asrRawTextController.clear();
          _asrParsedTextController.clear();
        });

        await _speechService!.start();
        if (!mounted) return;
        setState(() => _listening = true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedback = 'ASR start/stop failed: $e';
        _feedbackOk = false;
      });
    }
  }

  // -----------------------------
  // AUTOSAVE LOGIC (from partial)
  // -----------------------------
  void _scheduleAutoSaveFrom(String candidate) {
    final raw = candidate.trim();
    if (raw.isEmpty) return;

    final lower = raw.toLowerCase();
    final hasIdTrigger = (lower.contains('index') || lower.contains('id') || lower.contains('identity'));
    final hasValueTrigger = (lower.contains('value') ||
        lower.contains('kilo') ||
        lower.contains('kilos') ||
        lower.contains('killer') ||
        lower.contains('where you') ||
        lower.contains('well you') ||
        lower.contains('valued'));

    if (!(hasIdTrigger && hasValueTrigger)) {
      _autoSaveTimer?.cancel();
      _autoSaveCandidate = '';
      return;
    }

    final pairs = _cmdParser.parsePairs(raw);
    if (pairs.isEmpty) return;

    _autoSaveCandidate = raw;
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      final toSave = _autoSaveCandidate;
      _autoSaveCandidate = '';
      _processPairsFromText(toSave);
    });
  }

  // -----------------------------
  // MAIN SAVE: MULTI-PAIR SUPPORT
  // -----------------------------
  Future<void> _processPairsFromText(String rawText) async {
    final raw = rawText.trim();
    if (raw.isEmpty) return;

    final pairs = _cmdParser.parsePairs(raw);
    
    // Check for parse failures (ID invalid or value invalid)
    if (pairs.isEmpty) {
      final failures = _cmdParser.parseFailures(raw);
      if (failures.isNotEmpty && mounted) {
        final first = failures.first;
        if (first.reason == 'invalid_id') {
          setState(() {
            _feedback = 'Invalid ID: Cannot parse index';
            _feedbackOk = false;
          });
          return;
        } else if (first.reason == 'invalid_value') {
          setState(() {
            _feedback = 'Invalid value for Index ${first.id}: Must be 0-200 kg';
            _feedbackOk = false;
          });
          return;
        }
      }

      final lower = raw.toLowerCase();
      final looksLikeCommand =
          ((lower.contains('index') || lower.contains('id') || lower.contains('identity')) && 
           (lower.contains('value') || lower.contains('kilo') || lower.contains('kilos') || 
            lower.contains('killer') || lower.contains('where you') || lower.contains('valued')|| lower.contains('well you')));
      if (looksLikeCommand && mounted) {
        setState(() {
          _feedback =
              'Invalid command. Say: "Index <id> value <weight>" (supports multiple pairs).';
          _feedbackOk = false;
        });
      }
      return;
    }

    final now = DateTime.now();
    final todayKey = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';

    bool savedAny = false;
    String? lastError;

    for (final p in pairs) {
      final key = '$todayKey|${p.id}|${p.value.toStringAsFixed(2)}';
      if (_processedPairs.contains(key)) continue;

      try {
        await _weightRepo.upsertDailyWeight(personId: p.id, weight: p.value);
        _processedPairs.add(key);
        savedAny = true;

        _upsertTodayRow(index: p.id, value: p.value);

        setState(() {
          _feedback = 'Saved: Index ${p.id} = ${p.value.toStringAsFixed(1)}';
          _feedbackOk = true;
        });
      } catch (e) {
        lastError = e.toString().replaceAll('Exception: ', '');
      }
    }

    if (!mounted) return;

    if (savedAny) {
      // Clear so next command is clean
      setState(() => _spokenBuffer = '');
      _setControllerText(_asrRawTextController, '');
      _setControllerText(_asrParsedTextController, '');
      return;
    }

    if (lastError != null && lastError.isNotEmpty) {
      setState(() {
        _feedback = lastError!;
        _feedbackOk = false;
      });
    }
  }

  // -----------------------------
  // TODAY TABLE: overwrite by Index
  // -----------------------------
  void _upsertTodayRow({required String index, required double value}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (_todayKey == null || _todayKey != today) {
      _todayKey = today;
      _todayByIndex.clear();
      _todayOrder.clear();
    }

    final name = _persons.firstWhere(
      (p) => p.id == index,
      orElse: () => Person(id: index, name: ''),
    ).name;

    _todayByIndex[index] = _TodaySaveRow(
      rawNumber: _toRawNumberString(value),
      index: index,
      name: name,
      number: value,
      updatedAt: now,
    );

    _todayOrder.remove(index);
    _todayOrder.insert(0, index);

    const maxRows = 30;
    if (_todayOrder.length > maxRows) {
      final toRemove = _todayOrder.sublist(maxRows);
      for (final id in toRemove) {
        _todayByIndex.remove(id);
      }
      _todayOrder.removeRange(maxRows, _todayOrder.length);
    }

    // ignore: unawaited_futures
    _persistTodayTableToPrefs(); // was: unawaited(...)
  }

  // Display-only: once "index"/"id"/"identity" appears, hide everything before it.
  String _trimDisplayToFirstIndexOrId(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';

    final m = RegExp(r'\b(index|id|identity)\b', caseSensitive: false).firstMatch(s);
    if (m == null) return s;

    final start = m.start;
    if (start <= 0) return s;
    return s.substring(start).trim();
  }

  // -----------------------------
  // REAL-TIME PARSED DISPLAY
  // -----------------------------
  void _updateParsedPreview(String raw) {
    final rawTrim = raw.trim();

    // Only affects what user sees in the "Live speech-to-text" block
    final displayRaw = _trimDisplayToFirstIndexOrId(rawTrim);

    final parsed = _tryBuildParsedCommand(rawTrim);

    _setControllerText(_asrRawTextController, displayRaw);
    _setControllerText(_asrParsedTextController, parsed);

    if (parsed.isNotEmpty && mounted && _feedback.isNotEmpty && !_feedbackOk) {
      setState(() => _feedback = '');
    }
  }

  // FIX: missing (was underlined)
  String _toRawNumberString(double v) {
    final s = v.toStringAsFixed(3);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  // FIX: missing (was underlined)
  String _maybeTrimToLastStartIfUnparsed(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';

    // If user says "index"/"id"/"identity" again, ALWAYS treat as restart (even if parseable).
    final lower = s.toLowerCase();
    final re = RegExp(r'\b(index|id|identity)\b');
    final matches = re.allMatches(lower).toList(growable: false);
    if (matches.length >= 2) {
      final last = matches.last.start;
      if (last > 0 && last < s.length) return s.substring(last).trim();
    }

    // Otherwise keep current behavior: if parse already possible, don't trim.
    final pairs = _cmdParser.parsePairs(s);
    if (pairs.isNotEmpty) return s;

    return s;
  }

  // ADD: missing helper used by _updateParsedPreview/_processPairsFromText
  void _setControllerText(TextEditingController c, String text) {
    final t = text.trim();
    if (c.text == t) return;
    _settingAsrControllerText = true;
    c.text = t;
    c.selection = TextSelection.collapsed(offset: c.text.length);
    _settingAsrControllerText = false;
  }

  // ADD: missing helper used by _updateParsedPreview
  String _tryBuildParsedCommand(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';

    final lower = s.toLowerCase();
    final indexPos = lower.indexOf('index');
    final idPos = lower.indexOf('id');
    final valPos = lower.indexOf('value');

    int keyPos = -1;
    int keyLen = 0;
    if (indexPos != -1) {
      keyPos = indexPos;
      keyLen = 'index'.length;
    } else if (idPos != -1) {
      keyPos = idPos;
      keyLen = 'id'.length;
    }

    if (keyPos == -1 || valPos == -1 || valPos <= keyPos) return '';

    final idPart = s.substring(keyPos + keyLen, valPos).trim();
    final valuePart = s.substring(valPos + 'value'.length).trim();

    final id = _numParser.parseId(idPart);
    final value = _numParser.parseWeightValue(valuePart);
    if (id == null || id.isEmpty || value == null) return '';

    return 'Index $id value ${value.toStringAsFixed(1)}';
  }

  // ADD: missing helper used by _initVosk()
  Future<void> _disposeVoskAsync() async {
    await _resultsSub?.cancel();
    _resultsSub = null;

    try {
      await _speechService?.stop();
    } catch (_) {}
    try {
      _speechService?.dispose();
    } catch (_) {}
    _speechService = null;

    try {
      _recognizer?.dispose();
    } catch (_) {}
    _recognizer = null;

    try {
      _model?.dispose();
    } catch (_) {}
    _model = null;

    _asrReady = false;
    _listening = false;
  }

  // ADD: required override (your current file ends before this)
  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    // ignore: unawaited_futures
    _disposeVoskAsync();
    _asrRawTextController.dispose();
    _asrParsedTextController.dispose();
    super.dispose();
  }

  // ADD: required override (your current file ends before this)
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final ok = _feedbackOk;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Weight Measure'),
        actions: [
          IconButton(
            tooltip: 'Clear today table',
            onPressed: _clearTodayTable,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('ASR (Vosk)', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),

            if (_extractingModel) ...[
              const Text('Preparing model… (first time only)'),
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
            ],

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (_asrReady && !_extractingModel) ? _toggleListening : null,
                    icon: Icon(_listening ? Icons.stop : Icons.mic),
                    label: Text(_listening ? 'Stop Listening' : 'Start Listening'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            TextField(
              controller: _asrRawTextController,
              readOnly: true,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Live speech-to-text',
                hintText: 'Listening…',
              ),
            ),

            const SizedBox(height: 8),

            TextField(
              controller: _asrParsedTextController,
              readOnly: true,
              minLines: 1,
              maxLines: 2,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Parsed command',
                hintText: 'Index <id> value <weight> (e.g., value hundred)',
              ),
            ),

            const SizedBox(height: 16),

            if (_feedback.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: ok ? Colors.green : Colors.red),
                ),
                child: Text(
                  _feedback,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: ok ? Colors.green : Colors.red,
                  ),
                ),
              ),

            // Table moved to bottom with Expanded so it scrolls independently
            if (_todayOrder.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Today saves', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  child: _TodaySavesTable(
                    rows: _todayOrder.map((id) => _todayByIndex[id]!).toList(growable: false),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _collapseSpaces(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

  // Avoid duplicating text when partial already includes the finalized buffer.
  String _mergeFinalAndPartial(String finalBuf, String partial) {
    final f = _collapseSpaces(finalBuf);
    final p = _collapseSpaces(partial);
    if (p.isEmpty) return f;
    if (f.isEmpty) return p;

    final fLower = f.toLowerCase();
    final pLower = p.toLowerCase();

    // If partial already starts with finalized text, use partial (no duplication).
    if (pLower.startsWith(fLower)) return p;

    return '$f $p';
  }
}
