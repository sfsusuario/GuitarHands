import 'package:flutter/foundation.dart';

import '../models/guitar_tab.dart';
import '../services/fingering_engine.dart';

/// Controla la reproducción animada de una tablatura: posición temporal,
/// play/pausa, velocidad y navegación (atrás/adelante).
///
/// El tiempo avanza en "pasos" musicales (ver [TabParser.timePerColumn]);
/// un widget con Ticker debe llamar a [tick] con el delta en segundos.
class PlaybackController extends ChangeNotifier {
  GuitarTab _tab = const GuitarTab(title: '', events: []);
  List<FingeringFrame> _frames = [];

  double _time = 0;
  bool _playing = false;
  double _speed = 1.0;

  /// Se invoca cuando la reproducción alcanza un evento nuevo (también al
  /// saltar de nota con los botones, pero no al arrastrar la barra de
  /// progreso). Útil para reproducir tonos o efectos por nota.
  void Function(TabEvent event)? onEventStart;
  int _firedEventIndex = -1;

  /// Pasos musicales por segundo a velocidad 1x.
  static const double baseStepsPerSecond = 3.0;

  GuitarTab get tab => _tab;
  double get time => _time;
  bool get isPlaying => _playing;
  double get speed => _speed;
  double get duration => _tab.duration;
  double get progress => duration == 0 ? 0 : (_time / duration).clamp(0, 1);

  void loadTab(GuitarTab tab) {
    _tab = tab;
    _frames = FingeringEngine.compute(tab);
    _time = 0;
    _playing = false;
    _firedEventIndex = -1;
    notifyListeners();
  }

  /// Índice del último evento cuyo tiempo ya pasó (-1 si ninguno).
  int get currentEventIndex {
    final events = _tab.events;
    var index = -1;
    for (var i = 0; i < events.length; i++) {
      if (events[i].time <= _time + 1e-9) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }

  TabEvent? get currentEvent {
    final i = currentEventIndex;
    return i >= 0 ? _tab.events[i] : null;
  }

  FingeringFrame get currentFingering {
    final i = currentEventIndex;
    if (i < 0 || i >= _frames.length) return FingeringFrame.rest;
    return _frames[i];
  }

  FingeringFrame? fingeringAt(int index) =>
      index >= 0 && index < _frames.length ? _frames[index] : null;

  /// Eventos próximos a partir del actual (para previsualización).
  List<TabEvent> upcomingEvents(int count) {
    final start = currentEventIndex + 1;
    if (start >= _tab.events.length) return const [];
    final end = (start + count).clamp(0, _tab.events.length);
    return _tab.events.sublist(start, end);
  }

  void tick(double dtSeconds) {
    if (!_playing) return;
    _time += dtSeconds * baseStepsPerSecond * _speed;
    if (_time >= duration) {
      _time = duration;
      _playing = false;
    }
    _fireNewEvent();
    notifyListeners();
  }

  void play() {
    if (_tab.isEmpty) return;
    if (_time >= duration) {
      _time = 0;
      _firedEventIndex = -1;
    }
    _playing = true;
    notifyListeners();
  }

  void pause() {
    _playing = false;
    notifyListeners();
  }

  void togglePlay() => _playing ? pause() : play();

  /// Rango de velocidad: desde muy lento (5%) hasta el doble.
  static const double minSpeed = 0.02;
  static const double maxSpeed = 1.0;

  void setSpeed(double value) {
    _speed = value.clamp(minSpeed, maxSpeed);
    notifyListeners();
  }

  void seekToProgress(double p) {
    _time = (p.clamp(0.0, 1.0)) * duration;
    // Al arrastrar no se dispara onEventStart: sincronizar sin avisar.
    _firedEventIndex = currentEventIndex;
    notifyListeners();
  }

  /// Retrocede al evento anterior al actual.
  void stepBack() => _jumpToEvent(currentEventIndex - 1);

  /// Avanza al siguiente evento.
  void stepForward() => _jumpToEvent(currentEventIndex + 1);

  /// Retrocede aprox. un compás (4 pasos).
  void rewindMeasure() {
    _time = (_time - 4.0).clamp(0.0, duration);
    notifyListeners();
  }

  void restart() {
    _time = 0;
    _firedEventIndex = -1;
    notifyListeners();
  }

  void _jumpToEvent(int index) {
    final events = _tab.events;
    if (events.isEmpty) return;
    final i = index.clamp(0, events.length - 1);
    _time = events[i].time;
    _fireNewEvent();
    notifyListeners();
  }

  /// Dispara [onEventStart] si la posición actual cae en un evento distinto
  /// al último notificado.
  void _fireNewEvent() {
    final i = currentEventIndex;
    if (i == _firedEventIndex) return;
    _firedEventIndex = i;
    if (i < 0) return;
    final event = _tab.events[i];
    if (event.notes.isNotEmpty) onEventStart?.call(event);
  }
}
