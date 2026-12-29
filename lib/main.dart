// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';
import 'feedback.dart';
import 'model_store.dart';
import 'ui/about_page.dart';
import 'ui/languages_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicenses();
  final catalog = Catalog.parse(await rootBundle.loadString('assets/catalog.json'));
  // Not in the phone's backup: the models can be downloaded again.
  final support = await getApplicationSupportDirectory();
  final app = await PackageInfo.fromPlatform();
  final feedback = FeedbackOutbox(
    File('${support.path}/feedback.json'),
    appVersion: '${app.version} (${app.buildNumber})',
    system: Platform.isAndroid ? await FeedbackOutbox.androidSystem() : null,
  );
  // What the user sent without a connection.
  unawaited(feedback.sendWaiting());
  AppLifecycleListener(onResume: feedback.sendWaiting);
  runApp(
    PluryLiveApp(
      catalog: catalog,
      store: ModelStore(Directory('${support.path}/models')),
      feedback: feedback,
      preferences: await SharedPreferences.getInstance(),
    ),
  );
}

class PluryLiveApp extends StatelessWidget {
  const PluryLiveApp({
    super.key,
    required this.catalog,
    required this.store,
    required this.feedback,
    required this.preferences,
  });

  final Catalog catalog;
  final ModelStore store;
  final FeedbackOutbox feedback;
  final SharedPreferences preferences;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Plury Live',
    debugShowCheckedModeBanner: false,
    theme: pluryTheme(Brightness.light),
    darkTheme: pluryTheme(Brightness.dark),
    home: LanguagesPage(catalog: catalog, store: store, feedback: feedback, preferences: preferences),
  );
}
