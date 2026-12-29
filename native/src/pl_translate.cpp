// SPDX-License-Identifier: GPL-3.0-or-later
#include "pl_translate.h"

#include <cstdio>
#include <exception>
#include <memory>
#include <string>
#include <vector>

#include "common/logging.h"
#include "translator/parser.h"
#include "translator/response.h"
#include "translator/response_options.h"
#include "translator/service.h"
#include "translator/translation_model.h"

using marian::bergamot::BlockingService;
using marian::bergamot::Response;
using marian::bergamot::ResponseOptions;
using marian::bergamot::TranslationModel;

namespace {

void setError(char *err, size_t errLen, const char *message) {
  if (err != nullptr && errLen > 0) std::snprintf(err, errLen, "%s", message);
}

std::string quoted(const char *path) {
  std::string out = "'";
  for (const char *c = path; *c != '\0'; ++c) {
    if (*c == '\'') out += '\'';
    out += *c;
  }
  return out + "'";
}

// One service for the process: it owns the engine's loggers, which are global.
BlockingService &service() {
  static BlockingService instance{BlockingService::Config{}};
  return instance;
}

}  // namespace

struct pl_translator {
  std::shared_ptr<TranslationModel> model;
  std::string result;
};

extern "C" {

pl_translator *pl_translator_new(const char *model, const char *source_vocab, const char *target_vocab,
                                 const char *shortlist, char *err, size_t err_len) {
  if (model == nullptr || source_vocab == nullptr || target_vocab == nullptr || shortlist == nullptr) {
    setError(err, err_len, "a model file is missing");
    return nullptr;
  }
  try {
    // By default the engine ends the process on an error.
    marian::setThrowExceptionOnAbort(true);
    service();
    // The settings Firefox uses for the same models.
    std::string config = "models: [" + quoted(model) + "]\n" +                                  //
                         "vocabs: [" + quoted(source_vocab) + ", " + quoted(target_vocab) + "]\n" +  //
                         "shortlist: [" + quoted(shortlist) + ", false]\n" +                    //
                         "beam-size: 1\n"
                         "normalize: 1.0\n"
                         "word-penalty: 0\n"
                         "max-length-break: 128\n"
                         "mini-batch-words: 1024\n"
                         "workspace: 128\n"
                         "max-length-factor: 2.0\n"
                         "skip-cost: true\n"
                         "cpu-threads: 0\n"
                         "quiet: true\n"
                         "quiet-translation: true\n"
                         "ssplit-mode: paragraph\n"
                         "alignment: soft\n"
                         "gemm-precision: int8shiftAlphaAll\n";
    auto options = marian::bergamot::parseOptionsFromString(config, /*validate=*/false);
    auto t = std::make_unique<pl_translator>();
    t->model = std::make_shared<TranslationModel>(options);
    return t.release();
  } catch (const std::exception &e) {
    setError(err, err_len, e.what());
  } catch (...) {
    setError(err, err_len, "the translation model could not be loaded");
  }
  return nullptr;
}

const char *pl_translate(pl_translator *t, pl_translator *pivot, const char *text, char *err, size_t err_len) {
  if (t == nullptr || text == nullptr) {
    setError(err, err_len, "no translator or text");
    return nullptr;
  }
  try {
    std::vector<std::string> sources{text};
    std::vector<ResponseOptions> options(1);
    std::vector<Response> responses =
        pivot == nullptr ? service().translateMultiple(t->model, std::move(sources), options)
                         : service().pivotMultiple(t->model, pivot->model, std::move(sources), options);
    t->result = responses.at(0).target.text;
    return t->result.c_str();
  } catch (const std::exception &e) {
    setError(err, err_len, e.what());
  } catch (...) {
    setError(err, err_len, "the text could not be translated");
  }
  return nullptr;
}

void pl_translator_free(pl_translator *t) { delete t; }

}  // extern "C"
