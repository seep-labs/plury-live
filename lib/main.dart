// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';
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
  runApp(
    PluryLiveApp(
      catalog: catalog,
      store: ModelStore(Directory('${support.path}/models')),
      preferences: await SharedPreferences.getInstance(),
    ),
  );
}

class PluryLiveApp extends StatelessWidget {
  const PluryLiveApp({super.key, required this.catalog, required this.store, required this.preferences});

  final Catalog catalog;
  final ModelStore store;
  final SharedPreferences preferences;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Plury Live',
    debugShowCheckedModeBanner: false,
    theme: pluryTheme(Brightness.light),
    darkTheme: pluryTheme(Brightness.dark),
    home: LanguagesPage(catalog: catalog, store: store, preferences: preferences),
  );
}
