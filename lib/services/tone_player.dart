import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

import '../models/guitar_tab.dart';
import 'tone_synth.dart';

/// Reproduce un tono corto por cada evento de la tablatura (las notas del
/// evento mezcladas en un solo WAV sintetizado por [ToneSynth] y cacheado en
/// el directorio temporal).
///
/// El audio es una ayuda opcional: cualquier fallo de plataforma se ignora
/// en silencio para no interrumpir la práctica.
class TonePlayer {
  static const _poolSize = 3;

  /// Pequeño pool rotatorio para que notas rápidas se solapen sin cortarse.
  final List<AudioPlayer> _players = List.generate(
    _poolSize,
    (_) => AudioPlayer()..setReleaseMode(ReleaseMode.stop),
  );
  int _next = 0;
  final Map<String, String> _cachedFiles = {};
  Directory? _dir;

  Future<void> playEvent(TabEvent event) async {
    if (event.notes.isEmpty) return;
    try {
      final path = await _wavFileFor(event.notes);
      final player = _players[_next];
      _next = (_next + 1) % _poolSize;
      await player.stop();
      await player.play(DeviceFileSource(path));
    } catch (_) {
      // Sin audio disponible: la reproducción visual continúa.
    }
  }

  Future<String> _wavFileFor(List<TabNote> notes) async {
    final key = ToneSynth.cacheKey(notes);
    final cached = _cachedFiles[key];
    if (cached != null) return cached;

    _dir ??= await getTemporaryDirectory();
    final file = File(
        '${_dir!.path}${Platform.pathSeparator}guitarhands_tone_$key.wav');
    if (!file.existsSync()) {
      await file.writeAsBytes(ToneSynth.eventWav(notes), flush: true);
    }
    return _cachedFiles[key] = file.path;
  }

  void dispose() {
    for (final p in _players) {
      p.dispose();
    }
  }
}
