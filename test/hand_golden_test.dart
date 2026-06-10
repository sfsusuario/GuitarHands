import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_hands/controllers/playback_controller.dart';
import 'package:guitar_hands/services/tab_parser.dart';
import 'package:guitar_hands/widgets/fretboard_view.dart';

/// Golden de inspección visual del mástil + mano.
/// Regenerar con: flutter test --update-goldens test/hand_golden_test.dart
void main() {
  testWidgets('mano sobre un acorde en posición 5', (tester) async {
    const tabText = '''
Prueba

E|--5--------|
B|-----6-----|
G|--------7--|
D|--5--6--7--|
A|-----------|
E|-----------|
''';
    final controller = PlaybackController()
      ..loadTab(TabParser.parse(tabText));
    // Situarse en el primer acorde (trastes 5 y 6 sonando).
    controller.seekToProgress(0.45);

    await tester.binding.setSurfaceSize(const Size(900, 520));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ColoredBox(
          color: const Color(0xFF11141B),
          child: FretboardView(controller: controller),
        ),
      ),
    );
    // Dejar que los dedos lleguen a su objetivo (suavizado exponencial).
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    await expectLater(
      find.byType(FretboardView),
      matchesGoldenFile('goldens/hand_chord.png'),
    );
    controller.dispose();
  });

  testWidgets('mano en reposo con cuerdas al aire', (tester) async {
    const tabText = '''
Prueba

E|--0--------|
B|-----0-----|
G|-----------|
D|-----------|
A|-----------|
E|-----------|
''';
    final controller = PlaybackController()
      ..loadTab(TabParser.parse(tabText));

    await tester.binding.setSurfaceSize(const Size(900, 520));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ColoredBox(
          color: const Color(0xFF11141B),
          child: FretboardView(controller: controller),
        ),
      ),
    );
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    await expectLater(
      find.byType(FretboardView),
      matchesGoldenFile('goldens/hand_rest.png'),
    );
    controller.dispose();
  });
}
