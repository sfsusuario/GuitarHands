import 'package:flutter/material.dart';

import '../controllers/playback_controller.dart';
import 'fretboard_view.dart' show kFingerColors;

/// Tira inferior con la tablatura "fluyendo": las notas avanzan hacia la
/// línea de "ahora" sincronizadas con la reproducción.
class NoteRiver extends StatelessWidget {
  final PlaybackController controller;

  const NoteRiver({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => CustomPaint(
        painter: _NoteRiverPainter(controller),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _NoteRiverPainter extends CustomPainter {
  final PlaybackController controller;

  static const double pxPerStep = 30;

  _NoteRiverPainter(this.controller);

  @override
  void paint(Canvas canvas, Size size) {
    final nowX = size.width * 0.18;
    final time = controller.time;
    final events = controller.tab.events;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF161A22),
    );

    // Líneas de las 6 cuerdas.
    double stringY(int s) => size.height * (0.14 + s * 0.145);
    final linePaint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (var s = 0; s < 6; s++) {
      canvas.drawLine(
          Offset(0, stringY(s)), Offset(size.width, stringY(s)), linePaint);
    }

    // Línea de "ahora".
    canvas.drawLine(
      Offset(nowX, 4),
      Offset(nowX, size.height - 4),
      Paint()
        ..color = Colors.amberAccent
        ..strokeWidth = 2,
    );

    final currentIndex = controller.currentEventIndex;
    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      final x = nowX + (event.time - time) * pxPerStep;
      if (x < -30 || x > size.width + 30) continue;

      final isCurrent = i == currentIndex;
      final isPast = event.time < time && !isCurrent;
      final fingering = controller.fingeringAt(i);

      for (final note in event.notes) {
        Color color;
        if (isPast) {
          color = Colors.white24;
        } else if (note.fret == 0) {
          color = const Color(0xFF26A69A);
        } else {
          int? finger;
          if (fingering != null) {
            for (final p in fingering.placements) {
              if (p.string == note.string && p.fret == note.fret) {
                finger = p.finger;
                break;
              }
            }
          }
          color = kFingerColors[finger] ?? Colors.white60;
        }

        final center = Offset(x, stringY(note.string));
        final radius = isCurrent ? 9.0 : 7.0;
        canvas.drawCircle(center, radius, Paint()..color = color);
        if (isCurrent) {
          canvas.drawCircle(
            center,
            radius + 2.5,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Colors.amberAccent,
          );
        }
        _drawText(
          canvas,
          '${note.fret}',
          center,
          TextStyle(
            color: isPast ? Colors.white38 : Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.bold,
          ),
        );
      }
    }
  }

  void _drawText(Canvas canvas, String text, Offset center, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _NoteRiverPainter old) => true;
}
