// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

/// A file the app downloads: gzip-compressed at [url], checked against [sha256] and stored unpacked.
class ModelFile {
  const ModelFile({required this.id, required this.url, required this.size, required this.sha256});

  /// Path below the models folder, for example `translation/fa-en/model`.
  final String id;
  final Uri url;
  final int size;
  final String sha256;
}

/// The files for one task: recognizing a language or a few, or translating in one direction.
class ModelPack {
  const ModelPack(this.id, this.files);

  final String id;
  final List<ModelFile> files;

  int get size => files.fold(0, (sum, file) => sum + file.size);

  ModelFile? file(String name) => files.where((f) => f.id.endsWith('/$name')).firstOrNull;
}

class Language {
  const Language({
    required this.code,
    required this.name,
    required this.nativeName,
    this.speech,
    this.speechCode,
    this.toEnglish,
    this.fromEnglish,
  });

  final String code;
  final String name;
  final String nativeName;

  /// The speech pack that recognizes this language, and its code there. Null: it can only be read.
  final ModelPack? speech;
  final String? speechCode;
  final ModelPack? toEnglish;
  final ModelPack? fromEnglish;

  bool get isEnglish => code == 'en';
  bool get canBeSpoken => speech != null && (isEnglish || toEnglish != null);
  bool get canBeRead => isEnglish || fromEnglish != null;
  bool get isRightToLeft => const {'ar', 'fa', 'he', 'ug', 'ur'}.contains(code);
}

/// Speaking one language and reading another. Between two languages other than English, it goes through English.
class LanguagePair {
  LanguagePair(this.spoken, this.read) : assert(spoken.canBeSpoken && read.canBeRead && spoken.code != read.code);

  final Language spoken;
  final Language read;

  List<ModelPack> get translation => [if (!spoken.isEnglish) spoken.toEnglish!, if (!read.isEnglish) read.fromEnglish!];

  bool get goesThroughEnglish => translation.length == 2;
}

class Catalog {
  Catalog._(this.languages, this.vad, this.packs);

  factory Catalog.parse(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;

    ModelFile file(String id, Map<String, dynamic> f) =>
        ModelFile(id: id, url: Uri.parse(f['url'] as String), size: f['size'] as int, sha256: f['sha256'] as String);

    final speech = {
      for (final MapEntry(:key, :value) in (json['speech'] as Map<String, dynamic>).entries)
        key: ModelPack('speech/$key', [file('speech/$key/model', value as Map<String, dynamic>)]),
    };
    final translation = {
      for (final MapEntry(:key, :value) in (json['translation'] as Map<String, dynamic>).entries)
        key: ModelPack('translation/$key', [
          for (final MapEntry(key: kind, value: f) in (value as Map<String, dynamic>).entries)
            file('translation/$key/$kind', f as Map<String, dynamic>),
        ]),
    };
    final languages = [
      for (final l in (json['languages'] as List).cast<Map<String, dynamic>>())
        Language(
          code: l['code'] as String,
          name: l['name'] as String,
          nativeName: l['nativeName'] as String,
          speech: speech[(l['speech'] as Map<String, dynamic>?)?['model']],
          speechCode: (l['speech'] as Map<String, dynamic>?)?['code'] as String?,
          toEnglish: translation[l['toEnglish']],
          fromEnglish: translation[l['fromEnglish']],
        ),
    ]..sort((a, b) => a.name.compareTo(b.name));
    final vad = ModelPack('vad', [file('vad/model', json['vad'] as Map<String, dynamic>)]);
    return Catalog._(languages, vad, {
      for (final pack in [vad, ...speech.values, ...translation.values]) pack.id: pack,
    });
  }

  final List<Language> languages;

  /// Finds speech in the sound; every language needs it.
  final ModelPack vad;
  final Map<String, ModelPack> packs;

  Language? language(String? code) => languages.where((l) => l.code == code).firstOrNull;

  List<ModelPack> packsFor(LanguagePair pair) => [vad, pair.spoken.speech!, ...pair.translation];

  /// What a pack is for, in words.
  String describe(ModelPack pack) {
    if (pack.id == vad.id) return 'Finding speech';
    for (final l in languages) {
      if (l.toEnglish?.id == pack.id) return '${_sharing((o) => o.toEnglish, pack)} to English';
      if (l.fromEnglish?.id == pack.id) return 'English to ${l.name}';
    }
    return 'Speech: ${_sharing((o) => o.speech, pack)}';
  }

  String _sharing(ModelPack? Function(Language) of, ModelPack pack) =>
      languages.where((l) => of(l)?.id == pack.id).map((l) => l.name).join(', ');
}
