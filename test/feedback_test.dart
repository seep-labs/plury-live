// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plury_live/catalog.dart';
import 'package:plury_live/feedback.dart';

void main() {
  final catalog = Catalog.parse(File('assets/catalog.json').readAsStringSync());
  final pair = LanguagePair(catalog.language('fa')!, catalog.language('en')!);

  late Directory folder;
  late HttpServer server;
  late int answer;
  final received = <Map<String, dynamic>>[];

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('plury_live_test');
    received.clear();
    answer = HttpStatus.noContent;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      received.add(jsonDecode(await utf8.decodeStream(request)) as Map<String, dynamic>);
      request.response.statusCode = answer;
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    folder.deleteSync(recursive: true);
  });

  FeedbackOutbox open({int? port}) => FeedbackOutbox(
    File('${folder.path}/feedback.json'),
    appVersion: '1.2.3 (4)',
    system: 'Android X',
    address: Uri.parse('http://127.0.0.1:${port ?? server.port}/api/feedback'),
  );

  test('sends exactly what the form shows', () async {
    final outbox = open();
    expect(await outbox.send(outbox.write(FeedbackKind.translation, 'سلام is wrong', pair: pair)), isTrue);
    expect(received.single..remove('id'), {
      'kind': 'translation',
      'message': 'سلام is wrong',
      'spoken': 'fa',
      'read': 'en',
      'app': '1.2.3 (4)',
      'system': 'Android X',
    });
    expect(outbox.waiting, 0);
    expect(folder.listSync(), isEmpty);
  });

  test('keeps a message without a connection, also when the app closes, and sends it later', () async {
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = free.port;
    await free.close();
    final offline = open(port: port);
    expect(await offline.send(offline.write(FeedbackKind.idea, 'Read it aloud')), isFalse);

    final later = open();
    expect(later.waiting, 1);
    await later.sendWaiting();
    expect(received.single['message'], 'Read it aloud');
    expect(later.waiting, 0);
    expect(open().waiting, 0);
  });

  test('keeps a message when the server has a problem, and sends it again under the same id', () async {
    answer = HttpStatus.serviceUnavailable;
    final outbox = open();
    expect(await outbox.send(outbox.write(FeedbackKind.problem, 'It stops')), isFalse);
    answer = HttpStatus.noContent;
    await outbox.sendWaiting();
    expect(received.map((r) => r['id']).toSet(), hasLength(1));
    expect(outbox.waiting, 0);
  });

  test('a waiting message can be deleted', () async {
    answer = HttpStatus.serviceUnavailable;
    final outbox = open();
    await outbox.send(outbox.write(FeedbackKind.problem, 'It stops'));
    await outbox.deleteWaiting();
    expect(open().waiting, 0);
  });

  test('names the system of an iPhone plainly', () {
    expect(FeedbackOutbox.systemText('ios', 'Version 27.3 (Build 24D60)'), 'iOS 27.3');
    expect(FeedbackOutbox.systemText('ios', 'Version 26.0.1 (Build 23A355)'), 'iOS 26.0.1');
  });

  test("leaves out the name of an Android build, which can hold the phone's model", () {
    expect(FeedbackOutbox.systemText('android', 'AP3A.240905.015.S928BXXU4'), 'Android');
  });

  test('starts empty when its file is damaged', () {
    File('${folder.path}/feedback.json').writeAsStringSync('[{"id":');
    expect(open().waiting, 0);
  });
}
