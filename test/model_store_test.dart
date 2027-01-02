// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plury_live/catalog.dart';
import 'package:plury_live/model_store.dart';

void main() {
  late Directory folder;
  late HttpServer server;
  late ModelStore store;
  late List<int> body;
  var requests = 0;
  Completer<void>? hold;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('plury_live_test');
    body = gzip.encode(List.generate(300000, (i) => i * i % 251));
    requests = 0;
    hold = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests++;
      final response = request.response
        ..contentLength = body.length
        ..bufferOutput = false;
      try {
        response.add(body.sublist(0, 1000));
        await response.flush();
        await hold?.future;
        response.add(body.sublist(1000));
        await response.close();
      } on Exception {
        // The client went away.
      }
    });
    store = ModelStore(folder);
  });

  tearDown(() async {
    store.dispose();
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  ModelPack pack({String? hash, int? size}) => ModelPack('speech/xx', [
    ModelFile(
      id: 'speech/xx/model',
      url: Uri.parse('http://127.0.0.1:${server.port}/xx.gz'),
      size: size ?? body.length,
      sha256: hash ?? sha256.convert(body).toString(),
    ),
  ]);

  List<File> stored() => folder.listSync(recursive: true).whereType<File>().toList();

  test('downloads, checks and unpacks, once', () async {
    final p = pack();
    final progress = <int>[];
    await store.download([p], onProgress: progress.add);
    expect(store.has(p), isTrue);
    expect(await store.fileFor(p.files.single).readAsBytes(), gzip.decode(body));
    expect(progress.last, body.length);
    await store.download([p]);
    expect(requests, 1);
  });

  test('keeps nothing of a file with the wrong checksum', () async {
    final p = pack(hash: '0' * 64);
    await expectLater(store.download([p]), throwsA(isA<HttpException>()));
    expect(store.has(p), isFalse);
    expect(stored(), isEmpty);
  });

  test('refuses a file larger than expected', () async {
    await expectLater(store.download([pack(size: body.length - 1)]), throwsA(isA<HttpException>()));
    expect(stored(), isEmpty);
  });

  test('can be cancelled', () async {
    hold = Completer<void>();
    final result = expectLater(
      store.download([pack()], onProgress: (_) => store.cancel()),
      throwsA(isA<DownloadCancelled>()),
    );
    await result;
    hold!.complete();
    expect(stored(), isEmpty);
  });

  test('deletes a pack', () async {
    final p = pack();
    await store.download([p]);
    await store.delete(p);
    expect(store.has(p), isFalse);
    expect(stored(), isEmpty);
  });

  test('stores tinytranslate packs with .ttpack ending', () async {
    final p = ModelPack('tinytranslate/fa', [
      ModelFile(
        id: 'tinytranslate/fa/lang',
        url: Uri.parse('http://127.0.0.1:${server.port}/fa.ttpack.gz'),
        size: body.length,
        sha256: sha256.convert(body).toString(),
      ),
    ]);
    await store.download([p]);
    expect(store.fileFor(p.files.single).path, endsWith('.ttpack'));
  });
}
