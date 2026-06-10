import 'dart:async';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

/// Comandos que se pueden disparar con gestos faciales.
enum FaceCommand {
  /// Ambos ojos cerrados ~medio segundo: pausar / reanudar.
  togglePlay,

  /// Guiño con el ojo izquierdo: retroceder un compás.
  rewind,

  /// Guiño con el ojo derecho: avanzar.
  forward,
}

/// Reconocimiento de gestos faciales con la cámara frontal y ML Kit.
///
/// Gestos elegidos por su fiabilidad con las probabilidades de ojo
/// abierto/cerrado que entrega ML Kit (los guiños y el parpadeo sostenido
/// son los gestos con mejor relación señal/ruido, a diferencia de cejas o
/// muecas que ML Kit no clasifica directamente):
///  - Ambos ojos cerrados >= 500 ms  -> pausa/reanudar.
///  - Guiño izquierdo sostenido      -> retroceder.
///  - Guiño derecho sostenido        -> avanzar.
///
/// Solo disponible en Android/iOS; en escritorio [isSupported] es false y
/// la interfaz lo comunica.
class FaceGestureService extends ChangeNotifier {
  static const _closedThreshold = 0.25;
  static const _openThreshold = 0.65;
  static const _blinkHold = Duration(milliseconds: 500);
  static const _winkHold = Duration(milliseconds: 350);
  static const _cooldown = Duration(milliseconds: 1200);

  final _commands = StreamController<FaceCommand>.broadcast();
  Stream<FaceCommand> get commands => _commands.stream;

  CameraController? _camera;
  FaceDetector? _detector;
  bool _running = false;
  bool _busy = false;
  String? _error;

  DateTime? _bothClosedSince;
  DateTime? _leftWinkSince;
  DateTime? _rightWinkSince;
  DateTime _lastCommandAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  bool get isRunning => _running;
  String? get error => _error;

  Future<bool> start() async {
    if (!isSupported || _running) return _running;
    _error = null;
    try {
      final cameras = await availableCameras();
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      _camera = CameraController(
        front,
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await _camera!.initialize();

      _detector = FaceDetector(
        options: FaceDetectorOptions(
          enableClassification: true,
          performanceMode: FaceDetectorMode.fast,
        ),
      );

      await _camera!.startImageStream(_onImage);
      _running = true;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'No se pudo iniciar la cámara: $e';
      await stop();
      notifyListeners();
      return false;
    }
  }

  Future<void> stop() async {
    _running = false;
    try {
      if (_camera?.value.isStreamingImages ?? false) {
        await _camera?.stopImageStream();
      }
    } catch (_) {}
    await _camera?.dispose();
    _camera = null;
    await _detector?.close();
    _detector = null;
    _bothClosedSince = null;
    _leftWinkSince = null;
    _rightWinkSince = null;
    notifyListeners();
  }

  Future<void> _onImage(CameraImage image) async {
    if (_busy || !_running || _detector == null || _camera == null) return;
    _busy = true;
    try {
      final input = _toInputImage(image, _camera!.description);
      if (input == null) return;
      final faces = await _detector!.processImage(input);
      if (faces.isEmpty) {
        _bothClosedSince = null;
        _leftWinkSince = null;
        _rightWinkSince = null;
        return;
      }
      _evaluate(faces.first);
    } catch (_) {
      // Frame inválido: ignorar y seguir con el siguiente.
    } finally {
      _busy = false;
    }
  }

  void _evaluate(Face face) {
    final left = face.leftEyeOpenProbability;
    final right = face.rightEyeOpenProbability;
    if (left == null || right == null) return;

    final now = DateTime.now();
    if (now.difference(_lastCommandAt) < _cooldown) return;

    final leftClosed = left < _closedThreshold;
    final rightClosed = right < _closedThreshold;
    final leftOpen = left > _openThreshold;
    final rightOpen = right > _openThreshold;

    // Ambos cerrados -> pausa/reanudar.
    if (leftClosed && rightClosed) {
      _leftWinkSince = null;
      _rightWinkSince = null;
      _bothClosedSince ??= now;
      if (now.difference(_bothClosedSince!) >= _blinkHold) {
        _fire(FaceCommand.togglePlay, now);
      }
      return;
    }
    _bothClosedSince = null;

    // Guiño izquierdo (ojo izquierdo cerrado, derecho abierto).
    if (leftClosed && rightOpen) {
      _rightWinkSince = null;
      _leftWinkSince ??= now;
      if (now.difference(_leftWinkSince!) >= _winkHold) {
        _fire(FaceCommand.rewind, now);
      }
      return;
    }
    _leftWinkSince = null;

    // Guiño derecho.
    if (rightClosed && leftOpen) {
      _rightWinkSince ??= now;
      if (now.difference(_rightWinkSince!) >= _winkHold) {
        _fire(FaceCommand.forward, now);
      }
      return;
    }
    _rightWinkSince = null;
  }

  void _fire(FaceCommand command, DateTime now) {
    _lastCommandAt = now;
    _bothClosedSince = null;
    _leftWinkSince = null;
    _rightWinkSince = null;
    _commands.add(command);
  }

  InputImage? _toInputImage(CameraImage image, CameraDescription camera) {
    final rotation =
        InputImageRotationValue.fromRawValue(camera.sensorOrientation);
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    if (image.planes.isEmpty) return null;
    final bytes = image.planes.length == 1
        ? image.planes.first.bytes
        : _concatenatePlanes(image.planes);

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  Uint8List _concatenatePlanes(List<Plane> planes) {
    final builder = BytesBuilder(copy: false);
    for (final plane in planes) {
      builder.add(plane.bytes);
    }
    return builder.toBytes();
  }

  @override
  void dispose() {
    stop();
    _commands.close();
    super.dispose();
  }
}
