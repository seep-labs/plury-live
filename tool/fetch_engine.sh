#!/usr/bin/env bash
# Fetches the pinned source of the translation engine (Bergamot, from Mozilla's repository) and PCRE2 into
# third_party/. Run once after cloning, and again when a version below changes.
set -euo pipefail

TRANSLATIONS_REV=69c16b73f5e907466799d79e14b8df2241479c41
PCRE2_TAG=pcre2-10.47
TINYTRANSLATE_REV=7a5531ca12c0712394664dd7dc9f94d888c9a6c5

cd "$(dirname "$0")/../third_party"

fetch() { # directory, repository, revision, [paths to check out]
  local dir=$1 url=$2 rev=$3
  shift 3
  if [ ! -d "$dir/.git" ]; then
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
  fi
  if [ $# -gt 0 ]; then git -C "$dir" sparse-checkout set "$@"; fi
  git -C "$dir" fetch -q --depth 1 --filter=blob:none origin "$rev"
  git -C "$dir" checkout -q --force FETCH_HEAD
}

fetch translations https://github.com/mozilla/translations "$TRANSLATIONS_REV" inference
fetch pcre2 https://github.com/PCRE2Project/pcre2 "$PCRE2_TAG"
fetch tinytranslate https://github.com/dkaraush/tinytranslate "$TINYTRANSLATE_REV" src include

# Only the submodules a phone build needs, not the training ones.
marian=inference/marian-fork/src/3rd_party
git -C translations submodule update -q --init --depth 1 --force \
  inference/3rd_party/ssplit-cpp $marian/sentencepiece $marian/intgemm $marian/ruy $marian/simd_utils
git -C pcre2 submodule update -q --init --depth 1 deps/sljit
git -C translations/$marian/ruy submodule update -q --init --depth 1 --force third_party/cpuinfo
# The engine's build fetches the remaining ones by itself; they are for servers, graphics cards and browsers.
for name in nccl fbgemm simple-websocket-server onnxjs; do
  git -C translations config "submodule.inference/marian/src/3rd_party/$name.update" none
done
git -C translations/$marian/ruy config submodule.googletest.update none
# Lets Apple's compiler build the engine, lets iPhones newer than the 12 use their fast multiplication, and keeps the
# folder names of the computer that builds the app out of it.
patch -s -p1 -d translations < ../tool/engine.patch
echo "Engine source is ready in third_party/"
