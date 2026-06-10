import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../models/guitar_tab.dart';
import 'tab_parser.dart';

/// Librería interna de tablaturas: guarda los .txt importados en el
/// directorio de documentos de la app y mantiene un índice JSON.
class LibraryService extends ChangeNotifier {
  static const _indexFileName = 'index.json';
  static const _bundledExampleAsset = 'assets/tabs/tablatura_ejemplo.txt';

  final List<TabLibraryEntry> _entries = [];
  bool _loaded = false;
  Directory? _dir;

  List<TabLibraryEntry> get entries => List.unmodifiable(_entries);
  bool get isLoaded => _loaded;

  Future<Directory> _libraryDir() async {
    if (_dir != null) return _dir!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}guitar_hands_tabs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _dir = dir;
    return dir;
  }

  File _indexFile(Directory dir) =>
      File('${dir.path}${Platform.pathSeparator}$_indexFileName');

  Future<void> load() async {
    final dir = await _libraryDir();
    final indexFile = _indexFile(dir);
    _entries.clear();

    if (await indexFile.exists()) {
      try {
        final raw = jsonDecode(await indexFile.readAsString()) as List<dynamic>;
        _entries.addAll(raw
            .map((e) => TabLibraryEntry.fromJson(e as Map<String, dynamic>)));
      } catch (_) {
        // Índice corrupto: se reconstruye vacío.
      }
    }

    // Primer arranque: precargar la tablatura de ejemplo incluida en la app.
    if (_entries.isEmpty && !await indexFile.exists()) {
      try {
        final content = await rootBundle.loadString(_bundledExampleAsset);
        await _addContent(content, fallbackTitle: 'Tablatura de ejemplo');
      } catch (_) {
        // Sin asset (p. ej. en tests): continuar con librería vacía.
      }
    }

    _loaded = true;
    notifyListeners();
  }

  Future<void> _saveIndex() async {
    final dir = await _libraryDir();
    await _indexFile(dir)
        .writeAsString(jsonEncode(_entries.map((e) => e.toJson()).toList()));
  }

  /// Importa una tablatura desde el contenido de un archivo de texto.
  /// Devuelve la entrada creada, o null si el texto no contiene tablatura.
  Future<TabLibraryEntry?> importText(String content,
      {String? fallbackTitle}) async {
    final entry = await _addContent(content, fallbackTitle: fallbackTitle);
    return entry;
  }

  Future<TabLibraryEntry?> _addContent(String content,
      {String? fallbackTitle}) async {
    final parsed = TabParser.parse(content, fallbackTitle: fallbackTitle);
    if (parsed.isEmpty) return null;

    final dir = await _libraryDir();
    final id = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final fileName = 'tab_$id.txt';
    await File('${dir.path}${Platform.pathSeparator}$fileName')
        .writeAsString(content);

    final entry = TabLibraryEntry(
      id: id,
      title: parsed.title,
      fileName: fileName,
      addedAt: DateTime.now(),
    );
    _entries.add(entry);
    await _saveIndex();
    notifyListeners();
    return entry;
  }

  /// Lee y parsea la tablatura de una entrada de la librería.
  Future<GuitarTab> loadTab(TabLibraryEntry entry) async {
    final dir = await _libraryDir();
    final content =
        await File('${dir.path}${Platform.pathSeparator}${entry.fileName}')
            .readAsString();
    return TabParser.parse(content, fallbackTitle: entry.title);
  }

  Future<void> rename(TabLibraryEntry entry, String newTitle) async {
    final i = _entries.indexWhere((e) => e.id == entry.id);
    if (i < 0) return;
    _entries[i] = entry.copyWith(title: newTitle.trim());
    await _saveIndex();
    notifyListeners();
  }

  Future<void> delete(TabLibraryEntry entry) async {
    _entries.removeWhere((e) => e.id == entry.id);
    final dir = await _libraryDir();
    final file = File('${dir.path}${Platform.pathSeparator}${entry.fileName}');
    if (await file.exists()) {
      await file.delete();
    }
    await _saveIndex();
    notifyListeners();
  }
}
