// SPDX-License-Identifier: GPL-3.0-or-later

/// The C functions of the native engine (third_party/tinyasr/include/tinyasr.h, native/include/pl_translate.h).
/// hook/build.dart compiles the library and ties it to this file.
library;

import 'dart:ffi';

import 'package:ffi/ffi.dart';

final class AsrModels extends Opaque {}

final class AsrSession extends Opaque {}

final class Translator extends Opaque {}

@Native<Pointer<AsrModels> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Size)>(symbol: 'tinyasr_load_file')
external Pointer<AsrModels> asrLoad(Pointer<Utf8> model, Pointer<Utf8> vad, Pointer<Utf8> error, int errorLength);

@Native<Void Function(Pointer<AsrModels>)>(symbol: 'tinyasr_free')
external void asrFree(Pointer<AsrModels> models);

@Native<Void Function(Pointer<AsrModels>, Uint32)>(symbol: 'tinyasr_set_threads')
external void asrSetThreads(Pointer<AsrModels> models, int threads);

@Native<
  Pointer<AsrSession> Function(
    Pointer<AsrModels>,
    Pointer<Utf8>,
    Pointer<NativeFunction<Double Function()>>,
    Uint32,
    Int,
    Pointer<Utf8>,
    Size,
  )
>(symbol: 'tinyasr_session_new')
external Pointer<AsrSession> asrSessionNew(
  Pointer<AsrModels> models,
  Pointer<Utf8> language,
  Pointer<NativeFunction<Double Function()>> clock,
  int beam,
  int lowCpu,
  Pointer<Utf8> error,
  int errorLength,
);

@Native<Pointer<Utf8> Function(Pointer<AsrSession>, Pointer<Float>, Size)>(symbol: 'tinyasr_session_push')
external Pointer<Utf8> asrSessionPush(Pointer<AsrSession> session, Pointer<Float> samples, int count);

@Native<Pointer<Utf8> Function(Pointer<AsrSession>)>(symbol: 'tinyasr_session_finish')
external Pointer<Utf8> asrSessionFinish(Pointer<AsrSession> session);

@Native<Void Function(Pointer<AsrSession>)>(symbol: 'tinyasr_session_free')
external void asrSessionFree(Pointer<AsrSession> session);

@Native<Pointer<Translator> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Size)>(
  symbol: 'pl_translator_new',
)
external Pointer<Translator> translatorNew(
  Pointer<Utf8> model,
  Pointer<Utf8> sourceVocab,
  Pointer<Utf8> targetVocab,
  Pointer<Utf8> shortlist,
  Pointer<Utf8> error,
  int errorLength,
);

@Native<Pointer<Utf8> Function(Pointer<Translator>, Pointer<Translator>, Pointer<Utf8>, Pointer<Utf8>, Size)>(
  symbol: 'pl_translate',
)
external Pointer<Utf8> translate(
  Pointer<Translator> translator,
  Pointer<Translator> pivot,
  Pointer<Utf8> text,
  Pointer<Utf8> error,
  int errorLength,
);

@Native<Void Function(Pointer<Translator>)>(symbol: 'pl_translator_free')
external void translatorFree(Pointer<Translator> translator);
