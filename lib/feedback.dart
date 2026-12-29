// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';

enum FeedbackKind {
  translation('Wrong translation'),
  speech('Speech not understood'),
  problem('Another problem'),
  idea('Idea for a feature');

  const FeedbackKind(this.label);

  final String label;
}

/// What the user wrote, and everything that is sent with it.
class FeedbackReport {
  FeedbackReport({
    required this.kind,
    required this.message,
    required this.app,
    required this.system,
    this.spoken,
    this.read,
  }) : id = _randomId();

  FeedbackReport.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      kind = FeedbackKind.values.byName(json['kind'] as String),
      message = json['message'] as String,
      spoken = json['spoken'] as String?,
      read = json['read'] as String?,
      app = json['app'] as String,
      system = json['system'] as String;

  static const longestMessage = 2000;

  /// New for each report, so that one sent twice is stored once. It says nothing about the phone or the user.
  final String id;
  final FeedbackKind kind;
  final String message;

  /// Language codes.
  final String? spoken;
  final String? read;

  /// The versions of the app and of the phone's system.
  final String app;
  final String system;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'message': message,
    'spoken': ?spoken,
    'read': ?read,
    'app': app,
    'system': system,
  };

  static String _randomId() {
    final random = Random.secure();
    return [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }
}

/// Sends feedback, and keeps on the phone what could not be sent yet. Only what the user chose to send gets here.
class FeedbackOutbox extends ChangeNotifier {
  FeedbackOutbox(this.file, {required this.appVersion, String? system, HttpClient? client, Uri? address})
    : system = system ?? _phoneSystem(),
      _client = client ?? HttpClient(),
      _address = address ?? Uri.parse('https://live.plury.app/api/feedback') {
    _client.connectionTimeout = _patience;
    _load();
  }

  static const _patience = Duration(seconds: 15);

  final File file;
  final String appVersion;

  /// The phone's system and its version, not the phone's model or name.
  final String system;
  final HttpClient _client;
  final Uri _address;

  final List<FeedbackReport> _waiting = [];
  final _onTheWay = <String>{};
  Future<void> _saving = Future.value();

  int get waiting => _waiting.length;

  /// Android's version as people know it, such as "Android 16", or only "Android" when the phone does not tell.
  static Future<String> androidSystem() async {
    try {
      final version = await const MethodChannel('app.plury.live/system').invokeMethod<String>('androidVersion');
      if (version != null && version.isNotEmpty) return 'Android $version';
    } on Exception catch (e) {
      debugPrint('The Android version is unknown: $e');
    }
    return 'Android';
  }

  static String _phoneSystem() => systemText(Platform.operatingSystem, Platform.operatingSystemVersion);

  /// Such as "iOS 27.3". iPhones give their version as "Version 27.3 (Build 24D60)".
  @visibleForTesting
  static String systemText(String name, String version) => switch (name) {
    'ios' => 'iOS ${RegExp(r'\d+(\.\d+)*').firstMatch(version)?[0] ?? version}',
    // Dart gives the build's name, which can hold the phone's model. See [androidSystem].
    'android' => 'Android',
    _ => '$name $version',
  };

  FeedbackReport write(FeedbackKind kind, String message, {LanguagePair? pair}) => FeedbackReport(
    kind: kind,
    message: message,
    app: appVersion,
    system: system,
    spoken: pair?.spoken.code,
    read: pair?.read.code,
  );

  /// Whether it arrived. Otherwise it is kept for [sendWaiting].
  Future<bool> send(FeedbackReport report) async {
    _waiting.add(report);
    // Before sending: the phone may close the app at any time.
    await _save();
    return _send(report);
  }

  /// Tries again what did not arrive before.
  Future<void> sendWaiting() async {
    for (final report in [..._waiting]) {
      if (_waiting.contains(report)) await _send(report);
    }
  }

  Future<void> deleteWaiting() async {
    _waiting.clear();
    await _save();
  }

  Future<bool> _send(FeedbackReport report) async {
    if (!_onTheWay.add(report.id)) return false;
    try {
      await _post(report).timeout(_patience);
    } on Exception catch (e) {
      debugPrint('Feedback was not sent: $e');
      return false;
    } finally {
      _onTheWay.remove(report.id);
    }
    _waiting.remove(report);
    await _save();
    return true;
  }

  Future<void> _post(FeedbackReport report) async {
    final request = await _client.postUrl(_address);
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(report));
    final response = await request.close();
    await response.drain<void>();
    if (response.statusCode != HttpStatus.noContent) {
      throw HttpException('The server answered ${response.statusCode}', uri: _address);
    }
  }

  void _load() {
    try {
      if (!file.existsSync()) return;
      _waiting.addAll([
        for (final json in jsonDecode(file.readAsStringSync()) as List)
          FeedbackReport.fromJson(json as Map<String, dynamic>),
      ]);
    } catch (e) {
      debugPrint('The waiting feedback could not be read: $e');
    }
  }

  /// One after the other, so that an older list never replaces a newer one.
  Future<void> _save() {
    notifyListeners();
    return _saving = _saving.then((_) async {
      try {
        if (_waiting.isEmpty) {
          if (file.existsSync()) await file.delete();
          return;
        }
        final next = File('${file.path}.new');
        await next.writeAsString(jsonEncode(_waiting), flush: true);
        await next.rename(file.path);
      } on FileSystemException catch (e) {
        debugPrint('The waiting feedback could not be saved: $e');
      }
    });
  }

  @override
  void dispose() {
    _client.close(force: true);
    super.dispose();
  }
}
