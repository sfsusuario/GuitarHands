import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_hands/controllers/playback_controller.dart';
import 'package:guitar_hands/models/guitar_tab.dart';

GuitarTab _tab() => const GuitarTab(title: 't', events: [
      TabEvent(time: 0, notes: [TabNote(string: 0, fret: 1)]),
      TabEvent(time: 1, notes: [TabNote(string: 1, fret: 2)]),
      TabEvent(time: 2, notes: [TabNote(string: 2, fret: 3)]),
    ]);

void main() {
  group('PlaybackController.onEventStart', () {
    test('se dispara una vez por evento durante la reproducción', () {
      final controller = PlaybackController()..loadTab(_tab());
      final fired = <double>[];
      controller.onEventStart = (e) => fired.add(e.time);

      controller.play();
      // Avanzar hasta pasar los 3 eventos (3 pasos/s a velocidad 1x).
      for (var i = 0; i < 40; i++) {
        controller.tick(0.05);
      }

      expect(fired, [0, 1, 2]);
    });

    test('los saltos de nota disparan, arrastrar la barra no', () {
      final controller = PlaybackController()..loadTab(_tab());
      final fired = <double>[];
      controller.onEventStart = (e) => fired.add(e.time);

      controller.seekToProgress(0.99);
      expect(fired, isEmpty);

      controller.stepBack();
      expect(fired, [1]);

      controller.stepForward();
      expect(fired, [1, 2]);
    });

    test('reiniciar permite volver a oír el primer evento', () {
      final controller = PlaybackController()..loadTab(_tab());
      final fired = <double>[];
      controller.onEventStart = (e) => fired.add(e.time);

      controller.play();
      controller.tick(0.05);
      expect(fired, [0]);

      controller.restart();
      controller.play();
      controller.tick(0.05);
      expect(fired, [0, 0]);
    });
  });
}
