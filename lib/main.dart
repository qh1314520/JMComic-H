import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/network/route_book.dart';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'data/local/app_database.dart';
import 'data/local/app_paths.dart';
import 'providers/repositories.dart';
import 'ui/widgets/launch_reveal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // 漫画页是整页位图，默认 100MB 的内存缓存对长章节不够用。
  PaintingBinding.instance.imageCache.maximumSizeBytes = 320 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 600;

  final iconReady = LaunchReveal.warmUpIcon();
  final prefs = await SharedPreferences.getInstance();
  // Only obsolete connection metadata; keep account data and user files.
  for (final key in prefs.getKeys().where((key) => key.startsWith('dav.'))) {
    prefs.remove(key).ignore();
  }
  final routes = RouteBook.shared..init(prefs);
  final epoch = routes.epoch;
  Connectivity().checkConnectivity().then((links) {
    if (routes.epoch == epoch) routes.links(links);
  }).ignore();
  final documents = await getApplicationDocumentsDirectory();
  final cache = await getTemporaryDirectory();
  final paths = AppPaths(documentsDirectory: documents, cacheDirectory: cache);
  await paths.ensure();
  final database = await AppDatabase.open(paths);
  await iconReady;

  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        appPathsProvider.overrideWithValue(paths),
        databaseProvider.overrideWithValue(database),
      ],
      child: const JmComicApp(),
    ),
  );
}
