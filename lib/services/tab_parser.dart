import '../models/guitar_tab.dart';

/// Parser tolerante de tablaturas ASCII de guitarra.
///
/// Reconoce bloques de 6 líneas consecutivas con forma `E|---0---...`
/// (de arriba hacia abajo: e B G D A E). Extrae números de traste por
/// columna y agrupa en eventos las notas que coinciden en la misma columna.
/// Las decoraciones que no entiende (ligaduras, armónicos, repeticiones)
/// se ignoran sin romper el parseo.
class TabParser {
  /// Pasos musicales por columna de texto. En la mayoría de tablaturas
  /// una corchea ocupa ~3 columnas; esto preserva el ritmo relativo.
  static const double timePerColumn = 1.0 / 3.0;

  /// Separación (en pasos) entre bloques de tablatura consecutivos.
  static const double blockGap = 1.0;

  static final RegExp _stringLine = RegExp(r'^\s*[eEbBgGdDaA]?\|');
  static final RegExp _fretNumber = RegExp(r'\d{1,2}');

  static GuitarTab parse(String text, {String? fallbackTitle}) {
    final lines = text.split(RegExp(r'\r?\n'));

    final title = _extractTitle(lines) ?? fallbackTitle ?? 'Sin título';
    final events = <TabEvent>[];
    double timeOffset = 0;

    var i = 0;
    while (i < lines.length) {
      if (_stringLine.hasMatch(lines[i])) {
        // Reunir líneas de cuerda consecutivas.
        final block = <String>[];
        while (i < lines.length && _stringLine.hasMatch(lines[i])) {
          block.add(lines[i]);
          i++;
        }
        // Solo bloques completos de 6 cuerdas son tablatura real;
        // fragmentos sueltos (marcas de repetición, etc.) se descartan.
        if (block.length == 6) {
          final blockEvents = _parseBlock(block, timeOffset);
          if (blockEvents.isNotEmpty) {
            events.addAll(blockEvents);
            timeOffset = blockEvents.last.time + blockGap;
          }
        }
      } else {
        i++;
      }
    }

    events.sort((a, b) => a.time.compareTo(b.time));
    return GuitarTab(title: title, events: events);
  }

  /// El título es la primera línea no vacía antes del primer bloque de tab,
  /// siempre que no parezca una línea de duraciones (E E Q H...).
  static String? _extractTitle(List<String> lines) {
    for (final line in lines) {
      if (_stringLine.hasMatch(line)) return null;
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final isDurationRow =
          RegExp(r'^[EQHWS.\s()|]+$').hasMatch(trimmed) && trimmed.length > 1;
      if (isDurationRow) continue;
      return trimmed;
    }
    return null;
  }

  static List<TabEvent> _parseBlock(List<String> block, double timeOffset) {
    // Alinear todas las cuerdas a partir del primer '|'.
    // notesByColumn: columna -> notas que arrancan en esa columna.
    final notesByColumn = <int, List<TabNote>>{};
    var firstColumn = -1;

    for (var stringIndex = 0; stringIndex < 6; stringIndex++) {
      final line = block[stringIndex];
      final barIndex = line.indexOf('|');
      if (barIndex < 0) continue;
      final content = line.substring(barIndex + 1);

      for (final match in _fretNumber.allMatches(content)) {
        final fret = int.parse(match.group(0)!);
        if (fret > 24) continue;
        // Ignorar números que son anotaciones de repetición tipo "x2".
        final before = match.start > 0 ? content[match.start - 1] : '';
        if (before == 'x' || before == 'X') continue;

        final column = match.start;
        notesByColumn.putIfAbsent(column, () => []).add(
              TabNote(string: stringIndex, fret: fret),
            );
        if (firstColumn < 0 || column < firstColumn) firstColumn = column;
      }
    }

    if (notesByColumn.isEmpty) return [];

    // Agrupar columnas casi iguales (tolerancia 1) en un mismo evento:
    // en tablaturas reales un acorde puede estar desalineado por un carácter.
    final columns = notesByColumn.keys.toList()..sort();
    final events = <TabEvent>[];
    var groupStart = columns.first;
    var groupNotes = <TabNote>[...notesByColumn[columns.first]!];

    for (var c = 1; c < columns.length; c++) {
      final col = columns[c];
      if (col - groupStart <= 1) {
        groupNotes.addAll(notesByColumn[col]!);
      } else {
        events.add(_buildEvent(groupStart, firstColumn, timeOffset, groupNotes));
        groupStart = col;
        groupNotes = [...notesByColumn[col]!];
      }
    }
    events.add(_buildEvent(groupStart, firstColumn, timeOffset, groupNotes));
    return events;
  }

  static TabEvent _buildEvent(
      int column, int firstColumn, double timeOffset, List<TabNote> notes) {
    // Si dos números cayeron en la misma cuerda y columna (raro), conservar uno.
    final byString = <int, TabNote>{};
    for (final n in notes) {
      byString[n.string] = n;
    }
    final unique = byString.values.toList()
      ..sort((a, b) => a.string.compareTo(b.string));
    return TabEvent(
      time: timeOffset + (column - firstColumn) * timePerColumn,
      notes: unique,
    );
  }
}
