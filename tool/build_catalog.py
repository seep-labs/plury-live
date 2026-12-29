#!/usr/bin/env python3
"""Writes assets/catalog.json: the languages of the app and the model files it downloads for them.

Speech models come from a TinyASR checkout (their hashes are computed from it), translation models from Mozilla's
published list. Every translation file is downloaded once to compute its SHA-256, about 2.5 GB in total.

usage: tool/build_catalog.py <TinyASR checkout>
"""
import concurrent.futures
import hashlib
import json
import pathlib
import subprocess
import sys
import urllib.request
import zlib

MODELS = "https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data"

# code: (English name, own name, speech model file, code in that model, translation code to English, from English)
# A dash means there is no such model.
LANGUAGES = """
af|Afrikaans|Afrikaans|nl-sv-no-da-is-af|af|af|af
ar|Arabic|العربية|ar|ar|ar|ar
az|Azerbaijani|Azərbaycanca|tr-az|az|-|az
be|Belarusian|Беларуская|be|be|be|be
bg|Bulgarian|Български|bg-sr-hr-bs-sl-mk|bg|bg|bg
bn|Bengali|বাংলা|bn|bn|bn|bn
bs|Bosnian|Bosanski|bg-sr-hr-bs-sl-mk|bs|hbs|bs
ca|Catalan|Català|-|-|ca|ca
cs|Czech|Čeština|pl-cs-sk|cs|cs|cs
da|Danish|Dansk|nl-sv-no-da-is-af|da|da|da
de|German|Deutsch|fr-de|de|de|de
el|Greek|Ελληνικά|el|el|el|el
en|English|English|en-es-it-pt|en|-|-
es|Spanish|Español|en-es-it-pt|es|es|es
et|Estonian|Eesti|hu-fi-et|et|et|et
eu|Basque|Euskara|-|-|eu|eu
fa|Persian|فارسی|fa|fa|fa|fa
fi|Finnish|Suomi|hu-fi-et|fi|fi|fi
fr|French|Français|fr-de|fr|fr|fr
gl|Galician|Galego|-|-|gl|gl
gu|Gujarati|ગુજરાતી|gu-bn-pa-si-or-as|gu|gu|gu
he|Hebrew|עברית|he|he|he|he
hi|Hindi|हिन्दी|hi-mr-ur|hi|hi|hi
hr|Croatian|Hrvatski|bg-sr-hr-bs-sl-mk|hr|hbs|hr
hu|Hungarian|Magyar|hu-fi-et|hu|hu|hu
id|Indonesian|Bahasa Indonesia|id-ms|id|id|id
is|Icelandic|Íslenska|nl-sv-no-da-is-af|is|is|is
it|Italian|Italiano|en-es-it-pt|it|it|it
ja|Japanese|日本語|ja|ja|ja|ja
kn|Kannada|ಕನ್ನಡ|ta-te-kn-ml|kn|kn|kn
ko|Korean|한국어|ko|ko|ko|ko
lt|Lithuanian|Lietuvių|lt-lv|lt|lt|lt
lv|Latvian|Latviešu|lt-lv|lv|lv|lv
ml|Malayalam|മലയാളം|ta-te-kn-ml|ml|ml|ml
mr|Marathi|मराठी|hi-mr-ur|mr|mr|mr
ms|Malay|Bahasa Melayu|id-ms|ms|ms|ms
nb|Norwegian|Norsk|nl-sv-no-da-is-af|no-Bokmål|nb|nb
nl|Dutch|Nederlands|nl-sv-no-da-is-af|nl|nl|nl
pl|Polish|Polski|pl-cs-sk|pl|pl|pl
pt|Portuguese|Português|en-es-it-pt|pt|pt|pt
ro|Romanian|Română|ro-sq|ro|ro|ro
ru|Russian|Русский|en-ru-uk|ru|ru|ru
sk|Slovak|Slovenčina|pl-cs-sk|sk|sk|sk
sl|Slovenian|Slovenščina|bg-sr-hr-bs-sl-mk|sl|sl|sl
sq|Albanian|Shqip|ro-sq|sq|sq|sq
sr|Serbian|Српски|bg-sr-hr-bs-sl-mk|sr|hbs|sr
sv|Swedish|Svenska|nl-sv-no-da-is-af|sv|sv|sv
ta|Tamil|தமிழ்|ta-te-kn-ml|ta|ta|ta
te|Telugu|తెలుగు|ta-te-kn-ml|te|te|te
th|Thai|ไทย|th-lo|th|th|th
tl|Filipino|Filipino|-|-|tl|tl
tr|Turkish|Türkçe|tr-az|tr|tr|tr
ug|Uyghur|ئۇيغۇرچە|-|-|ug|ug
uk|Ukrainian|Українська|en-ru-uk|uk|uk|uk
ur|Urdu|اردو|hi-mr-ur|ur|ur|ur
vi|Vietnamese|Tiếng Việt|vi|vi|vi|vi
zh|Chinese (Simplified)|简体中文|zh|zh-Hans|zh|zh
zh_hant|Chinese (Traditional)|繁體中文|zh|zh-Hant|zh_hant|zh_hant
"""


def describe(url, chunks):
    """Size and SHA-256 of the .gz file as downloaded, and its size once unpacked."""
    digest, size, unpacked, gz = hashlib.sha256(), 0, 0, zlib.decompressobj(31)
    for chunk in chunks:
        digest.update(chunk)
        size += len(chunk)
        unpacked += len(gz.decompress(chunk))
    unpacked += len(gz.flush())
    if not gz.eof:
        raise ValueError(f"{url}: not a complete gzip file")
    return {"url": url, "size": size, "sha256": digest.hexdigest(), "unpackedSize": unpacked}


def read(source, n=1 << 20):
    with source:
        while chunk := source.read(n):
            yield chunk


def remote(url):
    for attempt in range(3):
        try:
            return describe(url, read(urllib.request.urlopen(url, timeout=60)))
        except (OSError, ValueError):
            if attempt == 2:
                raise


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    tinyasr = pathlib.Path(sys.argv[1])
    revision = subprocess.check_output(["git", "-C", tinyasr, "rev-parse", "HEAD"], text=True).strip()
    base = f"https://raw.githubusercontent.com/dkaraush/tinyasr/{revision}/models/"

    def local(name):
        return describe(base + name, read(open(tinyasr / "models" / name, "rb")))

    with urllib.request.urlopen(MODELS + "/db/models.json") as response:
        published = json.load(response)

    languages, speech, jobs = [], {}, {}
    pool = concurrent.futures.ThreadPoolExecutor(12)
    for line in LANGUAGES.strip().splitlines():
        code, name, own, model, model_code, to_en, from_en = line.split("|")
        language = {"code": code, "name": name, "nativeName": own}
        if model != "-":
            language["speech"] = {"model": model, "code": model_code}
            speech.setdefault(model, None)
        for key, pair in (("toEnglish", f"{to_en}-en"), ("fromEnglish", f"en-{from_en}")):
            if "-" in (to_en if key == "toEnglish" else from_en):
                continue
            language[key] = pair
            released = [m for m in published["models"][pair] if m["releaseStatus"] in ("Release", "Release Android")]
            if not released:
                sys.exit(f"{pair}: no released model")
            newest = released[-1]
            for kind, file in newest["files"].items():
                jobs[pair, kind] = pool.submit(remote, f"{MODELS}/{file['path']}")
        languages.append(language)

    speech = {m: local(m + ".tzf.gz") for m in speech}
    translation = {}
    for (pair, kind), job in jobs.items():
        translation.setdefault(pair, {})[kind] = job.result()

    catalog = {
        "tinyasrRevision": revision,
        "translationModelsGenerated": published["generated"],
        "vad": local("silero_vad.onnx.gz"),
        "languages": languages,
        "speech": speech,
        "translation": translation,
    }
    out = pathlib.Path(__file__).parent.parent / "assets" / "catalog.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps(catalog, ensure_ascii=False, indent=1) + "\n")
    print(f"{len(languages)} languages, {len(speech)} speech models, {len(translation)} translation directions")


main()
