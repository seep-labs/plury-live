// SPDX-License-Identifier: GPL-3.0-or-later
// Command-line check of the translation engine: one translation per line of standard input, with its time.
// pl_bench <folder with model.bin, vocab.spm or srcVocab.spm and trgVocab.spm, lexicalShortlist.bin> [second folder to translate through]
#include <chrono>
#include <cstdio>
#include <fstream>
#include <iostream>
#include <string>

#include "pl_translate.h"

static pl_translator *load(const std::string &dir) {
  char err[512] = "";
  bool shared = std::ifstream(dir + "/vocab.spm").good();
  std::string src = dir + (shared ? "/vocab.spm" : "/srcVocab.spm"), trg = dir + (shared ? "/vocab.spm" : "/trgVocab.spm");
  pl_translator *t = pl_translator_new((dir + "/model.bin").c_str(), src.c_str(), trg.c_str(),
                                       (dir + "/lexicalShortlist.bin").c_str(), err, sizeof err);
  if (t == nullptr) std::fprintf(stderr, "%s: %s\n", dir.c_str(), err);
  return t;
}

int main(int argc, char **argv) {
  if (argc < 2) return 2;
  pl_translator *first = load(argv[1]);
  pl_translator *second = argc > 2 ? load(argv[2]) : nullptr;
  if (first == nullptr || (argc > 2 && second == nullptr)) return 1;
  char err[512] = "";
  for (std::string line; std::getline(std::cin, line);) {
    auto start = std::chrono::steady_clock::now();
    const char *out = pl_translate(first, second, line.c_str(), err, sizeof err);
    double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();
    std::printf("%7.1f ms  %s\n", ms, out != nullptr ? out : err);
  }
  pl_translator_free(first);
  pl_translator_free(second);
}
