import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/json_file_storage.dart';
import 'data/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // App-private folder: survives restarts, is not shared with other apps.
  final dir = await getApplicationSupportDirectory();
  final store = KosmosStore(
    storage: JsonFileStorage(File('${dir.path}/kosmos/data.json')),
  );
  await store.load();
  store.seedExamplesOnce();

  runApp(KosmosApp(store: store));
}
