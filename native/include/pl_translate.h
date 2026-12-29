// SPDX-License-Identifier: GPL-3.0-or-later
// A small C interface to the Bergamot translation engine, for Dart's FFI.
#ifndef PL_TRANSLATE_H
#define PL_TRANSLATE_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct pl_translator pl_translator;

// Loads one translation direction from uncompressed files. source_vocab and target_vocab are the same path for models
// with a shared vocabulary. Returns NULL on failure, with the reason in err.
pl_translator *pl_translator_new(const char *model, const char *source_vocab, const char *target_vocab,
                                 const char *shortlist, char *err, size_t err_len);

// Translates UTF-8 text. pivot may be NULL; otherwise the result of t is translated again with pivot (for example
// Persian to English, then English to German). The returned UTF-8 string belongs to t and is valid until the next call
// with t. Returns NULL on failure, with the reason in err. A translator must not be used by two threads at once.
const char *pl_translate(pl_translator *t, pl_translator *pivot, const char *text, char *err, size_t err_len);

void pl_translator_free(pl_translator *t);

#ifdef __cplusplus
}
#endif
#endif
