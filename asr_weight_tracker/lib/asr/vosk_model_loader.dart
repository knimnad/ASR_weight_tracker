import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class VoskModelLoader {
  /// Extracts the model ZIP from assets to app documents directory (only once),
  /// and returns the extracted folder path to pass into Vosk Model().
  static Future<String> ensureExtracted({
    required String assetZipPath,
    required String modelFolderName, // e.g. "vosk-model-small-en-in-0.4"
  }) async {
    final docs = await getApplicationDocumentsDirectory();
    final modelDir = Directory(p.join(docs.path, modelFolderName));

    // If already extracted and valid, reuse
    if (await modelDir.exists()) {
      final conf = File(p.join(modelDir.path, 'conf', 'model.conf'));
      if (await conf.exists()) return modelDir.path;

      // broken extraction -> delete and re-extract
      await modelDir.delete(recursive: true);
    }

    await modelDir.create(recursive: true);

    // Load zip bytes from assets
    final data = await rootBundle.load(assetZipPath);
    final tmp = await getTemporaryDirectory();
    // IMPORTANT: ByteData may be a view into a larger buffer. Use offset+length.
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

    // Extract zip to a temp root directory first.
    // The zip already contains a top-level folder like:
    //   <modelFolderName>/conf/model.conf
    // So the extraction root should NOT include modelFolderName, otherwise it becomes:
    //   .../vosk_extract/<modelFolderName>/<modelFolderName>/conf/model.conf
    final tempExtractDir = Directory(p.join(tmp.path, 'vosk_extract'));
    if (await tempExtractDir.exists()) {
      await tempExtractDir.delete(recursive: true);
    }
    await tempExtractDir.create(recursive: true);

    final archive = ZipDecoder().decodeBytes(bytes);
    try {
      await _extractArchiveToDiskWithDiagnostics(archive, tempExtractDir.path);
    } catch (e) {
      throw Exception(
        'Vosk model extraction failed while decompressing the ZIP. '
        'asset="$assetZipPath", bytes=${bytes.length}. Error: $e',
      );
    }

    // Locate folder containing conf/model.conf
    Directory? actualModelDir;

    // Fast path: expected layout /<temp>/<modelFolderName>/conf/model.conf
    final expectedDir = Directory(p.join(tempExtractDir.path, modelFolderName));
    if (await File(p.join(expectedDir.path, 'conf', 'model.conf')).exists()) {
      actualModelDir = expectedDir;
    }

    // Fallback: search recursively
    if (actualModelDir == null) {
      await for (final entity in tempExtractDir.list(recursive: true)) {
        if (entity is Directory) {
          final confFile = File(p.join(entity.path, 'conf', 'model.conf'));
          if (await confFile.exists()) {
            actualModelDir = entity;
            break;
          }
        }
      }
    }

    if (actualModelDir == null) {
      // Emit a short listing to help diagnose unexpected ZIP layouts
      final sample = <String>[];
      await for (final e in tempExtractDir.list(recursive: true)) {
        sample.add(p.relative(e.path, from: tempExtractDir.path));
        if (sample.length >= 20) break;
      }
      throw Exception(
        'Vosk model extraction failed: conf/model.conf not found. Sample contents: ${sample.join(', ')}',
      );
    }

    // Debug trace: log the located model dir
    debugPrint('Vosk: found model dir at ${actualModelDir.path}');

    // Replace existing modelDir with the located folder (prefer rename)
    if (await modelDir.exists()) {
      await modelDir.delete(recursive: true);
    }
    try {
      await actualModelDir.rename(modelDir.path);
    } catch (_) {
      // Fallback to copy if rename across volumes fails
      await _copyDirectory(actualModelDir, modelDir);
    }

    // Debug: list a few entries in the final modelDir
    final sampleAfter = <String>[];
    await for (final e in modelDir.list(recursive: true)) {
      sampleAfter.add(p.relative(e.path, from: modelDir.path));
      if (sampleAfter.length >= 20) break;
    }
    debugPrint('Vosk: modelDir sample: ${sampleAfter.join(', ')}');

    // Clean up temp files
    await tempExtractDir.delete(recursive: true);

    // Validate extraction
    final conf = File(p.join(modelDir.path, 'conf', 'model.conf'));
    if (!await conf.exists()) {
      throw Exception('Vosk model extraction failed: conf/model.conf not found.');
    }

    return modelDir.path;
  }

  static Future<void> _extractArchiveToDiskWithDiagnostics(Archive archive, String outDir) async {
    for (final file in archive.files) {
      final filename = file.name;
      final outPath = p.join(outDir, filename);

      if (file.isFile) {
        try {
          final content = file.content;
          final bytes = content is List<int> ? content : (content as Uint8List).toList(growable: false);
          final outFile = File(outPath);
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(bytes, flush: true);
        } catch (e) {
          throw Exception('Failed to extract "$filename": $e');
        }
      } else {
        await Directory(outPath).create(recursive: true);
      }
    }
  }

  static Future<void> _copyDirectory(Directory source, Directory destination) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(recursive: false)) {
      final name = p.basename(entity.path);
      if (entity is File) {
        await entity.copy(p.join(destination.path, name));
      } else if (entity is Directory) {
        await _copyDirectory(entity, Directory(p.join(destination.path, name)));
      }
    }
  }
}
