// SPDX-License-Identifier: GPL-3.0-or-later

/// The C functions of the native engine (third_party/tinyasr/include/tinyasr.h, native/include/pl_translate.h).
/// hook/build.dart compiles the library and ties it to this file.
library;

import 'dart:ffi';

import 'package:ffi/ffi.dart';

final class AsrModels extends Opaque {}

final class AsrSession extends Opaque {}

final class Translator extends Opaque {}

final class TinyTranslateCore extends Opaque {}

final class TinyTranslateTranslator extends Opaque {}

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

@Native<Pointer<TinyTranslateCore> Function(Pointer<Utf8>, Pointer<Utf8>, Size)>(symbol: 'tinytranslate_core_load_file')
external Pointer<TinyTranslateCore> tinyTranslateCoreLoad(Pointer<Utf8> path, Pointer<Utf8> error, int errorLength);

@Native<Void Function(Pointer<TinyTranslateCore>)>(symbol: 'tinytranslate_core_free')
external void tinyTranslateCoreFree(Pointer<TinyTranslateCore> core);

@Native<
  Pointer<TinyTranslateTranslator> Function(
    Pointer<TinyTranslateCore>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Size,
  )
>(symbol: 'tinytranslate_load_file')
external Pointer<TinyTranslateTranslator> tinyTranslateLoad(
  Pointer<TinyTranslateCore> core,
  Pointer<Utf8> srcLang,
  Pointer<Utf8> srcIn,
  Pointer<Utf8> tgtLang,
  Pointer<Utf8> tgtOut,
  Pointer<Utf8> error,
  int errorLength,
);

@Native<Void Function(Pointer<TinyTranslateTranslator>)>(symbol: 'tinytranslate_free')
external void tinyTranslateFree(Pointer<TinyTranslateTranslator> translator);

@Native<Void Function(Pointer<TinyTranslateTranslator>, Uint32)>(symbol: 'tinytranslate_set_threads')
external void tinyTranslateSetThreads(Pointer<TinyTranslateTranslator> translator, int threads);

@Native<
  Pointer<Utf8> Function(Pointer<TinyTranslateTranslator>, Pointer<Utf8>, Size, Int, Uint32, Uint16, Pointer<Size>)
>(symbol: 'tinytranslate_translate')
external Pointer<Utf8> tinyTranslate(
  Pointer<TinyTranslateTranslator> translator,
  Pointer<Utf8> text,
  int textLen,
  int isHtml,
  int beam,
  int ctrlMask,
  Pointer<Size> outLen,
);

@Native<Void Function(Pointer<Utf8>)>(symbol: 'tinytranslate_string_free')
external void tinyTranslateStringFree(Pointer<Utf8> text);
