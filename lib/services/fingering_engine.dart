import 'dart:math' as math;

import '../models/guitar_tab.dart';

/// Calcula la digitación recomendada (qué dedo en qué cuerda/traste y la
/// posición de la mano) para cada evento de la tablatura.
///
/// Heurística clásica "un dedo por traste": la mano se ancla en una posición
/// P (traste del índice) y cubre los trastes P..P+3 con los dedos 1..4.
/// Se busca fluidez minimizando los desplazamientos de la mano:
///  - Si la posición anterior aún cubre las notas actuales, se mantiene.
///  - Con notas nuevas se mira hacia adelante (lookahead) para escoger la
///    posición que también sirva a los próximos eventos.
class FingeringEngine {
  /// Cuántos eventos futuros se consideran al decidir mover la mano.
  static const int lookahead = 4;

  /// Calcula un [FingeringFrame] por cada evento del tab.
  static List<FingeringFrame> compute(GuitarTab tab) {
    final frames = <FingeringFrame>[];
    var handPosition = 1;

    for (var i = 0; i < tab.events.length; i++) {
      final event = tab.events[i];

      if (!event.hasFrettedNotes) {
        // Solo cuerdas al aire: la mano descansa donde estaba.
        frames.add(FingeringFrame(handPosition: handPosition, placements: []));
        continue;
      }

      handPosition = _choosePosition(tab.events, i, handPosition);
      frames.add(_assignFingers(event, handPosition));
    }
    return frames;
  }

  /// Rango válido de posiciones de mano para un evento:
  /// P debe permitir alcanzar desde minFret hasta maxFret con 4 dedos.
  static (int, int)? _validRange(TabEvent event) {
    if (!event.hasFrettedNotes) return null;
    final minFret = event.minFrettedFret;
    final maxFret = event.maxFret;
    final low = math.max(1, maxFret - 3);
    final high = math.max(low, minFret);
    return (low, high);
  }

  static int _choosePosition(
      List<TabEvent> events, int index, int previous) {
    final range = _validRange(events[index]);
    if (range == null) return previous;
    final (low, high) = range;

    // Histéresis: si la posición previa sigue sirviendo, no mover la mano.
    if (previous >= low && previous <= high) return previous;

    // Candidatos: elegir el que minimice el salto actual y además
    // cubra la mayor cantidad de eventos próximos.
    var bestP = low;
    var bestScore = double.negativeInfinity;
    for (var p = low; p <= high; p++) {
      var score = -(p - previous).abs().toDouble();
      var coverage = 0;
      for (var j = index + 1;
          j < events.length && j <= index + lookahead;
          j++) {
        final r = _validRange(events[j]);
        if (r == null) continue;
        if (p >= r.$1 && p <= r.$2) coverage++;
      }
      score += coverage * 1.5;
      if (score > bestScore) {
        bestScore = score;
        bestP = p;
      }
    }
    return bestP;
  }

  static FingeringFrame _assignFingers(TabEvent event, int position) {
    final placements = <FingerPlacement>[];
    final usedFingers = <int>{};

    // Orden: primero por traste (los dedos bajos van a trastes bajos),
    // luego por cuerda para resolver empates de forma estable.
    final fretted = event.notes.where((n) => n.fret > 0).toList()
      ..sort((a, b) {
        final byFret = a.fret.compareTo(b.fret);
        return byFret != 0 ? byFret : a.string.compareTo(b.string);
      });

    for (final note in fretted) {
      var finger = (note.fret - position + 1).clamp(1, 4);
      // Mismo traste en varias cuerdas con el dedo 1 => cejilla (se permite
      // repetir dedo). Para trastes distintos, buscar el siguiente dedo libre.
      if (usedFingers.contains(finger)) {
        final isBarre = placements.any(
            (p) => p.finger == finger && p.fret == note.fret);
        if (!isBarre) {
          while (usedFingers.contains(finger) && finger < 4) {
            finger++;
          }
        }
      }
      usedFingers.add(finger);
      placements.add(
        FingerPlacement(finger: finger, string: note.string, fret: note.fret),
      );
    }

    return FingeringFrame(handPosition: position, placements: placements);
  }
}
