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
///
/// Restricciones físicas de la mano: un dedo nunca pisa dos cuerdas en
/// trastes distintos, y dos notas en el mismo traste usan dedos distintos
/// salvo que falten dedos (entonces se usa cejilla). El pulgar no participa:
/// es demasiado poco flexible para digitaciones recomendadas.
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

    // Candidatos: elegir el que minimice el salto actual y la tensión de los
    // dedos, y que además cubra la mayor cantidad de eventos próximos.
    var bestP = low;
    var bestScore = double.negativeInfinity;
    for (var p = low; p <= high; p++) {
      var score = -(p - previous).abs().toDouble();
      score -= _planFingers(events[index], p).strain * 0.5;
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

  static FingeringFrame _assignFingers(TabEvent event, int position) =>
      FingeringFrame(
        handPosition: position,
        placements: _planFingers(event, position).placements,
      );

  /// Reparte los dedos 1..4 entre las notas pisadas con la mano en [position].
  ///
  /// Reglas físicas:
  ///  - Un dedo nunca pisa dos cuerdas en trastes distintos.
  ///  - Varias notas en el mismo traste usan dedos distintos mientras haya
  ///    dedos libres; solo cuando las notas superan los 4 dedos se recurre a
  ///    una cejilla (un dedo tumbado sobre varias cuerdas del mismo traste).
  ///  - Dentro de un traste, la cuerda más grave recibe el dedo más bajo.
  ///
  /// El `strain` devuelto mide cuánto se desvían los dedos de su traste
  /// natural (P..P+3 => dedos 1..4) más el coste de cada cejilla; permite a
  /// [_choosePosition] comparar posiciones de mano candidatas.
  static ({List<FingerPlacement> placements, double strain}) _planFingers(
      TabEvent event, int position) {
    // Agrupar notas pisadas por traste; dentro del traste, graves primero.
    final byFret = <int, List<TabNote>>{};
    for (final note in event.notes) {
      if (note.fret > 0) (byFret[note.fret] ??= []).add(note);
    }
    final frets = byFret.keys.toList()..sort();
    for (final fret in frets) {
      byFret[fret]!.sort((a, b) => b.string.compareTo(a.string));
    }

    // Si las notas superan los 4 dedos, tumbar cejillas empezando por el
    // traste con más cuerdas (el más grave en caso de empate).
    final barredFrets = <int>{};
    var slots = frets.fold(0, (sum, fret) => sum + byFret[fret]!.length);
    while (slots > 4) {
      int? bestFret;
      for (final fret in frets) {
        if (barredFrets.contains(fret) || byFret[fret]!.length < 2) continue;
        if (bestFret == null ||
            byFret[fret]!.length > byFret[bestFret]!.length) {
          bestFret = fret;
        }
      }
      if (bestFret == null) break; // >4 trastes distintos: imposible.
      barredFrets.add(bestFret);
      slots -= byFret[bestFret]!.length - 1;
    }

    final placements = <FingerPlacement>[];
    var strain = barredFrets.length * 2.0;
    var nextFinger = 1;
    var remaining = slots;
    for (final fret in frets) {
      final notes = byFret[fret]!;
      final isBarre = barredFrets.contains(fret);
      final span = isBarre ? 1 : notes.length;
      final natural = (fret - position + 1).clamp(1, 4).toInt();
      // Anclar al traste natural, pero dejando dedos libres para los trastes
      // superiores y sin retroceder sobre dedos ya ocupados.
      var start = math.max(nextFinger, math.min(natural, 5 - remaining));
      start = math.min(start, 4);
      strain += (start - natural).abs();
      for (var k = 0; k < notes.length; k++) {
        final finger = isBarre ? start : math.min(start + k, 4);
        placements.add(
          FingerPlacement(finger: finger, string: notes[k].string, fret: fret),
        );
      }
      nextFinger = math.min(start + span, 5);
      remaining -= span;
    }
    return (placements: placements, strain: strain);
  }
}
