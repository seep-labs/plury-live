// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'catalog.dart';
import 'engine/live_engine.dart';
import 'model_store.dart';
import 'transcript.dart';

enum LiveState { idle, starting, listening, stopping }

/// Where the sound comes from. Tests use their own.
abstract interface class SoundSource {
  /// Mono, 16 kHz, 16-bit sound; null when the user did not allow the microphone.
  Future<Stream<Uint8List>?> start();
  Future<void> stop();
  Future<void> dispose();
}

class Microphone implements SoundSource {
  final _recorder = AudioRecorder();

  @override
  Future<Stream<Uint8List>?> start() async {
    if (!await _recorder.hasPermission()) return null;
    return _recorder.startStream(
      const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1),
    );
  }

  @override
  Future<void> stop() => _recorder.stop();

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Listens, recognizes and translates for one [LanguagePair].
class LiveController extends ChangeNotifier {
  LiveController({
    required this.catalog,
    required this.store,
    required this.pair,
    SoundSource? sound,
    this.keepScreenOn = _keepScreenOn,
  }) : _sound = sound ?? Microphone();

  final Catalog catalog;
  final ModelStore store;
  final LanguagePair pair;
  final SoundSource _sound;
  final Future<void> Function(bool on) keepScreenOn;

  final transcript = Transcript();

  /// Translation of the sentence still being spoken.
  String draftTranslation = '';
  LiveState state = LiveState.idle;
  String? error;

  /// How loud the sound is now, from 0 to 1.
  final level = ValueNotifier<double>(0);

  SpeechRecognizer? _recognizer;
  TextTranslator? _translator;
  StreamSubscription<Uint8List>? _subscription;

  final _waiting = Queue<Sentence>();
  String _translatedDraft = '';
  Future<void>? _translating;
  Future<void> _recognizing = Future.value();
  final _buffer = BytesBuilder(copy: false);
  bool _disposed = false;

  /// 100 ms of sound per step, so the work between isolates stays small.
  static const _stepBytes = 16000 * 2 ~/ 10;

  static Future<void> _keepScreenOn(bool on) => WakelockPlus.toggle(enable: on);

  Future<void> start() async {
    if (state != LiveState.idle) return;
    error = null;
    _setState(LiveState.starting);
    try {
      await _load();
      final stream = await _sound.start();
      if (stream == null) {
        error = 'Plury Live needs the microphone to hear you. Allow it in the phone’s settings.';
        _setState(LiveState.idle);
        return;
      }
      if (_disposed) return;
      _subscription = stream.listen(_onSound, onError: (Object e) => _fail(e));
      _setState(LiveState.listening);
      await keepScreenOn(true);
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> stop() async {
    if (state != LiveState.listening) return;
    _setState(LiveState.stopping);
    try {
      await _sound.stop();
      await _subscription?.cancel();
      _subscription = null;
      if (_buffer.isNotEmpty) _recognize(_buffer.takeBytes());
      await _recognizing;
      _show(await _recognizer!.finish(), last: true);
      await _translating;
      await keepScreenOn(false);
    } catch (e) {
      debugPrint('Stopping failed: $e');
      error ??= 'Something went wrong while translating.';
    }
    _setState(LiveState.idle);
  }

  void clear() {
    transcript.clear();
    _waiting.clear();
    draftTranslation = _translatedDraft = '';
    notifyListeners();
  }

  /// All finished sentences, as they were said and translated.
  String get spokenText => [for (final s in transcript.sentences) s.text].join('\n');
  String get translatedText => [for (final s in transcript.sentences) ?s.translation].join('\n');

  Future<void> _load() async {
    String path(ModelPack pack, String name) => store.fileFor(pack.file(name)!).path;
    _recognizer ??= await SpeechRecognizer.start(
      model: path(pair.spoken.speech!, 'model'),
      vad: path(catalog.vad, 'model'),
      language: pair.spoken.speechCode!,
    );
    _translator ??= await TextTranslator.start([
      for (final pack in pair.translation)
        TranslatorFiles(
          model: path(pack, 'model'),
          sourceVocab: path(pack, pack.file('vocab') != null ? 'vocab' : 'srcVocab'),
          targetVocab: path(pack, pack.file('vocab') != null ? 'vocab' : 'trgVocab'),
          shortlist: path(pack, 'lexicalShortlist'),
        ),
    ]);
  }

  void _onSound(Uint8List sound) {
    _buffer.add(sound);
    if (_buffer.length < _stepBytes) return;
    final bytes = _buffer.takeBytes();
    // A sample is two bytes; keep half of one for the next step.
    final whole = bytes.length & ~1;
    if (whole < bytes.length) _buffer.add(Uint8List.sublistView(bytes, whole));
    final step = Uint8List.sublistView(bytes, 0, whole);
    if (!_disposed) level.value = loudness(step);
    _recognize(step);
  }

  /// Quiet rooms are near 0 and a clear voice is near 1.
  @visibleForTesting
  static double loudness(Uint8List sound) {
    final samples = ByteData.sublistView(sound);
    final count = sound.length ~/ 2;
    if (count == 0) return 0;
    var sum = 0.0;
    for (var i = 0; i < count; i++) {
      final sample = samples.getInt16(i * 2, Endian.little) / 32768;
      sum += sample * sample;
    }
    if (sum == 0) return 0;
    final decibels = 10 * log(sum / count) / ln10;
    return ((decibels + 55) / 40).clamp(0, 1);
  }

  void _recognize(Uint8List sound) {
    _recognizing = _recognizing.then((_) async {
      if (_disposed || error != null) return;
      try {
        _show(await _recognizer!.push(sound));
      } catch (e) {
        _fail(e);
      }
    });
  }

  void _show(List<dynamic> events, {bool last = false}) {
    if (_disposed || (events.isEmpty && !last)) return;
    final finished = transcript.add(events, last: last);
    if (finished.isNotEmpty) {
      finished.first.provisional = draftTranslation;
      _waiting.addAll(finished);
      draftTranslation = _translatedDraft = '';
    }
    notifyListeners();
    _translating ??= _translate().whenComplete(() => _translating = null);
  }

  /// Finished sentences first, each once; then the sentence being spoken, skipping versions that are already old.
  Future<void> _translate() async {
    while (!_disposed && error == null) {
      try {
        if (_waiting.isNotEmpty) {
          final sentence = _waiting.removeFirst();
          sentence.translation = await _translator!.translate(withWesternDigits(sentence.text));
        } else {
          final draft = transcript.draft.trim();
          if (draft == _translatedDraft) return;
          final translation = draft.isEmpty ? '' : await _translator!.translate(withWesternDigits(draft));
          _translatedDraft = draft;
          // The sentence may have ended meanwhile; its own translation comes next.
          if (_waiting.isEmpty) draftTranslation = translation;
        }
      } catch (e) {
        _fail(e);
      }
      if (!_disposed) notifyListeners();
    }
  }

  void _fail(Object e) {
    if (_disposed) return;
    debugPrint('Live translation failed: $e');
    error = 'Something went wrong while translating.';
    unawaited(_subscription?.cancel());
    _subscription = null;
    unawaited(_sound.stop().catchError((_) {}));
    unawaited(keepScreenOn(false).catchError((_) {}));
    _setState(LiveState.idle);
  }

  void _setState(LiveState value) {
    if (_disposed) return;
    state = value;
    if (value != LiveState.listening) level.value = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_close());
    level.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    await _subscription?.cancel();
    if (state == LiveState.listening) {
      await _sound.stop();
      await keepScreenOn(false);
    }
    await _sound.dispose();
    await _recognizer?.close();
    await _translator?.close();
  }
}
