# Guitar Hands

App Flutter para aprendices de guitarra: visualiza tablaturas animadas sobre un
mástil que se desplaza suavemente, con una **mano 3D estilizada** que indica en
cada momento dónde colocar los dedos siguiendo la **digitación recomendada**
(heurística "un dedo por traste" con mínima distancia de desplazamiento de la
mano, para ganar fluidez).

## Funcionalidades

1. **Importar tablaturas** desde archivos de texto (`.txt` / `.tab`) en formato
   ASCII estándar (líneas `E|---0---`). Hay un ejemplo en [examples/](examples/).
2. **Mástil animado**: el diapasón se desplaza con suavidad siguiendo la
   posición de la mano; las notas actuales se resaltan y las próximas se
   previsualizan. Una tira inferior muestra la tablatura "fluyendo" hacia la
   línea de tiempo actual.
3. **Velocidad configurable** de 0.25x a 2x con el deslizador del reproductor.
4. **Mano animada** dibujada con volumen 3D (sombras, gradientes y perspectiva)
   cuyos dedos se mueven a la cuerda y traste correctos. Cada dedo tiene un
   color: 1 índice (azul), 2 medio (verde), 3 anular (naranja), 4 meñique
   (morado); las cuerdas al aire se marcan en verde azulado.
5. **Digitación recomendada**: el motor calcula la posición de mano más
   efectiva por evento, manteniéndola estable (histéresis + lookahead) para
   minimizar saltos.
6. **Librería interna**: las tablaturas importadas se guardan en el dispositivo;
   se pueden renombrar y eliminar. Al primer arranque se precarga el ejemplo.
7. **Gestos faciales** (opcional, activable con el icono de la cara en el
   reproductor; solo Android/iOS con cámara frontal, vía ML Kit):
   - Ambos ojos cerrados (½ s): pausar / reanudar.
   - Guiño con el ojo izquierdo: retroceder un compás.
   - Guiño con el ojo derecho: avanzar.

   Se eligieron guiños y parpadeo sostenido porque son los gestos con mejor
   fiabilidad en las probabilidades de apertura de ojos que entrega ML Kit.

## Estructura

| Ruta | Responsabilidad |
| --- | --- |
| `lib/models/guitar_tab.dart` | Modelos: notas, eventos, digitación, librería |
| `lib/services/tab_parser.dart` | Parser tolerante de tablaturas ASCII |
| `lib/services/fingering_engine.dart` | Cálculo de digitación y posición de mano |
| `lib/services/library_service.dart` | Librería interna persistente |
| `lib/services/face_gesture_service.dart` | Gestos faciales con cámara + ML Kit |
| `lib/controllers/playback_controller.dart` | Reproducción, velocidad, navegación |
| `lib/widgets/fretboard_view.dart` | Mástil animado + mano 3D (CustomPainter) |
| `lib/widgets/note_river.dart` | Tira de notas sincronizada |
| `lib/screens/` | Pantallas de librería y reproductor |

## Ejecutar

```bash
flutter pub get
flutter run            # Android/iOS (gestos faciales disponibles)
flutter run -d windows # Escritorio (gestos faciales desactivados)
```

## Tests

```bash
flutter test
```

Cubren el parser (incluido el archivo de ejemplo completo) y el motor de
digitación.
