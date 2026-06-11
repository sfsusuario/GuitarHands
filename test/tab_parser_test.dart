import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_hands/models/guitar_tab.dart';
import 'package:guitar_hands/services/fingering_engine.dart';
import 'package:guitar_hands/services/tab_parser.dart';

void main() {
  group('TabParser', () {
    test('parsea un bloque simple con título', () {
      const text = '''
Mi canción

E|--0-----3--|
B|-----1-----|
G|-----------|
D|-----------|
A|-----------|
E|-----------|
''';
      final tab = TabParser.parse(text);
      expect(tab.title, 'Mi canción');
      expect(tab.events.length, 3);

      expect(tab.events[0].notes, [const TabNote(string: 0, fret: 0)]);
      expect(tab.events[1].notes, [const TabNote(string: 1, fret: 1)]);
      expect(tab.events[2].notes, [const TabNote(string: 0, fret: 3)]);

      // El ritmo relativo se preserva: columnas crecientes => tiempos crecientes.
      expect(tab.events[0].time, lessThan(tab.events[1].time));
      expect(tab.events[1].time, lessThan(tab.events[2].time));
    });

    test('agrupa acordes en un solo evento', () {
      const text = '''
E|--0--|
B|--1--|
G|--0--|
D|--2--|
A|--3--|
E|-----|
''';
      final tab = TabParser.parse(text);
      expect(tab.events.length, 1);
      expect(tab.events.first.notes.length, 5);
    });

    test('soporta trastes de dos dígitos', () {
      const text = '''
E|--12-----10--|
B|-------------|
G|-------------|
D|-------------|
A|-------------|
E|-------------|
''';
      final tab = TabParser.parse(text);
      expect(tab.events.length, 2);
      expect(tab.events[0].notes.first.fret, 12);
      expect(tab.events[1].notes.first.fret, 10);
    });

    test('ignora fragmentos que no son bloques de 6 cuerdas', () {
      const text = '''
E|
B|
D|-| x2
''';
      final tab = TabParser.parse(text);
      expect(tab.events, isEmpty);
    });

    test('parsea el archivo de ejemplo completo sin errores', () {
      final content =
          File('examples/tablatura_ejemplo.txt').readAsStringSync();
      final tab = TabParser.parse(content);

      expect(tab.title, 'Vangelis - La Petite Fille De La Mer');
      expect(tab.events.length, greaterThan(100));
      // Todos los trastes en rango razonable.
      for (final event in tab.events) {
        for (final note in event.notes) {
          expect(note.fret, inInclusiveRange(0, 24));
          expect(note.string, inInclusiveRange(0, 5));
        }
      }
      // Tiempos estrictamente crecientes o iguales.
      for (var i = 1; i < tab.events.length; i++) {
        expect(tab.events[i].time,
            greaterThanOrEqualTo(tab.events[i - 1].time));
      }
    });
  });

  group('FingeringEngine', () {
    test('asigna un dedo por traste desde la posición de la mano', () {
      const text = '''
E|--1--2--3--4--|
B|--------------|
G|--------------|
D|--------------|
A|--------------|
E|--------------|
''';
      final tab = TabParser.parse(text);
      final frames = FingeringEngine.compute(tab);

      expect(frames.length, 4);
      // En posición 1, traste N => dedo N.
      for (var i = 0; i < 4; i++) {
        expect(frames[i].handPosition, 1);
        expect(frames[i].placements.single.finger, i + 1);
      }
    });

    test('las cuerdas al aire no usan dedos', () {
      const text = '''
E|--0--|
B|-----|
G|-----|
D|-----|
A|-----|
E|-----|
''';
      final tab = TabParser.parse(text);
      final frames = FingeringEngine.compute(tab);
      expect(frames.single.placements, isEmpty);
    });

    test('mueve la mano para notas agudas y mantiene posición estable', () {
      const text = '''
E|--5--7--5--7--|
B|--------------|
G|--------------|
D|--------------|
A|--------------|
E|--------------|
''';
      final tab = TabParser.parse(text);
      final frames = FingeringEngine.compute(tab);

      // Una sola posición debería cubrir 5-7 sin saltos de mano.
      final positions = frames.map((f) => f.handPosition).toSet();
      expect(positions.length, 1);
      final p = positions.first;
      expect(p, inInclusiveRange(4, 5));

      // Los dedos asignados son alcanzables (1..4).
      for (final frame in frames) {
        for (final placement in frame.placements) {
          expect(placement.finger, inInclusiveRange(1, 4));
        }
      }
    });

    test('acordes asignan dedos distintos a trastes distintos', () {
      const text = '''
E|--0--|
B|--1--|
G|--0--|
D|--2--|
A|--3--|
E|-----|
''';
      final tab = TabParser.parse(text);
      final frames = FingeringEngine.compute(tab);
      final placements = frames.single.placements;

      // 3 notas pisadas (trastes 1, 2, 3) con dedos diferentes.
      expect(placements.length, 3);
      final fingers = placements.map((p) => p.finger).toSet();
      expect(fingers.length, 3);
    });

    test('dos cuerdas en el mismo traste usan dedos distintos (Mi mayor)', () {
      const text = '''
E|--0--|
B|--0--|
G|--1--|
D|--2--|
A|--2--|
E|--0--|
''';
      final tab = TabParser.parse(text);
      final frames = FingeringEngine.compute(tab);
      final placements = frames.single.placements;

      // Digitación estándar: índice en G1, medio en A2, anular en D2.
      expect(placements.length, 3);
      FingerPlacement at(int string) =>
          placements.firstWhere((p) => p.string == string);
      expect(at(2).finger, 1); // G, traste 1
      expect(at(4).finger, 2); // A, traste 2 (grave => dedo más bajo)
      expect(at(3).finger, 3); // D, traste 2
    });

    test('la cejilla solo aparece cuando faltan dedos (Fa mayor)', () {
      const text = '''
E|--1--|
B|--1--|
G|--2--|
D|--3--|
A|--3--|
E|--1--|
''';
      final tab = TabParser.parse(text);
      final frames = FingeringEngine.compute(tab);
      final placements = frames.single.placements;

      expect(placements.length, 6);
      // Cejilla con el índice en el traste 1 (tres cuerdas).
      final atFret1 = placements.where((p) => p.fret == 1);
      expect(atFret1.map((p) => p.finger).toSet(), {1});
      // El resto con dedos propios: medio en G2, anular en A3, meñique en D3.
      FingerPlacement at(int string) =>
          placements.firstWhere((p) => p.string == string);
      expect(at(2).finger, 2);
      expect(at(4).finger, 3);
      expect(at(3).finger, 4);
    });

    test('un dedo nunca pisa dos trastes distintos a la vez', () {
      final content =
          File('examples/tablatura_ejemplo.txt').readAsStringSync();
      final tab = TabParser.parse(content);
      final frames = FingeringEngine.compute(tab);

      for (final frame in frames) {
        final fretByFinger = <int, int>{};
        for (final p in frame.placements) {
          final previous = fretByFinger[p.finger];
          if (previous != null) {
            expect(p.fret, previous,
                reason: 'dedo ${p.finger} en trastes $previous y ${p.fret}');
          }
          fretByFinger[p.finger] = p.fret;
        }
      }
    });

    test('todo el ejemplo produce digitaciones válidas', () {
      final content =
          File('examples/tablatura_ejemplo.txt').readAsStringSync();
      final tab = TabParser.parse(content);
      final frames = FingeringEngine.compute(tab);

      expect(frames.length, tab.events.length);
      for (final frame in frames) {
        expect(frame.handPosition, greaterThanOrEqualTo(1));
        for (final p in frame.placements) {
          expect(p.finger, inInclusiveRange(1, 4));
          expect(p.fret, greaterThan(0));
        }
      }
    });
  });
}
