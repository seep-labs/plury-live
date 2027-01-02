// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'catalog.dart';

class DownloadCancelled implements Exception {}

/// The model files on this phone.
class ModelStore extends ChangeNotifier {
  ModelStore(this.folder, {HttpClient? client}) : _client = client ?? HttpClient() {
    _client.connectionTimeout = const Duration(seconds: 20);
    // The files are gzip archives themselves; the client must not unpack them before they are checked.
    _client.autoUncompress = false;
  }

  final Directory folder;
  final HttpClient _client;
  Completer<void> _cancel = Completer();
  HttpClientRequest? _request;

  /// The unpacked file. Its name holds the checksum, so a newer model in an app update is downloaded again.
  /// The translation engines go by the endings.
  File fileFor(ModelFile file) {
    final ending = file.id.toLowerCase().endsWith('vocab')
        ? 'spm'
        : file.url.path.endsWith('.ttpack.gz')
        ? 'ttpack'
        : 'bin';
    return File('${folder.path}/${file.id}.${file.sha256.substring(0, 12)}.$ending');
  }

  bool has(ModelPack pack) => pack.files.every((f) => fileFor(f).existsSync());

  List<ModelPack> missing(List<ModelPack> packs) => [
    for (final pack in packs)
      if (!has(pack)) pack,
  ];

  /// Downloads, checks and unpacks what is missing of [packs]. [onProgress] gets the bytes received so far.
  /// Files that arrived completely are kept when a later one fails.
  Future<void> download(List<ModelPack> packs, {void Function(int received)? onProgress}) async {
    _cancel = Completer();
    var received = 0;
    try {
      for (final pack in packs) {
        for (final file in pack.files) {
          if (fileFor(file).existsSync()) {
            received += file.size;
            onProgress?.call(received);
            continue;
          }
          final before = received;
          await _download(file, (n) => onProgress?.call(received = before + n));
        }
      }
    } on Exception {
      if (_cancel.isCompleted) throw DownloadCancelled();
      rethrow;
    } finally {
      _request = null;
      notifyListeners();
    }
  }

  void cancel() {
    if (!_cancel.isCompleted) _cancel.complete();
    _request?.abort();
  }

  Future<void> _download(ModelFile file, void Function(int) onProgress) async {
    if (_cancel.isCompleted) throw DownloadCancelled();
    final target = fileFor(file);
    await target.parent.create(recursive: true);
    final partial = File('${target.path}.part');
    final out = partial.openWrite();
    StreamIterator<List<int>>? chunks;
    try {
      final request = await _unlessCancelled(_client.getUrl(file.url));
      _request = request;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await _unlessCancelled(request.close());
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('The server answered ${response.statusCode}', uri: file.url);
      }
      var received = 0;
      var unflushed = 0;
      Digest? digest;
      final hash = sha256.startChunkedConversion(
        ChunkedConversionSink.withCallback((digests) => digest = digests.single),
      );
      final unpack = gzip.decoder.startChunkedConversion(_Unclosed(out));
      chunks = StreamIterator(response.timeout(const Duration(seconds: 30)));
      while (await _unlessCancelled(chunks.moveNext())) {
        final chunk = chunks.current;
        received += chunk.length;
        if (received > file.size) throw HttpException('The file is larger than expected', uri: file.url);
        hash.add(chunk);
        unpack.add(chunk);
        unflushed += chunk.length;
        if (unflushed >= 1 << 20) {
          await out.flush();
          unflushed = 0;
        }
        onProgress(received);
      }
      hash.close();
      if (digest.toString() != file.sha256) {
        throw HttpException('The downloaded file is damaged', uri: file.url);
      }
      unpack.close();
      await out.flush();
      await out.close();
      await partial.rename(target.path);
    } finally {
      unawaited(chunks?.cancel());
      await out.close();
      if (partial.existsSync()) await partial.delete();
    }
  }

  /// A cancelled download must not wait for a slow server.
  Future<T> _unlessCancelled<T>(Future<T> step) =>
      Future.any([step, _cancel.future.then((_) => throw DownloadCancelled())]);

  Future<void> delete(ModelPack pack) async {
    final directory = Directory('${folder.path}/${pack.id}');
    if (directory.existsSync()) await directory.delete(recursive: true);
    notifyListeners();
  }

  @override
  void dispose() {
    _client.close(force: true);
    super.dispose();
  }
}

/// Passes data on, and leaves closing the file to the download.
class _Unclosed implements Sink<List<int>> {
  _Unclosed(this._out);

  final IOSink _out;

  @override
  void add(List<int> data) => _out.add(data);

  @override
  void close() {}
}
