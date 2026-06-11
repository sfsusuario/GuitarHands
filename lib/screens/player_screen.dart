import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../controllers/playback_controller.dart';
import '../models/guitar_tab.dart';
import '../services/app_settings.dart';
import '../services/face_gesture_service.dart';
import '../services/library_service.dart';
import '../services/tone_player.dart';
import '../widgets/fretboard_view.dart';
import '../widgets/note_river.dart';

/// Reproductor: mástil animado + mano 3D + tira de notas + controles.
class PlayerScreen extends StatefulWidget {
  final TabLibraryEntry entry;

  const PlayerScreen({super.key, required this.entry});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final PlaybackController _controller = PlaybackController();
  final TonePlayer _tones = TonePlayer();
  StreamSubscription<FaceCommand>? _gestureSub;
  late final FaceGestureService _gestures;
  late final AppSettings _settings;
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _gestures = context.read<FaceGestureService>();
    _settings = context.read<AppSettings>();
    _controller.onEventStart = _onEventStart;
    _applyWakelock(_settings.keepScreenOn);
    _loadTab();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncGestures());
  }

  void _onEventStart(TabEvent event) {
    if (_settings.tonesEnabled) _tones.playEvent(event);
  }

  /// Mantiene (o libera) la pantalla encendida; en plataformas sin soporte
  /// falla en silencio.
  Future<void> _applyWakelock(bool on) async {
    try {
      on ? await WakelockPlus.enable() : await WakelockPlus.disable();
    } catch (_) {}
  }

  Future<void> _loadTab() async {
    final library = context.read<LibraryService>();
    final settings = context.read<AppSettings>();
    try {
      final tab = await library.loadTab(widget.entry);
      _controller.loadTab(tab);
      _controller.setSpeed(settings.playbackSpeed);
    } catch (e) {
      _loadError = 'No se pudo cargar la tablatura: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _syncGestures() async {
    final settings = context.read<AppSettings>();
    final gestures = context.read<FaceGestureService>();
    if (settings.gesturesEnabled && gestures.isSupported) {
      await _enableGestures(gestures);
    }
  }

  Future<void> _enableGestures(FaceGestureService gestures) async {
    final ok = await gestures.start();
    if (!ok) {
      if (mounted && gestures.error != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(gestures.error!)));
      }
      return;
    }
    _gestureSub ??= gestures.commands.listen(_onGestureCommand);
  }

  void _onGestureCommand(FaceCommand command) {
    String feedback;
    switch (command) {
      case FaceCommand.togglePlay:
        _controller.togglePlay();
        feedback = _controller.isPlaying ? 'Reproduciendo' : 'Pausado';
      case FaceCommand.rewind:
        _controller.rewindMeasure();
        feedback = 'Atrás';
      case FaceCommand.forward:
        _controller.stepForward();
        feedback = 'Adelante';
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gesto: $feedback'),
          duration: const Duration(milliseconds: 700),
        ),
      );
    }
  }

  Future<void> _toggleGestures(bool value) async {
    final settings = context.read<AppSettings>();
    final gestures = context.read<FaceGestureService>();

    if (value && !gestures.isSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Los gestos faciales requieren la cámara de un dispositivo móvil (Android/iOS).'),
        ),
      );
      return;
    }

    await settings.setGesturesEnabled(value);
    if (value) {
      await _enableGestures(gestures);
    } else {
      await _gestureSub?.cancel();
      _gestureSub = null;
      await gestures.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _gestureSub?.cancel();
    _gestures.stop();
    _tones.dispose();
    _applyWakelock(false);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final gestures = context.watch<FaceGestureService>();
    final gesturesOn =
        settings.gesturesEnabled && gestures.isSupported && gestures.isRunning;

    return Scaffold(
      backgroundColor: const Color(0xFF11141B),
      appBar: AppBar(
        title: Text(widget.entry.title, overflow: TextOverflow.ellipsis),
        backgroundColor: const Color(0xFF1B2030),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: gesturesOn
                ? 'Gestos faciales activados'
                : 'Activar gestos faciales',
            icon: Icon(
              gesturesOn ? Icons.face_retouching_natural : Icons.face_outlined,
              color: gesturesOn ? Colors.greenAccent : null,
            ),
            onPressed: () => _toggleGestures(!settings.gesturesEnabled),
          ),
          IconButton(
            tooltip: 'Ayuda de gestos',
            icon: const Icon(Icons.help_outline),
            onPressed: _showGestureHelp,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Text(_loadError!,
                      style: const TextStyle(color: Colors.white70)))
              : Column(
                  children: [
                    _SpeedBar(controller: _controller),
                    Expanded(flex: 5, child: FretboardView(controller: _controller)),
                    const _FingerLegend(),
                    Expanded(flex: 2, child: NoteRiver(controller: _controller)),
                    _Controls(
                      controller: _controller,
                      tonesEnabled: settings.tonesEnabled,
                      keepScreenOn: settings.keepScreenOn,
                      onToggleTones: () =>
                          _settings.setTonesEnabled(!_settings.tonesEnabled),
                      onToggleKeepScreenOn: () async {
                        final value = !_settings.keepScreenOn;
                        await _settings.setKeepScreenOn(value);
                        await _applyWakelock(value);
                      },
                    ),
                  ],
                ),
    );
  }

  void _showGestureHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gestos faciales'),
        content: const Text(
          'Con los gestos activados, la cámara frontal reconoce:\n\n'
          '😑 Ambos ojos cerrados (½ segundo): pausar / reanudar\n'
          '😉 Guiño con el ojo izquierdo: retroceder un compás\n'
          '😜 Guiño con el ojo derecho: avanzar\n\n'
          'Disponible solo en dispositivos móviles con cámara frontal. '
          'Actívalos o desactívalos con el icono de la cara.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }
}

class _FingerLegend extends StatelessWidget {
  const _FingerLegend();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 14,
        children: [
          for (var f = 1; f <= 4; f++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 7,
                  backgroundColor: kFingerColors[f],
                  child: Text('$f',
                      style: const TextStyle(fontSize: 9, color: Colors.white)),
                ),
                const SizedBox(width: 4),
                Text(kFingerNames[f - 1],
                    style:
                        const TextStyle(color: Colors.white60, fontSize: 11)),
              ],
            ),
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(radius: 7, backgroundColor: Color(0xFF26A69A)),
              SizedBox(width: 4),
              Text('al aire',
                  style: TextStyle(color: Colors.white60, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Control de velocidad grande, encima del mástil: a la vista y fácil de
/// graduar mientras se practica.
class _SpeedBar extends StatelessWidget {
  final PlaybackController controller;

  const _SpeedBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Container(
          color: const Color(0xFF161B27),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Row(
            children: [
              const Icon(Icons.speed, color: Colors.white70, size: 26),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 8,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 13),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 22),
                  ),
                  child: Slider(
                    value: controller.speed,
                    min: PlaybackController.minSpeed,
                    max: PlaybackController.maxSpeed,
                    // Pasos de 0.05x: permiten ritmos de práctica muy lentos.
                    divisions: 39,
                    label: '${controller.speed.toStringAsFixed(2)}x',
                    activeColor: Colors.lightBlueAccent,
                    onChanged: (v) {
                      controller.setSpeed(v);
                      context.read<AppSettings>().setPlaybackSpeed(v);
                    },
                  ),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  '${controller.speed.toStringAsFixed(2)}x',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  final PlaybackController controller;
  final bool tonesEnabled;
  final bool keepScreenOn;
  final VoidCallback onToggleTones;
  final VoidCallback onToggleKeepScreenOn;

  const _Controls({
    required this.controller,
    required this.tonesEnabled,
    required this.keepScreenOn,
    required this.onToggleTones,
    required this.onToggleKeepScreenOn,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Container(
          color: const Color(0xFF1B2030),
          padding: EdgeInsets.fromLTRB(
              12, 4, 12, 10 + MediaQuery.of(context).viewPadding.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Barra de progreso.
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 7),
                ),
                child: Slider(
                  value: controller.progress.toDouble(),
                  activeColor: Colors.amberAccent,
                  onChanged: controller.tab.isEmpty
                      ? null
                      : (v) => controller.seekToProgress(v),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Reiniciar',
                    icon: const Icon(Icons.replay, color: Colors.white70),
                    onPressed: controller.restart,
                  ),
                  IconButton(
                    tooltip: 'Nota anterior',
                    icon: const Icon(Icons.skip_previous, color: Colors.white),
                    onPressed: controller.stepBack,
                  ),
                  IconButton.filled(
                    tooltip: controller.isPlaying ? 'Pausar' : 'Reproducir',
                    style: IconButton.styleFrom(
                        backgroundColor: Colors.amberAccent),
                    icon: Icon(
                      controller.isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.black,
                      size: 30,
                    ),
                    onPressed: controller.togglePlay,
                  ),
                  IconButton(
                    tooltip: 'Siguiente nota',
                    icon: const Icon(Icons.skip_next, color: Colors.white),
                    onPressed: controller.stepForward,
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: tonesEnabled
                        ? 'Silenciar tonos de las notas'
                        : 'Reproducir tonos de las notas',
                    icon: Icon(
                      tonesEnabled ? Icons.music_note : Icons.music_off,
                      color: tonesEnabled
                          ? Colors.lightBlueAccent
                          : Colors.white38,
                    ),
                    onPressed: onToggleTones,
                  ),
                  IconButton(
                    tooltip: keepScreenOn
                        ? 'Pantalla siempre encendida (tocar para permitir '
                            'que se apague)'
                        : 'Mantener la pantalla encendida',
                    icon: Icon(
                      keepScreenOn
                          ? Icons.lightbulb
                          : Icons.lightbulb_outline,
                      color:
                          keepScreenOn ? Colors.amberAccent : Colors.white38,
                    ),
                    onPressed: onToggleKeepScreenOn,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
