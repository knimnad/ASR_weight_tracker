import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vosk_flutter/vosk_flutter.dart';

import '../asr/command_parser.dart';
import '../asr/number_parser.dart';
import '../asr/vosk_model_loader.dart';
import '../data/person_repo.dart';
import '../data/weight_repo.dart';
import '../models/person.dart';
import 'persons_screen.dart';

class WeightMeasureScreen extends StatefulWidget {
  const WeightMeasureScreen({super.key});

  @override
  State<WeightMeasureScreen> createState() => _WeightMeasureScreenState();
}

/// One row in today's table (latest per Index)
class _TodaySaveRow {
  final String rawNumber;
  final String index;
  final String name;
  final double number;
  final DateTime updatedAt;

  const _TodaySaveRow({
    required this.rawNumber,
    required this.index,
    required this.name,
    required this.number,
    required this.updatedAt,
  });
}

class _WeightMeasureScreenState extends State<WeightMeasureScreen> {
  // -----------------------------
  // THEME (same as Home)
  // -----------------------------
  static const _headerGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF18D4D0), // teal
      Color(0xFF54B65A), // green
    ],
  );

  Widget _glassCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }

  // -----------------------------
  // DATA / REPOS
  // -----------------------------
  final _personRepo = PersonRepo();
  final _weightRepo = WeightRepo();
  final _numParser = NumberParser();
  final _cmdParser = CommandParser();

  List<Person> _persons = [];
  bool _loading = true;

  final _asrRawTextController = TextEditingController();
  final _asrParsedTextController = TextEditingController();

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

  // speech buffers
  String _spokenBuffer = '';
  String _displayBuffer = '';

  // autosave debounce
  Timer? _autoSaveTimer;
  String _autoSaveCandidate = '';

  // dedupe same pair
  final Set<String> _processedPairs = <String>{};

  // today table storage
  final Map<String, _TodaySaveRow> _todayByIndex = <String, _TodaySaveRow>{};
  final List<String> _todayOrder = <String>[];
  DateTime? _todayKey;

  bool _settingAsrControllerText = false;

  // -----------------------------
  // LISTENING TIMER (screen 2)
  // -----------------------------
  Timer? _listenTimer;
  int _listenSeconds = 0;

  String get _timeText {
    final m = (_listenSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_listenSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _startTimer() {
    _listenTimer?.cancel();
    _listenSeconds = 0;
    _listenTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _listenSeconds++);
    });
  }

  void _stopTimer() {
    _listenTimer?.cancel();
    _listenTimer = null;
  }

  @override
  void initState() {
    super.initState();
    _loadPersons();
    _initVosk();
    _loadTodayTableFromPrefs();
  }

  Future<void> _loadPersons() async {
    setState(() => _loading = true);
    final persons = await _personRepo.getAll();
    setState(() {
      _persons = persons;
      _loading = false;
    });
    _refreshTodayNamesFromPersons();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // -----------------------------
  // TODAY TABLE PERSISTENCE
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
    } catch (_) {}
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
    _snack('Cleared today records');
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

    _persistTodayTableToPrefs();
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
        assetZipPath: 'assets/vosk/vosk-model-small-en-us-0.15.zip',
        modelFolderName: 'vosk-model-small-en-us-0.15',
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
      if (m is Map && m[key] is String) return m[key] as String;
    } catch (_) {}
    return '';
  }

  // -----------------------------
  // START / STOP LISTENING
  // -----------------------------
  Future<void> _startListening() async {
    if (!_asrReady || _speechService == null) {
      setState(() {
        _feedback = 'ASR is not ready yet';
        _feedbackOk = false;
      });
      return;
    }

    _autoSaveTimer?.cancel();
    _autoSaveCandidate = '';

    setState(() {
      _feedback = '';
      _feedbackOk = false;

      _spokenBuffer = '';
      _processedPairs.clear();

      _asrRawTextController.clear();
      _asrParsedTextController.clear();

      _listening = true;
    });

    _startTimer();
    await _speechService!.start();
  }

  Future<void> _stopListening() async {
    try {
      await _speechService?.stop();
    } catch (_) {}

    _stopTimer();

    if (!mounted) return;
    setState(() => _listening = false);
  }

  // -----------------------------
  // AUTOSAVE + SAVE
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

  Future<void> _processPairsFromText(String rawText) async {
    final raw = rawText.trim();
    if (raw.isEmpty) return;

    final pairs = _cmdParser.parsePairs(raw);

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
      final looksLikeCommand = ((lower.contains('index') || lower.contains('id') || lower.contains('identity')) &&
          (lower.contains('value') ||
              lower.contains('kilo') ||
              lower.contains('kilos') ||
              lower.contains('killer') ||
              lower.contains('where you') ||
              lower.contains('valued') ||
              lower.contains('well you')));

      if (looksLikeCommand && mounted) {
        setState(() {
          _feedback = 'Invalid command. Say: "Index <id> value <weight>"';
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
          _feedback = 'Saved: Index ${p.id} = ${p.value.toStringAsFixed(1)} kg';
          _feedbackOk = true;
        });
      } catch (e) {
        lastError = e.toString().replaceAll('Exception: ', '');
      }
    }

    if (!mounted) return;

    if (savedAny) {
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

    // newest on TOP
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

    _persistTodayTableToPrefs();
  }

  // -----------------------------
  // REAL-TIME DISPLAY HELPERS
  // -----------------------------
  String _trimDisplayToFirstIndexOrId(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';

    final m = RegExp(r'\b(index|id|identity)\b', caseSensitive: false).firstMatch(s);
    if (m == null) return s;

    final start = m.start;
    if (start <= 0) return s;
    return s.substring(start).trim();
  }

  void _updateParsedPreview(String raw) {
    final rawTrim = raw.trim();
    final displayRaw = _trimDisplayToFirstIndexOrId(rawTrim);
    final parsed = _tryBuildParsedCommand(rawTrim);

    _setControllerText(_asrRawTextController, displayRaw);
    _setControllerText(_asrParsedTextController, parsed);

    if (parsed.isNotEmpty && mounted && _feedback.isNotEmpty && !_feedbackOk) {
      setState(() => _feedback = '');
    }
  }

  String _toRawNumberString(double v) {
    final s = v.toStringAsFixed(3);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  String _maybeTrimToLastStartIfUnparsed(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';

    final lower = s.toLowerCase();
    final re = RegExp(r'\b(index|id|identity)\b');
    final matches = re.allMatches(lower).toList(growable: false);
    if (matches.length >= 2) {
      final last = matches.last.start;
      if (last > 0 && last < s.length) return s.substring(last).trim();
    }

    final pairs = _cmdParser.parsePairs(s);
    if (pairs.isNotEmpty) return s;

    return s;
  }

  void _setControllerText(TextEditingController c, String text) {
    final t = text.trim();
    if (c.text == t) return;
    _settingAsrControllerText = true;
    c.text = t;
    c.selection = TextSelection.collapsed(offset: c.text.length);
    _settingAsrControllerText = false;
  }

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

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _stopTimer();
    _disposeVoskAsync();
    _asrRawTextController.dispose();
    _asrParsedTextController.dispose();
    super.dispose();
  }

  // -----------------------------
  // UI
  // -----------------------------
  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: const Color(0xFFF3F5F7),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.black,
        title: const Text('Weight Measure', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Clear today',
            onPressed: _clearTodayTable,
            icon: const Icon(Icons.delete_outline),
          ),
          IconButton(
            tooltip: 'Persons',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PersonsScreen()),
            ),
            icon: const Icon(Icons.people_outline),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: _listening ? _buildListeningScreen() : _buildReadyScreen(),
      ),
    );
  }

  // ---------- Screen 1 (Ready) ----------
  Widget _buildReadyScreen() {
    final canTapMic = (_asrReady && !_extractingModel);

    return Column(
      key: const ValueKey('ready'),
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(28),
            bottomRight: Radius.circular(28),
          ),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              18,
              MediaQuery.of(context).padding.top + 76,
              18,
              18,
            ),
            decoration: const BoxDecoration(gradient: _headerGradient),
            child: Column(
              children: [
                const SizedBox(height: 10),

                // ✅ BIG MIC is the START button
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: canTapMic ? _startListening : null,
                    child: Ink(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(canTapMic ? 0.18 : 0.10),
                      ),
                      child: Center(
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: _headerGradient,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.12),
                                blurRadius: 18,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.mic,
                            color: Colors.white,
                            size: 56,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                Text(
                  _extractingModel
                      ? 'Preparing ASR model…'
                      : (_asrReady ? 'Ready to record' : 'Initializing ASR…'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                      ),
                ),

                const SizedBox(height: 8),
                Text(
                  _extractingModel
                      ? 'Please wait… first time only'
                      : 'Tap the mic button to start recording',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withOpacity(0.92),
                        fontWeight: FontWeight.w600,
                      ),
                ),

                if (_extractingModel) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: const LinearProgressIndicator(minHeight: 8),
                  ),
                ],
              ],
            ),
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              children: [
                _glassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Voice Tips', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      SizedBox(height: 10),
                      _BulletTip('Say: index then value (example: "index 12 value 55")'),
                      _BulletTip('Speak clearly and keep phone close'),
                      _BulletTip('If wrong, repeat again with a small pause'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------- Screen 2 (Listening) ----------
  Widget _buildListeningScreen() {
    final ok = _feedbackOk;

    return Column(
      key: const ValueKey('listening'),
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(28),
            bottomRight: Radius.circular(28),
          ),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              18,
              MediaQuery.of(context).padding.top + 70,
              18,
              18,
            ),
            decoration: const BoxDecoration(gradient: _headerGradient),
            child: Column(
              children: [
                Text(
                  _timeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 46,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _extractingModel ? 'Preparing model...' : 'Listening…',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.92),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),

                // ✅ Proper sine waves
                SizedBox(
                  height: 90,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _WavePainter(),
                  ),
                ),
              ],
            ),
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 90),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _glassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Live speech-to-text',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFF18D4D0),
                            ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _asrRawTextController.text.isEmpty ? 'Listening…' : _asrRawTextController.text,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF2B2B2B),
                            ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                _glassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Parsed command',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFF54B65A),
                            ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _asrParsedTextController.text.isEmpty
                            ? 'Say: "index 12 value 55"'
                            : _asrParsedTextController.text,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: Colors.black.withOpacity(0.75),
                            ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                if (_feedback.isNotEmpty)
                  _glassCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          ok ? Icons.check_circle : Icons.error,
                          color: ok ? const Color(0xFF54B65A) : Colors.red,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _feedback,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: ok ? const Color(0xFF54B65A) : Colors.red,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 16),

                Text(
                  'Today Records',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF2B2B2B),
                      ),
                ),
                const SizedBox(height: 10),

                if (_todayOrder.isEmpty)
                  _glassCard(
                    child: Text(
                      'No records yet today.',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: Colors.black.withOpacity(0.55),
                          ),
                    ),
                  )
                else
                  ..._todayOrder.map((id) {
                    final r = _todayByIndex[id]!;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _glassCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Index ${r.index}\n${r.rawNumber} kg',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w900,
                                    ),
                              ),
                            ),
                            Text(
                              r.name.isEmpty ? '-' : r.name,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: Colors.black.withOpacity(0.60),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
              ],
            ),
          ),
        ),

        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: SizedBox(
              height: 58,
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _stopListening,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF54B65A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: const Text(
                  'Stop Listening',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // -----------------------------
  // MERGE FINAL + PARTIAL
  // -----------------------------
  String _collapseSpaces(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

  String _mergeFinalAndPartial(String finalBuf, String partial) {
    final f = _collapseSpaces(finalBuf);
    final p = _collapseSpaces(partial);
    if (p.isEmpty) return f;
    if (f.isEmpty) return p;
    if (p.toLowerCase().startsWith(f.toLowerCase())) return p;
    return '$f $p';
  }
}

// -----------------------------
// SMALL UI HELPERS
// -----------------------------
class _BulletTip extends StatelessWidget {
  final String text;
  const _BulletTip(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Icon(Icons.check_circle, size: 18, color: Color(0xFF54B65A)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Colors.black.withOpacity(0.70),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

// ✅ Proper sine-wave painter (fixed)
class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;

    final p1 = Paint()
      ..color = Colors.white.withOpacity(0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    final p2 = Paint()
      ..color = Colors.white.withOpacity(0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final path1 = Path()..moveTo(0, mid);
    final path2 = Path()..moveTo(0, mid);

    for (double x = 0; x <= size.width; x += 6) {
      final y1 = mid + 18 * math.sin(x / 22);
      final y2 = mid + 12 * math.cos(x / 18);
      path1.lineTo(x, y1);
      path2.lineTo(x, y2);
    }

    canvas.drawPath(path2, p2);
    canvas.drawPath(path1, p1);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
