import 'dart:io';

import 'package:path/path.dart' as p;

class AppPaths {
  AppPaths({required this.documentsDirectory, required this.cacheDirectory});

  final Directory documentsDirectory;
  final Directory cacheDirectory;

  Directory get downloadsDirectory =>
      Directory(p.join(documentsDirectory.path, 'downloads'));

  String get databasePath => p.join(documentsDirectory.path, 'jmcomic_h.db');

  Future<void> ensure() async {
    for (final directory in [
      documentsDirectory,
      cacheDirectory,
      downloadsDirectory,
    ]) {
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
    }
  }
}
