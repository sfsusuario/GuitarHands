/// Modelos de datos para tablaturas de guitarra.
library;

/// Una nota individual: cuerda + traste.
/// `string`: 0 = E aguda (1ª cuerda) ... 5 = E grave (6ª cuerda).
/// `fret`: 0 = cuerda al aire.
class TabNote {
  final int string;
  final int fret;

  const TabNote({required this.string, required this.fret});

  @override
  String toString() => 'TabNote(s:$string f:$fret)';

  @override
  bool operator ==(Object other) =>
      other is TabNote && other.string == string && other.fret == fret;

  @override
  int get hashCode => Object.hash(string, fret);
}

/// Un instante de la tablatura: una o varias notas que suenan a la vez.
/// `time` está en "pasos" musicales (proporcional a las columnas del texto).
class TabEvent {
  final double time;
  final List<TabNote> notes;

  const TabEvent({required this.time, required this.notes});

  int get minFrettedFret {
    final fretted = notes.where((n) => n.fret > 0);
    if (fretted.isEmpty) return 0;
    return fretted.map((n) => n.fret).reduce((a, b) => a < b ? a : b);
  }

  int get maxFret {
    if (notes.isEmpty) return 0;
    return notes.map((n) => n.fret).reduce((a, b) => a > b ? a : b);
  }

  bool get hasFrettedNotes => notes.any((n) => n.fret > 0);
}

/// Tablatura completa ya parseada.
class GuitarTab {
  final String title;
  final List<TabEvent> events;

  const GuitarTab({required this.title, required this.events});

  double get duration => events.isEmpty ? 0 : events.last.time + 1.0;

  bool get isEmpty => events.isEmpty;
}

/// Colocación de un dedo: qué dedo, en qué cuerda y traste.
/// `finger`: 1 = índice, 2 = medio, 3 = anular, 4 = meñique.
class FingerPlacement {
  final int finger;
  final int string;
  final int fret;

  const FingerPlacement({
    required this.finger,
    required this.string,
    required this.fret,
  });

  @override
  String toString() => 'Finger($finger en c:$string t:$fret)';
}

/// Posición completa de la mano para un evento:
/// posición (traste donde se ancla el índice) + dedos colocados.
class FingeringFrame {
  /// Traste base de la mano (donde cae el dedo índice). Mínimo 1.
  final int handPosition;
  final List<FingerPlacement> placements;

  const FingeringFrame({
    required this.handPosition,
    required this.placements,
  });

  FingerPlacement? placementForFinger(int finger) {
    for (final p in placements) {
      if (p.finger == finger) return p;
    }
    return null;
  }

  static const rest = FingeringFrame(handPosition: 1, placements: []);
}

/// Entrada de la librería interna de tablaturas.
class TabLibraryEntry {
  final String id;
  final String title;
  final String fileName;
  final DateTime addedAt;

  const TabLibraryEntry({
    required this.id,
    required this.title,
    required this.fileName,
    required this.addedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'fileName': fileName,
        'addedAt': addedAt.toIso8601String(),
      };

  factory TabLibraryEntry.fromJson(Map<String, dynamic> json) =>
      TabLibraryEntry(
        id: json['id'] as String,
        title: json['title'] as String,
        fileName: json['fileName'] as String,
        addedAt: DateTime.tryParse(json['addedAt'] as String? ?? '') ??
            DateTime.now(),
      );

  TabLibraryEntry copyWith({String? title}) => TabLibraryEntry(
        id: id,
        title: title ?? this.title,
        fileName: fileName,
        addedAt: addedAt,
      );
}
