// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'bindings.dart' as native;

class EngineException implements Exception {
  EngineException(this.message);
  final String message;
  @override
  String toString() => message;
}

class TranslatorFiles {
  const TranslatorFiles({
    required this.model,
    required this.sourceVocab,
    required this.targetVocab,
    required this.shortlist,
  });

  final String model;
  final String sourceVocab;
  final String targetVocab;
  final String shortlist;
}

/// Recognizes live sound in one language, on its own thread. Sound is mono, 16 kHz, 16-bit.
class SpeechRecognizer {
  SpeechRecognizer._(this._worker);

  static Future<SpeechRecognizer> start({
    required String model,
    required String vad,
    required String language,
    int threads = 2,
  }) async => SpeechRecognizer._(await _Worker.spawn(_speechWorker, (model, vad, language, threads)));

  final _Worker _worker;

  /// Returns the engine's events for this piece of sound (see tinyasr_session_new in tinyasr.h).
  Future<List<dynamic>> push(Uint8List pcm16) async =>
      jsonDecode(await _worker.ask(TransferableTypedData.fromList([pcm16])) as String) as List;

  /// Ends the recording and returns the last events. The next [push] starts a new one.
  Future<List<dynamic>> finish() async => jsonDecode(await _worker.ask(null) as String) as List;

  Future<void> close() => _worker.close();
}

/// Translates text on its own thread, either with TinyTranslate or Mozilla Bergamot.
class TextTranslator {
  TextTranslator._(this._worker);

  static Future<TextTranslator> start(List<TranslatorFiles> steps) async {
    assert(steps.length == 1 || steps.length == 2);
    return TextTranslator._(await _Worker.spawn(_translationWorker, steps));
  }

  static Future<TextTranslator> startTinyTranslate({
    required String core,
    required String srcLang,
    required String srcIn,
    required String tgtLang,
    required String tgtOut,
    int threads = 4,
    int beam = 4,
  }) async => TextTranslator._(
    await _Worker.spawn(_tinyTranslateWorker, (core, srcLang, srcIn, tgtLang, tgtOut, threads, beam)),
  );

  final _Worker _worker;

  Future<String> translate(String text) async => await _worker.ask(text) as String;

  Future<void> close() => _worker.close();
}

typedef _Handler = ({Object? Function(Object? message) handle, void Function() close});

/// A long-lived isolate that answers messages one by one, in order.
class _Worker {
  _Worker._(this._commands, this._answers);

  final SendPort _commands;
  final StreamIterator<dynamic> _answers;
  Future<void> _last = Future.value();
  bool _closed = false;

  static Future<_Worker> spawn<T>(_Handler Function(T) create, T argument) async {
    final port = ReceivePort();
    await Isolate.spawn(_run<T>, (port.sendPort, create, argument), onExit: port.sendPort);
    final answers = StreamIterator<dynamic>(port);
    final commands = _value(await answers.moveNext() ? answers.current : null) as SendPort;
    return _Worker._(commands, answers);
  }

  static void _run<T>((SendPort, _Handler Function(T), T) setup) {
    final (answers, create, argument) = setup;
    final _Handler handler;
    try {
      handler = create(argument);
    } catch (e) {
      answers.send((ok: false, value: '$e'));
      return;
    }
    final commands = ReceivePort();
    answers.send((ok: true, value: commands.sendPort));
    commands.listen((message) {
      if (message == #close) {
        handler.close();
        commands.close();
        return;
      }
      try {
        answers.send((ok: true, value: handler.handle(message)));
      } catch (e) {
        answers.send((ok: false, value: '$e'));
      }
    });
  }

  static Object? _value(dynamic answer) {
    if (answer is! ({bool ok, Object? value})) throw EngineException('The engine stopped');
    if (!answer.ok) throw EngineException('${answer.value}');
    return answer.value;
  }

  Future<Object?> ask(Object? message) {
    if (_closed) throw EngineException('The engine is closed');
    final answer = _last.then((_) async {
      _commands.send(message);
      return _value(await _answers.moveNext() ? _answers.current : null);
    });
    _last = answer.then((_) {}, onError: (_) {});
    return answer;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _last;
    _commands.send(#close);
    // The isolate's exit is the last message.
    await _answers.moveNext();
    await _answers.cancel();
  }
}

const _errorLength = 512;

T _withStrings<T>(List<String> values, T Function(List<Pointer<Utf8>> strings, Pointer<Utf8> error) body) =>
    using((arena) {
      final error = arena<Uint8>(_errorLength).cast<Utf8>();
      error.cast<Uint8>().value = 0;
      return body([for (final v in values) v.toNativeUtf8(allocator: arena)], error);
    });

_Handler _speechWorker((String, String, String, int) setup) {
  final (model, vad, language, threads) = setup;
  final models = _withStrings([model, vad], (s, error) {
    final models = native.asrLoad(s[0], s[1], error, _errorLength);
    if (models == nullptr) throw EngineException(error.toDartString());
    return models;
  });
  native.asrSetThreads(models, threads);

  Pointer<native.AsrSession> open() => _withStrings([language], (s, error) {
    final session = native.asrSessionNew(models, s[0], nullptr, 0, 0, error, _errorLength);
    if (session == nullptr) throw EngineException(error.toDartString());
    return session;
  });

  var session = open();
  return (
    handle: (message) {
      if (message == null) {
        final events = native.asrSessionFinish(session).toDartString();
        native.asrSessionFree(session);
        session = open();
        return events;
      }
      final pcm = (message as TransferableTypedData).materialize().asInt16List();
      return using((arena) {
        final samples = arena<Float>(pcm.length);
        final list = samples.asTypedList(pcm.length);
        for (var i = 0; i < pcm.length; i++) {
          list[i] = pcm[i] / 32768;
        }
        return native.asrSessionPush(session, samples, pcm.length).toDartString();
      });
    },
    close: () {
      native.asrSessionFree(session);
      native.asrFree(models);
    },
  );
}

_Handler _translationWorker(List<TranslatorFiles> steps) {
  final translators = <Pointer<native.Translator>>[];
  for (final step in steps) {
    translators.add(
      _withStrings([step.model, step.sourceVocab, step.targetVocab, step.shortlist], (s, error) {
        final translator = native.translatorNew(s[0], s[1], s[2], s[3], error, _errorLength);
        if (translator == nullptr) throw EngineException(error.toDartString());
        return translator;
      }),
    );
  }
  return (
    handle: (message) => _withStrings([message as String], (s, error) {
      final pivot = translators.length > 1 ? translators[1] : nullptr;
      final result = native.translate(translators[0], pivot, s[0], error, _errorLength);
      if (result == nullptr) throw EngineException(error.toDartString());
      return result.toDartString();
    }),
    close: () => translators.forEach(native.translatorFree),
  );
}

_Handler _tinyTranslateWorker((String, String, String, String, String, int, int) setup) {
  final (corePath, srcLang, srcIn, tgtLang, tgtOut, threads, beam) = setup;
  final translator = _withStrings([corePath, srcLang, srcIn, tgtLang, tgtOut], (s, error) {
    final core = native.tinyTranslateCoreLoad(s[0], error, _errorLength);
    if (core == nullptr) throw EngineException(error.toDartString());
    try {
      final tr = native.tinyTranslateLoad(core, s[1], s[2], s[3], s[4], error, _errorLength);
      if (tr == nullptr) throw EngineException(error.toDartString());
      return tr;
    } finally {
      native.tinyTranslateCoreFree(core);
    }
  });
  native.tinyTranslateSetThreads(translator, threads);
  return (
    handle: (message) => _withStrings([message as String], (s, _) {
      final result = native.tinyTranslate(translator, s[0], 0, 0, beam, 0, nullptr);
      if (result == nullptr) throw EngineException('The text could not be translated');
      try {
        return result.toDartString();
      } finally {
        native.tinyTranslateStringFree(result);
      }
    }),
    close: () => native.tinyTranslateFree(translator),
  );
}
