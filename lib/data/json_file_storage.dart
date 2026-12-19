import 'dart:convert';
import 'dart:io';

import 'storage.dart';

/// Stores everything in one JSON file. Writes go to a temporary file first and
/// are then renamed over the real one, so a crash mid-write cannot corrupt it.
class JsonFileStorage implements KosmosStorage, BackupCapableKosmosStorage {
  JsonFileStorage(this.file);

  final File file;

  /// Preserves the original V2 file before the first Core-format save.
  ///
  /// The backup is never overwritten. If an existing backup differs from the
  /// current source, migration stops so neither copy is silently discarded.
  @override
  Future<void> backupOriginal() async {
    if (!await file.exists()) return;

    final backup = File('${file.path}.v2-backup');
    final originalBytes = await file.readAsBytes();

    if (await backup.exists()) {
      final backupBytes = await backup.readAsBytes();

      if (!_sameBytes(originalBytes, backupBytes)) {
        throw StateError(
          'Existing V2 backup differs from the current data file: '
          '${backup.path}',
        );
      }

      return;
    }

    await backup.parent.create(recursive: true);
    await file.copy(backup.path);

    final copiedBytes = await backup.readAsBytes();
    if (!_sameBytes(originalBytes, copiedBytes)) {
      await backup.delete();
      throw StateError('V2 backup verification failed: ${backup.path}');
    }
  }

  bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;

    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }

    return true;
  }

  @override
  Future<Map<String, dynamic>?> load() async {
    if (!await file.exists()) return null;
    final text = await file.readAsString();
    if (text.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Fall through: keep the unreadable file instead of overwriting it.
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    await file.rename('${file.path}.corrupt-$stamp');
    return null;
  }

  @override
  Future<void> save(Map<String, dynamic> data) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(file.path);
  }
}
