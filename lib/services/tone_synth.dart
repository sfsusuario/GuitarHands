import 'dart:math' as math;
import 'dart:typed_data';

import '../models/guitar_tab.dart';

/// Sintetiza tonos cortos de guitarra (algoritmo Karplus-Strong) y los
/// empaqueta como WAV PCM 16-bit mono, listos para reproducir.
///
/// Es Dart puro (sin Flutter ni plugins) para poder testearlo de forma
/// aislada; la reproducción vive en `TonePlayer`.
class ToneSynth {
  static const int sampleRate = 22050;
  static const double noteSeconds = 0.5;

  /// Nota MIDI de cada cuerda al aire en afinación estándar.
  /// Índices como en [TabNote.string]: 0 = e aguda (E4) ... 5 = E grave (E2).
  static const List<int> openStringMidi = [64, 59, 55, 50, 45, 40];

  static int midiForNote(TabNote note) =>
      openStringMidi[note.string] + note.fret;

  static double frequency(int midi) =>
      440.0 * math.pow(2.0, (midi - 69) / 12.0);

  /// Clave estable para cachear el WAV de un conjunto de notas.
  static String cacheKey(Iterable<TabNote> notes) {
    final midis = notes.map(midiForNote).toList()..sort();
    return midis.join('_');
  }

  /// WAV con todas las notas del evento mezcladas (acorde incluido).
  static Uint8List eventWav(Iterable<TabNote> notes) {
    final midis = notes.map(midiForNote).toList()..sort();
    final n = (sampleRate * noteSeconds).round();
    final mix = Float64List(n);
    for (final midi in midis) {
      _addPluck(mix, frequency(midi));
    }

    // Normalizar por número de voces y aplicar envolvente global:
    // ataque de ~3 ms y fundido de salida en el último 20%.
    final gain = 0.6 / math.sqrt(midis.isEmpty ? 1 : midis.length);
    final attack = (sampleRate * 0.003).round();
    final release = (n * 0.2).round();
    final pcm = Int16List(n);
    for (var i = 0; i < n; i++) {
      var v = mix[i] * gain;
      if (i < attack) v *= i / attack;
      if (i >= n - release) v *= (n - i) / release;
      pcm[i] = (v.clamp(-1.0, 1.0) * 32767).round();
    }
    return _wav(pcm);
  }

  /// Suma a [mix] una cuerda pulsada (Karplus-Strong) de frecuencia [freq].
  static void _addPluck(Float64List mix, double freq) {
    final period = (sampleRate / freq).round().clamp(2, 1 << 14);
    // Ruido inicial determinista (misma nota => mismo timbre).
    final rnd = math.Random(period);
    final buf =
        List<double>.generate(period, (_) => rnd.nextDouble() * 2 - 1);
    var idx = 0;
    for (var i = 0; i < mix.length; i++) {
      final current = buf[idx];
      final next = buf[(idx + 1) % period];
      mix[i] += current;
      buf[idx] = 0.5 * (current + next) * 0.996; // filtro + decaimiento
      idx = (idx + 1) % period;
    }
  }

  /// Cabecera RIFF/WAVE + datos PCM 16-bit mono.
  static Uint8List _wav(Int16List pcm) {
    final dataLen = pcm.length * 2;
    final bytes = ByteData(44 + dataLen);
    void str(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        bytes.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    bytes.setUint32(4, 36 + dataLen, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little); // tamaño del bloque fmt
    bytes.setUint16(20, 1, Endian.little); // PCM
    bytes.setUint16(22, 1, Endian.little); // mono
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little); // byte rate
    bytes.setUint16(32, 2, Endian.little); // block align
    bytes.setUint16(34, 16, Endian.little); // bits por muestra
    str(36, 'data');
    bytes.setUint32(40, dataLen, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      bytes.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return bytes.buffer.asUint8List();
  }
}
