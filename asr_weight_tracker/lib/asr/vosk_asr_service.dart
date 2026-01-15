import 'dart:async';
import 'dart:convert';

import 'package:permission_handler/permission_handler.dart';
import 'package:vosk_flutter/vosk_flutter.dart';

class VoskAsrService {
  VoskAsrService({
    required this.modelZipAssetPath, // e.g. assets/vosk/vosk-model-small-en-in-0.4.zip
    this.sampleRate = 16000,
  });

  final String modelZipAssetPath;
  final int sampleRate;

  final _vosk = VoskFlutterPlugin.instance();

  Model? _model;
  Recognizer? _recognizer;
  SpeechService? _speech;

  StreamSubscription<String>? _sub;

  final _partialCtrl = StreamController<String>.broadcast();
  final _finalCtrl = StreamController<String>.broadcast();

  Stream<String> get partialStream => _partialCtrl.stream;
  Stream<String> get finalStream => _finalCtrl.stream;

  bool get isReady => _model != null && _recognizer != null && _speech != null;
  bool get isListening => _listening;
  bool _listening = false;

  Future<void> init() async {
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      throw Exception('Microphone permission is required for ASR');
    }

    // Create model from asset ZIP (plugin handles extraction internally)
    _model = await _vosk.createModel(modelZipAssetPath);

    _recognizer = await _vosk.createRecognizer(
      model: _model!,
      sampleRate: sampleRate,
    );

    _speech = await _vosk.initSpeechService(_recognizer!);

    // Listen once; we route partial & final into streams
    _sub = _speech!.onResult().listen((result) {
      final parsed = _tryParseJson(result);

      // partial
      final partial = parsed?['partial'];
      if (partial is String && partial.trim().isNotEmpty) {
        _partialCtrl.add(_normalizeAsrText(partial));
        return;
      }

      // final text
      final text = parsed?['text'];
      if (text is String && text.trim().isNotEmpty) {
        _finalCtrl.add(_normalizeAsrText(text));
      }
    });
  }

  String _normalizeAsrText(String s) {
    var t = s.trim();

    // Common Vosk misrecognition: "valued" -> "value"
    // (keep word-boundary to avoid corrupting other words)
    t = t.replaceAll(RegExp(r'\bvalued\b', caseSensitive: false), 'value');

    return t;
  }

  Future<void> start() async {
    if (_speech == null) throw Exception('ASR not initialized');
    if (_listening) return;
    await _speech!.start();
    _listening = true;
  }

  Future<void> stop() async {
    if (_speech == null) return;
    if (!_listening) return;
    await _speech!.stop();
    _listening = false;
  }

  Future<void> dispose() async {
    await stop();
    await _sub?.cancel();
    await _partialCtrl.close();
    await _finalCtrl.close();

    // Depending on plugin version, these may be dispose/free.
    // Your current code uses .dispose(), so keep that safely:
    try {
      _speech?.dispose();
    } catch (_) {}
    try {
      _recognizer?.dispose();
    } catch (_) {}
    try {
      _model?.dispose();
    } catch (_) {}
  }

  Map<String, dynamic>? _tryParseJson(String s) {
    try {
      final v = json.decode(s);
      if (v is Map<String, dynamic>) return v;
    } catch (_) {}
    return null;
  }
}
