import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../controllers/playback_controller.dart';
import '../models/guitar_tab.dart';

/// Colores por dedo: 1 índice, 2 medio, 3 anular, 4 meñique.
const Map<int, Color> kFingerColors = {
  1: Color(0xFF2196F3),
  2: Color(0xFF4CAF50),
  3: Color(0xFFFF9800),
  4: Color(0xFF9C27B0),
};

const List<String> kFingerNames = ['índice', 'medio', 'anular', 'meñique'];

/// Duración (s) del efecto visual de cuerda vibrando tras sonar una nota.
const double kStringVibeDuration = 0.8;

/// Mástil de guitarra animado con una mano estilizada en 3D que indica
/// dónde colocar cada dedo. El mástil se desplaza suavemente siguiendo la
/// posición recomendada de la mano y los dedos se animan hacia su objetivo.
class FretboardView extends StatefulWidget {
  final PlaybackController controller;

  const FretboardView({super.key, required this.controller});

  @override
  State<FretboardView> createState() => _FretboardViewState();
}

class _FretboardViewState extends State<FretboardView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  /// Desplazamiento actual del mástil, en unidades de traste (suavizado).
  double _scrollFret = 0;

  /// Posición suavizada de cada dedo (índice 0..3 = dedos 1..4) en
  /// coordenadas lógicas: x en trastes absolutos, y en índice de cuerda
  /// (valores negativos = por encima de la 1ª cuerda, flotando).
  final List<Offset> _fingerPos = List.generate(
    4,
    (i) => Offset(0.45 + i * 0.78, -0.5),
  );

  /// Qué dedos están presionando actualmente (para dibujarlos "apoyados").
  final List<bool> _fingerDown = List.filled(4, false);

  /// Segundos transcurridos desde que cada cuerda sonó por última vez
  /// (infinito = en reposo). Alimenta el efecto de "cuerda vibrando".
  final List<double> _stringVibe = List.filled(6, double.infinity);
  int _lastEventIndex = -1;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt =
        ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastElapsed = elapsed;

    widget.controller.tick(dt);

    final frame = widget.controller.currentFingering;
    final targetScroll = math.max(0.0, frame.handPosition - 2.3);

    var changed = false;

    // Efecto de cuerda vibrando: al llegar a un evento nuevo, las cuerdas
    // que suenan arrancan su animación; luego el reloj avanza hasta apagarse.
    final eventIndex = widget.controller.currentEventIndex;
    if (eventIndex != _lastEventIndex) {
      _lastEventIndex = eventIndex;
      final event = widget.controller.currentEvent;
      if (eventIndex >= 0 && event != null) {
        for (final note in event.notes) {
          _stringVibe[note.string] = 0;
        }
        changed = true;
      }
    }
    for (var s = 0; s < 6; s++) {
      if (_stringVibe[s] < kStringVibeDuration) {
        _stringVibe[s] += dt;
        changed = true;
      }
    }

    // Suavizado exponencial hacia los objetivos.
    final scrollEase = 1 - math.exp(-dt * 5.0);
    final newScroll = _scrollFret + (targetScroll - _scrollFret) * scrollEase;
    if ((newScroll - _scrollFret).abs() > 1e-4) {
      _scrollFret = newScroll;
      changed = true;
    }

    final fingerEase = 1 - math.exp(-dt * 9.0);
    for (var f = 0; f < 4; f++) {
      final target = _fingerTarget(frame, f + 1);
      final isDown = frame.placementForFinger(f + 1) != null;
      if (isDown != _fingerDown[f]) {
        _fingerDown[f] = isDown;
        changed = true;
      }
      final next = Offset.lerp(_fingerPos[f], target, fingerEase)!;
      if ((next - _fingerPos[f]).distance > 1e-4) {
        _fingerPos[f] = next;
        changed = true;
      }
    }

    if (changed || widget.controller.isPlaying) {
      setState(() {});
    }
  }

  /// Objetivo lógico de un dedo: su nota si está colocado, o una posición
  /// de reposo flotando sobre el mástil siguiendo la posición de la mano.
  /// En una cejilla (varias cuerdas con el mismo dedo) apunta a la cuerda
  /// más grave para que el cuerpo del dedo cubra las demás.
  Offset _fingerTarget(FingeringFrame frame, int finger) {
    Offset? target;
    for (final p in frame.placements) {
      if (p.finger != finger) continue;
      if (target == null || p.string > target.dy) {
        target = Offset(p.fret - 0.5, p.string.toDouble());
      }
    }
    if (target != null) return target;
    final restX = frame.handPosition - 0.30 + (finger - 1) * 0.55;
    return Offset(restX, -0.55 + (finger - 1) * 0.06);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return CustomPaint(
      painter: _FretboardPainter(
        scrollFret: _scrollFret,
        fingerPos: List.of(_fingerPos),
        fingerDown: List.of(_fingerDown),
        fingering: controller.currentFingering,
        currentEvent: controller.currentEvent,
        upcoming: controller.upcomingEvents(3),
        stringVibe: List.of(_stringVibe),
      ),
      child: const SizedBox.expand(),
    );
  }
}

/// Geometría compartida del mástil dentro del canvas.
class _NeckGeometry {
  final Size size;
  final double scrollFret;
  late final double neckTop;
  late final double neckHeight;
  late final double stringSpacing;
  late final double fretWidth;
  static const double leftPad = 34;

  _NeckGeometry(this.size, this.scrollFret) {
    neckHeight = size.height * 0.46;
    neckTop = size.height * 0.40;
    stringSpacing = neckHeight / 6;
    fretWidth = (size.width - leftPad) / 6.2;
  }

  /// X del alambre del traste [fret] (puede ser fraccional para centros).
  double fretX(double fret) => leftPad + (fret - scrollFret) * fretWidth;

  /// X del centro del espacio donde se pisa el traste [fret].
  double noteX(int fret) => fretX(fret - 0.5);

  /// Y de la cuerda [s] (0 = E aguda arriba). Acepta valores fraccionales.
  double stringY(double s) => neckTop + (s + 0.5) * stringSpacing;
}

class _FretboardPainter extends CustomPainter {
  final double scrollFret;
  final List<Offset> fingerPos;
  final List<bool> fingerDown;
  final FingeringFrame fingering;
  final TabEvent? currentEvent;
  final List<TabEvent> upcoming;

  /// Segundos desde que cada cuerda sonó (>= [kStringVibeDuration] = quieta).
  final List<double> stringVibe;

  _FretboardPainter({
    required this.scrollFret,
    required this.fingerPos,
    required this.fingerDown,
    required this.fingering,
    required this.currentEvent,
    required this.upcoming,
    required this.stringVibe,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final g = _NeckGeometry(size, scrollFret);
    _paintNeck(canvas, size, g);
    _paintUpcoming(canvas, g);
    _paintCurrentNotes(canvas, g);
    _paintHand(canvas, size, g);
    _paintPositionLabel(canvas, size, g);
  }

  void _paintNeck(Canvas canvas, Size size, _NeckGeometry g) {
    // Madera del mástil.
    final neckRect = Rect.fromLTWH(0, g.neckTop, size.width, g.neckHeight);
    canvas.drawRect(
      neckRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF6D4C2F), Color(0xFF8B5E3C), Color(0xFF5D4027)],
        ).createShader(neckRect),
    );

    final firstFret = scrollFret.floor();
    final lastFret = (scrollFret + 7).ceil().clamp(0, 24);

    // Marcadores de posición (incrustaciones).
    const markers = {3, 5, 7, 9, 15, 17, 19, 21};
    final markerPaint = Paint()..color = const Color(0x55FFF8E1);
    for (var f = math.max(1, firstFret); f <= lastFret; f++) {
      final cx = g.noteX(f);
      if (cx < _NeckGeometry.leftPad - 4 || cx > size.width) continue;
      final cy = g.neckTop + g.neckHeight / 2;
      if (markers.contains(f)) {
        canvas.drawCircle(Offset(cx, cy), g.stringSpacing * 0.28, markerPaint);
      } else if (f == 12 || f == 24) {
        canvas.drawCircle(Offset(cx, cy - g.stringSpacing),
            g.stringSpacing * 0.28, markerPaint);
        canvas.drawCircle(Offset(cx, cy + g.stringSpacing),
            g.stringSpacing * 0.28, markerPaint);
      }
    }

    // Trastes y números de traste.
    for (var f = firstFret; f <= lastFret; f++) {
      final x = g.fretX(f.toDouble());
      if (x < _NeckGeometry.leftPad - 6 || x > size.width + 6) continue;
      final isNut = f == 0;
      canvas.drawLine(
        Offset(x, g.neckTop),
        Offset(x, g.neckTop + g.neckHeight),
        Paint()
          ..color = isNut ? const Color(0xFFEFEBE0) : const Color(0xFFB0A89B)
          ..strokeWidth = isNut ? 7 : 3,
      );
      if (f > 0) {
        _drawText(
          canvas,
          '$f',
          Offset(g.noteX(f), g.neckTop + g.neckHeight + 14),
          const TextStyle(color: Colors.white54, fontSize: 12),
        );
      }
    }

    // Cuerdas (más graves = más gruesas). Las que acaban de sonar se dibujan
    // como una onda que se desvanece: ayuda visual del momento de cada nota.
    for (var s = 0; s < 6; s++) {
      final y = g.stringY(s.toDouble());
      final elapsed = stringVibe[s];
      final paint = Paint()..strokeWidth = 1.0 + s * 0.55;
      if (elapsed >= kStringVibeDuration) {
        paint.color = const Color(0xFFD9D4C5);
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        continue;
      }
      final decay = 1 - elapsed / kStringVibeDuration;
      paint
        ..color = Color.lerp(const Color(0xFFD9D4C5), Colors.amberAccent,
            0.7 * decay)!
        ..style = PaintingStyle.stroke;
      // Onda viajera amortiguada; las graves vibran más lento y más amplio.
      final amp = g.stringSpacing * (0.16 + s * 0.015) * decay * decay;
      final omega = 2 * math.pi * (15.0 - s * 1.4);
      final k = 2 * math.pi / (g.fretWidth * 1.35);
      final wave = Path()..moveTo(0, y);
      for (var x = 8.0; x <= size.width; x += 8.0) {
        wave.lineTo(x, y + amp * math.sin(k * x - omega * elapsed));
      }
      wave.lineTo(size.width, y);
      canvas.drawPath(wave, paint);
      // Halo suave alrededor de la cuerda que vibra.
      canvas.drawPath(
        wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1.0 + s * 0.55) + 4
          ..color = Colors.amberAccent.withValues(alpha: 0.18 * decay)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }

    // Etiquetas de cuerdas.
    const names = ['e', 'B', 'G', 'D', 'A', 'E'];
    for (var s = 0; s < 6; s++) {
      _drawText(
        canvas,
        names[s],
        Offset(12, g.stringY(s.toDouble())),
        const TextStyle(
            color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
      );
    }
  }

  void _paintUpcoming(Canvas canvas, _NeckGeometry g) {
    for (var i = 0; i < upcoming.length; i++) {
      final opacity = 0.30 - i * 0.09;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: opacity.clamp(0.05, 1.0));
      for (final note in upcoming[i].notes) {
        final x = note.fret == 0
            ? _NeckGeometry.leftPad * 0.55
            : g.noteX(note.fret);
        canvas.drawCircle(
          Offset(x, g.stringY(note.string.toDouble())),
          g.stringSpacing * 0.30,
          paint,
        );
      }
    }
  }

  void _paintCurrentNotes(Canvas canvas, _NeckGeometry g) {
    final event = currentEvent;
    if (event == null) return;

    for (final note in event.notes) {
      final y = g.stringY(note.string.toDouble());
      if (note.fret == 0) {
        // Cuerda al aire: anillo junto a la cejuela.
        final c = Offset(_NeckGeometry.leftPad * 0.55, y);
        canvas.drawCircle(
          c,
          g.stringSpacing * 0.32,
          Paint()..color = const Color(0xFF26A69A),
        );
        _drawText(canvas, '0', c,
            const TextStyle(color: Colors.white, fontSize: 12));
      } else {
        // Aro de objetivo bajo el dedo.
        final c = Offset(g.noteX(note.fret), y);
        canvas.drawCircle(
          c,
          g.stringSpacing * 0.42,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Colors.amberAccent.withValues(alpha: 0.9),
        );
      }
    }
  }

  // ---------------------------------------------------------------------
  // Mano estilizada con volumen: dorso con nudillos, dedos ahusados con
  // uña coloreada (guía pedagógica) y pulgar asomando tras el mástil.
  // Se dibuja de forma procedural porque ningún modelo 3D pre-animado
  // permite llevar cada dedo a una cuerda/traste arbitraria.
  // ---------------------------------------------------------------------

  static const _skin = Color(0xFFE8B28E);
  static const _skinLight = Color(0xFFF6D4BC);
  static const _skinDark = Color(0xFFC98F66);
  static const _skinEdge = Color(0xFFA9764F);

  void _paintHand(Canvas canvas, Size size, _NeckGeometry g) {
    // Ancla de la mano: sigue el promedio de los dedos.
    var avgX = 0.0;
    var avgS = 0.0;
    for (final p in fingerPos) {
      avgX += p.dx;
      avgS += p.dy;
    }
    avgX /= fingerPos.length;
    avgS /= fingerPos.length;

    final ks = g.fretWidth * 0.50; // separación entre nudillos
    final palmCx = g.fretX(avgX + 0.30);
    // Nudillos altos para que los dedos en reposo queden a la vista;
    // la palma desciende cuando los dedos alcanzan cuerdas graves.
    final knuckleY = g.stringY(-2.2 + math.max(0.0, avgS) * 0.45);
    // Proporción de dorso real (~más alto que ancho entre nudillos).
    final palmH = ks * 2.1;

    // Nudillos: índice y meñique ligeramente más bajos (arco natural).
    final knuckles = List<Offset>.generate(4, (i) {
      final drop = (i == 0 || i == 3) ? g.stringSpacing * 0.12 : 0.0;
      return Offset(palmCx + (i - 1.5) * ks, knuckleY + drop);
    });

    _paintThumb(canvas, g, palmCx, ks);

    final palm = _palmPath(knuckles, ks, palmH);

    // Sombra de la mano proyectada sobre el diapasón.
    canvas.drawPath(
      palm.shift(const Offset(8, 10)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // Dedos primero: emergen por debajo de la línea de nudillos.
    for (var f = 0; f < 4; f++) {
      _paintFinger(canvas, g, f, knuckles[f]);
    }

    // Dorso de la mano con luz desde arriba a la izquierda.
    final palmBounds = palm.getBounds();
    canvas.drawPath(
      palm,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_skinLight, _skin, _skinDark],
          stops: [0.0, 0.55, 1.0],
        ).createShader(palmBounds),
    );
    canvas.drawPath(
      palm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = _skinEdge.withValues(alpha: 0.65),
    );

    // Sombreado suave de los nudillos.
    final knucklePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..color = _skinDark.withValues(alpha: 0.55);
    for (final k in knuckles) {
      canvas.drawArc(
        Rect.fromCenter(
          center: k.translate(0, -ks * 0.10),
          width: ks * 0.58,
          height: ks * 0.36,
        ),
        0.15 * math.pi,
        0.70 * math.pi,
        false,
        knucklePaint,
      );
    }

    // Antebrazo: sale de la muñeca inclinado hacia la cejuela y se
    // desvanece hacia el borde superior del lienzo.
    final wristTop = knuckleY - palmH;
    final wristL = Offset(knuckles[0].dx - ks * 0.95, wristTop);
    final wristR = Offset(knuckles[2].dx + ks * 0.25, wristTop);
    final armLen = palmH * 1.3;
    final armShift = ks * 0.8; // el brazo se aleja hacia la izquierda
    final forearm = Path()
      ..moveTo(wristL.dx, wristL.dy + 2)
      ..lineTo(wristR.dx, wristR.dy + 2)
      ..lineTo(wristR.dx - armShift, wristTop - armLen)
      ..lineTo(wristL.dx - armShift, wristTop - armLen)
      ..close();
    canvas.drawPath(
      forearm,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(palmCx, wristTop),
          Offset(palmCx - armShift, wristTop - armLen),
          [_skin, _skin.withValues(alpha: 0.0)],
        ),
    );
  }

  /// Contorno del dorso de la mano: lados curvos, muñeca inclinada hacia
  /// la cejuela y línea inferior con el relieve de los 4 nudillos.
  Path _palmPath(List<Offset> k, double ks, double palmH) {
    final leftX = k[0].dx - ks * 0.62;
    final rightX = k[3].dx + ks * 0.62;
    final topY = k[1].dy - palmH;
    final wristL = Offset(k[0].dx - ks * 0.95, topY);
    final wristR = Offset(k[2].dx + ks * 0.25, topY);

    final p = Path()..moveTo(leftX, k[0].dy);
    // Lado del índice (sube hacia la muñeca, ligeramente cóncavo).
    p.cubicTo(
      leftX - ks * 0.18, k[0].dy - palmH * 0.45,
      wristL.dx - ks * 0.10, topY + palmH * 0.30,
      wristL.dx, wristL.dy,
    );
    // Muñeca.
    p.quadraticBezierTo(
      (wristL.dx + wristR.dx) / 2, topY - ks * 0.20,
      wristR.dx, wristR.dy,
    );
    // Lado del meñique (borde cubital, con bulto carnoso).
    p.cubicTo(
      rightX + ks * 0.50, topY + palmH * 0.35,
      rightX + ks * 0.32, k[3].dy - palmH * 0.30,
      rightX, k[3].dy,
    );
    // Línea de nudillos de derecha a izquierda, con un montículo por dedo.
    for (var i = 3; i >= 0; i--) {
      final endX = i == 0 ? leftX : (k[i].dx + k[i - 1].dx) / 2;
      final endY = i == 0 ? k[0].dy : (k[i].dy + k[i - 1].dy) / 2;
      p.quadraticBezierTo(k[i].dx, k[i].dy + ks * 0.30, endX, endY);
    }
    p.close();
    return p;
  }

  /// Pulgar: solo asoma su punta por debajo del mástil (presiona detrás),
  /// alineado verticalmente con la palma.
  void _paintThumb(Canvas canvas, _NeckGeometry g, double palmCx, double ks) {
    final neckBottom = g.neckTop + g.neckHeight;
    final base =
        Offset(palmCx - ks * 0.75, neckBottom + g.stringSpacing * 1.15);
    final tip = Offset(palmCx - ks * 0.40, neckBottom - g.stringSpacing * 0.05);
    final control = Offset(
      base.dx + (tip.dx - base.dx) * 0.35,
      base.dy + (tip.dy - base.dy) * 0.60,
    );

    final pts = _quadPoints(base, control, tip, 10);
    final unit = math.min(g.stringSpacing * 1.05, g.fretWidth * 0.34);
    final w0 = unit * 1.15;
    final w1 = unit * 0.92;
    final body = _taperedPath(pts, w0, w1);

    canvas.drawPath(
      body.shift(const Offset(4, 5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    // Más oscuro: queda en la sombra del mástil.
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          base,
          tip,
          [_skinDark, _skin],
        ),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _skinEdge.withValues(alpha: 0.55),
    );
    // Uña del pulgar.
    _paintNail(canvas, pts, w1, _skinLight.withValues(alpha: 0.95), null);
  }

  void _paintFinger(Canvas canvas, _NeckGeometry g, int index, Offset base) {
    final finger = index + 1;
    final isDown = fingerDown[index];
    final tip = Offset(
      g.fretX(fingerPos[index].dx),
      g.stringY(fingerPos[index].dy),
    );

    // Curvatura: el dedo se arquea hacia el mástil; más curvo si presiona.
    final bend = isDown ? 0.52 : 0.34;
    final control = Offset(
      base.dx + (tip.dx - base.dx) * 0.42 - g.fretWidth * 0.10,
      base.dy + (tip.dy - base.dy) * bend,
    );
    final pts = _quadPoints(base, control, tip, 14);

    // Ancho por dedo (el medio es el más ancho, el meñique el más fino),
    // ahusado hacia la punta. Escala con el traste, no con las cuerdas:
    // el diagrama es mucho más ancho que alto y los dedos quedaban finos.
    const baseWidths = [0.95, 1.0, 0.95, 0.78];
    final unit = math.min(g.stringSpacing * 1.05, g.fretWidth * 0.34);
    final w0 = unit * baseWidths[index];
    final w1 = w0 * 0.72;
    final body = _taperedPath(pts, w0, w1);

    // Sombra sobre la madera.
    canvas.drawPath(
      body.shift(const Offset(5, 7)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // Cuerpo: gradiente a lo largo del dedo + contorno fino.
    canvas.drawPath(
      body,
      Paint()..shader = ui.Gradient.linear(base, tip, [_skin, _skinLight]),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _skinEdge.withValues(alpha: 0.55),
    );

    // Brillo longitudinal (luz desde arriba a la izquierda).
    final highlight = Path()
      ..moveTo(pts[1].dx - w0 * 0.14, pts[1].dy - w0 * 0.10);
    for (var i = 2; i < pts.length - 1; i++) {
      highlight.lineTo(pts[i].dx - w0 * 0.14, pts[i].dy - w0 * 0.10);
    }
    canvas.drawPath(
      highlight,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w0 * 0.18
        ..color = _skinLight.withValues(alpha: 0.55),
    );

    // Pliegues de las articulaciones.
    final creasePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = _skinDark.withValues(alpha: 0.5);
    for (final t in const [0.42, 0.70]) {
      final i = (t * 14).round();
      final p = pts[i];
      var d = pts[i + 1] - pts[i - 1];
      final len = d.distance == 0 ? 1.0 : d.distance;
      d = d / len;
      final n = Offset(-d.dy, d.dx);
      final w = (w0 + (w1 - w0) * t) * 0.34;
      final c1 = p + n * w;
      final c2 = p - n * w;
      canvas.drawPath(
        Path()
          ..moveTo(c1.dx, c1.dy)
          ..quadraticBezierTo(
              p.dx + d.dx * w * 0.8, p.dy + d.dy * w * 0.8, c2.dx, c2.dy),
        creasePaint,
      );
    }

    // Resplandor cuando el dedo presiona.
    final tipColor = kFingerColors[finger]!;
    if (isDown) {
      canvas.drawCircle(
        tip,
        w1 * 0.95,
        Paint()
          ..color = tipColor.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }

    // Uña coloreada según el dedo (guía) con su número.
    _paintNail(canvas, pts, w1, tipColor, '$finger');
  }

  /// Puntos muestreados de una curva cuadrática de Bézier.
  List<Offset> _quadPoints(Offset a, Offset c, Offset b, int n) {
    return List<Offset>.generate(n + 1, (i) {
      final t = i / n;
      final u = 1 - t;
      return a * (u * u) + c * (2 * u * t) + b * (t * t);
    });
  }

  /// Polígono cerrado que sigue [pts] con ancho que se ahúsa de [w0] a [w1]
  /// y punta redondeada.
  Path _taperedPath(List<Offset> pts, double w0, double w1) {
    final n = pts.length - 1;
    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i <= n; i++) {
      var d = pts[i == n ? n : i + 1] - pts[i == 0 ? 0 : i - 1];
      final len = d.distance == 0 ? 1.0 : d.distance;
      d = d / len;
      final normal = Offset(-d.dy, d.dx);
      final w = (w0 + (w1 - w0) * (i / n)) / 2;
      left.add(pts[i] + normal * w);
      right.add(pts[i] - normal * w);
    }
    var dirEnd = pts[n] - pts[n - 1];
    final endLen = dirEnd.distance == 0 ? 1.0 : dirEnd.distance;
    dirEnd = dirEnd / endLen;
    final tipExt = pts[n] + dirEnd * (w1 * 0.62);

    final path = Path()..moveTo(left.first.dx, left.first.dy);
    for (final p in left.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    // Punta redondeada.
    path.quadraticBezierTo(tipExt.dx, tipExt.dy, right.last.dx, right.last.dy);
    for (final p in right.reversed.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    return path;
  }

  /// Uña en la punta de un dedo, orientada según la dirección final de la
  /// curva. Si [label] no es nulo se dibuja el número del dedo encima.
  void _paintNail(
      Canvas canvas, List<Offset> pts, double w, Color color, String? label) {
    final tip = pts.last;
    var dir = pts.last - pts[pts.length - 2];
    final len = dir.distance == 0 ? 1.0 : dir.distance;
    dir = dir / len;
    final center = tip - dir * (w * 0.18);
    final angle = math.atan2(dir.dy, dir.dx) + math.pi / 2;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final nailRect = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.68,
      height: w * 0.92,
    );
    canvas.drawOval(
      nailRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: [
            Color.lerp(color, Colors.white, 0.40)!,
            color,
            Color.lerp(color, Colors.black, 0.18)!,
          ],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(nailRect),
    );
    canvas.drawOval(
      nailRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.5),
    );
    canvas.restore();

    if (label != null) {
      _drawText(
        canvas,
        label,
        center,
        TextStyle(
          color: Colors.white,
          fontSize: w * 0.62,
          fontWeight: FontWeight.bold,
        ),
      );
    }
  }

  void _paintPositionLabel(Canvas canvas, Size size, _NeckGeometry g) {
    _drawText(
      canvas,
      'Posición: traste ${fingering.handPosition}',
      Offset(size.width / 2, 16),
      const TextStyle(
        color: Colors.white70,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  void _drawText(Canvas canvas, String text, Offset center, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _FretboardPainter old) => true;
}
